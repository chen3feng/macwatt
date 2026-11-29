import Foundation
import Combine
import ServiceManagement

final class AppSettings: ObservableObject {

    enum BatteryIconStyle: String, CaseIterable, Identifiable {
        case none
        case icon
        case percentage

        var id: String { rawValue }

        var title: String {
            switch self {
            case .none: return L10n.t("icon.none")
            case .icon: return L10n.t("icon.icon")
            case .percentage: return L10n.t("icon.percentage")
            }
        }
    }

    enum PowerDisplay: String, CaseIterable, Identifiable {
        case none
        case batteryArrows
        case batteryWatts
        case systemWatts

        var id: String { rawValue }

        var title: String {
            switch self {
            case .none: return L10n.t("power.none")
            case .batteryArrows: return L10n.t("power.batteryArrows")
            case .batteryWatts: return L10n.t("power.batteryWatts")
            case .systemWatts: return L10n.t("power.systemWatts")
            }
        }
    }

    struct CurrencyOption: Identifiable, Hashable {
        let code: String
        let symbol: String
        let name: String

        var id: String { code }
    }

    static let currencyOptions: [CurrencyOption] = [
        CurrencyOption(code: "USD", symbol: "$", name: "US Dollar"),
        CurrencyOption(code: "CNY", symbol: "¥", name: "Chinese Yuan"),
        CurrencyOption(code: "EUR", symbol: "€", name: "Euro"),
        CurrencyOption(code: "GBP", symbol: "£", name: "British Pound"),
        CurrencyOption(code: "JPY", symbol: "¥", name: "Japanese Yen"),
        CurrencyOption(code: "HKD", symbol: "HK$", name: "Hong Kong Dollar"),
        CurrencyOption(code: "TWD", symbol: "NT$", name: "New Taiwan Dollar"),
        CurrencyOption(code: "KRW", symbol: "₩", name: "Korean Won"),
        CurrencyOption(code: "INR", symbol: "₹", name: "Indian Rupee"),
        CurrencyOption(code: "AUD", symbol: "A$", name: "Australian Dollar"),
        CurrencyOption(code: "CAD", symbol: "C$", name: "Canadian Dollar"),
        CurrencyOption(code: "SGD", symbol: "S$", name: "Singapore Dollar"),
        CurrencyOption(code: "CHF", symbol: "Fr", name: "Swiss Franc"),
    ]

    static var availableCurrencies: [CurrencyOption] {
        var options = currencyOptions
        let current = Locale.current.currency?.identifier ?? "USD"
        if !options.contains(where: { $0.code == current }) {
            options.insert(
                CurrencyOption(
                    code: current,
                    symbol: Locale.current.currencySymbol ?? current,
                    name: L10n.t("currency.system")
                ),
                at: 0
            )
        }
        return options
    }

    @Published var currencyCode: String {
        didSet { defaults.set(currencyCode, forKey: Keys.currencyCode) }
    }

    var currencySymbol: String {
        Self.availableCurrencies.first(where: { $0.code == currencyCode })?.symbol
            ?? Locale.current.currencySymbol
            ?? "$"
    }

    @Published var language: AppLanguage {
        didSet {
            defaults.set(language.rawValue, forKey: Keys.language)
            L10n.apply(language)
        }
    }

    @Published var batteryIconStyle: BatteryIconStyle {
        didSet { defaults.set(batteryIconStyle.rawValue, forKey: Keys.batteryIconStyle) }
    }

    @Published var powerDisplay: PowerDisplay {
        didSet { defaults.set(powerDisplay.rawValue, forKey: Keys.powerDisplay) }
    }

    @Published var hoverToOpen: Bool {
        didSet { defaults.set(hoverToOpen, forKey: Keys.hoverToOpen) }
    }

    /// When Keep Awake is active, let the display sleep normally by default
    /// and only prevent system idle sleep.
    @Published var keepAwakeAllowDisplaySleep: Bool {
        didSet { defaults.set(keepAwakeAllowDisplaySleep, forKey: Keys.keepAwakeAllowDisplaySleep) }
    }

