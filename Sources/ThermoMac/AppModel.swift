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
    /// La temperatura ammorbidita e la velocità richiesta, quando la curva è attiva.
    @Published private(set) var curvePosition: CurvePoint?
    @Published var settings: Settings {
        didSet {
            guard settings != oldValue else { return }
            settings.save(to: defaults)
            if settings.source != oldValue.source || settings.mode != oldValue.mode { smoother = TemperatureSmoother() }
            control()
            onChange?()
        }
    }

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
    private var smoother = TemperatureSmoother()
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
            self?.smoother = TemperatureSmoother()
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
        queue.async {
            let temperatures = sensorReader.temperatures()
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

    /// Decide la velocità e la manda al servizio, oppure restituisce le ventole a macOS.
    private func control() {
        let percent = wantedPercent()
        guard let percent else {
            guard needsRelease else { return }
            commander.release { [weak self] failure in
                if failure == nil { self?.needsRelease = false }
                self?.setFailure(failure)
            }
            return
        }
        needsRelease = true
        commander.set(percent: percent) { [weak self] failure in self?.setFailure(failure) }
    }

    private func wantedPercent() -> Double? {
        let now = ProcessInfo.processInfo.systemUptime
        defer { lastControl = now }
        guard canControlFans, !isAsleep, otherFanApp == nil, failure != .helperOutdated else {
            curvePosition = nil
            return nil
        }
        switch settings.mode {
        case .automatic:
            curvePosition = nil
            return nil
        case .fixed:
            curvePosition = nil
            return settings.fixedPercent
        case .curve:
            guard let celsius = settings.source.value(in: temperatures) else {
                curvePosition = nil
                return nil
            }
            let smooth = smoother.next(celsius, elapsed: now - (lastControl ?? now))
            let percent = settings.curve.percent(at: smooth)
            curvePosition = CurvePoint(smooth, percent)
            return percent
        }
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
