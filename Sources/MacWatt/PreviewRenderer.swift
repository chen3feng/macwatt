import SwiftUI
import AppKit

/// Development helper: `MacWatt --render` renders the popover to
/// /tmp/macwatt-panel.png without needing screen-recording permission.
enum PreviewRenderer {
    @MainActor
    static func runIfRequested() -> Bool {
        if CommandLine.arguments.contains("--render-status") {
            renderStatusPreview()
            return true
        }

        guard CommandLine.arguments.contains("--render") else { return false }

        let monitor = BatteryMonitor()
        monitor.refresh()
        let stats = StatsStore()
        stats.seedPreviewSamples()
        let settings = AppSettings()
        let keepAwake = KeepAwakeStore(settings: settings, assertions: PreviewPowerAssertions())
        keepAwake.start(.indefinite)
        if let language = languageOverride() {
            L10n.apply(language)
        }

        print(
            "smc available=\(SMCReader.shared.isAvailable) temp=\(String(describing: SMCReader.shared.batteryTemperature()))"
        )

        let view = ZStack {
            Color(red: 0.09, green: 0.09, blue: 0.11)
            PopoverView(
                monitor: monitor,
                stats: stats,
                settings: settings,
                energyMode: EnergyModeStore(current: .automatic),
                keepAwake: keepAwake,
                openSettings: {},
                openBatterySettings: {},
                quit: {},
                previewMode: true
            )
        }
        .environment(\.colorScheme, .dark)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 2

        guard let image = renderer.nsImage,
            let tiff = image.tiffRepresentation,
            let bitmap = NSBitmapImageRep(data: tiff),
            let png = bitmap.representation(using: .png, properties: [:])
        else {
            FileHandle.standardError.write("render failed\n".data(using: .utf8)!)
            return true
        }

        let url = URL(fileURLWithPath: "/tmp/macwatt-panel.png")
        try? png.write(to: url)
        print("wrote \(url.path) size=\(Int(image.size.width))x\(Int(image.size.height))")
        return true
    }

    /// `--render --lang zh-Hans` renders the panel in a specific language
    /// without changing the saved preference.
    private static func languageOverride() -> AppLanguage? {
        guard let index = CommandLine.arguments.firstIndex(of: "--lang"),
            CommandLine.arguments.indices.contains(index + 1)
        else { return nil }
        return AppLanguage(rawValue: CommandLine.arguments[index + 1])
    }

    /// `--render-status` writes a preview of the menu bar battery icons at
    /// several charge levels to /tmp/macwatt-status.png.
    @MainActor
    private static func renderStatusPreview() {
        let percents = [100, 75, 50, 25, 10]
        let scale: CGFloat = 4
        let iconSize = NSSize(width: 27 * scale, height: 14 * scale)
        let cellWidth: CGFloat = 130
        let rowHeight: CGFloat = 100
        let size = NSSize(width: cellWidth * CGFloat(percents.count) + 20, height: rowHeight * 2 + 30)

        let image = NSImage(size: size)
        image.lockFocus()
        NSColor(red: 0.23, green: 0.31, blue: 0.45, alpha: 1).setFill()
        NSRect(origin: .zero, size: size).fill()

        let rows = [true, false]
        let labelAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: NSColor.white,
        ]

        for (row, showPercent) in rows.enumerated() {
            for (index, percent) in percents.enumerated() {
                let charging = showPercent && (percent == 100 || percent == 50)
                let icon = BatteryIconRenderer.image(
                    percent: percent,
                    charging: charging,
                    showPercent: showPercent,
                    tint: .white
                )
                icon.isTemplate = false

                let x = 10 + CGFloat(index) * cellWidth
                let y = size.height - CGFloat(row + 1) * rowHeight + 24
                icon.draw(in: NSRect(x: x, y: y, width: iconSize.width, height: iconSize.height))

                let label = "\(percent)%\(charging ? " ⚡" : "")" as NSString
                label.draw(at: NSPoint(x: x, y: y - 16), withAttributes: labelAttributes)
            }
        }

        image.unlockFocus()

        guard let tiff = image.tiffRepresentation,
            let bitmap = NSBitmapImageRep(data: tiff),
            let png = bitmap.representation(using: .png, properties: [:])
        else {
            FileHandle.standardError.write("status render failed\n".data(using: .utf8)!)
            return
        }

        let url = URL(fileURLWithPath: "/tmp/macwatt-status.png")
        try? png.write(to: url)
        print("wrote \(url.path) size=\(Int(image.size.width))x\(Int(image.size.height))")
    }
}

/// Preview rendering must not create real power assertions.
private final class PreviewPowerAssertions: PowerAsserting {
    func acquireSystemSleepAssertion() -> Bool { true }
    func acquireDisplaySleepAssertion() -> Bool { true }
    func releaseDisplaySleepAssertion() {}
    func releaseAll() {}
}
