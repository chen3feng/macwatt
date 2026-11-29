# MacWatt

[English](README.md) · [简体中文](README.zh-CN.md)

[![CI](https://github.com/chen3feng/macwatt/actions/workflows/ci.yml/badge.svg)](https://github.com/chen3feng/macwatt/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/chen3feng/macwatt)](https://github.com/chen3feng/macwatt/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

一个轻量的 macOS 菜单栏应用：实时显示**电池充电 / 放电功率**，悬停或点击展开一个类似控制中心的浮窗，展示功率流向、电池健康与能耗统计。

完全使用 SwiftUI、Swift Charts 与 IOKit 从零实现。

![MacWatt 面板](docs/screenshot-zh.png)

## 功能

- **菜单栏实时功率**，例如 `↓ 12.3W` / `↑ 45.6W`
  - 电池图标：不显示、普通电池图标，或把电量百分比画在电池内部
  - 功率显示：不显示、带箭头的电池充放电功率、纯电池功率、系统功耗
  - 图标和功率相互独立，可以自由组合
- **悬停展开**面板（也可点击固定）
- **功率流向**：充电器额定功率、适配器输入、电池功率、系统功耗
- **能源模式**：在面板中切换自动、低功耗、高功耗
- **保持唤醒**：阻止系统休眠 15 分钟到 5 小时或永久，可选同时保持屏幕常亮
- **电池详情**：电量百分比、循环次数、温度、健康度、电压、电流、剩余时间
- **统计**：最近一小时功率曲线、电池变化速率（%/分钟）、今日 / 累计能耗、费用估算
- **设置**：刷新间隔、每度电价格、币种（`¥`、`$`、`€`、`£` 等）、语言、开机启动、重置统计
- **中英文界面**，可在设置中切换，默认跟随系统语言
- **隐私优先**：不联网、无遥测，仅读取本地 IOKit 电池数据

## 系统要求

- macOS 13 Ventura 或更高版本
- 从源码构建需要 Swift 5.9+ 工具链（Xcode 15+ 或 Command Line Tools）

## 安装

### 下载安装

从 [Releases](https://github.com/chen3feng/macwatt/releases) 下载最新的通用二进制
（`arm64` + `x86_64`），解压后将 `MacWatt.app` 拖入 `/Applications`。

应用使用 ad-hoc 签名，**未经过公证**，因此首次启动可能被 macOS 拦截。可以右键点击
应用选择「打开」，或移除隔离属性：

```bash
xattr -dr com.apple.quarantine /Applications/MacWatt.app
open /Applications/MacWatt.app
```

### 从源码构建

```bash
./Scripts/build_app.sh
open build/MacWatt.app
```

应用是辅助型应用（`LSUIElement`），只存在于菜单栏，不会显示 Dock 图标。

## 使用说明

- 菜单栏显示实时功率，鼠标悬停展开面板，点击可固定。
- 点击面板中的齿轮按钮打开**设置**：分别选择电池图标和功率显示、开关悬停展开、设置刷新间隔、选择语言和币种、填写每度电价格。
- **语言**：设置 → 通用 → 语言，可选择**跟随系统**、English 或简体中文。切换后立即生效，无需重启。
- **能源模式**：在面板中点击按钮切换自动、低功耗、高功耗。修改该模式需要 root 权限，macOS 会要求输入管理员密码。
- 电池卡片中的**电池设置…**会直接打开「系统设置 → 电池」。
- **保持唤醒**：在「保持唤醒」卡片中选择 15 分钟、30 分钟、1 小时、2 小时、5 小时或永久。默认开启**允许屏幕休眠**，只阻止系统休眠；关闭后屏幕也会保持常亮。点击**停止**可提前结束。计时结束、手动停止或退出 MacWatt 时都会自动释放；合上盖子仍会使 Mac 休眠。无需管理员权限，也不会修改系统设置。
- **无法接管系统电池图标。** Apple 没有公开 API 可以为控制中心的电池项绑定悬停/点击事件，因此 MacWatt 会添加**自己的**状态栏项。可以选择电池图标（带或不带电量），并把「功率显示」设为「不显示」，在视觉上替代它，并在「系统设置 → 控制中心」中隐藏系统电池，只保留一个读数。
- 悬停使用非激活面板，不会抢走当前应用的焦点。

## 数据来源

| 数值 | 来源 |
| --- | --- |
| 电池功率 | Apple Silicon 上使用 `PowerTelemetryData.BatteryPower`（保证 适配器 + 电池 = 系统 一致）；回退到 `Voltage` × `InstantAmperage` |
| 适配器输入 / 系统功耗 | Apple Silicon 上读取 `AppleSmartBattery` → `PowerTelemetryData`（`SystemPowerIn`、`SystemLoad`，单位 mW） |
| 电量百分比 | `StateOfCharge`（回退：`CurrentCapacity` / `MaxCapacity`） |
| 健康度 | `BatteryData.FullChargeCapacity` / `BatteryData.DesignCapacity` |
| 循环次数 | `CycleCount` |
| 温度 | 优先 `AppleSmartBattery.Temperature`，否则读取 SMC `TB0T`（较新的 Apple Silicon 只通过 SMC 暴露温度） |
| 充电器额定功率 | `AdapterDetails.Watts` |

较新的 macOS 会把容量字段嵌套在 `BatteryData` 中；电池驱动还可能把负的
`InstantAmperage` 以无符号 64 位整数上报，这两种情况都已处理。

Intel Mac 没有 `PowerTelemetryData`，此时系统功耗由电池放电功率近似，适配器输入显示 `—`。

能耗总量由每隔几秒的采样积分得到，保存在：

```text
~/Library/Application Support/MacWatt/stats.json
```

统计会忽略超过 2 分钟的空档（睡眠、应用重启），因此总量是近似值。

## 开发

```bash
swift build                        # 调试构建
swift test                         # 单元测试
./Scripts/build_app.sh             # 打包 release .app
ARCHS="arm64 x86_64" ./Scripts/build_app.sh   # 通用二进制

.build/debug/MacWatt --demo        # 立即打开面板
.build/debug/MacWatt --render      # 离屏渲染 /tmp/macwatt-panel.png
.build/debug/MacWatt --render --lang zh-Hans   # 以指定语言渲染
swift Scripts/make_icon.swift      # 重新生成 Resources/AppIcon.icns
```

代码风格由 `swift-format` 检查：

```bash
xcrun swift-format lint --strict --recursive Sources Tests
xcrun swift-format format --in-place --recursive Sources Tests
```

CI 会在每次 push 和 PR 时运行格式检查、警告即错误的构建和单元测试。推送 `v*`
标签会构建通用二进制并附加到 GitHub Release。

## 已知限制

- 「开机启动」使用 `SMAppService`，要求应用包已签名；ad-hoc 构建可能需要移动到 `/Applications`。
- Release 未公证（未使用 Apple Developer 账号），首次启动需要手动确认。
- 不支持按应用统计能耗（需要 `powermetrics`/root 权限）。

## 许可证

[MIT](LICENSE) © CHEN Feng
