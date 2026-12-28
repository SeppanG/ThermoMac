import Foundation
import ThermoCore

/// `ThermoMac --probe`: stampa quello che l'app legge, senza comandare nulla.
/// Serve per le segnalazioni su modelli di Mac non ancora provati.
enum Probe {
    static func run() -> Int32 {
        print("Mac: \(Machine.model), \(ProcessInfo.processInfo.operatingSystemVersionString)")
        print(L("Servizio ventole: ", "Fan service: ") + helperStatus())
        guard let smc = SMC() else {
            print(L("SMC non disponibile.", "SMC not available."))
            return 1
        }
        let reader = SensorReader(smc: smc)
        let temperatures = reader.temperatures()
        print("CPU: \(degrees(temperatures.cpu))  GPU: \(degrees(temperatures.gpu))")
        for fan in FanReader(smc: smc).fans() {
            let mode = smc.number("F\(fan.id)Md").map { $0 == 0 ? "auto" : "manual" } ?? "?"
            print("Fan \(fan.id): \(Int(fan.rpm)) rpm (\(Int(fan.minimum))-\(Int(fan.maximum))), \(mode), "
                + "F\(fan.id)Tg \(smc.type(of: "F\(fan.id)Tg") ?? "?")")
        }
        for sensor in reader.all() {
            print("\(sensor.key)  \(String(format: "%5.1f", sensor.celsius))  \(SensorNames.name(of: sensor.key) ?? "")")
        }
        return 0
    }

    private static func helperStatus() -> String {
        var status: String?
        let client = HelperClient()
        client.check { failure in status = failure.map { "\($0)" } ?? "ok" }
        let deadline = Date().addingTimeInterval(3)
        while status == nil, Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        return status ?? "timeout"
    }
}
