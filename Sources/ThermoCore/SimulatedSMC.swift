import Foundation

/// Un SMC finto con due ventole, per i test e per la modalità demo (`ThermoMac --demo`).
public final class SimulatedSMC: SMCAccess {
    public var values: [String: SMCValue] = [:]
    public var refusesWrites = false
    public private(set) var writes: [String] = []

    public init(cpu: Double = 62, gpu: Double = 55) {
        set("FNum", 2, type: "ui8 ")
        for id in 0...1 {
            set("F\(id)Ac", 2000, type: "flt ")
            set("F\(id)Mn", 1800, type: "flt ")
            set("F\(id)Mx", 5600, type: "flt ")
            set("F\(id)Tg", 1800, type: "flt ")
            set("F\(id)Md", 0, type: "ui8 ")
        }
        set("TCXC", cpu, type: "sp78")
        set("TGDD", gpu, type: "sp78")
        set("TB0T", 33, type: "sp78")
        set("Ts0P", 31, type: "sp78")
    }

    public func set(_ key: String, _ number: Double, type: String) {
        values[key] = SMCValue(type: type, bytes: SMCValue.encode(number, type: type)!)
    }

    public func read(_ key: String) -> SMCValue? { values[key] }
    public func type(of key: String) -> String? { values[key]?.type }
    public func allKeys() -> [String] { Array(values.keys) }

    public func write(_ key: String, bytes: [UInt8]) -> Bool {
        guard !refusesWrites, let old = values[key], old.bytes.count == bytes.count else { return false }
        values[key] = SMCValue(type: old.type, bytes: bytes)
        writes.append(key)
        return true
    }
}
