import SwiftUI
import Charts
import AppKit
import Darwin

struct PopoverView: View {
    @ObservedObject var monitor: BatteryMonitor
    @ObservedObject var stats: StatsStore
    @ObservedObject var settings: AppSettings
    @ObservedObject var energyMode: EnergyModeStore
    @ObservedObject var keepAwake: KeepAwakeStore

    var openSettings: () -> Void
    var openBatterySettings: () -> Void
    var quit: () -> Void

    /// Offscreen previews cannot render NSVisualEffectView; use a solid fill instead.
    var previewMode: Bool = false

    private var snap: BatterySnapshot { monitor.snapshot }

    private var accent: Color {
        if snap.isActivelyCharging { return .green }
        if snap.isDischarging { return .orange }
        return .secondary
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            powerFlowCard
            batteryCard
            if energyMode.isSupported {
                energyModeCard
            }
            keepAwakeCard
            statisticsCard
            footer
        }
        .padding(16)
        .frame(width: 340)
        .background {
            if previewMode {
                Color(red: 0.11, green: 0.11, blue: 0.13)
            } else {
                PanelBackground()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.5)
        )
        .padding(12)
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: snap.directionIcon)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(accent)
                    .frame(width: 22)

                Text(Fmt.watts(abs(snap.batteryWatts)))
                    .font(.system(size: 44, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)

                Text("W")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.secondary)

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(snap.hasBattery ? "\(snap.percent)%" : "—")
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text(snap.statusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text(Self.chipName)
                .font(.caption)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
    }

    // MARK: - Power flow

    private var powerFlowCard: some View {
        card {
            VStack(alignment: .leading, spacing: 9) {
                sectionTitle(L10n.t("section.powerFlow"))

                if snap.externalConnected, snap.adapterRatedWatts > 0 {
                    flowRow(
                        icon: "bolt.fill",
                        label: L10n.t("row.charger"),
                        value: chargerText,
                        tint: .yellow
                    )
                }
                flowRow(
                    icon: "powerplug.fill",
                    label: L10n.t("row.input"),
                    value: adapterText,
                    tint: .blue
                )
                flowRow(
                    icon: "battery.100",
                    label: L10n.t("row.battery"),
                    value: snap.hasBattery ? Fmt.signedWatts(snap.batteryWatts) : "—",
                    tint: accent
                )

                Divider().opacity(0.5)

                flowRow(
                    icon: "desktopcomputer",
                    label: L10n.t("row.system"),
                    value: snap.hasBattery ? Fmt.wattsWithUnit(snap.systemWatts) : "—",
                    tint: .primary
                )
            }
        }
    }

    private var chargerText: String {
        String(format: L10n.t("charger.wattsMax"), snap.adapterRatedWatts)
    }

    private var adapterText: String {
        if snap.wallWatts > 0.1 {
            return Fmt.wattsWithUnit(snap.wallWatts)
        }
        return "—"
    }

    // MARK: - Battery

    private var batteryCard: some View {
        card {
            VStack(alignment: .leading, spacing: 10) {
                sectionTitle(L10n.t("section.battery"))

                HStack(alignment: .center, spacing: 16) {
                    BatteryGauge(percent: snap.percent)

                    VStack(spacing: 4) {
                        infoRow(L10n.t("row.cycles"), snap.cycleCount > 0 ? "\(snap.cycleCount)" : "—")
                        infoRow(
                            L10n.t("row.temp"),
                            snap.temperature > 0 ? String(format: "%.0f°C", snap.temperature) : "—")
                        infoRow(
                            L10n.t("row.health"),
                            snap.healthPercent > 0 ? String(format: "%.0f%%", snap.healthPercent) : "—",
                            tint: healthTint
                        )
                        infoRow(
                            L10n.t("row.voltage"),
                            snap.voltage > 0 ? String(format: "%.1f V", snap.voltage) : "—")
                        infoRow(
                            L10n.t("row.current"),
                            abs(snap.amperage) > 0.001 ? String(format: "%.2f A", snap.amperage) : "—")
                    }
                }

                if let remaining = snap.timeRemainingMinutes, snap.isDischarging, !snap.externalConnected {
                    Text(String(format: L10n.t("battery.aboutRemaining"), formattedMinutes(remaining)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Divider().opacity(0.5)

                Button(action: openBatterySettings) {
                    HStack(spacing: 6) {
                        Image(systemName: "battery.100")
                            .font(.system(size: 11, weight: .semibold))
                        Text(L10n.t("action.batterySettings"))
                            .font(.system(size: 11, weight: .medium))
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var healthTint: Color {
        guard snap.healthPercent > 0 else { return .secondary }
        if snap.healthPercent >= 85 { return .green }
        if snap.healthPercent >= 70 { return .orange }
        return .red
    }

    // MARK: - Energy mode

    private var energyModeCard: some View {
        card {
            VStack(alignment: .leading, spacing: 8) {
                sectionTitle(L10n.t("section.energyMode"))

                if energyMode.current != nil {
                    HStack(spacing: 4) {
                        ForEach(EnergyMode.displayOrder) { mode in
                            energyModeSegment(mode)
                        }
                    }
                    .help(L10n.t("energy.hint"))
                } else {
                    ProgressView()
                        .controlSize(.small)
                        .frame(maxWidth: .infinity)
                }

                if let error = energyMode.lastError {
                    Text(error)
                        .font(.caption2)
                        .foregroundStyle(.red)
                }
            }
        }
    }

    private func energyModeSegment(_ mode: EnergyMode) -> some View {
        let selected = energyMode.current == mode

        return Button {
            NSApp.activate(ignoringOtherApps: true)
            energyMode.set(mode)
        } label: {
            Text(mode.title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(selected ? Color.white : Color.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(selected ? Color.accentColor : Color.primary.opacity(0.06))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(energyMode.isChanging)
    }

    // MARK: - Keep Awake

    private var keepAwakeCard: some View {
        card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    sectionTitle(L10n.t("section.keepAwake"))
                    Spacer()
                    if keepAwake.isActive {
                        Text(keepAwakeEndText)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 6) {
                    Image(systemName: keepAwake.isActive ? "cup.and.saucer.fill" : "cup.and.saucer")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(keepAwake.isActive ? Color.orange : Color.secondary)
                    Text(
                        keepAwake.isActive
                            ? L10n.t("keepAwake.active")
                            : L10n.t("keepAwake.subtitle")
                    )
                    .font(.system(size: 11, weight: .medium))
                    Spacer()
                    if keepAwake.isActive, keepAwake.endDate != nil {
                        Text(
                            String(
                                format: L10n.t("keepAwake.remaining"),
                                KeepAwakeStore.remainingText(keepAwake.remaining))
                        )
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 3) {
                    ForEach(KeepAwakeDuration.presets) { duration in
                        keepAwakeChip(duration)
                    }
                    if keepAwake.isActive {
                        stopChip
                    }
                }

                Toggle(
                    L10n.t("keepAwake.allowDisplaySleep"),
                    isOn: $settings.keepAwakeAllowDisplaySleep
                )
                .toggleStyle(CompactSwitchStyle())

                if let error = keepAwake.lastError {
                    Text(error)
                        .font(.caption2)
                        .foregroundStyle(.red)
                }
            }
            .help(L10n.t("keepAwake.hint"))
        }
    }

    private func keepAwakeChip(_ duration: KeepAwakeDuration) -> some View {
        let selected = keepAwake.isActive && keepAwake.selectedDuration == duration

        return Button {
            keepAwake.start(duration)
        } label: {
            Text(duration.title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(selected ? Color.white : Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(selected ? Color.accentColor : Color.primary.opacity(0.06))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var stopChip: some View {
        Button {
            keepAwake.stop()
        } label: {
            Text(L10n.t("keepAwake.stop"))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.red)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.red.opacity(0.12))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var keepAwakeEndText: String {
        guard let endDate = keepAwake.endDate else {
            return L10n.t("keepAwake.indefinitely")
        }
        return String(
            format: L10n.t("keepAwake.until"),
            Self.clockFormatter.string(from: endDate))
    }

    // MARK: - Statistics

    private var statisticsCard: some View {
        card {
            VStack(alignment: .leading, spacing: 10) {
                sectionTitle(L10n.t("section.statistics"))

                powerChart

                HStack(alignment: .top) {
                    statColumn(L10n.t("stats.rate"), rateText, tint: rateTint)
                    Spacer()
                    statColumn(L10n.t("stats.today"), Fmt.energy(stats.todayWh))
                    Spacer()
                    statColumn(L10n.t("stats.lifetime"), Fmt.energy(stats.lifetimeWh))
                }

                HStack(spacing: 4) {
                    Text(L10n.t("stats.costToday"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(todayCostText)
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Text(nowCostText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var todayCostText: String {
        Fmt.money(
            stats.todayWh / 1000 * settings.pricePerKWh,
            symbol: settings.currencySymbol)
    }

    private var nowCostText: String {
        let cost = Fmt.money(
            snap.systemWatts / 1000 * settings.pricePerKWh,
            symbol: settings.currencySymbol)
        return String(format: L10n.t("stats.perHourNow"), cost)
    }

    private var powerChart: some View {
        let points = chartPoints
        let peak = max(10, points.map(\.watts).max() ?? 10)

        return Group {
            if points.count < 2 {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                    Text(L10n.t("chart.collecting"))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .frame(height: 64)
            } else {
                Chart(points) { point in
                    AreaMark(
                        x: .value("Time", point.date),
                        y: .value("Watts", point.watts)
                    )
                    .interpolationMethod(.monotone)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [accent.opacity(0.32), accent.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    LineMark(
                        x: .value("Time", point.date),
                        y: .value("Watts", point.watts)
                    )
                    .interpolationMethod(.monotone)
                    .foregroundStyle(accent)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartYScale(domain: 0...(peak * 1.15))
                .frame(height: 64)
            }
        }
    }

    private var chartPoints: [ChartPoint] {
        stats.chartSamples(minutes: 60).map { ChartPoint(date: $0.date, watts: $0.sys) }
    }

    private var rateText: String {
        guard snap.hasBattery, snap.isDischarging else { return "—" }
        guard let rate = stats.percentRate(), abs(rate) >= 0.005 else { return "—" }
        return String(format: "%+.2f", rate) + "%" + L10n.t("stats.perMinuteUnit")
    }

    private var rateTint: Color {
        guard snap.hasBattery, snap.isDischarging else { return .secondary }
        guard let rate = stats.percentRate(), abs(rate) >= 0.005 else { return .secondary }
        return rate < 0 ? .orange : .green
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            iconButton("gearshape.fill", help: L10n.t("action.settings"), action: openSettings)
            Spacer()
            Text("MacWatt")
                .font(.caption2.weight(.medium))
                .foregroundStyle(.tertiary)
            Spacer()
            iconButton("power", help: L10n.t("action.quit"), action: quit)
        }
        .padding(.horizontal, 2)
    }

    // MARK: - Building blocks

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(0.055))
            )
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(.secondary)
    }

    private func flowRow(icon: String, label: String, value: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 18)
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
    }

    private func infoRow(_ label: String, _ value: String, tint: Color = .primary) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)
        }
    }

    private func statColumn(_ label: String, _ value: String, tint: Color = .primary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)
        }
    }

    private func iconButton(_ systemName: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.primary.opacity(0.07)))
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func formattedMinutes(_ minutes: Int) -> String {
        if minutes >= 60 {
            return String(format: L10n.t("time.hoursMinutes"), minutes / 60, minutes % 60)
        }
        return String(format: L10n.t("time.minutes"), minutes)
    }

    private static let clockFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    private static let chipName: String = {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        guard size > 0 else { return "Mac" }
        var buffer = [CChar](repeating: 0, count: size)
        sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0)
        return String(cString: buffer)
    }()
}

// MARK: - Chart point

private struct ChartPoint: Identifiable {
    let date: Date
    let watts: Double
    var id: Date { date }
}

// MARK: - Battery gauge

private struct BatteryGauge: View {
    var percent: Int

    private var tint: Color {
        if percent <= 15 { return .red }
        if percent <= 30 { return .orange }
        return .green
    }

    var body: some View {
        HStack(spacing: 2) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.secondary.opacity(0.45), lineWidth: 1.5)

                GeometryReader { geo in
                    let inset: CGFloat = 4
                    let available = max(0, geo.size.width - inset * 2)
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [tint.opacity(0.95), tint.opacity(0.7)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: max(3, available * CGFloat(percent) / 100))
                        .padding(inset)
                }

                Text("\(percent)%")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.35), radius: 1, y: 0.5)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .frame(width: 78, height: 38)

            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(Color.secondary.opacity(0.45))
                .frame(width: 3, height: 12)
        }
    }
}

// MARK: - Compact switch

/// A small custom switch: the native one does not render in `ImageRenderer`,
/// which would break the offscreen preview.
private struct CompactSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 6) {
                configuration.label
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                Capsule()
                    .fill(configuration.isOn ? Color.accentColor : Color.primary.opacity(0.15))
                    .frame(width: 26, height: 15)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 12, height: 12)
                            .padding(1.5)
                    }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Material background

private struct PanelBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
