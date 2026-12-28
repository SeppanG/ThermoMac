import Foundation
import ThermoCore

enum CommandFailure: Equatable {
    case helperMissing
    case helperOutdated
    case fan(FanError)
}

/// Chi esegue i comandi alle ventole: il servizio di sistema, oppure la simulazione della demo.
protocol FanCommander: AnyObject {
    func check(completion: @escaping (CommandFailure?) -> Void)
    func set(percents: [Double], completion: @escaping (CommandFailure?) -> Void)
    func release(completion: @escaping (CommandFailure?) -> Void)
}

/// Parla via XPC con il servizio di sistema. I risultati arrivano sulla coda principale.
final class HelperClient: FanCommander {
    private var connection: NSXPCConnection?

    func check(completion: @escaping (CommandFailure?) -> Void) {
        call(completion) { helper, finish in
            helper.protocolVersion { finish($0 == Helper.protocolVersion ? nil : .helperOutdated) }
        }
    }

    func set(percents: [Double], completion: @escaping (CommandFailure?) -> Void) {
        call(completion) { helper, finish in
            helper.setFans(percents: percents) { finish(Self.failure($0)) }
        }
    }

    func release(completion: @escaping (CommandFailure?) -> Void) {
        call(completion) { helper, finish in
            helper.releaseFans { finish(Self.failure($0)) }
        }
    }

    private static func failure(_ code: String?) -> CommandFailure? {
        code.map { .fan(FanError(rawValue: $0) ?? .writeFailed) }
    }

    private func call(_ completion: @escaping (CommandFailure?) -> Void,
                      _ body: (HelperProtocol, @escaping (CommandFailure?) -> Void) -> Void) {
        let finish: (CommandFailure?) -> Void = { failure in DispatchQueue.main.async { completion(failure) } }
        let proxy = currentConnection().remoteObjectProxyWithErrorHandler { _ in finish(.helperMissing) }
        guard let helper = proxy as? HelperProtocol else { return finish(.helperMissing) }
        body(helper, finish)
    }

    private func currentConnection() -> NSXPCConnection {
        if let connection { return connection }
        let new = NSXPCConnection(machServiceName: Helper.label, options: .privileged)
        new.remoteObjectInterface = NSXPCInterface(with: HelperProtocol.self)
        new.invalidationHandler = { [weak self, weak new] in
            DispatchQueue.main.async { if self?.connection === new { self?.connection = nil } }
        }
        new.resume()
        connection = new
        return new
    }
}

/// Modalità demo: temperature e ventole finte, con le stesse protezioni del servizio vero.
final class DemoMachine: FanCommander {
    let smc = SimulatedSMC()
    private lazy var controller = FanController(smc: smc, marker: nil, appleSilicon: false)
    private var step = 0.0

    /// Fa avanzare la simulazione di una lettura.
    func advance() {
        step += 1
        smc.set("TCXC", 72 + 14 * sin(step / 9), type: "sp78")
        smc.set("TGDD", 63 + 9 * sin(step / 13), type: "sp78")
        for id in 0...1 {
            let forced = smc.number("F\(id)Md") == 1
            let target = forced ? smc.number("F\(id)Tg") ?? 0 : 2200
            let rpm = smc.number("F\(id)Ac") ?? 0
            smc.set("F\(id)Ac", rpm + (target - rpm) * 0.5, type: "flt ")
        }
    }

    func check(completion: @escaping (CommandFailure?) -> Void) { completion(nil) }

    func set(percents: [Double], completion: @escaping (CommandFailure?) -> Void) {
        completion(controller.request(percents: percents).map(CommandFailure.fan))
    }

    func release(completion: @escaping (CommandFailure?) -> Void) {
        completion(controller.release().map(CommandFailure.fan))
    }
}
