import AppKit
import ThermoCore

/// Legge i sensori ogni due secondi, applica la modalità scelta e tiene lo stato per l'interfaccia.
/// Va usato solo dalla coda principale; le letture SMC girano su una coda a parte.
final class AppModel: ObservableObject {
    private static let pollInterval: TimeInterval = 2

    @Published private(set) var temperatures = Temperatures()
    @Published private(set) var fans: [Fan] = []
    @Published private(set) var sensors: [Sensor] = []
    @Published private(set) var failure: CommandFailure?
    @Published private(set) var otherFanApp: String?
    /// Per ogni ventola, la temperatura ammorbidita e la velocità richiesta. Vuoto se la curva non è attiva.
    @Published private(set) var curvePositions: [CurvePoint] = []
    @Published var settings: Settings {
        didSet {
            guard settings != oldValue else { return }
            settings.save(to: defaults)
            if settings.mode != oldValue.mode { smoothers = [:] }
            if settings.cpuSensor != oldValue.cpuSensor || settings.gpuSensor != oldValue.gpuSensor {
                // I valori letti finora vengono da un altro sensore: si aspetta la prossima lettura.
                smoothers = [:]
                poll()
            } else {
                control()
            }
            onChange?()
        }
    }

    @Published var tab: MainTab = ProcessInfo.processInfo.environment["TAB"] == "i" ? .settings : .about

    /// Aggiorna la barra dei menu.
    var onChange: (() -> Void)?
    /// L'elenco completo dei sensori si legge solo quando la finestra è aperta.
    var windowIsOpen = false { didSet { if windowIsOpen { poll() } } }

    let canControlFans: Bool
    let sensorsAvailable: Bool

    private let defaults: UserDefaults
    private let demo: DemoMachine?
    private let commander: FanCommander
    private let queue = DispatchQueue(label: "sensors", qos: .utility)
    private let sensorReader: SensorReader?
    private let fanReader: FanReader?
    /// Uno per temperatura: le ventole che seguono la stessa vedono lo stesso valore.
    private var smoothers: [CurveSource: TemperatureSmoother] = [:]
    private var lastControl: TimeInterval?
    private var timer: Timer?
    private var isPolling = false
    private var isAsleep = false
    /// Vero da quando si comandano le ventole fino al rilascio riuscito.
    private var needsRelease = false

