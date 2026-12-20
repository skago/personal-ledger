import XCTest
@testable import PersonalLedger

final class CategoryChartColorPolicyTests: XCTestCase {
    typealias Preference = CategoryChartColorPolicy.Preference

    func testPreferredCategoryColorIsKeptAndCollisionsGetFallbackColors() {
        let preferences = [
            Preference(id: "salary", color: "#D97757"),
            Preference(id: "rent", color: "#5D8AA8"),
            Preference(id: "salary-other", color: "#D97757"),
            Preference(id: "late-preferred", color: "#4E79A7")
        ]
        let result = CategoryChartColorPolicy.assignments(for: preferences)

        XCTAssertEqual(result["salary"], "#D97757")
        XCTAssertEqual(result["rent"], "#5D8AA8")
        XCTAssertEqual(result["late-preferred"], "#4E79A7")
        XCTAssertNotEqual(result["salary-other"], "#D97757")
        XCTAssertNotEqual(result["salary-other"], "#5D8AA8")
        XCTAssertNotEqual(result["salary-other"]?.lowercased(), "#4e79a7")
    }

    func testLargeCategorySetGetsUniqueColorsBeyondCuratedPalette() {
        let preferences = (0..<60).map { index in
            Preference(id: "category-\(index)",
                       color: index.isMultiple(of: 2) ? "#D97757" : "#5D8AA8")
        }
        let result = CategoryChartColorPolicy.assignments(for: preferences)
        let colors = Set(result.values.map { $0.lowercased() })

        XCTAssertEqual(result.count, preferences.count)
        XCTAssertEqual(colors.count, preferences.count)
    }

    func testAssignmentIsDeterministicForSameOrderedInput() {
        let preferences = (0..<24).map { index in
            Preference(id: "category-\(index)", color: index.isMultiple(of: 3) ? "#6B9B7D" : "#B46A7A")
        }
        let first = CategoryChartColorPolicy.assignments(for: preferences)
        let second = CategoryChartColorPolicy.assignments(for: preferences)

        XCTAssertEqual(first, second)
        XCTAssertEqual(Set(first.values).count, preferences.count)
    }
}
