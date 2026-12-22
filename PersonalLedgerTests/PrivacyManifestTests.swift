import XCTest

/// Guards the app bundle's privacy manifest against the two regressions that
/// would block an App Store upload: dropping the UserDefaults required-reason
/// declaration, or accidentally claiming tracking/collected data.
final class PrivacyManifestTests: XCTestCase {
    private func manifest() throws -> [String: Any] {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"),
                                "PrivacyInfo.xcprivacy must be copied into the app bundle")
        let data = try Data(contentsOf: url)
        return try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
        )
    }

    func testUserDefaultsIsDeclaredAndNoDataIsCollectedOrTracked() throws {
        let manifest = try manifest()

        XCTAssertEqual(manifest["NSPrivacyTracking"] as? Bool, false)
        XCTAssertEqual((manifest["NSPrivacyTrackingDomains"] as? [Any])?.count, 0)
        XCTAssertEqual((manifest["NSPrivacyCollectedDataTypes"] as? [Any])?.count, 0)

        let accessed = try XCTUnwrap(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let userDefaults = try XCTUnwrap(accessed.first {
            $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryUserDefaults"
        }, "UserDefaults is used for preferences, time-range selection and app-lock flags")
        let reasons = try XCTUnwrap(userDefaults["NSPrivacyAccessedAPITypeReasons"] as? [String])
        XCTAssertEqual(reasons, ["CA92.1"])

        // SafetyBackupStore reads creation/modification dates inside the app
        // container to display and order local safety copies. Apple lists
        // creationDateKey / contentModificationDateKey as required-reason APIs;
        // C617.1 covers metadata of files inside the app's own container.
        let fileTimestamp = try XCTUnwrap(accessed.first {
            $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryFileTimestamp"
        }, "SafetyBackupStore uses creationDateKey/contentModificationDateKey")
        let timestampReasons = try XCTUnwrap(
            fileTimestamp["NSPrivacyAccessedAPITypeReasons"] as? [String]
        )
        XCTAssertEqual(timestampReasons, ["C617.1"])
    }
}
