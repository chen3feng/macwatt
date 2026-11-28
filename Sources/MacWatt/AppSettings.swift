import Foundation
import Combine
import ServiceManagement

final class AppSettings: ObservableObject {

    enum MenuBarMode: String, CaseIterable, Identifiable {
        case batteryArrows
        case batteryWatts
        case systemWatts
        case iconAndPercent
        case iconAndWatts
        case icon
        case percent

        var id: String { rawValue }

        var title: String {
            switch self {
            case .batteryArrows: return L10n.t("mode.batteryArrows")
            case .batteryWatts: return L10n.t("mode.batteryWatts")
            case .systemWatts: return L10n.t("mode.systemWatts")
            case .iconAndPercent: return L10n.t("mode.iconAndPercent")
            case .iconAndWatts: return L10n.t("mode.iconAndWatts")
            case .icon: return L10n.t("mode.icon")
            case .percent: return L10n.t("mode.percent")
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

    @Published var menuBarMode: MenuBarMode {
        didSet { defaults.set(menuBarMode.rawValue, forKey: Keys.menuBarMode) }
    }

    @Published var hoverToOpen: Bool {
        didSet { defaults.set(hoverToOpen, forKey: Keys.hoverToOpen) }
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
        static let menuBarMode = "menuBarMode"
        static let hoverToOpen = "hoverToOpen"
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
            Keys.menuBarMode: MenuBarMode.batteryArrows.rawValue,
            Keys.hoverToOpen: true,
            Keys.refreshInterval: 2.0,
            Keys.launchAtLogin: false,
        ])

        let region = Locale.current.region?.identifier ?? ""
        let defaultPrice = (region == "CN") ? 0.55 : 0.15

        language = AppLanguage(rawValue: store.string(forKey: Keys.language) ?? "") ?? .system
        menuBarMode = MenuBarMode(rawValue: store.string(forKey: Keys.menuBarMode) ?? "") ?? .batteryArrows
        hoverToOpen = store.bool(forKey: Keys.hoverToOpen)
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

        L10n.apply(language)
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
