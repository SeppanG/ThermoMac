import ServiceManagement
import SwiftUI
import ThermoCore

enum MainTab { case fans, sensors, settings, about }

struct MainView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Tile(title: "CPU", value: degrees(model.temperatures.cpu))
                Tile(title: "GPU", value: degrees(model.temperatures.gpu))
                ForEach(model.fans) { fan in
                    Tile(title: fanName(fan, of: model.fans.count), value: "\(Int(fan.rpm.rounded()))", unit: "rpm")
                }
            }
            if let problem = model.problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
            }
            TabView(selection: $model.tab) {
                FansTab(model: model).tabItem { Text(L("Ventole", "Fans")) }.tag(MainTab.fans)
                SensorsTab(sensors: model.sensors).tabItem { Text(L("Sensori", "Sensors")) }.tag(MainTab.sensors)
                SettingsTab(model: model).tabItem { Text(L("Impostazioni", "Settings")) }.tag(MainTab.settings)
                AboutTab().tabItem { Text(L("Informazioni", "About")) }.tag(MainTab.about)
            }
        }
        .padding(16)
        .frame(minWidth: 560, minHeight: 540)
    }
}

func fanName(_ fan: Fan, of count: Int) -> String {
    switch (count, fan.id) {
    case (2, 0): return L("Ventola sinistra", "Left fan")
    case (2, 1): return L("Ventola destra", "Right fan")
    default: return L("Ventola", "Fan") + (count > 1 ? " \(fan.id + 1)" : "")
    }
}

private struct Tile: View {
    let title: String
    let value: String
    var unit = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.system(size: 24, weight: .semibold, design: .rounded)).monospacedDigit()
                Text(unit).font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }
}

private struct FansTab: View {
    @ObservedObject var model: AppModel
    @State private var selectedFan = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(L("Modalità", "Mode"), selection: $model.settings.mode) {
                ForEach(FanMode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .disabled(!model.canControlFans)

            switch model.settings.mode {
            case .automatic:
                Text(L("macOS decide la velocità delle ventole, come se ThermoMac non ci fosse.",
                       "macOS decides the fan speed, as if ThermoMac were not there."))
                    .foregroundStyle(.secondary)
            case .curve: curve
            case .fixed: fixed
            }
            Spacer(minLength: 0)
        }
        .padding(14)
    }

