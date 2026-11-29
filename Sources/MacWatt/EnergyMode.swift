import Foundation
import Combine

/// The macOS energy mode, as stored by `pmset` in the `powermode` key.
enum EnergyMode: Int, CaseIterable, Identifiable {
    case lowPower = 0
    case automatic = 1
    case highPower = 2

    var id: Int { rawValue }

    /// The order used by the panel, matching System Settings.
    static let displayOrder: [EnergyMode] = [.automatic, .lowPower, .highPower]

    var title: String {
        switch self {
        case .automatic: return L10n.t("energy.automatic")
        case .lowPower: return L10n.t("energy.lowPower")
        case .highPower: return L10n.t("energy.highPower")
        }
    }
}

/// Reads and changes the system energy mode. Writing `powermode` requires
/// root, so changes go through `osascript` and macOS asks for an
/// administrator password.
final class EnergyModeStore: ObservableObject {
    @Published private(set) var current: EnergyMode?
    @Published private(set) var isSupported = true
    @Published private(set) var isChanging = false
    @Published private(set) var lastError: String?

    private let workQueue = DispatchQueue(label: "com.chen3feng.macwatt.energy-mode")

    init(current: EnergyMode? = nil) {
        self.current = current
    }

    /// Reads the mode for the power source that is currently in use.
    func refresh() {
        workQueue.async { [weak self] in
            let result = Self.run("/usr/bin/pmset", ["-g"])
            let mode = result.status == 0 ? Self.parse(result.output) : nil
            DispatchQueue.main.async {
                guard let self else { return }
                self.isSupported = mode != nil
                if let mode {
                    self.current = mode
                }
            }
        }
    }

    func set(_ mode: EnergyMode) {
        guard !isChanging, current != mode else { return }

        let previous = current
        current = mode
        isChanging = true
        lastError = nil

        workQueue.async { [weak self] in
            let result = Self.run("/usr/bin/osascript", ["-e", Self.setScript(mode)])
            DispatchQueue.main.async {
                guard let self else { return }
                self.isChanging = false
                if result.status == 0 {
                    self.current = mode
                } else {
                    self.current = previous
                    self.lastError = L10n.t("energy.error")
                    NSLog("MacWatt: energy mode change failed: \(result.output)")
                }
            }
        }
    }

    // MARK: - Commands

    private static func setScript(_ mode: EnergyMode) -> String {
        "do shell script \"/usr/bin/pmset -a powermode \(mode.rawValue)\" with administrator privileges"
    }

    /// Finds the last `powermode` value in `pmset -g` output. Custom profiles
    /// can contain one value per power source; the active one comes last.
    static func parse(_ output: String) -> EnergyMode? {
        var result: EnergyMode?
        for line in output.split(separator: "\n") {
            let fields = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard fields.count >= 2, fields[0] == "powermode", let value = Int(fields[1]) else {
                continue
            }
            result = EnergyMode(rawValue: value)
        }
        return result
    }

    private static func run(_ executable: String, _ arguments: [String]) -> (
        status: Int32, output: String
    ) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        do {
            try process.run()
        } catch {
            return (-1, error.localizedDescription)
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}
