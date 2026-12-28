// Usato dai test su GitHub: chiede una velocità al servizio installato e stampa la risposta.
import Foundation

let connection = NSXPCConnection(machServiceName: Helper.label, options: .privileged)
connection.remoteObjectInterface = NSXPCInterface(with: HelperProtocol.self)
connection.resume()
let proxy = connection.synchronousRemoteObjectProxyWithErrorHandler { print("XPC: \($0)") }
(proxy as? HelperProtocol)?.setFans(percents: [50, 50]) { print($0 ?? "ok") }