    @Published var refreshInterval: Double {
        didSet { defaults.set(refreshInterval, forKey: Keys.refreshInterval) }
    }

    @Published var pricePerKWh: Double {
        didSet { defaults.set(pricePerKWh, forKey: Keys.pricePerKWh) }
    }

    @Published var launchAtLogin: Bool {
        didSet {
            defaults.set(launchAtLogin, forKey: Keys.launchAtLogin)
            applyLaunchAtLogin()
        }
    }

    private enum Keys {
        static let language = "language"
        static let batteryIconStyle = "batteryIconStyle"
        static let powerDisplay = "powerDisplay"
        static let legacyMenuBarMode = "menuBarMode"
        static let hoverToOpen = "hoverToOpen"
        static let keepAwakeAllowDisplaySleep = "keepAwakeAllowDisplaySleep"
        static let refreshInterval = "refreshInterval"
        static let pricePerKWh = "pricePerKWh"
        static let currencyCode = "currencyCode"
        static let launchAtLogin = "launchAtLogin"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let store = defaults
        store.register(defaults: [
            Keys.hoverToOpen: true,
            Keys.refreshInterval: 2.0,
            Keys.launchAtLogin: false,
            Keys.keepAwakeAllowDisplaySleep: true,
        ])

        let region = Locale.current.region?.identifier ?? ""
        let defaultPrice = (region == "CN") ? 0.55 : 0.15

        let legacy = Self.legacyMode(store.string(forKey: Keys.legacyMenuBarMode))

        language = AppLanguage(rawValue: store.string(forKey: Keys.language) ?? "") ?? .system
        batteryIconStyle =
            BatteryIconStyle(rawValue: store.string(forKey: Keys.batteryIconStyle) ?? "")
            ?? legacy?.icon
            ?? .none
        powerDisplay =
            PowerDisplay(rawValue: store.string(forKey: Keys.powerDisplay) ?? "")
            ?? legacy?.power
            ?? .batteryArrows
        hoverToOpen = store.bool(forKey: Keys.hoverToOpen)
        keepAwakeAllowDisplaySleep = store.bool(forKey: Keys.keepAwakeAllowDisplaySleep)
        refreshInterval = store.double(forKey: Keys.refreshInterval)
        currencyCode =
            store.string(forKey: Keys.currencyCode)
            ?? Locale.current.currency?.identifier
            ?? "USD"
        pricePerKWh =
            store.object(forKey: Keys.pricePerKWh) == nil
            ? defaultPrice
            : store.double(forKey: Keys.pricePerKWh)
        launchAtLogin = store.bool(forKey: Keys.launchAtLogin)

        // Persist the migrated split settings so later launches do not depend
        // on the legacy key.
        if store.object(forKey: Keys.batteryIconStyle) == nil {
            store.set(batteryIconStyle.rawValue, forKey: Keys.batteryIconStyle)
        }
        if store.object(forKey: Keys.powerDisplay) == nil {
            store.set(powerDisplay.rawValue, forKey: Keys.powerDisplay)
        }

        L10n.apply(language)
    }

    /// Maps the pre-1.2 combined menu bar mode to the split settings.
    private static func legacyMode(_ raw: String?) -> (icon: BatteryIconStyle, power: PowerDisplay)? {
        switch raw {
        case "batteryArrows": return (.none, .batteryArrows)
        case "batteryWatts": return (.none, .batteryWatts)
        case "systemWatts": return (.none, .systemWatts)
        case "percent": return (.percentage, .none)
        case "iconAndPercent": return (.percentage, .none)
        case "iconAndWatts": return (.icon, .batteryWatts)
        case "icon": return (.icon, .none)
        default: return nil
        }
    }

    private func applyLaunchAtLogin() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        do {
            if launchAtLogin {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("MacWatt: launch at login failed: \(error.localizedDescription)")
        }
    }
}