    init(demo: DemoMachine?, defaults: UserDefaults) {
        self.demo = demo
        self.defaults = defaults
        commander = demo ?? HelperClient()
        let smc: SMCAccess? = demo?.smc ?? SMC()
        let appleSilicon = demo == nil && Machine.isAppleSilicon
        sensorsAvailable = smc != nil
        canControlFans = !appleSilicon
        sensorReader = smc.map { SensorReader(smc: $0, appleSilicon: appleSilicon) }
        fanReader = smc.map(FanReader.init)
        settings = Settings.load(from: defaults)
    }

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            // In stop le ventole restano a macOS, anche durante i risvegli brevi in background.
            self?.isAsleep = true
            self?.control()
        }
        center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.isAsleep = false
            self?.smoothers = [:]
            self?.poll()
        }
        checkHelper()
        poll()
        let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in self?.poll() }
        timer.tolerance = 0.3
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func checkHelper() {
        guard canControlFans else { return }
        commander.check { [weak self] failure in self?.setFailure(failure) }
    }

    private func poll() {
        guard !isPolling, !isAsleep, let sensorReader, let fanReader else { return }
        isPolling = true
        demo?.advance()
        let wantsAll = windowIsOpen
        let (cpuSensor, gpuSensor) = (settings.cpuSensor, settings.gpuSensor)
        queue.async {
            let temperatures = sensorReader.temperatures(cpuKey: cpuSensor, gpuKey: gpuSensor)
            let fans = fanReader.fans()
            let sensors = wantsAll ? sensorReader.all() : []
            DispatchQueue.main.async {
                self.isPolling = false
                self.temperatures = temperatures
                self.fans = fans
                if wantsAll { self.sensors = sensors }
                self.otherFanApp = self.demo == nil ? Self.runningFanApp() : nil
                self.control()
                self.onChange?()
            }
        }
    }

    /// Decide le velocità e le manda al servizio, oppure restituisce le ventole a macOS.
    private func control() {
        curvePositions = []
        guard let percents = wantedPercents() else {
            guard needsRelease else { return }
            commander.release { [weak self] failure in
                if failure == nil { self?.needsRelease = false }
                self?.setFailure(failure)
            }
            return
        }
        needsRelease = true
        commander.set(percents: percents) { [weak self] failure in self?.setFailure(failure) }
    }

    private func wantedPercents() -> [Double]? {
        guard canControlFans, !isAsleep, !fans.isEmpty, otherFanApp == nil, failure != .helperOutdated else { return nil }
        switch settings.mode {
        case .automatic: return nil
        case .fixed: return fans.map { _ in settings.fixedPercent }
        case .curve:
            let smooth = smoothedTemperatures()
            let positions = fans.indices.compactMap { index -> CurvePoint? in
                let profile = settings[fan: index, of: fans.count]
                return smooth[profile.source].map { CurvePoint($0, profile.curve.percent(at: $0)) }
            }
            // Se manca la temperatura di una ventola, tutte tornano a macOS.
            guard positions.count == fans.count else { return nil }
            curvePositions = positions
            return positions.map(\.percent)
        }
    }

    private func smoothedTemperatures() -> [CurveSource: Double] {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = now - (lastControl ?? now)
        lastControl = now
        var result: [CurveSource: Double] = [:]
        for source in CurveSource.allCases {
            guard let celsius = source.value(in: temperatures) else { continue }
            result[source] = smoothers[source, default: TemperatureSmoother()].next(celsius, elapsed: elapsed)
        }
        return result
    }

    private func setFailure(_ new: CommandFailure?) {
        guard failure != new else { return }
        failure = new
        onChange?()
    }

    /// Due app che comandano le ventole insieme si disturbano: se ce n'è un'altra, ThermoMac si ferma.
    private static func runningFanApp() -> String? {
        let names = ["macs fan control", "tg pro", "smcfancontrol"]
        return NSWorkspace.shared.runningApplications.compactMap(\.localizedName).first { names.contains($0.lowercased()) }
    }

    /// Il motivo per cui il comando delle ventole non è attivo, da mostrare all'utente.
    var problem: String? {
        if !sensorsAvailable { return L("Sensori non disponibili su questo Mac.", "Sensors are not available on this Mac.") }
        if !canControlFans {
            return L("Sui Mac Apple Silicon ThermoMac mostra solo le temperature.",
                     "On Apple Silicon Macs ThermoMac only shows temperatures.")
        }
        if let otherFanApp {
            return L("\(otherFanApp) è aperta: chiudila per comandare le ventole da qui.",
                     "\(otherFanApp) is running: quit it to control the fans from here.")
        }
        switch failure {
        case nil: return nil
        case .helperMissing:
            return L("Il servizio per le ventole non è installato: installa ThermoMac dal pacchetto .pkg.",
                     "The fan service is not installed: install ThermoMac from the .pkg package.")
        case .helperOutdated:
            return L("Il servizio per le ventole è di un'altra versione: reinstalla il pacchetto .pkg.",
                     "The fan service is from another version: reinstall the .pkg package.")
        case .fan(.noFans): return L("Nessuna ventola comandabile.", "No controllable fans.")
        case .fan(.noTemperature):
            return L("Temperature non leggibili: le ventole restano a macOS.", "Temperatures unreadable: macOS keeps the fans.")
        case .fan(.unsupported): return L("Mac non supportato.", "Unsupported Mac.")
        case .fan(.writeFailed): return L("Il Mac ha rifiutato il comando alle ventole.", "The Mac rejected the fan command.")
        }
    }
}
