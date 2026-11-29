import AppKit
import SwiftUI
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate {

    private let monitor = BatteryMonitor()
    private let stats = StatsStore()
    private let settings = AppSettings()
    private let energyMode = EnergyModeStore()

    private var statusItem: NSStatusItem!
    private var panel: HoverPanel!
    private var hostingController: NSHostingController<PopoverView>?
    private var settingsWindow: NSWindow?

    private var cancellables = Set<AnyCancellable>()
    private var hoverTimer: Timer?
    private var hoverArmedAt: Date?
    private var outsideSince: Date?
    private var isPinned = false
    private var isHiding = false

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        setupPanel()
        bind()
        monitor.start()
        startHoverTracking()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        // Development helper: `MacWatt --demo` opens the panel immediately,
        // useful for screenshots and UI checks.
        if CommandLine.arguments.contains("--demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.showPanel(pinned: true)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        stats.save()
    }

    // MARK: - Status item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem.button else { return }

        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.imagePosition = .imageLeading
        button.toolTip = L10n.t("statusItem.tooltip")
        updateStatusItem()
    }

    private func updateStatusItem() {
        guard let button = statusItem.button else { return }

        let snap = monitor.snapshot
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.labelColor,
        ]

        let bothHidden = settings.batteryIconStyle == .none && settings.powerDisplay == .none
        if snap.hasBattery, bothHidden {
            // Keep a compact, clickable presence in the menu bar.
            button.image = fallbackBoltIcon()
        } else if snap.hasBattery, settings.batteryIconStyle != .none {
            button.image = batteryIcon(
                for: snap, showPercent: settings.batteryIconStyle == .percentage)
        } else {
            button.image = nil
        }
        button.imagePosition = .imageLeading

        var title = powerText(for: snap)
        if button.image != nil, !title.isEmpty {
            title = " " + title
        }
        if title.isEmpty, button.image == nil {
            title = "AC"
        }

        button.attributedTitle = NSAttributedString(string: title, attributes: attributes)
    }

    private func powerText(for snap: BatterySnapshot) -> String {
        switch settings.powerDisplay {
        case .none:
            return ""
        case .batteryArrows:
            return snap.hasBattery
                ? "\(snap.directionSymbol) \(Fmt.watts(abs(snap.batteryWatts)))W"
                : "AC"
        case .batteryWatts:
            return snap.hasBattery ? "\(Fmt.watts(abs(snap.batteryWatts)))W" : "AC"
        case .systemWatts:
            return snap.hasBattery ? "\(Fmt.watts(snap.systemWatts))W" : "AC"
        }
    }

    private func batteryIcon(for snap: BatterySnapshot, showPercent: Bool) -> NSImage {
        // Match the system icon: show the bolt whenever the adapter is
        // connected, even if the battery is full and no longer charging.
        let lowBattery = snap.percent <= 10 && !snap.externalConnected
        let image = BatteryIconRenderer.image(
            percent: snap.percent,
            charging: snap.externalConnected,
            showPercent: showPercent,
            tint: lowBattery ? .systemRed : .labelColor
        )
        image.isTemplate = !lowBattery
        return image
    }

    /// A small bolt used when the user hides both the battery icon and the
    /// power readout, so the status item stays visible and clickable.
    private func fallbackBoltIcon() -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        let image = NSImage(
            systemSymbolName: "bolt.fill",
            accessibilityDescription: L10n.t("accessibility.battery")
        )?.withSymbolConfiguration(configuration)
        image?.isTemplate = true
        return image
    }

    // MARK: - Panel

    private func setupPanel() {
        let view = PopoverView(
            monitor: monitor,
            stats: stats,
            settings: settings,
            energyMode: energyMode,
            openSettings: { [weak self] in self?.openSettings() },
            openBatterySettings: { [weak self] in self?.openBatterySettings() },
            quit: { NSApp.terminate(nil) }
        )

        let controller = NSHostingController(rootView: view)
        controller.view.frame = NSRect(x: 0, y: 0, width: 364, height: 560)

        let panel = HoverPanel(contentRect: NSRect(x: 0, y: 0, width: 364, height: 560))
        panel.contentViewController = controller
        panel.setContentSize(NSSize(width: 364, height: 560))

        self.panel = panel
        self.hostingController = controller
    }

    private func resizePanelToFit() {
        guard let controller = hostingController else { return }
        controller.view.layoutSubtreeIfNeeded()
        let fitting = controller.view.fittingSize
        let height = fitting.height > 120 ? fitting.height : 560
        panel.setContentSize(NSSize(width: 364, height: height))
    }

    private func positionPanel() {
        guard let button = statusItem.button,
            let buttonWindow = button.window
        else { return }

        let buttonFrame = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let size = panel.frame.size

        var x = buttonFrame.midX - size.width / 2
        let screen = buttonWindow.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        x = min(max(x, screen.minX + 8), screen.maxX - size.width - 8)

        let y = buttonFrame.minY - size.height - 4
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func showPanel(pinned: Bool) {
        guard let button = statusItem.button, button.window != nil else { return }

        energyMode.startMonitoring()
        isPinned = pinned
        outsideSince = nil
        isHiding = false

        resizePanelToFit()
        positionPanel()

        if !panel.isVisible {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                panel.animator().alphaValue = 1
            }
        } else {
            panel.alphaValue = 1
            panel.orderFrontRegardless()
        }
    }

    private func hidePanel() {
        guard panel.isVisible else { return }
        isPinned = false
        outsideSince = nil
        isHiding = true
        energyMode.stopMonitoring()

        NSAnimationContext.runAnimationGroup(
            { context in
                context.duration = 0.10
                panel.animator().alphaValue = 0
            },
            completionHandler: { [weak self] in
                guard let self, self.isHiding else { return }
                self.panel.orderOut(nil)
                self.panel.alphaValue = 1
                self.isHiding = false
            })
    }

    // MARK: - Hover

    private func startHoverTracking() {
        let timer = Timer(timeInterval: 0.12, repeats: true) { [weak self] _ in
            self?.tickHover()
        }
        RunLoop.main.add(timer, forMode: .common)
        hoverTimer = timer
    }

    private func tickHover() {
        guard settings.hoverToOpen else { return }
        guard settingsWindow?.isVisible != true else { return }

        let mouse = NSEvent.mouseLocation
        let overButton = statusButtonFrame()?.contains(mouse) ?? false
        let overPanel = panel.isVisible && panel.frame.contains(mouse)

        if overButton {
            outsideSince = nil
            guard !panel.isVisible else { return }
            if hoverArmedAt == nil {
                hoverArmedAt = Date()
            } else if Date().timeIntervalSince(hoverArmedAt!) >= 0.18 {
                hoverArmedAt = nil
                showPanel(pinned: false)
            }
        } else {
            hoverArmedAt = nil
            guard panel.isVisible, !isPinned, !isHiding else { return }

            if overPanel {
                outsideSince = nil
            } else if outsideSince == nil {
                outsideSince = Date()
            } else if Date().timeIntervalSince(outsideSince!) >= 0.30 {
                hidePanel()
            }
        }
    }

    private func statusButtonFrame() -> NSRect? {
        guard let button = statusItem.button, let window = button.window else { return nil }
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }

    @objc private func screenParametersChanged() {
        if panel.isVisible { positionPanel() }
    }

    // MARK: - Clicks

    @objc private func statusItemClicked(_ sender: Any?) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showContextMenu()
            return
        }

        if panel.isVisible && !isHiding {
            if isPinned {
                hidePanel()
            } else {
                isPinned = true
            }
        } else {
            showPanel(pinned: true)
        }
    }

    private func showContextMenu() {
        guard let button = statusItem.button else { return }

        let menu = NSMenu()
        let settingsItem = NSMenuItem(
            title: L10n.t("menu.settings"), action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let batteryItem = NSMenuItem(
            title: L10n.t("menu.batterySettings"),
            action: #selector(openBatterySettings),
            keyEquivalent: ""
        )
        batteryItem.target = self
        menu.addItem(batteryItem)

        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: L10n.t("menu.quit"), action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    @objc private func openBatterySettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.Battery-Settings.extension",
            "x-apple.systempreferences:com.apple.preference.battery",
        ]
        for candidate in candidates {
            guard let url = URL(string: candidate) else { continue }
            if NSWorkspace.shared.open(url) { return }
        }
    }

    // MARK: - Settings window

    @objc private func openSettings() {
        hidePanel()

        if settingsWindow == nil {
            let view = SettingsView(settings: settings, stats: stats)
            let controller = NSHostingController(rootView: view)
            let window = NSWindow(contentViewController: controller)
            window.title = L10n.t("settings.windowTitle")
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }

        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    // MARK: - Bindings

    private func bind() {
        monitor.$snapshot
            .receive(on: RunLoop.main)
            .sink { [weak self] snapshot in
                guard let self else { return }
                self.updateStatusItem()
                self.stats.ingest(snapshot)
            }
            .store(in: &cancellables)

        settings.$refreshInterval
            .receive(on: RunLoop.main)
            .sink { [weak self] interval in
                self?.monitor.interval = interval
            }
            .store(in: &cancellables)

        settings.$batteryIconStyle
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateStatusItem()
            }
            .store(in: &cancellables)

        settings.$powerDisplay
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateStatusItem()
            }
            .store(in: &cancellables)

        settings.$language
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.statusItem.button?.toolTip = L10n.t("statusItem.tooltip")
                self?.settingsWindow?.title = L10n.t("settings.windowTitle")
            }
            .store(in: &cancellables)
    }
}

// MARK: - Hover panel

final class HoverPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        isMovable = false
        isMovableByWindowBackground = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        becomesKeyOnlyIfNeeded = true
        worksWhenModal = true
    }
}
