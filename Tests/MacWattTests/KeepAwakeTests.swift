import XCTest
@testable import MacWatt

final class KeepAwakeTests: XCTestCase {

    private final class FakePowerAssertions: PowerAsserting {
        var systemAcquired = 0
        var displayAcquired = 0
        var displayReleased = 0
        var releasedAll = 0
        var systemResult = true
        var displayResult = true

        func acquireSystemSleepAssertion() -> Bool {
            systemAcquired += 1
            return systemResult
        }

        func acquireDisplaySleepAssertion() -> Bool {
            displayAcquired += 1
            return displayResult
        }

        func releaseDisplaySleepAssertion() {
            displayReleased += 1
        }

        func releaseAll() {
            releasedAll += 1
        }
    }

    private var suiteName: String!
    private var defaults: UserDefaults!
    private var settings: AppSettings!
    private var assertions: FakePowerAssertions!
    private var store: KeepAwakeStore!
    private var now = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUpWithError() throws {
        try super.setUpWithError()
        suiteName = "MacWattKeepAwakeTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        XCTAssertNotNil(defaults)
        settings = AppSettings(defaults: defaults)
        assertions = FakePowerAssertions()
        now = Date(timeIntervalSince1970: 1_700_000_000)
        store = KeepAwakeStore(settings: settings, assertions: assertions, now: { [unowned self] in self.now })
    }

    override func tearDownWithError() throws {
        store?.stop()
        store = nil
        assertions = nil
        settings = nil
        L10n.apply(.system)
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        try super.tearDownWithError()
    }

    func testPresetOrderAndIntervals() {
        XCTAssertEqual(
            KeepAwakeDuration.presets,
            [.fifteenMinutes, .thirtyMinutes, .oneHour, .twoHours, .fiveHours, .indefinite]
        )
        XCTAssertEqual(KeepAwakeDuration.fifteenMinutes.timeInterval, 15 * 60)
        XCTAssertEqual(KeepAwakeDuration.thirtyMinutes.timeInterval, 30 * 60)
        XCTAssertEqual(KeepAwakeDuration.oneHour.timeInterval, 60 * 60)
        XCTAssertEqual(KeepAwakeDuration.twoHours.timeInterval, 2 * 60 * 60)
        XCTAssertEqual(KeepAwakeDuration.fiveHours.timeInterval, 5 * 60 * 60)
        XCTAssertNil(KeepAwakeDuration.indefinite.timeInterval)
    }

    func testStartWithFiniteDurationAcquiresSystemAssertion() {
        store.start(.fifteenMinutes)

        XCTAssertTrue(store.isActive)
        XCTAssertEqual(store.selectedDuration, .fifteenMinutes)
        XCTAssertEqual(store.endDate, now.addingTimeInterval(900))
        XCTAssertEqual(store.remaining, 900)
        XCTAssertEqual(assertions.systemAcquired, 1)
        XCTAssertNil(store.lastError)
    }

    func testStartIndefinitelyHasNoEndDate() {
        store.start(.indefinite)

        XCTAssertTrue(store.isActive)
        XCTAssertEqual(store.selectedDuration, .indefinite)
        XCTAssertNil(store.endDate)
        XCTAssertEqual(store.remaining, 0)
        XCTAssertEqual(assertions.systemAcquired, 1)
    }

    func testTickCountsDown() {
        store.start(.oneHour)
        now = now.addingTimeInterval(125)

        store.tick()

        XCTAssertTrue(store.isActive)
        XCTAssertEqual(store.remaining, 3475)
    }

    func testTickExpiresAndStops() {
        store.start(.fifteenMinutes)
        now = now.addingTimeInterval(901)

        store.tick()

        XCTAssertFalse(store.isActive)
        XCTAssertNil(store.endDate)
        XCTAssertNil(store.selectedDuration)
        XCTAssertEqual(store.remaining, 0)
        XCTAssertEqual(assertions.releasedAll, 1)
    }

    func testStopReleasesAssertions() {
        store.start(.indefinite)
        store.stop()

        XCTAssertFalse(store.isActive)
        XCTAssertNil(store.selectedDuration)
        XCTAssertEqual(assertions.releasedAll, 1)
    }

    func testRestartKeepsSingleSystemAssertion() {
        store.start(.fifteenMinutes)
        now = now.addingTimeInterval(60)

        store.start(.oneHour)

        XCTAssertEqual(assertions.systemAcquired, 1)
        XCTAssertEqual(store.endDate, now.addingTimeInterval(3600))
        XCTAssertEqual(store.selectedDuration, .oneHour)
    }

    func testDisplayAssertionFollowsSetting() {
        settings.keepAwakeAllowDisplaySleep = false
        store.start(.fifteenMinutes)

        XCTAssertEqual(assertions.displayAcquired, 1)
        XCTAssertEqual(assertions.displayReleased, 0)

        settings.keepAwakeAllowDisplaySleep = true

        XCTAssertEqual(assertions.displayReleased, 1)
    }

    func testDisplaySettingChangeWhileInactiveDoesNothing() {
        settings.keepAwakeAllowDisplaySleep = false
        settings.keepAwakeAllowDisplaySleep = true

        XCTAssertEqual(assertions.displayAcquired, 0)
        XCTAssertEqual(assertions.displayReleased, 0)
    }

    func testSystemAssertionFailureReportsError() {
        assertions.systemResult = false

        store.start(.fifteenMinutes)

        XCTAssertFalse(store.isActive)
        XCTAssertNil(store.selectedDuration)
        XCTAssertNotNil(store.lastError)
    }

    func testRemainingTextFormatting() {
        XCTAssertEqual(KeepAwakeStore.remainingText(900), "15:00")
        XCTAssertEqual(KeepAwakeStore.remainingText(59.2), "1:00")
        XCTAssertEqual(KeepAwakeStore.remainingText(0), "0:00")
        XCTAssertEqual(KeepAwakeStore.remainingText(-5), "0:00")
        XCTAssertEqual(KeepAwakeStore.remainingText(3661), "1:01:01")
    }

    func testLocalizedDurationTitles() {
        L10n.apply(.english)
        XCTAssertEqual(KeepAwakeDuration.fifteenMinutes.title, "15m")
        XCTAssertEqual(KeepAwakeDuration.fiveHours.title, "5h")
        XCTAssertEqual(KeepAwakeDuration.indefinite.title, "Forever")

        L10n.apply(.simplifiedChinese)
        XCTAssertEqual(KeepAwakeDuration.fifteenMinutes.title, "15分")
        XCTAssertEqual(KeepAwakeDuration.fiveHours.title, "5小时")
        XCTAssertEqual(KeepAwakeDuration.indefinite.title, "永久")
    }
}
