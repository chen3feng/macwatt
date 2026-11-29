import Foundation
import Combine
import AppKit
import IOKit.pwr_mgt

/// The preset durations offered by the Keep Awake card.
enum KeepAwakeDuration: String, CaseIterable, Identifiable {
    case fifteenMinutes
    case thirtyMinutes
    case oneHour
    case twoHours
    case fiveHours
    case indefinite

    var id: String { rawValue }

    static let presets: [KeepAwakeDuration] = [
        .fifteenMinutes, .thirtyMinutes, .oneHour, .twoHours, .fiveHours, .indefinite,
    ]

    var timeInterval: TimeInterval? {
        switch self {
        case .fifteenMinutes: return 15 * 60
        case .thirtyMinutes: return 30 * 60
        case .oneHour: return 60 * 60
        case .twoHours: return 2 * 60 * 60
        case .fiveHours: return 5 * 60 * 60
        case .indefinite: return nil
        }
    }

    var title: String {
        switch self {
        case .fifteenMinutes: return L10n.t("keepAwake.15m")
        case .thirtyMinutes: return L10n.t("keepAwake.30m")
        case .oneHour: return L10n.t("keepAwake.1h")
        case .twoHours: return L10n.t("keepAwake.2h")
        case .fiveHours: return L10n.t("keepAwake.5h")
        case .indefinite: return L10n.t("keepAwake.forever")
        }
    }
}

/// Abstraction over the IOKit assertions so the store can be tested.
protocol PowerAsserting: AnyObject {
    func acquireSystemSleepAssertion() -> Bool
    func acquireDisplaySleepAssertion() -> Bool
    func releaseDisplaySleepAssertion()
    func releaseAll()
}

final class IOKitPowerAssertions: PowerAsserting {
    private var systemAssertion: IOPMAssertionID = 0
    private var displayAssertion: IOPMAssertionID = 0
    private var hasSystemAssertion = false
    private var hasDisplayAssertion = false

    func acquireSystemSleepAssertion() -> Bool {
        guard !hasSystemAssertion else { return true }
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "MacWatt is keeping your Mac awake" as CFString,
            &systemAssertion
        )
        hasSystemAssertion = result == kIOReturnSuccess
        return hasSystemAssertion
    }

    func acquireDisplaySleepAssertion() -> Bool {
        guard !hasDisplayAssertion else { return true }
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "MacWatt is keeping the display awake" as CFString,
            &displayAssertion
        )
        hasDisplayAssertion = result == kIOReturnSuccess
        return hasDisplayAssertion
    }

    func releaseDisplaySleepAssertion() {
        guard hasDisplayAssertion else { return }
        IOPMAssertionRelease(displayAssertion)
        hasDisplayAssertion = false
    }

    func releaseAll() {
        if hasSystemAssertion {
            IOPMAssertionRelease(systemAssertion)
            hasSystemAssertion = false
        }
        releaseDisplaySleepAssertion()
    }
}

/// Owns the active Keep Awake session, its countdown, and the IOKit
/// assertions that keep the Mac from idle sleeping.
final class KeepAwakeStore: ObservableObject {
    @Published private(set) var isActive = false
    @Published private(set) var selectedDuration: KeepAwakeDuration?
    @Published private(set) var endDate: Date?
    @Published private(set) var remaining: TimeInterval = 0
    @Published private(set) var lastError: String?

    private let settings: AppSettings
    private let assertions: PowerAsserting
    private let now: () -> Date
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()

    init(
        settings: AppSettings,
        assertions: PowerAsserting = IOKitPowerAssertions(),
        now: @escaping () -> Date = Date.init
    ) {
        self.settings = settings
        self.assertions = assertions
        self.now = now

        settings.$keepAwakeAllowDisplaySleep
            .dropFirst()
            .sink { [weak self] allowDisplaySleep in
                self?.displaySleepSettingChanged(allowDisplaySleep)
            }
            .store(in: &cancellables)

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(clockDidChange),
            name: NSNotification.Name.NSSystemClockDidChange,
            object: nil
        )
    }

    deinit {
        timer?.invalidate()
        assertions.releaseAll()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    func start(_ duration: KeepAwakeDuration) {
        lastError = nil

        if !isActive {
            guard assertions.acquireSystemSleepAssertion() else {
                lastError = L10n.t("keepAwake.error")
                return
            }
            isActive = true
        }

        selectedDuration = duration
        let start = now()
        if let interval = duration.timeInterval {
            endDate = start.addingTimeInterval(interval)
            remaining = interval
            startTimer()
        } else {
            endDate = nil
            remaining = 0
            stopTimer()
        }
        syncDisplayAssertion()
    }

    func stop() {
        stopTimer()
        assertions.releaseAll()
        isActive = false
        selectedDuration = nil
        endDate = nil
        remaining = 0
        lastError = nil
    }

    /// Advances the countdown. The timer calls this every second; tests call
    /// it with an explicit date.
    func tick(now date: Date? = nil) {
        guard isActive, let endDate else { return }

        let remaining = endDate.timeIntervalSince(date ?? now())
        if remaining <= 0 {
            stop()
        } else {
            self.remaining = remaining
        }
    }

    static func remainingText(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.up)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    // MARK: - Private

    private func startTimer() {
        stopTimer()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func syncDisplayAssertion() {
        guard isActive else { return }
        if settings.keepAwakeAllowDisplaySleep {
            assertions.releaseDisplaySleepAssertion()
        } else {
            _ = assertions.acquireDisplaySleepAssertion()
        }
    }

    private func displaySleepSettingChanged(_ allowDisplaySleep: Bool) {
        guard isActive else { return }
        if allowDisplaySleep {
            assertions.releaseDisplaySleepAssertion()
        } else {
            _ = assertions.acquireDisplaySleepAssertion()
        }
    }

    @objc private func systemDidWake() {
        tick()
    }

    @objc private func clockDidChange() {
        tick()
    }
}
