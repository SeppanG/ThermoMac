import Foundation

public struct Fan: Identifiable, Equatable {
    public let id: Int
    public let rpm: Double
    public let minimum: Double
    public let maximum: Double

    /// Limiti assurdi vogliono dire che la lettura non è affidabile: quella ventola non si tocca.
    var isControllable: Bool { minimum > 0 && maximum > minimum && maximum < 20_000 }
}

/// Lettura delle ventole (permessa a tutti gli utenti).
public struct FanReader {
    private let smc: SMCAccess

    public init(smc: SMCAccess) { self.smc = smc }

    public func fans() -> [Fan] {
        let count = Int(min(max(smc.number("FNum") ?? 0, 0), 10))
        return (0..<count).compactMap { id in
            guard let rpm = smc.number("F\(id)Ac"),
                  let minimum = smc.number("F\(id)Mn"),
                  let maximum = smc.number("F\(id)Mx") else { return nil }
            return Fan(id: id, rpm: rpm, minimum: minimum, maximum: maximum)
        }
    }
}

public enum FanError: String {
    case unsupported, noFans, noTemperature, writeFailed
}

/// Comanda le ventole e contiene le protezioni. Lo usa il servizio di sistema:
/// le regole valgono quindi qualunque cosa chieda l'app.
///
/// - La velocità resta sempre tra il minimo e il massimo dichiarati dal Mac.
/// - Sopra `emergencyOn` gradi le ventole vanno al massimo.
/// - Senza temperature leggibili, o senza notizie dall'app per `timeout` secondi, il comando torna a macOS.
/// - Un file segnala che le ventole sono sotto controllo: se il servizio si interrompe, all'avvio le rilascia.
public final class FanController {
    static let emergencyOn = 97.0
    static let emergencyOff = 90.0
    static let timeout: TimeInterval = 10

    private let smc: SMCAccess
    private let sensors: SensorReader
    private let appleSilicon: Bool
    private let marker: URL?
    private let now: () -> TimeInterval

    private var requested: [Double]?
    private var lastRequest: TimeInterval = 0
    private var emergency = false
    public private(set) var isControlling = false

    public init(smc: SMCAccess, marker: URL?, appleSilicon: Bool = Machine.isAppleSilicon,
                now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.smc = smc
        self.marker = marker
        self.appleSilicon = appleSilicon
        self.now = now
        sensors = SensorReader(smc: smc, appleSilicon: appleSilicon)
        // Il servizio si era interrotto mentre comandava le ventole.
        isControlling = marker.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }

    /// Chiede una velocità (0-100) per ogni ventola. Va ripetuta: senza rinnovo scade dopo `timeout` secondi.
    public func request(percents: [Double]) -> FanError? {
        guard !appleSilicon else { return .unsupported }
        requested = percents.map { $0.isFinite ? min(max($0, 0), 100) : 100 }
        lastRequest = now()
        return update()
    }

    /// Restituisce il comando a macOS.
    @discardableResult
    public func release() -> FanError? {
        requested = nil
        emergency = false
        guard isControlling else { return nil }
        var released = true
        if smc.type(of: "F0Md") != nil {
            for id in fanIDs() where !smc.write("F\(id)Md", number: 0) { released = false }
        } else {
            released = smc.write("FS! ", number: 0)
        }
        // Se la scrittura fallisce resta "sotto controllo", così si riprova al prossimo giro.
        guard released else { return .writeFailed }
        isControlling = false
        if let marker { try? FileManager.default.removeItem(at: marker) }
        return nil
    }

    /// Da chiamare ogni secondo mentre `isControlling` è vero.
    @discardableResult
    public func update() -> FanError? {
        guard let requested, now() - lastRequest <= Self.timeout else { return release() }
        guard let hottest = sensors.hottest() else {
            release()
            return .noTemperature
        }
        if hottest >= Self.emergencyOn { emergency = true }
        if hottest < Self.emergencyOff { emergency = false }
        return apply(percents: emergency ? requested.map { _ in 100 } : requested)
    }

    private func apply(percents: [Double]) -> FanError? {
        let fans = FanReader(smc: smc).fans()
        // Una richiesta con un numero diverso di ventole è ambigua: meglio lasciar fare a macOS.
        guard !fans.isEmpty, fans.count == percents.count, fans.allSatisfy(\.isControllable) else {
            release()
            return .noFans
        }
        if !isControlling {
            isControlling = true
            if let marker { FileManager.default.createFile(atPath: marker.path, contents: nil) }
        }
        guard setManual(fans) else {
            release()
            return .writeFailed
        }
        for (fan, percent) in zip(fans, percents) {
            let target = (fan.minimum + (fan.maximum - fan.minimum) * percent / 100).rounded()
            guard smc.write("F\(fan.id)Tg", number: target) else {
                release()
                return .writeFailed
            }
        }
        return nil
    }

    /// I Mac dal 2018 circa hanno una chiave per ventola, i precedenti una maschera di bit unica.
    private func setManual(_ fans: [Fan]) -> Bool {
        if smc.type(of: "F0Md") != nil {
            return fans.allSatisfy { smc.number("F\($0.id)Md") == 1 || smc.write("F\($0.id)Md", number: 1) }
        }
        let mask = fans.reduce(0) { $0 | (1 << $1.id) }
        return smc.write("FS! ", number: Double(mask))
    }

    private func fanIDs() -> Range<Int> { 0..<Int(min(max(smc.number("FNum") ?? 0, 0), 10)) }
}
