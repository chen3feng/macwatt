import Foundation

/// Languages the UI can be displayed in. `.system` follows the user's
/// preferred macOS languages.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case english = "en"
    case simplifiedChinese = "zh-Hans"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return L10n.t("language.followSystem")
        case .english: return "English"
        case .simplifiedChinese: return "简体中文"
        }
    }
}

/// A small in-app string table. Using an explicit table (instead of `.lproj`
/// resources) lets the language switch at runtime without restarting.
enum L10n {
    enum Resolved {
        case english
        case simplifiedChinese
    }

    private(set) static var resolved: Resolved = resolve(.system)

    static func apply(_ language: AppLanguage) {
        resolved = resolve(language)
    }

    static func resolve(_ language: AppLanguage) -> Resolved {
        switch language {
        case .english:
            return .english
        case .simplifiedChinese:
            return .simplifiedChinese
        case .system:
            let preferred = Locale.preferredLanguages.first ?? "en"
            return preferred.hasPrefix("zh") ? .simplifiedChinese : .english
        }
    }

    static func t(_ key: String) -> String {
        switch resolved {
        case .english:
            return english[key] ?? key
        case .simplifiedChinese:
            return chinese[key] ?? english[key] ?? key
        }
    }

    static func currencyName(_ code: String, fallback: String) -> String {
        let key = "currency.\(code)"
        switch resolved {
        case .english:
            return english[key] ?? fallback
        case .simplifiedChinese:
            return chinese[key] ?? fallback
        }
    }

    // MARK: - English

    private static let english: [String: String] = [
        "language.followSystem": "Follow System",

        "status.noBattery": "No battery",
        "status.charging": "Charging",
        "status.fullyCharged": "Fully Charged",
        "status.adapterBattery": "Adapter + Battery",
        "status.acPower": "AC Power",
        "status.onBattery": "On Battery",

        "section.powerFlow": "Power Flow",
        "section.battery": "Battery",
        "section.energyMode": "Energy Mode",
        "section.keepAwake": "Keep Awake",
        "section.statistics": "Statistics",

        "row.input": "Input",
        "row.charger": "Charger",
        "row.battery": "Battery",
        "row.system": "System",
        "row.cycles": "Cycles",
        "row.temp": "Temp",
        "row.health": "Health",
        "row.voltage": "Voltage",
        "row.current": "Current",

        "stats.rate": "Rate",
        "stats.today": "Today",
        "stats.lifetime": "Lifetime",
        "stats.costToday": "Cost today",
        "stats.perHourNow": "%@/hr now",
        "stats.perMinuteUnit": "/m",
        "chart.collecting": "Collecting data…",

        "battery.aboutRemaining": "About %@ remaining",
        "charger.wattsMax": "%.0f W (max)",
        "time.hoursMinutes": "%dh %dm",
        "time.minutes": "%dm",

        "energy.automatic": "Automatic",
        "energy.lowPower": "Low Power",
        "energy.highPower": "High Power",
        "energy.hint": "Changing the energy mode requires administrator approval.",
        "energy.error": "Could not change the energy mode.",

        "keepAwake.subtitle": "Prevent idle sleep",
        "keepAwake.active": "Keeping your Mac awake",
        "keepAwake.until": "Awake until %@",
        "keepAwake.indefinitely": "Indefinitely",
        "keepAwake.remaining": "%@ remaining",
        "keepAwake.stop": "Stop",
        "keepAwake.allowDisplaySleep": "Allow display to sleep",
        "keepAwake.error": "Could not keep your Mac awake.",
        "keepAwake.hint": "Closing the lid still puts your Mac to sleep.",
        "keepAwake.15m": "15m",
        "keepAwake.30m": "30m",
        "keepAwake.1h": "1h",
        "keepAwake.2h": "2h",
        "keepAwake.5h": "5h",
        "keepAwake.forever": "Forever",

        "action.settings": "Settings",
        "action.batterySettings": "Battery Settings…",
        "action.quit": "Quit MacWatt",
        "statusItem.tooltip": "MacWatt — battery power",
        "accessibility.battery": "Battery",

        "menu.settings": "Settings…",
        "menu.quit": "Quit MacWatt",
        "settings.windowTitle": "MacWatt Settings",

        "settings.language": "Language",
        "settings.batteryIcon": "Battery icon",
        "settings.powerDisplay": "Power display",
        "settings.iconHint": "The percentage is drawn inside the battery icon.",
        "settings.menuBarSection": "Menu Bar",
        "settings.hover": "Open panel on hover",
        "settings.refreshEvery": "Refresh every",
        "settings.refreshOneSecond": "1 second",
        "settings.refreshSeconds": "%d seconds",
        "settings.energyCostSection": "Energy Cost",
        "settings.currency": "Currency",
        "settings.pricePerKWh": "Price per kWh",
        "settings.priceHint": "Used to estimate the cost of the energy recorded today.",
        "settings.generalSection": "General",
        "settings.launchAtLogin": "Launch at login",
        "settings.recordedEnergy": "Recorded energy",
        "settings.todayLifetime": "Today %@ · Lifetime %@",
        "settings.resetStats": "Reset statistics",

        "icon.none": "None",
        "icon.icon": "Battery icon",
        "icon.percentage": "Battery icon with percentage",
        "power.none": "None",
        "power.batteryArrows": "↓ 12.3W  (battery charge / discharge)",
        "power.batteryWatts": "12.3W  (battery)",
        "power.systemWatts": "141.8W  (system draw)",

        "currency.system": "System",
        "currency.USD": "US Dollar",
        "currency.CNY": "Chinese Yuan",
        "currency.EUR": "Euro",
        "currency.GBP": "British Pound",
        "currency.JPY": "Japanese Yen",
        "currency.HKD": "Hong Kong Dollar",
        "currency.TWD": "New Taiwan Dollar",
        "currency.KRW": "Korean Won",
        "currency.INR": "Indian Rupee",
        "currency.AUD": "Australian Dollar",
        "currency.CAD": "Canadian Dollar",
        "currency.SGD": "Singapore Dollar",
        "currency.CHF": "Swiss Franc",
    ]

