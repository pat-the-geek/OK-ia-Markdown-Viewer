import SwiftUI
import WebKit

// 1.7 (Patrick, 13/12/2026 : « Ajoute aussi pour YouTube sans ouvrir le site ») — un lien YouTube
// ou Vimeo touché dans le lecteur joue la vidéo dans md Viewer, dans une feuille, au lieu d'ouvrir
// le site. YouTube refuse son lecteur intégré à une page sans adresse web (erreur 153) : la page
// du document est un fichier, alors la vidéo joue dans sa propre vue web, dont la page porte
// l'identifiant de l'app comme adresse, ce que YouTube demande aux apps. Le lecteur sans cookies
// (youtube-nocookie.com) ne garde rien tant qu'on ne joue pas.

// Et la musique (Patrick, 13/12/2026 : « Tu as oublié les albums de musique ») : un album, un
// titre ou une liste d'Apple Music, Spotify, Deezer ou TIDAL joue dans le lecteur intégré du
// service — des extraits, ou tout le titre si l'on y est abonné et connecté. Un épisode Spotify
// aussi (Spotify ne donne pas son fichier audio).

/// Une vidéo ou une musique à jouer : son lecteur intégré et son adresse d'origine.
struct VideoIntegree: Identifiable {
    let id = UUID()
    let lecteur: URL
    let origine: URL
    let service: String
    /// Un lecteur de musique : une hauteur fixe, pas le 16:9 d'une vidéo.
    var musique = false

    /// La vidéo d'un lien YouTube ou Vimeo, avec l'instant de départ (`t=90`, `t=1m30s`).
    init?(_ u: URL) {
        let requete = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let depart = Self.secondes(requete.first { $0.name == "t" || $0.name == "start" }?.value
                                   ?? u.fragment.flatMap { $0.hasPrefix("t=") ? String($0.dropFirst(2)) : nil })
        if let m = Self.musique(u) {
            lecteur = m.lecteur
            service = m.service
            musique = true
        } else if let id = MediaLien.idYouTube(u) {
            var c = URLComponents(string: "https://www.youtube-nocookie.com/embed/\(id)")!
            c.queryItems = [.init(name: "autoplay", value: "1"), .init(name: "playsinline", value: "1"),
                            .init(name: "rel", value: "0")]
            if let d = depart { c.queryItems?.append(.init(name: "start", value: String(d))) }
            lecteur = c.url!
            service = u.host?.lowercased() == "music.youtube.com" ? "YouTube Music" : "YouTube"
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

    private static func musique(_ u: URL) -> (lecteur: URL, service: String)? {
        if let m = MediaLien.idsMusique(u) {
            let adresse: String
            switch m.service {
            case "Apple Music":
                var c = URLComponents(url: u, resolvingAgainstBaseURL: false)
                c?.host = "embed.music.apple.com"
                guard let a = c?.url?.absoluteString else { return nil }
                adresse = a
            case "Spotify": adresse = "https://open.spotify.com/embed/\(m.genre)/\(m.id)"
            case "Deezer": adresse = "https://widget.deezer.com/widget/auto/\(m.genre)/\(m.id)"
            case "TIDAL": adresse = "https://embed.tidal.com/\(m.genre)s/\(m.id)"
            default: return nil
            }
            return URL(string: adresse).map { ($0, m.service) }
        }
        // Un épisode ou une émission Spotify.
        if MediaLien.estSpotify(u) {
            let p = u.path.split(separator: "/").map(String.init)
            guard let i = p.firstIndex(where: { $0 == "episode" || $0 == "show" }), i + 1 < p.count else { return nil }
            return URL(string: "https://open.spotify.com/embed/\(p[i])/\(p[i + 1])").map { ($0, "Spotify") }
        }
        return nil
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
            Group {
                if video.musique {
                    LecteurVideoWeb(lecteur: video.lecteur, direct: true)
                        .frame(maxWidth: 660, maxHeight: 480)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .padding()
                } else {
                    LecteurVideoWeb(lecteur: video.lecteur)
                        .aspectRatio(16 / 9, contentMode: .fit)
                }
            }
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
    /// Le lecteur chargé tel quel (musique), pas dans un cadre : Spotify et Apple Music refusent
    /// de s'afficher dans le cadre d'une page sans adresse web.
    var direct = false

    func makeCoordinator() -> Coordinateur { Coordinateur() }

    /// Un lien touché dans le lecteur (« Ouvrir dans Spotify ») part vers l'app ou le navigateur,
    /// sans remplacer le lecteur.
    final class Coordinateur: NSObject, WKNavigationDelegate, WKUIDelegate {
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            if action.navigationType == .linkActivated, action.targetFrame?.isMainFrame ?? true, let u = action.request.url {
                decisionHandler(.cancel)
                UIApplication.shared.open(u)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let u = action.request.url { UIApplication.shared.open(u) }
            return nil
        }
    }

    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        c.allowsPictureInPictureMediaPlayback = true
        let vue = WKWebView(frame: .zero, configuration: c)
        vue.isOpaque = false
        vue.backgroundColor = .black
        vue.scrollView.isScrollEnabled = direct
        vue.navigationDelegate = context.coordinator
        vue.uiDelegate = context.coordinator
        if direct {
            vue.load(URLRequest(url: lecteur))
            return vue
        }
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
