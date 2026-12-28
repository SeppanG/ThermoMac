import Foundation

/// Il dialogo XPC tra l'app e il servizio di sistema.
@objc public protocol HelperProtocol {
    func protocolVersion(reply: @escaping (Int) -> Void)
    /// Una velocità (0-100) per ogni ventola, nell'ordine del Mac.
    /// `reply` riceve nil se è andata bene, altrimenti il `rawValue` di un `FanError`.
    func setFans(percents: [Double], reply: @escaping (String?) -> Void)
    func releaseFans(reply: @escaping (String?) -> Void)
}

public enum Helper {
    /// Usato come nome del servizio launchd, del file .plist e dell'eseguibile installato.
    public static let label = "io.github.seppang.thermomac.helper"
    /// Da aumentare quando cambia `HelperProtocol`: l'app chiede di reinstallare il pacchetto.
    public static let protocolVersion = 2
}
