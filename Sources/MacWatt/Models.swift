import Foundation

// MARK: - Battery snapshot

/// A normalized view of the values exposed by AppleSmartBattery.
struct BatterySnapshot: Equatable {
    var timestamp: Date = .distantPast
    var hasBattery: Bool = true

    var percent: Int = 0
    var isCharging: Bool = false
    var fullyCharged: Bool = false
    var externalConnected: Bool = false

    /// Positive = energy flowing into the battery (charging),
    /// negative = energy flowing out of the battery (discharging).
    var batteryWatts: Double = 0
    /// Estimated total system power draw.
    var systemWatts: Double = 0
    /// Actual power drawn from the wall adapter, when telemetry is available.
    var wallWatts: Double = 0

    var voltage: Double = 0  // V
    var amperage: Double = 0  // A (signed)
    var temperature: Double = 0  // °C

    var cycleCount: Int = 0
    var designCapacity: Int = 0  // mAh
    var maxCapacity: Int = 0  // mAh
    var healthPercent: Double = 0

    var adapterRatedWatts: Double = 0
    var adapterVoltage: Double = 0
    var adapterAmperage: Double = 0

    var timeRemainingMinutes: Int? = nil
    var hasTelemetry: Bool = false

    var isActivelyCharging: Bool { batteryWatts > 0.1 }
    var isDischarging: Bool { batteryWatts < -0.1 }

    var statusText: String {
        if !hasBattery { return L10n.t("status.noBattery") }
        if isActivelyCharging { return L10n.t("status.charging") }
        if fullyCharged { return L10n.t("status.fullyCharged") }
        if externalConnected {
            return isDischarging ? L10n.t("status.adapterBattery") : L10n.t("status.acPower")
        }
        return L10n.t("status.onBattery")
    }

    var directionSymbol: String {
        if isActivelyCharging { return "↑" }
        if isDischarging { return "↓" }
        return "•"
    }

    var directionIcon: String {
        if isActivelyCharging { return "arrow.up" }
        if isDischarging { return "arrow.down" }
        return "minus"
    }
}

// MARK: - Stored sample

struct PowerSample: Codable, Identifiable, Equatable {
    var t: TimeInterval  // seconds since 1970
    var sys: Double  // system watts
    var bat: Double  // battery watts (signed)
    var wall: Double  // adapter watts
    var pct: Int

    var id: TimeInterval { t }
    var date: Date { Date(timeIntervalSince1970: t) }
}

// MARK: - Formatting

enum Fmt {
    /// "12.3", "141.8", "1.2k"
    static func watts(_ value: Double) -> String {
        let v = abs(value)
        if v >= 1000 { return String(format: "%.2f", v / 1000) }
        if v >= 100 { return String(format: "%.1f", v) }
        return String(format: "%.1f", v)
    }

    static func wattsWithUnit(_ value: Double) -> String {
        let v = abs(value)
        if v >= 1000 { return String(format: "%.2f kW", v / 1000) }
        return String(format: "%.1f W", v)
    }

    static func signedWatts(_ value: Double) -> String {
        let sign = value > 0.05 ? "+" : (value < -0.05 ? "−" : "")
        return "\(sign)\(watts(value)) W"
    }

    static func energy(_ wh: Double) -> String {
        if wh >= 1000 { return String(format: "%.2f kWh", wh / 1000) }
        return String(format: "%.0f Wh", wh)
    }

    static func money(_ value: Double, symbol: String) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = .current
        formatter.currencySymbol = symbol
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }
}
