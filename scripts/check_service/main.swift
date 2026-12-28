// Usato dai test su GitHub: manda delle velocità al servizio installato e stampa la risposta.
// Sono più delle ventole di qualunque Mac: il servizio deve rifiutarle, quindi la prova non comanda nulla.
import Foundation

let connection = NSXPCConnection(machServiceName: Helper.label, options: .privileged)
connection.remoteObjectInterface = NSXPCInterface(with: HelperProtocol.self)
connection.resume()
let proxy = connection.synchronousRemoteObjectProxyWithErrorHandler { print("XPC: \($0)") }
(proxy as? HelperProtocol)?.setFans(percents: Array(repeating: 50, count: 11)) { print($0 ?? "ok") }
