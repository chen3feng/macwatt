import Foundation
import IOKit
import Combine
import Darwin

/// Polls AppleSmartBattery through IOKit and publishes a normalized snapshot.
final class BatteryMonitor: ObservableObject {
    @Published private(set) var snapshot = BatterySnapshot()

    var interval: TimeInterval = 2 {
        didSet {
            guard isRunning else { return }
            schedule()
        }
    }

    private var timer: Timer?
    private var isRunning = false

    func start() {
        guard !isRunning else { return }
        isRunning = true
        refresh()
        schedule()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        isRunning = false
    }

    private func schedule() {
        timer?.invalidate()
        let t = Timer(timeInterval: max(0.5, interval), repeats: true) { [weak self] _ in
            self?.refresh()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func refresh() {
        let next = BatteryReader.read()
        snapshot = next
    }
}

// MARK: - IOKit reader

enum BatteryReader {

    static func read() -> BatterySnapshot {
        var snap = BatterySnapshot()
        snap.timestamp = Date()

        guard let props = properties() else {
            snap.hasBattery = false
            return snap
        }

        snap.hasBattery = bool(props, "BatteryInstalled") ?? true
        snap.externalConnected = bool(props, "ExternalConnected") ?? false
        snap.isCharging = bool(props, "IsCharging") ?? false
        snap.fullyCharged = bool(props, "FullyCharged") ?? false

        let batteryData = props["BatteryData"] as? [String: Any] ?? [:]

        // Charge percentage
        if let soc = int(props, "StateOfCharge") {
            snap.percent = clamp(soc, 0, 100)
        } else if let current = int(props, "CurrentCapacity"),
            let maxCap = int(props, "MaxCapacity")
        {
            if maxCap == 100 {
                snap.percent = clamp(current, 0, 100)
            } else if maxCap > 0 {
                snap.percent = clamp(Int((Double(current) / Double(maxCap) * 100).rounded()), 0, 100)
            }
        }

        // Electrical values
        snap.voltage = (number(props, "Voltage") ?? 0) / 1000.0
        var milliAmps = signedNumber(props, "InstantAmperage") ?? 0
        if abs(milliAmps) < 0.5, let amperage = signedNumber(props, "Amperage") {
            milliAmps = amperage
        }
        snap.amperage = milliAmps / 1000.0
        var batteryWatts = snap.voltage * snap.amperage

        // Temperature: AppleSmartBattery may expose it directly (older Macs);
        // recent Apple Silicon machines only expose it through SMC's TB0T.
        if let raw = number(props, "Temperature"), raw > 0 {
            if raw > 1000 {
                snap.temperature = raw / 100.0
            } else if raw > 200 {
                snap.temperature = raw / 10.0
            } else {
                snap.temperature = raw
            }
        } else if let smc = SMCReader.shared.batteryTemperature(), smc > 0 {
            snap.temperature = smc
        }

        // Capacity / health
        snap.cycleCount = int(props, "CycleCount") ?? int(batteryData, "CycleCount") ?? 0
        snap.designCapacity =
            int(batteryData, "DesignCapacity")
            ?? int(props, "DesignCapacity")
            ?? 0

        var maxCapacity =
            int(batteryData, "FullChargeCapacity")
            ?? int(props, "AppleRawMaxCapacity")
            ?? int(batteryData, "NominalChargeCapacity")
            ?? int(props, "NominalChargeCapacity")
            ?? 0
        if maxCapacity == 0, let legacy = int(props, "MaxCapacity"), legacy > 100 {
            maxCapacity = legacy
        }
        snap.maxCapacity = maxCapacity

        if snap.designCapacity > 0, snap.maxCapacity > 0 {
            snap.healthPercent = min(100, Double(snap.maxCapacity) / Double(snap.designCapacity) * 100)
        }

        // Adapter details
        if let adapter = props["AdapterDetails"] as? [String: Any] {
            snap.adapterRatedWatts = number(adapter, "Watts") ?? 0
            snap.adapterVoltage = (number(adapter, "AdapterVoltage") ?? 0) / 1000.0
            snap.adapterAmperage = (number(adapter, "Current") ?? 0) / 1000.0
        }

        // Power telemetry (Apple Silicon): values are in milliwatts.
        if let telemetry = props["PowerTelemetryData"] as? [String: Any] {
            snap.hasTelemetry = true
            let systemLoad = (number(telemetry, "SystemLoad") ?? 0) / 1000.0
            let systemPowerIn = (number(telemetry, "SystemPowerIn") ?? 0) / 1000.0
            let batteryPower = (signedNumber(telemetry, "BatteryPower") ?? 0) / 1000.0

            if systemLoad > 0.1 { snap.systemWatts = systemLoad }
            if systemPowerIn > 0.1 { snap.wallWatts = systemPowerIn }

            // Telemetry is the value the system itself uses for power flow
            // (wall + battery = system load), so prefer it over V × I.
            if abs(batteryPower) > 0.1 {
                batteryWatts = batteryPower
            }
        }

        snap.batteryWatts = batteryWatts

        // Fallbacks when telemetry is missing (Intel Macs, older systems).
        if snap.systemWatts <= 0 {
            if batteryWatts < 0 {
                snap.systemWatts = -batteryWatts
            } else if snap.wallWatts > 0 {
                snap.systemWatts = max(0, snap.wallWatts - batteryWatts)
            }
        }

        if let remaining = int(props, "TimeRemaining"), remaining > 0, remaining < 65535 {
            snap.timeRemainingMinutes = remaining
        } else if !snap.externalConnected,
            let average = int(batteryData, "AvgTimeToEmpty"),
            average > 0, average < 65535
        {
            snap.timeRemainingMinutes = average
        }

        return snap
    }

    // MARK: IOKit plumbing

    private static func properties() -> [String: Any]? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        var unmanaged: Unmanaged<CFMutableDictionary>?
        let result = IORegistryEntryCreateCFProperties(service, &unmanaged, kCFAllocatorDefault, 0)
        guard result == KERN_SUCCESS,
            let dict = unmanaged?.takeRetainedValue() as? [String: Any]
        else {
            return nil
        }
        return dict
    }

    // MARK: Value helpers

    private static func number(_ dict: [String: Any], _ key: String) -> Double? {
        if let n = dict[key] as? NSNumber { return n.doubleValue }
        if let i = dict[key] as? Int { return Double(i) }
        if let d = dict[key] as? Double { return d }
        return nil
    }

    private static func int(_ dict: [String: Any], _ key: String) -> Int? {
        if let n = dict[key] as? NSNumber { return n.intValue }
        if let i = dict[key] as? Int { return i }
        return nil
    }

    /// Reads a value that the battery driver may expose as an unsigned integer
    /// even though it is semantically signed (InstantAmperage, BatteryPower).
    static func signedNumber(_ dict: [String: Any], _ key: String) -> Double? {
        guard let raw = dict[key] else { return nil }
        if let n = raw as? NSNumber {
            return decodeSigned(n, objCType: String(cString: n.objCType))
        }
        if let i = raw as? Int { return Double(i) }
        return nil
    }

    /// Interprets an NSNumber as two's complement based on the width reported
    /// by its Objective-C type, since the battery driver may expose negative
    /// values as unsigned integers.
    static func decodeSigned(_ number: NSNumber, objCType: String) -> Double {
        switch objCType {
        case "Q", "L":
            return Double(Int64(bitPattern: number.uint64Value))
        case "I":
            return Double(Int32(bitPattern: number.uint32Value))
        case "S":
            return Double(Int16(bitPattern: number.uint16Value))
        default:
            return number.doubleValue
        }
    }

    private static func bool(_ dict: [String: Any], _ key: String) -> Bool? {
        if let b = dict[key] as? Bool { return b }
        if let n = dict[key] as? NSNumber { return n.boolValue }
        return nil
    }

    private static func clamp(_ value: Int, _ low: Int, _ high: Int) -> Int {
        min(max(value, low), high)
    }
}
