import Foundation
import SystemConfiguration
import ThermoCore

// Servizio di sistema di ThermoMac: gira come root perché solo root può scrivere nell'SMC.
// Accetta un'unica richiesta, "ventole a queste percentuali"; le protezioni sono in FanController.

final class HelperService: NSObject, NSXPCListenerDelegate {
    private let controller: FanController
    private var timer: Timer?
    /// La connessione che comanda le ventole: quando si chiude, le ventole tornano a macOS.
    private weak var owner: NSXPCConnection?

    init(controller: FanController) {
        self.controller = controller
        super.init()
        if controller.isControlling {
            NSLog("ThermoMacHelper: riavvio dopo un'interruzione, restituisco le ventole a macOS")
            controller.release()
            keepWatching()
        }
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        // Solo l'utente seduto davanti al Mac, oppure root.
        guard connection.effectiveUserIdentifier == 0
            || connection.effectiveUserIdentifier == Self.consoleUser() else { return false }
        connection.exportedInterface = NSXPCInterface(with: HelperProtocol.self)
        connection.exportedObject = Session(service: self, connection: connection)
        connection.invalidationHandler = { [weak self, weak connection] in
            DispatchQueue.main.async { self?.connectionClosed(connection) }
        }
        connection.resume()
        return true
    }

    func setFans(percents: [Double], from connection: NSXPCConnection?) -> FanError? {
        guard let connection else { return nil }
        owner = connection
        let error = controller.request(percents: percents)
        keepWatching()
        return error
    }

    func release() -> FanError? {
        owner = nil
        return controller.release()
    }

    func shutDown() -> Never {
        controller.release()
        exit(0)
    }

    private func connectionClosed(_ connection: NSXPCConnection?) {
        // `owner` è debole: se è già nil la connessione che comandava non esiste più.
        guard owner == nil || owner === connection else { return }
        _ = release()
    }

    /// Il timer esiste solo mentre le ventole sono sotto controllo, così a riposo il servizio non fa nulla.
    private func keepWatching() {
        guard timer == nil, controller.isControlling else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            self.controller.update()
            if !self.controller.isControlling {
                timer.invalidate()
                self.timer = nil
            }
        }
    }

    private static func consoleUser() -> uid_t? {
        var uid: uid_t = 0
        guard SCDynamicStoreCopyConsoleUser(nil, &uid, nil) != nil else { return nil }
        return uid
    }
}

/// L'oggetto che risponde a una singola connessione. Passa tutto alla coda principale.
final class Session: NSObject, HelperProtocol {
    private let service: HelperService
    private weak var connection: NSXPCConnection?

    init(service: HelperService, connection: NSXPCConnection) {
        self.service = service
        self.connection = connection
    }

    func protocolVersion(reply: @escaping (Int) -> Void) { reply(Helper.protocolVersion) }

    func setFans(percents: [Double], reply: @escaping (String?) -> Void) {
        DispatchQueue.main.async { reply(self.service.setFans(percents: percents, from: self.connection)?.rawValue) }
    }

    func releaseFans(reply: @escaping (String?) -> Void) {
        DispatchQueue.main.async { reply(self.service.release()?.rawValue) }
    }
}

guard getuid() == 0 else {
    FileHandle.standardError.write(Data("ThermoMacHelper va avviato da launchd come root.\n".utf8))
    exit(1)
}

/// Senza SMC (per esempio in una macchina virtuale) il servizio risponde comunque, ma non trova ventole.
final class NoSMC: SMCAccess {
    func read(_ key: String) -> SMCValue? { nil }
    func type(of key: String) -> String? { nil }
    func write(_ key: String, bytes: [UInt8]) -> Bool { false }
    func allKeys() -> [String] { [] }
}

let smc: SMCAccess = SMC() ?? NoSMC()
let marker = URL(fileURLWithPath: "/Library/Application Support/ThermoMac/controlling")
try? FileManager.default.createDirectory(at: marker.deletingLastPathComponent(), withIntermediateDirectories: true)

let service = HelperService(controller: FanController(smc: smc, marker: marker))

// launchd manda SIGTERM allo spegnimento, all'aggiornamento e alla disinstallazione.
let signalSources = [SIGTERM, SIGINT].map { number -> DispatchSourceSignal in
    signal(number, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
    source.setEventHandler { service.shutDown() }
    source.resume()
    return source
}

let listener = NSXPCListener(machServiceName: Helper.label)
listener.delegate = service
listener.resume()
RunLoop.main.run()
