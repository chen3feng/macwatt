import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var stats: StatsStore

    var body: some View {
        Form {
            Section("Menu Bar") {
                Picker("Show", selection: $settings.menuBarMode) {
                    ForEach(AppSettings.MenuBarMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }

                Toggle("Open panel on hover", isOn: $settings.hoverToOpen)

                Picker("Refresh every", selection: $settings.refreshInterval) {
                    Text("1 second").tag(1.0)
                    Text("2 seconds").tag(2.0)
                    Text("5 seconds").tag(5.0)
                }
            }

            Section("Energy Cost") {
                Picker("Currency", selection: $settings.currencyCode) {
                    ForEach(AppSettings.availableCurrencies) { currency in
                        Text("\(currency.symbol)  \(currency.code) — \(currency.name)")
                            .tag(currency.code)
                    }
                }

                HStack {
                    Text("Price per kWh")
                    Spacer()
                    Text(settings.currencySymbol)
                        .foregroundStyle(.secondary)
                    TextField("", value: $settings.pricePerKWh, format: .number)
                        .frame(width: 80)
                        .multilineTextAlignment(.trailing)
                }
                Text("Used to estimate the cost of the energy recorded today.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("General") {
                Toggle("Launch at login", isOn: $settings.launchAtLogin)

                HStack {
                    Text("Recorded energy")
                    Spacer()
                    Text("Today \(Fmt.energy(stats.todayWh)) · Lifetime \(Fmt.energy(stats.lifetimeWh))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Button("Reset statistics", role: .destructive) {
                    stats.reset()
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 440)
    }
}
