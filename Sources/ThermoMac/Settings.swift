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

enum CurveSource: String, CaseIterable, Identifiable {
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

struct Settings: Equatable {
    var mode = FanMode.automatic
    var curve = FanCurve.balanced
    var source = CurveSource.hottest
    var fixedPercent = 40.0
    var menuBar = MenuBarItems()

    static func load(from defaults: UserDefaults) -> Settings {
        var settings = Settings()
        if let mode = defaults.string(forKey: "mode").flatMap(FanMode.init) { settings.mode = mode }
        if let source = defaults.string(forKey: "source").flatMap(CurveSource.init) { settings.source = source }
        if let curve: FanCurve = decode(defaults.data(forKey: "curve")) { settings.curve = curve }
        if let menuBar: MenuBarItems = decode(defaults.data(forKey: "menuBar")) { settings.menuBar = menuBar }
        if defaults.object(forKey: "fixedPercent") != nil {
            settings.fixedPercent = min(max(defaults.double(forKey: "fixedPercent"), 0), 100)
        }
        return settings
    }

    func save(to defaults: UserDefaults) {
        defaults.set(mode.rawValue, forKey: "mode")
        defaults.set(source.rawValue, forKey: "source")
        defaults.set(fixedPercent, forKey: "fixedPercent")
        defaults.set(try? JSONEncoder().encode(curve), forKey: "curve")
        defaults.set(try? JSONEncoder().encode(menuBar), forKey: "menuBar")
    }

    private static func decode<T: Decodable>(_ data: Data?) -> T? {
        data.flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
}
