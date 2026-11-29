import XCTest
@testable import MacWatt

final class AppSettingsTests: XCTestCase {

    private var suiteName: String!
    private var defaults: UserDefaults!
    private var settings: AppSettings!

    override func setUpWithError() throws {
        try super.setUpWithError()
        suiteName = "MacWattTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        XCTAssertNotNil(defaults)
        settings = AppSettings(defaults: defaults)
    }

    override func tearDownWithError() throws {
        L10n.apply(.system)
        defaults.removePersistentDomain(forName: suiteName)
        settings = nil
        defaults = nil
        suiteName = nil
        try super.tearDownWithError()
    }

    func testDefaultCurrencyFollowsSystem() {
        let expected = Locale.current.currency?.identifier ?? "USD"
        XCTAssertEqual(settings.currencyCode, expected)
        XCTAssertFalse(settings.currencySymbol.isEmpty)
    }

    func testLanguageDefaultsToSystem() {
        XCTAssertEqual(settings.language, .system)
    }

    func testLanguagePersistsAndAppliesImmediately() {
        settings.language = .simplifiedChinese
        XCTAssertEqual(L10n.t("status.charging"), "充电中")

        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(reloaded.language, .simplifiedChinese)
        XCTAssertEqual(L10n.t("status.charging"), "充电中")
    }

    func testCurrencySymbolForKnownCurrencies() {
        settings.currencyCode = "CNY"
        XCTAssertEqual(settings.currencySymbol, "¥")

        settings.currencyCode = "EUR"
        XCTAssertEqual(settings.currencySymbol, "€")

        settings.currencyCode = "GBP"
        XCTAssertEqual(settings.currencySymbol, "£")

        settings.currencyCode = "SGD"
        XCTAssertEqual(settings.currencySymbol, "S$")
    }

    func testUnknownCurrencyFallsBackToSystemSymbol() {
        settings.currencyCode = "XXX"
        XCTAssertEqual(settings.currencySymbol, Locale.current.currencySymbol ?? "$")
    }

    func testCurrencySelectionPersists() {
        settings.currencyCode = "CNY"

        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(reloaded.currencyCode, "CNY")
        XCTAssertEqual(reloaded.currencySymbol, "¥")
    }

    func testMenuBarSettingsPersist() {
        settings.batteryIconStyle = .percentage
        settings.powerDisplay = .systemWatts

        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(reloaded.batteryIconStyle, .percentage)
        XCTAssertEqual(reloaded.powerDisplay, .systemWatts)
    }

    func testDefaultMenuBarSettings() {
        XCTAssertEqual(settings.batteryIconStyle, .none)
        XCTAssertEqual(settings.powerDisplay, .batteryArrows)
    }

    func testLegacyMenuBarModeIsMigrated() {
        let cases: [(String, AppSettings.BatteryIconStyle, AppSettings.PowerDisplay)] = [
            ("batteryArrows", .none, .batteryArrows),
            ("batteryWatts", .none, .batteryWatts),
            ("systemWatts", .none, .systemWatts),
            ("percent", .percentage, .none),
            ("iconAndPercent", .percentage, .none),
            ("iconAndWatts", .icon, .batteryWatts),
            ("icon", .icon, .none),
        ]

        for (raw, icon, power) in cases {
            let suite = "MacWattLegacy-\(UUID().uuidString)"
            let legacyDefaults = UserDefaults(suiteName: suite)!
            defer { legacyDefaults.removePersistentDomain(forName: suite) }
            legacyDefaults.set(raw, forKey: "menuBarMode")

            let migrated = AppSettings(defaults: legacyDefaults)
            XCTAssertEqual(migrated.batteryIconStyle, icon, "legacy \(raw)")
            XCTAssertEqual(migrated.powerDisplay, power, "legacy \(raw)")
        }
    }

    func testAvailableCurrenciesContainsSystemCurrency() {
        let systemCode = Locale.current.currency?.identifier ?? "USD"
        XCTAssertTrue(AppSettings.availableCurrencies.contains { $0.code == systemCode })
    }
}
