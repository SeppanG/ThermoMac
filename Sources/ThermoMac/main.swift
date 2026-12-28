import AppKit

let arguments = CommandLine.arguments
if arguments.contains("--probe") { exit(Probe.run()) }

// `--demo` usa sensori finti e impostazioni separate, senza toccare il Mac.
let isDemo = arguments.contains("--demo")
let defaults = isDemo ? UserDefaults(suiteName: "io.github.seppang.thermomac.demo")! : .standard
let model = AppModel(demo: isDemo ? DemoMachine() : nil, defaults: defaults)
if isDemo { model.settings.mode = .curve }

let application = NSApplication.shared
let delegate = AppDelegate(model: model, opensWindow: isDemo)
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
