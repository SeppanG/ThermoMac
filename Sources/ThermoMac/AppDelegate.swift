import AppKit
import SwiftUI
import ThermoCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private static let hotCelsius = 90.0

    private let model: AppModel
    private let opensWindow: Bool
    private var statusItem: NSStatusItem!
    private var window: NSWindow?
    private let menu = NSMenu()

    init(model: AppModel, opensWindow: Bool) {
        self.model = model
        self.opensWindow = opensWindow
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.menu = menu
        menu.delegate = self
        model.onChange = { [weak self] in self?.updateStatusItem() }
        updateStatusItem()
        model.start()
        if opensWindow { showWindow() }
    }

    /// Aprire di nuovo l'app (per esempio dal Finder) mostra la finestra.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return false
    }

    // MARK: Barra dei menu

    private func updateStatusItem() {
        guard let button = statusItem.button else { return }
        let items = model.settings.menuBar
        var parts: [(text: String, hot: Bool)] = []
        if items.cpu { parts.append(("CPU \(degrees(model.temperatures.cpu))", isHot(model.temperatures.cpu))) }
        if items.gpu { parts.append(("GPU \(degrees(model.temperatures.gpu))", isHot(model.temperatures.gpu))) }
        if items.fan, let rpm = model.fans.map(\.rpm).max() { parts.append(("\(Int(rpm.rounded())) rpm", false)) }

        let title = NSMutableAttributedString()
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        for part in parts {
            if title.length > 0 { title.append(NSAttributedString(string: "  ", attributes: [.font: font])) }
            var attributes: [NSAttributedString.Key: Any] = [.font: font]
            if part.hot { attributes[.foregroundColor] = NSColor.systemRed }
            title.append(NSAttributedString(string: part.text, attributes: attributes))
        }
        button.attributedTitle = title
        // Se non c'è testo serve un'icona, altrimenti l'app non sarebbe più raggiungibile.
        button.image = parts.isEmpty
            ? NSImage(systemSymbolName: "thermometer.medium", accessibilityDescription: "ThermoMac") : nil
        button.toolTip = model.problem
    }

    private func isHot(_ celsius: Double?) -> Bool { (celsius ?? 0) >= Self.hotCelsius }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        addInfo("CPU  \(degrees(model.temperatures.cpu))")
        addInfo("GPU  \(degrees(model.temperatures.gpu))")
        for fan in model.fans {
            addInfo("\(fanName(fan, of: model.fans.count))  \(Int(fan.rpm.rounded())) rpm")
        }
        if let problem = model.problem {
            menu.addItem(.separator())
            addInfo(problem)
        }
        if model.canControlFans {
            menu.addItem(.separator())
            for mode in FanMode.allCases {
                let item = addAction(mode.title, #selector(selectMode(_:)))
                item.representedObject = mode
                item.state = model.settings.mode == mode ? .on : .off
            }
        }
        menu.addItem(.separator())
        addAction(L("Apri ThermoMac…", "Open ThermoMac…"), #selector(showWindow))
        addAction(L("Informazioni su ThermoMac…", "About ThermoMac…"), #selector(showAbout))
        addAction(L("Esci", "Quit"), #selector(quit), key: "q")
    }

    private func addInfo(_ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }

    @discardableResult
    private func addAction(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
        return item
    }

    @objc private func selectMode(_ sender: NSMenuItem) {
        if let mode = sender.representedObject as? FanMode { model.settings.mode = mode }
    }

    /// Chiudendo l'app si chiude la connessione, e il servizio restituisce le ventole a macOS.
    @objc private func quit() { NSApp.terminate(nil) }

    // MARK: Finestra

    @objc private func showWindow() {
        if window == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 600),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
            window.title = "ThermoMac"
            window.contentViewController = NSHostingController(rootView: MainView(model: model))
            window.isReleasedWhenClosed = false
            window.delegate = self
            // La vista ha appena ridimensionato la finestra: va centrata dopo aver fissato la misura.
            window.setContentSize(NSSize(width: 600, height: 600))
            window.center()
            self.window = window
        }
        model.windowIsOpen = true
        model.checkHelper()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    @objc private func showAbout() {
        model.tab = .about
        showWindow()
    }

    func windowWillClose(_ notification: Notification) { model.windowIsOpen = false }
}
