import AppKit
import SwiftUI

struct AppInfo: Equatable {
    static let author = "Jörg Brors"
    static let website = URL(string: "https://github.com/JoergBrors/mac-snip")!

    var version: String
    var build: String

    init(bundle: Bundle = .main) {
        version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    }
}

/// About window with author and version. Five clicks on the icon open a small game.
struct AboutView: View {
    static let clicksForGame = 5
    var info = AppInfo()
    @State private var clicks = 0
    @State private var playing = false

    var body: some View {
        if playing {
            PongView { playing = false; clicks = 0 }
        } else {
            VStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 96, height: 96)
                    .onTapGesture {
                        clicks += 1
                        if clicks >= Self.clicksForGame { playing = true }
                    }
                    .accessibilityLabel("MacSnip")
                Text("MacSnip").font(.title.bold())
                Text(L10n.t("about.version", info.version, info.build))
                    .textSelection(.enabled)
                Text(L10n.t("about.author", AppInfo.author))
                Text(L10n.t("about.description")).font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true) // wrap instead of truncating
                Link(L10n.t("about.website"), destination: AppInfo.website)
                Text(L10n.t("about.license")).font(.caption).foregroundStyle(.secondary)
            }
            .padding(24)
            .frame(width: 360)
        }
    }
}