    @ViewBuilder private var curve: some View {
        if model.fans.count > 1 {
            HStack {
                Toggle(L("Una curva per ogni ventola", "One curve per fan"), isOn: $model.settings.separateFans)
                Spacer()
                if model.settings.separateFans {
                    Picker(L("Ventola", "Fan"), selection: $selectedFan) {
                        ForEach(Array(model.fans.enumerated()), id: \.offset) { index, fan in
                            Text(fanName(fan, of: model.fans.count)).tag(index)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
            }
        }
        HStack {
            Picker(L("Segue", "Follows"), selection: profile.source) {
                ForEach(CurveSource.allCases) { Text($0.title).tag($0) }
            }
            .fixedSize()
            Spacer()
            Menu(L("Curve pronte", "Presets")) {
                Button(L("Silenziosa", "Quiet")) { profile.wrappedValue.curve = .quiet }
                Button(L("Bilanciata", "Balanced")) { profile.wrappedValue.curve = .balanced }
                Button(L("Fresca", "Cool")) { profile.wrappedValue.curve = .cool }
            }
            .fixedSize()
        }
        CurveEditor(curve: profile.curve, position: position)
            .frame(minHeight: 220)
        Text(L("Trascina i punti. Doppio clic per aggiungerne uno, clic destro per eliminarlo.",
               "Drag the points. Double-click to add one, right-click to delete it."))
            .font(.caption).foregroundStyle(.secondary)
        Text(limits).font(.caption).foregroundStyle(.secondary)
    }

    @ViewBuilder private var fixed: some View {
        HStack {
            Slider(value: $model.settings.fixedPercent, in: 0...100)
            Text("\(Int(model.settings.fixedPercent.rounded()))%").monospacedDigit().frame(width: 44, alignment: .trailing)
        }
        Text(limits).font(.caption).foregroundStyle(.secondary)
    }

    /// La ventola di cui si vede la curva. Se la curva è comune vale la prima.
    private var shownFan: Int {
        model.settings.separateFans && model.fans.indices.contains(selectedFan) ? selectedFan : 0
    }

    private var profile: Binding<FanProfile> {
        $model.settings[fan: shownFan, of: model.fans.count]
    }

    private var position: CurvePoint? {
        model.curvePositions.indices.contains(shownFan) ? model.curvePositions[shownFan] : nil
    }

    private var limits: String {
        guard let fan = model.fans.indices.contains(shownFan) ? model.fans[shownFan] : nil else { return "" }
        return L("0% = \(Int(fan.minimum)) rpm, 100% = \(Int(fan.maximum)) rpm. Sopra 97° le ventole vanno sempre al massimo.",
                 "0% = \(Int(fan.minimum)) rpm, 100% = \(Int(fan.maximum)) rpm. Above 97° the fans always run at full speed.")
    }
}

private struct SensorsTab: View {
    let sensors: [Sensor]

    var body: some View {
        List(sensors) { sensor in
            HStack {
                Text(SensorNames.name(of: sensor.key) ?? sensor.key)
                Spacer()
                if SensorNames.name(of: sensor.key) != nil {
                    Text(sensor.key).font(.caption.monospaced()).foregroundStyle(.secondary)
                }
                Text(degrees(sensor.celsius)).monospacedDigit().frame(width: 44, alignment: .trailing)
            }
        }
    }
}

private struct SensorPicker: View {
    let title: String
    let sensors: [Sensor]
    @Binding var selection: String?

    var body: some View {
        Picker(title, selection: $selection) {
            Text(L("Automatico", "Automatic")).tag(String?.none)
            Divider()
            ForEach(keys, id: \.self) { key in
                Text(SensorNames.name(of: key).map { "\($0) (\(key))" } ?? key).tag(String?.some(key))
            }
        }
    }

    /// Prima i sensori con un nome. Quello scelto c'è sempre, anche se in questo momento non risponde.
    private var keys: [String] {
        let all = Set(sensors.map(\.key)).union(selection.map { [$0] } ?? []).sorted()
        return all.filter { SensorNames.name(of: $0) != nil } + all.filter { SensorNames.name(of: $0) == nil }
    }
}

private struct SettingsTab: View {
    @ObservedObject var model: AppModel
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section(L("Nella barra dei menu", "In the menu bar")) {
                Toggle(L("Temperatura CPU", "CPU temperature"), isOn: $model.settings.menuBar.cpu)
                Toggle(L("Temperatura GPU", "GPU temperature"), isOn: $model.settings.menuBar.gpu)
                Toggle(L("Velocità ventole", "Fan speed"), isOn: $model.settings.menuBar.fan)
            }
            Section {
                SensorPicker(title: L("Temperatura CPU da", "CPU temperature from"),
                             sensors: model.sensors, selection: $model.settings.cpuSensor)
                SensorPicker(title: L("Temperatura GPU da", "GPU temperature from"),
                             sensors: model.sensors, selection: $model.settings.gpuSensor)
            } header: {
                Text(L("Sensori", "Sensors"))
            } footer: {
                Text(L("Vale per la barra dei menu e per le curve. Se il sensore scelto non risponde si usa quello automatico.",
                       "Used by the menu bar and the curves. If the chosen sensor does not respond, the automatic one is used."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle(L("Apri al login", "Open at login"), isOn: Binding(get: { opensAtLogin }, set: setLogin))
                if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
            }
        }
        .formStyle(.grouped)
    }

    private func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}
