import SwiftUI
import AppKit

/// Development helper: `MacWatt --render` renders the popover to
/// /tmp/macwatt-panel.png without needing screen-recording permission.
enum PreviewRenderer {
    @MainActor
    static func runIfRequested() -> Bool {
        guard CommandLine.arguments.contains("--render") else { return false }

        let monitor = BatteryMonitor()
        monitor.refresh()
        let stats = StatsStore()
        stats.seedPreviewSamples()
        let settings = AppSettings()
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
                openSettings: {},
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
}
