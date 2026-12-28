import Foundation
import IOKit

/// Accesso all'SMC. È un protocollo per poter usare un SMC simulato nei test e in modalità demo.
public protocol SMCAccess: AnyObject {
    func read(_ key: String) -> SMCValue?
    func type(of key: String) -> String?
    func write(_ key: String, bytes: [UInt8]) -> Bool
    func allKeys() -> [String]
}

public extension SMCAccess {
    func number(_ key: String) -> Double? { read(key)?.double }

    func write(_ key: String, number: Double) -> Bool {
        guard let type = type(of: key), let bytes = SMCValue.encode(number, type: type) else { return false }
        return write(key, bytes: bytes)
    }
}

/// L'SMC vero, tramite il servizio IOKit "AppleSMC".
/// Leggere è permesso a tutti, scrivere solo a root.
public final class SMC: SMCAccess {
    /// Il driver scambia una struttura C di 80 byte. Qui è un buffer con gli offset espliciti,
    /// perché Swift non garantisce la stessa disposizione dei campi.
    private enum Offset {
        static let key = 0
        static let dataSize = 28
        static let dataType = 32
        static let result = 40
        static let command = 42
        static let index = 44
        static let bytes = 48
        static let total = 80
    }

    private enum Command: UInt8 {
        case read = 5, write = 6, keyFromIndex = 8, keyInfo = 9
    }

    private struct KeyInfo {
        let size: Int
        let type: String
    }

    private let connection: io_connect_t
    private var infoCache: [String: KeyInfo] = [:]

    public init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == kIOReturnSuccess else { return nil }
        self.connection = connection
    }

    deinit { IOServiceClose(connection) }

    public func read(_ key: String) -> SMCValue? {
        guard let info = info(for: key),
              let output = call(.read, key: key, dataSize: info.size) else { return nil }
        return SMCValue(type: info.type, bytes: Array(output[Offset.bytes..<Offset.bytes + info.size]))
    }

    public func type(of key: String) -> String? { info(for: key)?.type }

    public func write(_ key: String, bytes: [UInt8]) -> Bool {
        guard let info = info(for: key), info.size == bytes.count else { return false }
        return call(.write, key: key, dataSize: info.size, bytes: bytes) != nil
    }

    public func allKeys() -> [String] {
        guard let count = number("#KEY"), count > 0, count < 10_000 else { return [] }
        return (0..<UInt32(count)).compactMap { index in
            call(.keyFromIndex, index: index).map { Self.string(Self.uint32($0, at: Offset.key)) }
        }
    }

    private func info(for key: String) -> KeyInfo? {
        if let cached = infoCache[key] { return cached }
        guard let output = call(.keyInfo, key: key) else { return nil }
        let size = Int(Self.uint32(output, at: Offset.dataSize))
        guard (1...32).contains(size) else { return nil }
        let info = KeyInfo(size: size, type: Self.string(Self.uint32(output, at: Offset.dataType)))
        infoCache[key] = info
        return info
    }

    private func call(_ command: Command, key: String? = nil, dataSize: Int = 0,
                      index: UInt32 = 0, bytes: [UInt8] = []) -> [UInt8]? {
        var input = [UInt8](repeating: 0, count: Offset.total)
        if let key {
            guard key.utf8.count == 4 else { return nil }
            Self.store(UInt32(bigEndianBytes: Array(key.utf8)), in: &input, at: Offset.key)
        }
        Self.store(UInt32(dataSize), in: &input, at: Offset.dataSize)
        Self.store(index, in: &input, at: Offset.index)
        input[Offset.command] = command.rawValue
        input.replaceSubrange(Offset.bytes..<Offset.bytes + bytes.count, with: bytes)

        var output = [UInt8](repeating: 0, count: Offset.total)
        var outputSize = Offset.total
        let handleEvent: UInt32 = 2
        let status = IOConnectCallStructMethod(connection, handleEvent, input, input.count, &output, &outputSize)
        guard status == kIOReturnSuccess, output[Offset.result] == 0 else { return nil }
        return output
    }

    private static func store(_ value: UInt32, in buffer: inout [UInt8], at offset: Int) {
        buffer.replaceSubrange(offset..<offset + 4, with: withUnsafeBytes(of: value) { Array($0) })
    }

    private static func uint32(_ buffer: [UInt8], at offset: Int) -> UInt32 {
        buffer.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
    }

    private static func string(_ code: UInt32) -> String {
        String(decoding: code.bigEndianBytes, as: UTF8.self)
    }
}
