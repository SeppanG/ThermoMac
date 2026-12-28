import Foundation

public struct Sensor: Identifiable, Equatable {
    public let key: String
    public let celsius: Double
    public var id: String { key }
}

public struct Temperatures: Equatable {
    public var cpu: Double?
    public var gpu: Double?

    public init(cpu: Double? = nil, gpu: Double? = nil) {
        self.cpu = cpu
        self.gpu = gpu
    }

    public var hottest: Double? { [cpu, gpu].compactMap { $0 }.max() }
}

/// Legge le temperature. Le chiavi cambiano tra i modelli di Mac, quindi per CPU e GPU
/// si prova una lista in ordine di preferenza e si usa la prima che dà un valore credibile.
public final class SensorReader {
    /// Un sensore spento o assente risponde con 0, valori negativi o 127-129.
    static let plausible = 5.0..<125.0

    static let intelCPU = ["TCXC", "TCXc", "TC0E", "TC0F", "TC0D", "TC0C", "TC1C", "TC0P"]
    /// La scheda grafica dedicata: si usa il valore più alto. A scheda inattiva i sensori interni
    /// (TGDD) restano fermi su un valore finto, 35,0° sul MacBookPro16,1, mentre quello vicino (TG0P)
    /// continua a misurare; a scheda attiva quelli interni sono i più caldi.
    static let intelDedicatedGPU = ["TGDD", "TG0D", "TG1D", "TG0P"]
    /// La grafica integrata nel processore, per i Mac senza scheda dedicata.
    static let intelIntegratedGPU = ["TCGC", "TCGc"]
    /// Tutto quello che può scottare: usato per la protezione, che guarda il valore più alto.
    static let intelHot = intelCPU + intelDedicatedGPU + intelIntegratedGPU + (0...9).flatMap { ["TC\($0)C", "TC\($0)c"] }

    private let smc: SMCAccess
    private let appleSilicon: Bool
    private lazy var temperatureKeys: [String] = smc.allKeys().filter { key in
        key.hasPrefix("T") && ["flt ", "sp78", "ioft"].contains(smc.type(of: key))
    }.sorted()

    public init(smc: SMCAccess, appleSilicon: Bool = Machine.isAppleSilicon) {
        self.smc = smc
        self.appleSilicon = appleSilicon
    }

    /// `cpuKey` e `gpuKey` sono i sensori scelti dall'utente. Se non ce n'è uno scelto,
    /// o se non dà un valore credibile, vale la scelta automatica: le ventole non restano senza temperatura.
    public func temperatures(cpuKey: String? = nil, gpuKey: String? = nil) -> Temperatures {
        let chosen = Temperatures(cpu: cpuKey.flatMap(celsius), gpu: gpuKey.flatMap(celsius))
        if chosen.cpu != nil, chosen.gpu != nil { return chosen }
        let automatic = automaticTemperatures()
        return Temperatures(cpu: chosen.cpu ?? automatic.cpu, gpu: chosen.gpu ?? automatic.gpu)
    }

    private func automaticTemperatures() -> Temperatures {
        if appleSilicon {
            // Le chiavi cambiano a ogni generazione: si usa la media dei sensori di ogni gruppo.
            return Temperatures(cpu: average(prefixes: ["Tp", "Te"]), gpu: average(prefixes: ["Tg"]))
        }
        return Temperatures(cpu: first(of: Self.intelCPU), gpu: intelGPU())
    }

    /// La temperatura più alta tra i sensori di CPU e GPU (solo Intel).
    public func hottest() -> Double? {
        Self.intelHot.compactMap(celsius).max()
    }

    /// Tutti i sensori di temperatura con un valore credibile.
    public func all() -> [Sensor] {
        temperatureKeys.compactMap { key in celsius(key).map { Sensor(key: key, celsius: $0) } }
    }

    private func celsius(_ key: String) -> Double? {
        guard let value = smc.number(key), Self.plausible.contains(value) else { return nil }
        return value
    }

    private func intelGPU() -> Double? {
        Self.intelDedicatedGPU.compactMap(celsius).max() ?? first(of: Self.intelIntegratedGPU)
    }

    private func first(of keys: [String]) -> Double? {
        for key in keys { if let value = celsius(key) { return value } }
        return nil
    }

    private func average(prefixes: [String]) -> Double? {
        let values = temperatureKeys.filter { key in prefixes.contains { key.hasPrefix($0) } }.compactMap(celsius)
        return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }
}

public enum Machine {
    /// Vero anche quando il programma gira con Rosetta.
    public static let isAppleSilicon = sysctl("hw.optional.arm64") == 1

    public static let model: String = {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        guard size > 0 else { return "?" }
        var buffer = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &buffer, &size, nil, 0)
        return String(cString: buffer)
    }()

    private static func sysctl(_ name: String) -> Int32 {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname(name, &value, &size, nil, 0) == 0 ? value : 0
    }
}
