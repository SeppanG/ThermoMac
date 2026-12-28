import Foundation

/// Un valore grezzo dell'SMC con il suo tipo (quattro caratteri, es. "flt ", "sp78").
public struct SMCValue: Equatable {
    public let type: String
    public let bytes: [UInt8]

    public init(type: String, bytes: [UInt8]) {
        self.type = type
        self.bytes = bytes
    }

    /// I tipi interi e a virgola fissa sono big-endian; "flt " e "ioft" sono little-endian.
    public var double: Double? {
        switch type {
        case "flt ":
            guard bytes.count == 4 else { return nil }
            let value = Float(bitPattern: UInt32(littleEndianBytes: bytes))
            return value.isFinite ? Double(value) : nil
        case "ioft":
            guard bytes.count == 8 else { return nil }
            return Double(UInt64(littleEndianBytes: bytes)) / 65536
        case "ui8 ", "flag":
            return bytes.count == 1 ? Double(bytes[0]) : nil
        case "ui16":
            return bytes.count == 2 ? Double(UInt16(bigEndianBytes: bytes)) : nil
        case "ui32":
            return bytes.count == 4 ? Double(UInt32(bigEndianBytes: bytes)) : nil
        default:
            guard bytes.count == 2, let format = FixedPoint(type: type) else { return nil }
            let raw = UInt16(bigEndianBytes: bytes)
            let number = format.signed ? Double(Int16(bitPattern: raw)) : Double(raw)
            return number / Double(1 << format.fractionBits)
        }
    }

    /// Codifica un numero nel tipo indicato. Restituisce nil se il tipo non è gestito
    /// o se il numero non ci sta.
    public static func encode(_ number: Double, type: String) -> [UInt8]? {
        guard number.isFinite else { return nil }
        switch type {
        case "flt ":
            return Float(number).bitPattern.littleEndianBytes
        case "ui8 ", "flag":
            return UInt8(exactly: number.rounded()).map { [$0] }
        case "ui16":
            return UInt16(exactly: number.rounded())?.bigEndianBytes
        default:
            guard let format = FixedPoint(type: type) else { return nil }
            let scaled = (number * Double(1 << format.fractionBits)).rounded()
            if format.signed {
                return Int16(exactly: scaled).map { UInt16(bitPattern: $0).bigEndianBytes }
            }
            return UInt16(exactly: scaled)?.bigEndianBytes
        }
    }

    /// "fpe2" = 14 bit interi e 2 decimali senza segno; "sp78" = segno, 7 interi, 8 decimali.
    private struct FixedPoint {
        let signed: Bool
        let fractionBits: Int

        init?(type: String) {
            let chars = Array(type)
            guard chars.count == 4, chars[1] == "p", chars[0] == "f" || chars[0] == "s",
                  let bits = Int(String(chars[3]), radix: 16) else { return nil }
            signed = chars[0] == "s"
            fractionBits = bits
        }
    }
}

extension FixedWidthInteger {
    init(bigEndianBytes bytes: [UInt8]) {
        self = bytes.reduce(0) { ($0 << 8) | Self($1) }
    }

    init(littleEndianBytes bytes: [UInt8]) {
        self.init(bigEndianBytes: bytes.reversed())
    }

    var bigEndianBytes: [UInt8] {
        withUnsafeBytes(of: bigEndian) { Array($0) }
    }

    var littleEndianBytes: [UInt8] {
        withUnsafeBytes(of: littleEndian) { Array($0) }
    }
}
