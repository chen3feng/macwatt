import Foundation
import Combine
import Darwin

/// `notify.h` is not part of the Swift Darwin module, so declare the one
/// function we need directly. It lives in libsystem_notify, which is linked
/// by default.
@_silgen_name("notify_register_dispatch")
private func registerDarwinNotification(
    _ name: UnsafePointer<CChar>,
    _ token: UnsafeMutablePointer<Int32>,
    _ queue: DispatchQueue,
    _ handler: @escaping @convention(block) (Int32) -> Void
) -> UInt32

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
    private var timer: Timer?
    private var notificationObservers: [NSObjectProtocol] = []
    private var darwinRegistered = false
    private var isMonitoring = false
    private var refreshGeneration = 0

    init(current: EnergyMode? = nil) {
        self.current = current
    }

    /// Watches for energy mode changes while the panel is visible. System
    /// Settings posts distributed notifications; polling covers the cases
    /// where no notification is sent.
    func startMonitoring() {
        isMonitoring = true
        refresh()
        guard timer == nil else { return }

        let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        let center = DistributedNotificationCenter.default()
        let names = [
            "com.apple.system.lowpowermode",
            "com.apple.system.highpowermode",
            "com.apple.powerexperience.powermode.update",
        ]
        for name in names {
            let token = center.addObserver(
                forName: Notification.Name(name), object: nil, queue: .main
            ) { [weak self] _ in
                self?.refresh()
            }
            notificationObservers.append(token)
        }

        // Some of the power mode notifications are Darwin notifications
        // rather than distributed notifications; observe both. These tokens
        // live for the lifetime of the app and are gated by `isMonitoring`.
        if !darwinRegistered {
            darwinRegistered = true
            for name in names {
                var token: Int32 = 0
                _ = name.withCString { pointer in
                    registerDarwinNotification(pointer, &token, DispatchQueue.main) {
                        [weak self] _ in
                        guard let self, self.isMonitoring else { return }
                        self.refresh()
                    }
                }
            }
        }
    }

    func stopMonitoring() {
        isMonitoring = false
        timer?.invalidate()
        timer = nil

        let center = DistributedNotificationCenter.default()
        for token in notificationObservers {
            center.removeObserver(token)
        }
        notificationObservers.removeAll()
    }

    /// Reads the mode for the power source that is currently in use.
    func refresh() {
        guard !isChanging else { return }

        refreshGeneration += 1
        let generation = refreshGeneration

        workQueue.async { [weak self] in
            let result = Self.run("/usr/bin/pmset", ["-g"])
            let mode = result.status == 0 ? Self.parse(result.output) : nil
            DispatchQueue.main.async {
                guard let self, generation == self.refreshGeneration else { return }
                self.isSupported = mode != nil
                if let mode, !self.isChanging {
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
        refreshGeneration += 1

        workQueue.async { [weak self] in
            var outcome = PrivilegedRunner.shared.run(Self.setCommand(mode))
            if case .unavailable(let reason) = outcome {
                NSLog("MacWatt: privileged runner unavailable: \(reason); falling back")
                let legacy = Self.run("/usr/bin/osascript", ["-e", Self.setScript(mode)])
                outcome =
                    legacy.status == 0 ? .success(legacy.output) : .failed(legacy.output)
            }

            DispatchQueue.main.async {
                guard let self else { return }
                self.refreshGeneration += 1
                self.isChanging = false
                switch outcome {
                case .success:
                    self.current = mode
                case .cancelled:
                    self.current = previous
                case .failed(let output):
                    self.current = previous
                    self.lastError = L10n.t("energy.error")
                    NSLog("MacWatt: energy mode change failed: \(output)")
                case .unavailable(let reason):
                    self.current = previous
                    self.lastError = L10n.t("energy.error")
                    NSLog("MacWatt: energy mode unavailable: \(reason)")
                }
            }
        }
    }

    // MARK: - Commands

    private static func setCommand(_ mode: EnergyMode) -> String {
        "/usr/bin/pmset -a powermode \(mode.rawValue)"
    }

    private static func setScript(_ mode: EnergyMode) -> String {
        "do shell script \"\(setCommand(mode))\" with administrator privileges"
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
