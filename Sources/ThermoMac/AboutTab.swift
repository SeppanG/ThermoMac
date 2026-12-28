import AppKit
import SwiftUI
import ThermoCore

enum AppInfo {
    static let author = "SeppanG"
    static let repository = URL(string: "https://github.com/SeppanG/ThermoMac")!

    /// Il simbolo comune delle app di SeppanG (disegno originale, Resources/Badge.svg).
    static let badge = Bundle.main.image(forResource: "Badge")

    static let version: String = {
        guard let version = value("CFBundleShortVersionString"), let build = value("CFBundleVersion") else { return "–" }
        return "\(version) (build \(build))"
    }()

    static let releases: [Release] = {
        guard let url = Bundle.main.url(forResource: L("CHANGELOG", "CHANGELOG.en"), withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return Release.parse(text)
    }()

    private static func value(_ key: String) -> String? { Bundle.main.object(forInfoDictionaryKey: key) as? String }
}

struct AboutTab: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("ThermoMac").font(.title2.bold())
                        Text(L("Versione ", "Version ") + AppInfo.version).textSelection(.enabled)
                        Text(L("Creata da \(AppInfo.author). Licenza MIT.", "Created by \(AppInfo.author). MIT license."))
                            .foregroundStyle(.secondary)
                        Link(L("Codice sorgente su GitHub", "Source code on GitHub"), destination: AppInfo.repository)
                    }
                    Spacer()
                    VStack(spacing: 4) {
                        if let badge = AppInfo.badge {
                            Image(nsImage: badge).resizable().frame(width: 48, height: 48).accessibilityHidden(true)
                        }
                        Text(L("Creata con Claude", "Made with Claude")).font(.caption).foregroundStyle(.secondary)
                    }
                }
                ForEach(AppInfo.releases) { release in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L("Novità della \(release.version)", "What's new in \(release.version)")).font(.headline)
                        ForEach(release.changes, id: \.self) { change in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("•")
                                Text(change).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
        }
    }
}