    // MARK: - Simplified Chinese

    private static let chinese: [String: String] = [
        "language.followSystem": "跟随系统",

        "status.noBattery": "无电池",
        "status.charging": "充电中",
        "status.fullyCharged": "已充满",
        "status.adapterBattery": "适配器 + 电池",
        "status.acPower": "电源供电",
        "status.onBattery": "电池供电",

        "section.powerFlow": "功率流向",
        "section.battery": "电池",
        "section.energyMode": "能源模式",
        "section.keepAwake": "保持唤醒",
        "section.statistics": "统计",

        "row.input": "输入",
        "row.charger": "充电器",
        "row.battery": "电池",
        "row.system": "系统",
        "row.cycles": "循环次数",
        "row.temp": "温度",
        "row.health": "健康度",
        "row.voltage": "电压",
        "row.current": "电流",

        "stats.rate": "速率",
        "stats.today": "今日",
        "stats.lifetime": "累计",
        "stats.costToday": "今日费用",
        "stats.perHourNow": "当前 %@/小时",
        "stats.perMinuteUnit": "/分",
        "chart.collecting": "正在收集数据…",

        "battery.aboutRemaining": "约剩余 %@",
        "charger.wattsMax": "%.0f W（最大）",
        "time.hoursMinutes": "%d小时%d分",
        "time.minutes": "%d分钟",

        "energy.automatic": "自动",
        "energy.lowPower": "低功耗",
        "energy.highPower": "高功耗",
        "energy.hint": "修改能源模式需要管理员授权。",
        "energy.error": "无法修改能源模式。",

        "keepAwake.subtitle": "阻止系统休眠",
        "keepAwake.active": "正在保持 Mac 唤醒",
        "keepAwake.until": "唤醒至 %@",
        "keepAwake.indefinitely": "一直保持",
        "keepAwake.remaining": "剩余 %@",
        "keepAwake.stop": "停止",
        "keepAwake.allowDisplaySleep": "允许屏幕休眠",
        "keepAwake.error": "无法保持 Mac 唤醒。",
        "keepAwake.hint": "合上盖子仍会使 Mac 休眠。",
        "keepAwake.15m": "15分",
        "keepAwake.30m": "30分",
        "keepAwake.1h": "1小时",
        "keepAwake.2h": "2小时",
        "keepAwake.5h": "5小时",
        "keepAwake.forever": "永久",

        "action.settings": "设置",
        "action.batterySettings": "电池设置…",
        "action.quit": "退出 MacWatt",
        "statusItem.tooltip": "MacWatt — 电池功率",
        "accessibility.battery": "电池",

        "menu.settings": "设置…",
        "menu.quit": "退出 MacWatt",
        "settings.windowTitle": "MacWatt 设置",

        "settings.language": "语言",
        "settings.batteryIcon": "电池图标",
        "settings.powerDisplay": "功率显示",
        "settings.iconHint": "电量百分比仅在电池图标内显示。",
        "settings.menuBarSection": "菜单栏",
        "settings.hover": "悬停时打开面板",
        "settings.refreshEvery": "刷新间隔",
        "settings.refreshOneSecond": "1 秒",
        "settings.refreshSeconds": "%d 秒",
        "settings.energyCostSection": "电费",
        "settings.currency": "币种",
        "settings.pricePerKWh": "每度电价格",
        "settings.priceHint": "用于估算今日记录电量的费用。",
        "settings.generalSection": "通用",
        "settings.launchAtLogin": "开机启动",
        "settings.recordedEnergy": "已记录电量",
        "settings.todayLifetime": "今日 %@ · 累计 %@",
        "settings.resetStats": "重置统计",

        "icon.none": "不显示",
        "icon.icon": "电池图标",
        "icon.percentage": "电池图标 + 电量",
        "power.none": "不显示",
        "power.batteryArrows": "↓ 12.3W（电池充放电）",
        "power.batteryWatts": "12.3W（电池）",
        "power.systemWatts": "141.8W（系统功耗）",

        "currency.system": "系统",
        "currency.USD": "美元",
        "currency.CNY": "人民币",
        "currency.EUR": "欧元",
        "currency.GBP": "英镑",
        "currency.JPY": "日元",
        "currency.HKD": "港币",
        "currency.TWD": "新台币",
        "currency.KRW": "韩元",
        "currency.INR": "印度卢比",
        "currency.AUD": "澳元",
        "currency.CAD": "加元",
        "currency.SGD": "新加坡元",
        "currency.CHF": "瑞士法郎",
    ]
}
