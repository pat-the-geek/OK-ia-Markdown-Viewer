import SwiftUI
import WebKit

// 1.7 (Patrick, 13/12/2026 : « Ajoute aussi pour YouTube sans ouvrir le site ») — un lien YouTube
// ou Vimeo touché dans le lecteur joue la vidéo dans md Viewer, dans une feuille, au lieu d'ouvrir
// le site. YouTube refuse son lecteur intégré à une page sans adresse web (erreur 153) : la page
// du document est un fichier, alors la vidéo joue dans sa propre vue web, dont la page porte
// l'identifiant de l'app comme adresse, ce que YouTube demande aux apps. Le lecteur sans cookies
// (youtube-nocookie.com) ne garde rien tant qu'on ne joue pas.

/// Une vidéo à jouer : son lecteur intégré et son adresse d'origine.
struct VideoIntegree: Identifiable {
    let id = UUID()
    let lecteur: URL
    let origine: URL
    let service: String

    /// La vidéo d'un lien YouTube ou Vimeo, avec l'instant de départ (`t=90`, `t=1m30s`).
    init?(_ u: URL) {
        let requete = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let depart = Self.secondes(requete.first { $0.name == "t" || $0.name == "start" }?.value
                                   ?? u.fragment.flatMap { $0.hasPrefix("t=") ? String($0.dropFirst(2)) : nil })
        if let id = MediaLien.idYouTube(u) {
            var c = URLComponents(string: "https://www.youtube-nocookie.com/embed/\(id)")!
            c.queryItems = [.init(name: "autoplay", value: "1"), .init(name: "playsinline", value: "1"),
                            .init(name: "rel", value: "0")]
            if let d = depart { c.queryItems?.append(.init(name: "start", value: String(d))) }
            lecteur = c.url!
            service = "YouTube"
        } else if MediaLien.estVimeo(u), let id = u.path.split(separator: "/").last(where: { $0.allSatisfy(\.isNumber) }) {
            var c = URLComponents(string: "https://player.vimeo.com/video/\(id)")!
            c.queryItems = [.init(name: "autoplay", value: "1"), .init(name: "dnt", value: "1")]
            lecteur = depart.flatMap { URL(string: c.url!.absoluteString + "#t=\($0)s") } ?? c.url!
            service = "Vimeo"
        } else {
            return nil
        }
        origine = u
    }

    private static func secondes(_ v: String?) -> Int? {
        guard let v, !v.isEmpty else { return nil }
        if let n = Int(v.trimmingCharacters(in: CharacterSet(charactersIn: "s"))) { return n }
        var total = 0, nombre = 0
        for c in v {
            if let n = c.wholeNumberValue { nombre = nombre * 10 + n; continue }
            switch c { case "h": total += nombre * 3600; case "m": total += nombre * 60; case "s": total += nombre; default: return nil }
            nombre = 0
        }
        return total > 0 ? total : nil
    }
}

struct LecteurVideoView: View {
    let video: VideoIntegree
    @Environment(\.dismiss) private var fermer
    @Environment(\.openURL) private var ouvrir

    var body: some View {
        NavigationStack {
            LecteurVideoWeb(lecteur: video.lecteur)
                .aspectRatio(16 / 9, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
                .navigationTitle(video.service)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(tr("Fermer")) { fermer() }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            fermer()
                            ouvrir(video.origine)
                        } label: {
                            Label(tr("Ouvrir dans %@", video.service), systemImage: "arrow.up.forward.square")
                        }
                    }
                }
        }
        .preferredColorScheme(.dark)
    }
}

private struct LecteurVideoWeb: UIViewRepresentable {
    let lecteur: URL

    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        c.allowsPictureInPictureMediaPlayback = true
        let vue = WKWebView(frame: .zero, configuration: c)
        vue.isOpaque = false
        vue.backgroundColor = .black
        vue.scrollView.isScrollEnabled = false
        let src = lecteur.absoluteString.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "\"", with: "&quot;")
        let page = """
        <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
        <style>html,body{margin:0;height:100%;background:#000}iframe{border:0;width:100%;height:100%}</style>
        </head><body><iframe src="\(src)" allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
        allowfullscreen referrerpolicy="strict-origin-when-cross-origin"></iframe></body></html>
        """
        // L'adresse de la page : l'identifiant de l'app, comme YouTube le demande aux apps.
        vue.loadHTMLString(page, baseURL: URL(string: "https://" + (Bundle.main.bundleIdentifier ?? "ch.ok-ia.markdownviewer").lowercased() + "/"))
        return vue
    }

    func updateUIView(_ vue: WKWebView, context: Context) {}
}
