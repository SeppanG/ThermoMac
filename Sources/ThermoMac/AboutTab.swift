import AppKit
import SwiftUI
import ThermoCore

enum AppInfo {
    static let author = "SeppanG"
    static let repository = URL(string: "https://github.com/SeppanG/ThermoMac")!

    static let logo = Bundle.main.image(forResource: "LogoSeppanG")
    static let claudeSymbol = Bundle.main.image(forResource: "SimboloClaude")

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
                authorLogo.frame(maxWidth: .infinity)
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("ThermoMac").font(.title2.bold())
                        Text(L("Versione ", "Version ") + AppInfo.version).textSelection(.enabled)
                        Text(L("Creata da \(AppInfo.author) con Claude. Licenza MIT.", "Created by \(AppInfo.author) with Claude. MIT license."))
                            .foregroundStyle(.secondary)
                        Link(L("Codice sorgente su GitHub", "Source code on GitHub"), destination: AppInfo.repository)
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
                Text(L("App non affiliata ad Anthropic. Claude è un marchio di Anthropic.",
                       "Not affiliated with Anthropic. Claude is a trademark of Anthropic."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
        }
    }
    /// Il logo dell'autore, con il simbolo di Claude nell'angolo in alto a destra.
    @ViewBuilder private var authorLogo: some View {
        if let logo = AppInfo.logo {
            Image(nsImage: logo).resizable().aspectRatio(contentMode: .fit).frame(width: 332)
                .overlay(alignment: .topTrailing) {
                    if let symbol = AppInfo.claudeSymbol {
                        Image(nsImage: symbol).resizable().frame(width: 26, height: 26).padding(5)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L("Logo \(AppInfo.author), con Claude", "\(AppInfo.author) logo, with Claude"))
        }
    }
}
