import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var stats: StatsStore

    var body: some View {
        Form {
            Section(L10n.t("settings.generalSection")) {
                Picker(L10n.t("settings.language"), selection: $settings.language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.title).tag(language)
                    }
                }

                Toggle(L10n.t("settings.launchAtLogin"), isOn: $settings.launchAtLogin)

                HStack {
                    Text(L10n.t("settings.recordedEnergy"))
                    Spacer()
                    Text(
                        String(
                            format: L10n.t("settings.todayLifetime"),
                            Fmt.energy(stats.todayWh),
                            Fmt.energy(stats.lifetimeWh))
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Button(L10n.t("settings.resetStats"), role: .destructive) {
                    stats.reset()
                }
            }

            Section(L10n.t("settings.menuBarSection")) {
                Picker(L10n.t("settings.batteryIcon"), selection: $settings.batteryIconStyle) {
                    ForEach(AppSettings.BatteryIconStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }

                Picker(L10n.t("settings.powerDisplay"), selection: $settings.powerDisplay) {
                    ForEach(AppSettings.PowerDisplay.allCases) { display in
                        Text(display.title).tag(display)
                    }
                }

                Text(L10n.t("settings.iconHint"))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle(L10n.t("settings.hover"), isOn: $settings.hoverToOpen)

                Picker(L10n.t("settings.refreshEvery"), selection: $settings.refreshInterval) {
                    Text(L10n.t("settings.refreshOneSecond")).tag(1.0)
                    Text(String(format: L10n.t("settings.refreshSeconds"), 2)).tag(2.0)
                    Text(String(format: L10n.t("settings.refreshSeconds"), 5)).tag(5.0)
                }
            }

            Section(L10n.t("settings.energyCostSection")) {
                Picker(L10n.t("settings.currency"), selection: $settings.currencyCode) {
                    ForEach(AppSettings.availableCurrencies) { currency in
                        Text(
                            "\(currency.symbol)  \(currency.code) — "
                                + L10n.currencyName(currency.code, fallback: currency.name)
                        )
                        .tag(currency.code)
                    }
                }

                HStack {
                    Text(L10n.t("settings.pricePerKWh"))
                    Spacer()
                    Text(settings.currencySymbol)
                        .foregroundStyle(.secondary)
                    TextField("", value: $settings.pricePerKWh, format: .number)
                        .frame(width: 80)
                        .multilineTextAlignment(.trailing)
                }
                Text(L10n.t("settings.priceHint"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 560)
    }
}
