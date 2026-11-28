import Foundation
import IOKit
import Darwin

/// Minimal AppleSMC reader, used for values that AppleSmartBattery no longer
/// exposes on recent Apple Silicon Macs (notably battery temperature).
final class SMCReader {
    static let shared = SMCReader()

    private typealias SMCBytes = (
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
        UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8
    )

    private struct Vers {
        var major: UInt8 = 0
        var minor: UInt8 = 0
        var build: UInt8 = 0
        var reserved: UInt8 = 0
        var release: UInt16 = 0
    }

    private struct PLimitData {
        var version: UInt16 = 0
        var length: UInt16 = 0
        var cpuPLimit: UInt32 = 0
        var gpuPLimit: UInt32 = 0
        var memPLimit: UInt32 = 0
    }

    // Padded to the C layout (12 bytes).
    private struct KeyInfo {
        var dataSize: UInt32 = 0
        var dataType: UInt32 = 0
        var dataAttributes: UInt8 = 0
        var pad0: UInt8 = 0
        var pad1: UInt8 = 0
        var pad2: UInt8 = 0
    }

    // Must stay byte-for-byte compatible with SMCKeyData_t (80 bytes).
    private struct KeyData {
        var key: UInt32 = 0
        var vers = Vers()
        var pad0: UInt16 = 0
        var pLimitData = PLimitData()
        var keyInfo = KeyInfo()
        var result: UInt8 = 0
        var status: UInt8 = 0
        var data8: UInt8 = 0
        var pad1: UInt8 = 0
        var data32: UInt32 = 0
        var bytes: SMCBytes = (
            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
            0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        )
    }

    private let kernelIndexSMC: UInt32 = 2
    private let cmdReadBytes: UInt8 = 5
    private let cmdReadKeyInfo: UInt8 = 9

    private var connection: io_connect_t = 0
    private(set) var isAvailable = false

    private init() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }

        var conn: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &conn) == KERN_SUCCESS else { return }
        connection = conn
        isAvailable = true
    }

    deinit {
        if connection != 0 { IOServiceClose(connection) }
    }

    /// Battery temperature in °C from the TB0T sensor.
    func batteryTemperature() -> Double? {
        readTemperature(key: "TB0T")
    }

    func readTemperature(key: String) -> Double? {
        guard isAvailable, let (type, bytes) = readKey(key) else { return nil }

        switch type {
        case "flt ":
            guard bytes.count >= 4 else { return nil }
            let raw =
                UInt32(bytes[0])
                | UInt32(bytes[1]) << 8
                | UInt32(bytes[2]) << 16
                | UInt32(bytes[3]) << 24
            let value = Double(Float(bitPattern: raw))
            return value.isFinite ? value : nil
        case "sp78":
            guard bytes.count >= 2 else { return nil }
            let raw = Int16(bitPattern: UInt16(bytes[0]) << 8 | UInt16(bytes[1]))
            return Double(raw) / 256.0
        case "ui8 ":
            return bytes.first.map(Double.init)
        case "ui16":
            guard bytes.count >= 2 else { return nil }
            return Double(UInt16(bytes[0]) << 8 | UInt16(bytes[1]))
        case "ui32":
            guard bytes.count >= 4 else { return nil }
            let raw = UInt32(bytes[0]) << 24 | UInt32(bytes[1]) << 16 | UInt32(bytes[2]) << 8 | UInt32(bytes[3])
            return Double(raw)
        default:
            return nil
        }
    }

    // MARK: - Low level

    private func readKey(_ key: String) -> (String, [UInt8])? {
        var input = KeyData()
        var output = KeyData()
        var outputSize = MemoryLayout<KeyData>.size

        input.key = fourCC(key)
        input.data8 = cmdReadKeyInfo

        var result = IOConnectCallStructMethod(
            connection,
            kernelIndexSMC,
            &input,
            MemoryLayout<KeyData>.size,
            &output,
            &outputSize
        )
        guard result == KERN_SUCCESS else { return nil }

        let size = output.keyInfo.dataSize
        let type = typeString(output.keyInfo.dataType)
        guard size > 0, size <= 32 else { return nil }

        input.keyInfo.dataSize = size
        input.data8 = cmdReadBytes
        outputSize = MemoryLayout<KeyData>.size

        result = IOConnectCallStructMethod(
            connection,
            kernelIndexSMC,
            &input,
            MemoryLayout<KeyData>.size,
            &output,
            &outputSize
        )
        guard result == KERN_SUCCESS else { return nil }

        let bytes = withUnsafeBytes(of: output.bytes) { Array($0.prefix(Int(size))) }
        return (type, bytes)
    }

    private func fourCC(_ string: String) -> UInt32 {
        var value: UInt32 = 0
        for byte in string.utf8 { value = (value << 8) | UInt32(byte) }
        return value
    }

    private func typeString(_ value: UInt32) -> String {
        let chars = [24, 16, 8, 0].map { UInt8((value >> UInt32($0)) & 0xff) }
        return String(bytes: chars, encoding: .ascii) ?? "????"
    }
}
