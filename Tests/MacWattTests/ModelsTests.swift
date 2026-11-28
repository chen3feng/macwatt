import XCTest
@testable import MacWatt

final class FormattingTests: XCTestCase {

    func testWatts() {
        XCTAssertEqual(Fmt.watts(0), "0.0")
        XCTAssertEqual(Fmt.watts(12.34), "12.3")
        XCTAssertEqual(Fmt.watts(-12.34), "12.3")
        XCTAssertEqual(Fmt.watts(123.4), "123.4")
        XCTAssertEqual(Fmt.watts(1234), "1.23")
    }

    func testWattsWithUnit() {
        XCTAssertEqual(Fmt.wattsWithUnit(85.5), "85.5 W")
        XCTAssertEqual(Fmt.wattsWithUnit(-85.5), "85.5 W")
        XCTAssertEqual(Fmt.wattsWithUnit(1234), "1.23 kW")
    }

    func testSignedWatts() {
        XCTAssertEqual(Fmt.signedWatts(5), "+5.0 W")
        XCTAssertEqual(Fmt.signedWatts(-5), "−5.0 W")
        XCTAssertEqual(Fmt.signedWatts(0), "0.0 W")
        XCTAssertEqual(Fmt.signedWatts(0.04), "0.0 W")
    }

    func testEnergy() {
        XCTAssertEqual(Fmt.energy(500), "500 Wh")
        XCTAssertEqual(Fmt.energy(1234), "1.23 kWh")
    }

    func testMoneyUsesRequestedSymbol() {
        let yuan = Fmt.money(1.234, symbol: "¥")
        XCTAssertTrue(yuan.contains("¥"), "expected ¥ in \(yuan)")
        XCTAssertTrue(yuan.contains("1"), "expected amount in \(yuan)")

        let euro = Fmt.money(0, symbol: "€")
        XCTAssertTrue(euro.contains("€"), "expected € in \(euro)")
    }
}

final class BatterySnapshotTests: XCTestCase {

    override func setUp() {
        super.setUp()
        L10n.apply(.english)
    }

    override func tearDown() {
        L10n.apply(.system)
        super.tearDown()
    }

    private func snapshot(
        batteryWatts: Double,
        externalConnected: Bool = false,
        fullyCharged: Bool = false,
        hasBattery: Bool = true
    ) -> BatterySnapshot {
        var snapshot = BatterySnapshot()
        snapshot.hasBattery = hasBattery
        snapshot.batteryWatts = batteryWatts
        snapshot.externalConnected = externalConnected
        snapshot.fullyCharged = fullyCharged
        return snapshot
    }

    func testFlowDirection() {
        XCTAssertTrue(snapshot(batteryWatts: 5).isActivelyCharging)
        XCTAssertFalse(snapshot(batteryWatts: 5).isDischarging)
        XCTAssertTrue(snapshot(batteryWatts: -5).isDischarging)
        XCTAssertFalse(snapshot(batteryWatts: -5).isActivelyCharging)
        XCTAssertFalse(snapshot(batteryWatts: 0.1).isActivelyCharging)
        XCTAssertFalse(snapshot(batteryWatts: -0.1).isDischarging)
    }

    func testStatusText() {
        XCTAssertEqual(snapshot(batteryWatts: 0, hasBattery: false).statusText, "No battery")
        XCTAssertEqual(snapshot(batteryWatts: 5).statusText, "Charging")
        XCTAssertEqual(
            snapshot(batteryWatts: 0, externalConnected: true, fullyCharged: true).statusText,
            "Fully Charged"
        )
        XCTAssertEqual(
            snapshot(batteryWatts: 0, externalConnected: true).statusText,
            "AC Power"
        )
        XCTAssertEqual(
            snapshot(batteryWatts: -5, externalConnected: true).statusText,
            "Adapter + Battery"
        )
        XCTAssertEqual(snapshot(batteryWatts: -5).statusText, "On Battery")
    }

    func testDirectionSymbolsAndIcons() {
        XCTAssertEqual(snapshot(batteryWatts: 5).directionSymbol, "↑")
        XCTAssertEqual(snapshot(batteryWatts: -5).directionSymbol, "↓")
        XCTAssertEqual(snapshot(batteryWatts: 0).directionSymbol, "•")

        XCTAssertEqual(snapshot(batteryWatts: 5).directionIcon, "arrow.up")
        XCTAssertEqual(snapshot(batteryWatts: -5).directionIcon, "arrow.down")
        XCTAssertEqual(snapshot(batteryWatts: 0).directionIcon, "minus")
    }
}

final class PowerSampleTests: XCTestCase {

    func testDateAndIdentity() {
        let sample = PowerSample(t: 1_700_000_000, sys: 10, bat: -2, wall: 12, pct: 80)
        XCTAssertEqual(sample.id, 1_700_000_000)
        XCTAssertEqual(sample.date, Date(timeIntervalSince1970: 1_700_000_000))
    }
}
