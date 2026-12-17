import XCTest
@testable import PersonalLedger

final class SmokeTests: XCTestCase {
    func testMoneyParsing() {
        XCTAssertEqual(Money.parse("35.56"), 3556)
    }
}
