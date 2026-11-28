import XCTest
@testable import MacWatt

final class L10nTests: XCTestCase {

    override func tearDown() {
        L10n.apply(.system)
        super.tearDown()
    }

    func testEnglishStrings() {
        L10n.apply(.english)
        XCTAssertEqual(L10n.t("status.charging"), "Charging")
        XCTAssertEqual(L10n.t("settings.language"), "Language")
        XCTAssertEqual(L10n.currencyName("CNY", fallback: "Chinese Yuan"), "Chinese Yuan")
    }

    func testChineseStrings() {
        L10n.apply(.simplifiedChinese)
        XCTAssertEqual(L10n.t("status.charging"), "充电中")
        XCTAssertEqual(L10n.t("section.powerFlow"), "功率流向")
        XCTAssertEqual(L10n.currencyName("CNY", fallback: "Chinese Yuan"), "人民币")
    }

    func testMissingKeyFallsBackToKey() {
        L10n.apply(.english)
        XCTAssertEqual(L10n.t("missing.key"), "missing.key")
    }

    func testLanguageTitles() {
        L10n.apply(.english)
        XCTAssertEqual(AppLanguage.system.title, "Follow System")
        XCTAssertEqual(AppLanguage.english.title, "English")
        XCTAssertEqual(AppLanguage.simplifiedChinese.title, "简体中文")

        L10n.apply(.simplifiedChinese)
        XCTAssertEqual(AppLanguage.system.title, "跟随系统")
    }
}
