import SwiftUI
import UIKit

/// L'article Wikipédia d'une entité, d'après son identifiant Wikidata (Patrick, 29/11/2026 : « depuis
/// la fiche de l'entité, un lien sur la page Wikipedia par un bouton qui ouvre le navigateur par
/// défaut »).
///
/// Le titre d'un article n'est pas le nom de l'entité et change d'une langue à l'autre : Wikidata
/// le donne (`sitelinks`). Une seule requête, au toucher, gardée pour la suite : dans la langue de
/// l'app, sinon celle du document, sinon en anglais, sinon la première langue où l'article existe.
/// Sans réponse, la page de Wikidata qui redirige vers l'article (`Special:GoToLinkedPage`).
enum LienWikipedia {
    @MainActor private static var gardes: [String: URL] = [:]

    /// Le code d'un Wikipédia pour une langue de l'app (« zh-Hans » → « zh », « pt-BR » → « pt »).
    static func wiki(_ langue: String) -> String {
        String(langue.split(separator: "-").first ?? Substring(langue)).lowercased()
    }

    @MainActor
    static func url(qid: String, langues: [String]) async -> URL {
        let ordre = langues.map(wiki).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        let cle = qid + "|" + ordre.joined(separator: ",")
        if let u = gardes[cle] { return u }
        var comps = URLComponents(string: "https://www.wikidata.org/w/api.php")!
        comps.queryItems = [.init(name: "action", value: "wbgetentities"), .init(name: "ids", value: qid),
                            .init(name: "props", value: "sitelinks/urls"), .init(name: "format", value: "json")]
        var requete = URLRequest(url: comps.url!, timeoutInterval: 8)
        requete.setValue(fornewsUserAgent, forHTTPHeaderField: "User-Agent")
        if let (data, _) = try? await URLSession.shared.data(for: requete),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let entite = (json["entities"] as? [String: Any])?[qid] as? [String: Any],
           let liens = entite["sitelinks"] as? [String: Any] {
            // Les Wikipédia seulement : ni Commons, ni Wikidata, ni les autres projets.
            let autres: Set<String> = ["commonswiki", "specieswiki", "wikidatawiki", "metawiki", "mediawikiwiki",
                                       "sourceswiki", "outreachwiki", "wikimaniawiki", "incubatorwiki"]
            func adresse(_ site: String) -> URL? {
                ((liens[site] as? [String: Any])?["url"] as? String).flatMap(URL.init(string:))
            }
            let trouve = ordre.lazy.compactMap { adresse($0 + "wiki") }.first
                ?? liens.keys.filter { $0.hasSuffix("wiki") && !autres.contains($0) }.sorted().lazy.compactMap(adresse).first
            if let trouve { gardes[cle] = trouve; return trouve }
        }
        return URL(string: "https://www.wikidata.org/wiki/Special:GoToLinkedPage/\(ordre.first ?? "en")wiki/\(qid)")
            ?? URL(string: "https://www.wikidata.org/wiki/\(qid)")!
    }
}

/// « Ouvrir dans Wikipédia » : l'article dans le navigateur par défaut, hors de l'app.
struct BoutonWikipedia: View {
    let qid: String
    /// La langue du document où l'entité paraît, après celle de l'app.
    var langueDocument: String?
    @ObservedObject private var loc = Localization.shared
    @State private var enCours = false
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    var body: some View {
        Button {
            enCours = true
            Task {
                let langues = [loc.code] + [langueDocument].compactMap { $0 } + ["en"]
                let url = await LienWikipedia.url(qid: qid, langues: langues)
                enCours = false
                // Le navigateur par défaut de l'utilisateur, pas une vue Safari dans l'app.
                await UIApplication.shared.open(url)
            }
        } label: {
            HStack(spacing: 8) {
                if enCours { ProgressView().controlSize(.small) } else { Image(systemName: "book.pages") }
                Text(tr("Ouvrir dans Wikipédia"))
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(.footnote)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(orange)
        .disabled(enCours)
        .accessibilityHint(tr("S’ouvre dans le navigateur."))
    }
}
