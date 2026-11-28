import XCTest
@testable import MacWatt

final class StatsStoreTests: XCTestCase {

    private var directory: URL!
    private var store: StatsStore!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacWattTests-\(UUID().uuidString)", isDirectory: true)
        store = StatsStore(directory: directory)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
        store = nil
        directory = nil
        try super.tearDownWithError()
    }

    private func snapshot(
        at timestamp: TimeInterval,
        systemWatts: Double = 100,
        percent: Int = 80
    ) -> BatterySnapshot {
        var snapshot = BatterySnapshot()
        snapshot.timestamp = Date(timeIntervalSince1970: timestamp)
        snapshot.systemWatts = systemWatts
        snapshot.percent = percent
        return snapshot
    }

    func testIntegratesEnergyWithTrapezoidRule() {
        let now = Date().timeIntervalSince1970
        store.ingest(snapshot(at: now - 10, systemWatts: 100))
        store.ingest(snapshot(at: now, systemWatts: 100))

        let expected = 100.0 * 10 / 3600
        XCTAssertEqual(store.todayWh, expected, accuracy: 0.0001)
        XCTAssertEqual(store.lifetimeWh, expected, accuracy: 0.0001)
        XCTAssertEqual(store.samples.count, 2)
    }

    func testAveragesTheTwoEndpoints() {
        let now = Date().timeIntervalSince1970
        store.ingest(snapshot(at: now - 10, systemWatts: 0))
        store.ingest(snapshot(at: now, systemWatts: 100))

        let expected = 50.0 * 10 / 3600
        XCTAssertEqual(store.todayWh, expected, accuracy: 0.0001)
    }

    func testIgnoresLongGaps() {
        let now = Date().timeIntervalSince1970
        store.ingest(snapshot(at: now - 300))
        store.ingest(snapshot(at: now))

        XCTAssertEqual(store.todayWh, 0, accuracy: 0.0001)
    }

    func testIgnoresNonPositiveIntervals() {
        let now = Date().timeIntervalSince1970
        store.ingest(snapshot(at: now))
        store.ingest(snapshot(at: now))

        XCTAssertEqual(store.todayWh, 0, accuracy: 0.0001)
    }

    func testPercentRate() {
        let now = Date().timeIntervalSince1970
        store.ingest(snapshot(at: now - 600, percent: 80))
        store.ingest(snapshot(at: now, percent: 90))

        let rate = store.percentRate()
        XCTAssertNotNil(rate)
        XCTAssertEqual(rate ?? 0, 1.0, accuracy: 0.0001)
    }

    func testChartSamplesDownsamples() {
        let now = Date().timeIntervalSince1970
        for index in 0..<200 {
            store.ingest(snapshot(at: now - Double(199 - index) * 6, systemWatts: Double(index)))
        }

        let points = store.chartSamples(minutes: 60, maxPoints: 140)
        XCTAssertLessThanOrEqual(points.count, 141)
        XCTAssertEqual(points.last?.t, now)
    }

    func testPersistenceRoundTrip() {
        let now = Date().timeIntervalSince1970
        store.ingest(snapshot(at: now - 10))
        store.ingest(snapshot(at: now))
        store.save()

        let reloaded = StatsStore(directory: directory)
        XCTAssertEqual(reloaded.samples.count, 2)
        XCTAssertEqual(reloaded.todayWh, store.todayWh, accuracy: 0.0001)
        XCTAssertEqual(reloaded.lifetimeWh, store.lifetimeWh, accuracy: 0.0001)
    }

    func testResetClearsTotals() {
        let now = Date().timeIntervalSince1970
        store.ingest(snapshot(at: now - 10))
        store.ingest(snapshot(at: now))
        XCTAssertGreaterThan(store.todayWh, 0)

        store.reset()
        XCTAssertEqual(store.todayWh, 0)
        XCTAssertEqual(store.lifetimeWh, 0)
        XCTAssertTrue(store.samples.isEmpty)
    }

    func testIgnoresMachinesWithoutBattery() {
        var snapshot = snapshot(at: Date().timeIntervalSince1970)
        snapshot.hasBattery = false
        store.ingest(snapshot)

        XCTAssertTrue(store.samples.isEmpty)
    }
}
