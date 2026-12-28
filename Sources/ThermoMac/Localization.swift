import Foundation
import ThermoCore

private let isItalian = Locale.preferredLanguages.first?.hasPrefix("it") ?? false

/// L'app è in italiano o in inglese, secondo la lingua del Mac.
func L(_ italian: String, _ english: String) -> String { isItalian ? italian : english }

func degrees(_ celsius: Double?) -> String {
    celsius.map { "\(Int($0.rounded()))°" } ?? "–"
}

enum SensorNames {
    private static let known: [String: String] = [
        "TCXC": "CPU (PECI)", "TCXc": "CPU (PECI)", "TC0P": L("CPU, vicinanze", "CPU proximity"),
        "TC0E": "CPU die", "TC0F": "CPU die", "TC0D": "CPU die",
        "TCSA": "CPU System Agent", "TCGC": L("GPU integrata", "Integrated GPU"), "TCGc": L("GPU integrata", "Integrated GPU"),
        "TGDD": "GPU", "TG0D": "GPU die", "TG1D": "GPU 2 die", "TG0P": L("GPU, vicinanze", "GPU proximity"),
        "TB0T": L("Batteria", "Battery"), "TB1T": L("Batteria 1", "Battery 1"), "TB2T": L("Batteria 2", "Battery 2"),
        "TM0P": L("Memoria, vicinanze", "Memory proximity"), "TPCD": "Platform Controller Hub",
        "TW0P": "Wi-Fi", "Ts0P": L("Poggiapolsi", "Palm rest"),
        "Th1H": L("Dissipatore 1", "Heatsink 1"), "Th2H": L("Dissipatore 2", "Heatsink 2"),
        "TaLC": L("Aria a sinistra", "Airflow left"), "TaRC": L("Aria a destra", "Airflow right"),
    ]

    static func name(of key: String) -> String? {
        if let name = known[key] { return name }
        let chars = Array(key)
        if !Machine.isAppleSilicon, key.hasPrefix("TC"), key.lowercased().hasSuffix("c"), let core = chars[2].wholeNumberValue {
            return "CPU core \(core)"
        }
        return nil
    }
}
