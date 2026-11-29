import XCTest
@testable import MacWatt

final class EnergyModeTests: XCTestCase {

    override func tearDown() {
        L10n.apply(.system)
        super.tearDown()
    }

    func testParsesEachMode() {
        XCTAssertEqual(EnergyModeStore.parse(" powermode 0"), .lowPower)
        XCTAssertEqual(EnergyModeStore.parse(" powermode 1"), .automatic)
        XCTAssertEqual(EnergyModeStore.parse(" powermode 2"), .highPower)
    }

    func testParsesPowermodeAmongOtherSettings() {
        let output = """
            System-wide power settings:
            Currently in use:
             lidwake              1
             powermode            2
             sleep                0
            """
        XCTAssertEqual(EnergyModeStore.parse(output), .highPower)
    }

    func testUsesLastPowermodeValue() {
        let output = """
            Battery Power:
             powermode            0
            AC Power:
             powermode            2
            """
        XCTAssertEqual(EnergyModeStore.parse(output), .highPower)
    }

    func testUnsupportedOrInvalidValuesReturnNil() {
        XCTAssertNil(EnergyModeStore.parse(""))
        XCTAssertNil(EnergyModeStore.parse(" sleep 1\n displaysleep 2"))
        XCTAssertNil(EnergyModeStore.parse(" powermode 9"))
        XCTAssertNil(EnergyModeStore.parse(" powermode"))
    }

    func testDisplayOrderMatchesSystemSettings() {
        XCTAssertEqual(EnergyMode.displayOrder, [.automatic, .lowPower, .highPower])
    }

    func testLocalizedTitles() {
        L10n.apply(.english)
        XCTAssertEqual(EnergyMode.automatic.title, "Automatic")
        XCTAssertEqual(EnergyMode.lowPower.title, "Low Power")
        XCTAssertEqual(EnergyMode.highPower.title, "High Power")

        L10n.apply(.simplifiedChinese)
        XCTAssertEqual(EnergyMode.automatic.title, "自动")
        XCTAssertEqual(EnergyMode.lowPower.title, "低功耗")
        XCTAssertEqual(EnergyMode.highPower.title, "高功耗")
    }
}
