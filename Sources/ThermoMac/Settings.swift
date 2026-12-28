import Foundation
import ThermoCore

enum FanMode: String, CaseIterable, Identifiable {
    case automatic, curve, fixed
    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: return L("Automatico (macOS)", "Automatic (macOS)")
        case .curve: return L("Curva", "Curve")
        case .fixed: return L("Velocità fissa", "Fixed speed")
        }
    }
}

enum CurveSource: String, CaseIterable, Identifiable, Codable {
    case hottest, cpu, gpu
    var id: String { rawValue }

    var title: String {
        switch self {
        case .hottest: return L("La più calda tra CPU e GPU", "Hotter of CPU and GPU")
        case .cpu: return "CPU"
        case .gpu: return "GPU"
        }
    }

    func value(in temperatures: Temperatures) -> Double? {
        switch self {
        case .hottest: return temperatures.hottest
        case .cpu: return temperatures.cpu
        case .gpu: return temperatures.gpu
        }
    }
}

struct MenuBarItems: Codable, Equatable {
    var cpu = true
    var gpu = true
    var fan = false
}

/// Quale temperatura segue una ventola, e con quale curva.
struct FanProfile: Codable, Equatable {
    var source: CurveSource
    var curve = FanCurve.balanced
}

struct Settings: Equatable {
    var mode = FanMode.automatic
    /// Se è vero ogni ventola segue il suo profilo, altrimenti tutte seguono `shared`.
    var separateFans = true
    var shared = FanProfile(source: .hottest)
    /// Un profilo per ventola. Con due ventole, all'inizio la prima segue la CPU e la seconda la GPU.
    private var perFan: [FanProfile] = [FanProfile(source: .cpu), FanProfile(source: .gpu)]
    var fixedPercent = 40.0
    var menuBar = MenuBarItems()
    /// Le chiavi dei sensori da usare per CPU e GPU. nil = scelta automatica.
    var cpuSensor: String?
    var gpuSensor: String?

    /// Il profilo usato dalla ventola `index`, di `count`. Con una sola ventola vale sempre quello comune.
    subscript(fan index: Int, of count: Int) -> FanProfile {
        get {
            guard separateFans, count > 1 else { return shared }
            return perFan.indices.contains(index) ? perFan[index] : FanProfile(source: .hottest)
        }
        set {
            guard separateFans, count > 1 else { return shared = newValue }
            while perFan.count <= index { perFan.append(FanProfile(source: .hottest)) }
            perFan[index] = newValue
        }
    }

    static func load(from defaults: UserDefaults) -> Settings {
        var settings = Settings()
        if let mode = defaults.string(forKey: "mode").flatMap(FanMode.init) { settings.mode = mode }
        // Le prime versioni avevano una sola curva: si parte da quella anche per le singole ventole.
        if let curve: FanCurve = decode(defaults.data(forKey: "curve")) {
            settings.shared.curve = curve
            for index in settings.perFan.indices { settings.perFan[index].curve = curve }
        }
        if let shared: FanProfile = decode(defaults.data(forKey: "sharedProfile")) { settings.shared = shared }
        if let perFan: [FanProfile] = decode(defaults.data(forKey: "fanProfiles")) { settings.perFan = perFan }
        if defaults.object(forKey: "separateFans") != nil { settings.separateFans = defaults.bool(forKey: "separateFans") }
        if let menuBar: MenuBarItems = decode(defaults.data(forKey: "menuBar")) { settings.menuBar = menuBar }
        settings.cpuSensor = defaults.string(forKey: "cpuSensor")
        settings.gpuSensor = defaults.string(forKey: "gpuSensor")
        if defaults.object(forKey: "fixedPercent") != nil {
            settings.fixedPercent = min(max(defaults.double(forKey: "fixedPercent"), 0), 100)
        }
        return settings
    }

    func save(to defaults: UserDefaults) {
        defaults.set(mode.rawValue, forKey: "mode")
        defaults.set(cpuSensor, forKey: "cpuSensor")
        defaults.set(gpuSensor, forKey: "gpuSensor")
        defaults.set(separateFans, forKey: "separateFans")
        defaults.set(fixedPercent, forKey: "fixedPercent")
        defaults.set(try? JSONEncoder().encode(shared), forKey: "sharedProfile")
        defaults.set(try? JSONEncoder().encode(perFan), forKey: "fanProfiles")
        defaults.set(try? JSONEncoder().encode(menuBar), forKey: "menuBar")
    }

    private static func decode<T: Decodable>(_ data: Data?) -> T? {
        data.flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
}
