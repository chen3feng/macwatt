import XCTest
@testable import MacWatt

final class BatteryReaderTests: XCTestCase {

    func testSignedNumberDecodesUnsigned64Bit() {
        // AppleSmartBattery exposes -2390 mA as 2^64 - 2390.
        let raw = NSNumber(value: UInt64.max - 2389)
        XCTAssertEqual(BatteryReader.signedNumber(["value": raw], "value"), -2390)
    }

    func testSignedNumberDecodesUnsigned32Bit() {
        let raw = NSNumber(value: UInt32(0xFFFF_F6D0))
        XCTAssertEqual(BatteryReader.decodeSigned(raw, objCType: "I"), -2352)
    }

    func testSignedNumberDecodesUnsigned16Bit() {
        let raw = NSNumber(value: UInt16(0xF6D0))
        XCTAssertEqual(BatteryReader.decodeSigned(raw, objCType: "S"), -2352)
    }

    func testDecodeSignedKeepsSignedValues() {
        XCTAssertEqual(BatteryReader.decodeSigned(NSNumber(value: -500), objCType: "q"), -500)
        XCTAssertEqual(BatteryReader.decodeSigned(NSNumber(value: 12.5), objCType: "d"), 12.5)
    }

    func testSignedNumberReturnsNilForMissingKey() {
        XCTAssertNil(BatteryReader.signedNumber([:], "missing"))
    }
}
