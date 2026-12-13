import Foundation

/// 1.7 — Les liens internet par un assistant (Patrick, 13/12/2026 : « Il faut aussi prévoir la
/// fonction mcp pour gérer les liens web »). La même carte que « Insérer › Lien internet… » :
///
/// - `mdviewer_read_link` dit ce que md Viewer sait d'une adresse (article, vidéo, épisode, album,
///   publication) et rend la carte en Markdown, sans rien écrire. Dans l'Atelier aussi : la carte
///   s'insère alors au curseur avec mdviewer_editor_insert.
/// - `mdviewer_insert_link` l'insère dans un document du coffre ; la vignette et l'icône du site
///   sont rangées à côté du document, comme depuis l'éditeur : la carte reste entière hors ligne.
///
/// Les liens d'un document se lisent avec mdviewer_get_links (`web_links`).
extension OutilsMCPCoffre {

    static let outilsLiens: [MCP.Outil] = [
        MCP.Outil("mdviewer_read_link", "Lire un lien internet",
                  "Ce que md Viewer sait d'une adresse web, comme « Insérer › Lien internet… » : le genre (`kind` : page, video, podcast, music, post), le titre, le service, l'auteur ou l'artiste, l'album, l'année, le nombre de titres, la durée, la vignette, le résumé, l'extrait audio. Pour une vidéo (YouTube, Vimeo), un épisode (Apple Podcasts, Spotify, fichier audio), un album ou un titre de musique (Apple Music, Spotify, Deezer, TIDAL, Qobuz, Bandcamp, YouTube Music) ou une publication (X, Mastodon, Bluesky), md Viewer demande au service lui-même ; sinon il lit la page. Rend aussi `markdown`, la carte prête à insérer (images par leur adresse web) : avec mdviewer_editor_insert, au curseur de l'utilisateur. N'écrit rien. Seule l'adresse part au service.",
                  proprietes: ["url": .texte("L'adresse, http ou https.")],
                  requis: ["url"]),
        MCP.Outil("mdviewer_insert_link", "Insérer un lien internet",
                  "Insère une carte de lien dans un document du coffre, si md Viewer l'autorise (can_edit_documents dans mdviewer_vault_info) : la carte de « Insérer › Lien internet… » — vignette, titre, site (« Radiohead · Spotify · 1997 »), résumé ; un épisode ou un extrait de musique avec son lecteur audio. Dans le lecteur de md Viewer, une vidéo ou un album (Apple Music, Spotify, Deezer, TIDAL) y joue ; plusieurs cartes à la suite font une liste. La vignette et l'icône du site sont rangées à côté du document (dossier images) : la carte reste entière hors ligne. `title` et `summary` remplacent ceux du service ; `plain: true` insère un lien simple. Où : comme mdviewer_insert_markdown (`after_section`, `after_text`, `position`). Rend le nouvel `etag` et le Markdown inséré.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "url": .texte("L'adresse, http ou https."),
                               "title": .texte("Facultatif : le titre de la carte, à la place de celui du service."),
                               "summary": .texte("Facultatif : le résumé, à la place de celui du service ; vide pour aucun."),
                               "thumbnail": .booleen("La vignette (vrai par défaut)."),
                               "favicon": .booleen("L'icône du site devant son nom (vrai par défaut)."),
                               "audio": .booleen("Le lecteur audio d'un épisode ou d'un extrait de musique (vrai par défaut)."),
                               "plain": .booleen("Un lien simple, [titre](adresse), au lieu d'une carte (faux par défaut)."),
                               "after_section": .texte("Insérer à la fin de cette section (titre ou numéro)."),
                               "after_text": .texte("Ou après le paragraphe qui contient ce passage exact."),
                               "position": .texte("Ou start (sous le titre du document) ou end (par défaut)."),
                               "etag": .texte("Facultatif : l'`etag` rendu par mdviewer_get_document."),
                               "reason": .texte(raisonDescription)],
                  requis: ["path", "url"], ecrit: true, idempotent: false),
    ]

    // MARK: - Lire une adresse

    /// L'adresse donnée, si c'est une adresse web.
    private static func adresseWeb(_ a: [String: MCP.Valeur]) -> URL? {
        let t = (a["url"]?.texteOuNil ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let u = URL(string: t), let s = u.scheme?.lowercased(), ["http", "https"].contains(s), u.host != nil else { return nil }
        return u
    }

    private static func genre(_ m: MediaLien?) -> String {
        switch m?.genre {
        case .video: "video"; case .podcast: "podcast"; case .musique: "music"; case .publication: "post"; case nil: "page"
        }
    }

    /// La description d'une adresse lue, pour l'assistant.
    private static func decrire(_ u: URL, _ p: PageWeb, _ m: MediaLien?) -> [String: Any] {
        var d: [String: Any] = ["url": u.absoluteString, "kind": genre(m),
                                "title": LienWeb.titre(p, adresse: u),
                                "site": LienWeb.site(p, adresse: u),
                                "plays_in_md_viewer": VideoIntegree(u) != nil]
        let r = LienWeb.resume(p, media: m)
        if !r.isEmpty { d["summary"] = r }
        if let i = p.image { d["thumbnail"] = i }
        if let i = LienWeb.icone(p, adresse: u) { d["favicon"] = i.absoluteString }
        if let m {
            d["service"] = m.service
            d["genre_label"] = LienWeb.genre(m)
            if let x = m.auteur { d["author"] = x }
            if let x = m.album { d["album"] = x }
            if let x = m.annee { d["year"] = x }
            if let x = m.titres { d["tracks"] = x }
            if let x = m.duree, x > 0 { d["duration_seconds"] = x }
            if let x = m.date { d["date"] = jour(x) }
            if let x = m.audio {
                d["audio"] = x.absoluteString
                d["audio_is_preview"] = m.extrait
            }
        }
        return d
    }

    /// La carte, ou le lien simple, avec les images données (adresses web ou chemins rangés).
    private static func carte(_ u: URL, _ p: PageWeb?, _ m: MediaLien?, _ a: [String: MCP.Valeur],
                              vignette: String?, icone: String?) -> String {
        let titreDonne = a["title"]?.texteOuNil?.trimmingCharacters(in: .whitespacesAndNewlines)
        let titre = titreDonne.flatMap { $0.isEmpty ? nil : $0 } ?? p.map { LienWeb.titre($0, adresse: u) } ?? LienWeb.site(nil, adresse: u)
        if a["plain"]?.booleenOuNil == true {
            return "[\(LienWeb.echapper(titre))](\(LienWeb.adresse(u.absoluteString)))"
        }
        let resume: String? = a["summary"]?.texteOuNil.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            ?? p.map { LienWeb.resume($0, media: m) }
        let audio = a["audio"]?.booleenOuNil == false ? nil : m?.audio
        let l = LienWebChoisi(adresse: u, titre: titre, site: LienWeb.site(p, adresse: u),
                              vignette: nil, resume: resume.flatMap { $0.isEmpty ? nil : $0 }, icone: nil,
                              audio: audio, extrait: m?.extrait ?? false)
        return LienWeb.markdown(l, vignette: a["thumbnail"]?.booleenOuNil == false ? nil : vignette,
                                icone: a["favicon"]?.booleenOuNil == false ? nil : icone)
    }

    static func lireLien(_ a: [String: MCP.Valeur]) async -> Data {
        guard let u = adresseWeb(a) else { return MCP.erreurOutil("`url` doit être une adresse web (http ou https).") }
        do {
            let (p, m) = try await LienWeb.lire(u)
            var d = decrire(u, p, m)
            d["markdown"] = carte(u, p, m, a, vignette: p.image, icone: LienWeb.icone(p, adresse: u)?.absoluteString)
            d["note"] = "Rien n'a été écrit. Pour l'insérer : mdviewer_insert_link (un document du coffre, images rangées à côté) ou mdviewer_editor_insert avec `markdown` (au curseur de l'utilisateur)."
            return MCP.contenu(d)
        } catch {
            return MCP.erreurOutil("md Viewer n'a pas pu lire cette adresse : \(error.localizedDescription)")
        }
    }

    // MARK: - Insérer

    static func insererLien(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        guard modificationAutorisee else { return (MCP.erreurOutil(lectureSeule ? refusLectureSeule : refusModification), nil) }
        guard let u = adresseWeb(a) else { return (MCP.erreurOutil("`url` doit être une adresse web (http ou https)."), nil) }
        let brut = a["path"]?.texteOuNil ?? ""
        guard let r = resoudre(vault, brut), r.downloaded, let racine = await vault.racineHorsFil() else {
            return (introuvable(vault, brut), nil)
        }
        let simple = a["plain"]?.booleenOuNil == true
        var p: PageWeb?, m: MediaLien?, avertissement: String?
        do {
            (p, m) = try await LienWeb.lire(u)
        } catch {
            // Une page illisible : la carte avec le titre donné, sinon rien.
            let titre = a["title"]?.texteOuNil?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard simple || !titre.isEmpty else {
                return (MCP.erreurOutil("md Viewer n'a pas pu lire cette adresse (\(error.localizedDescription)) : rien n'a été écrit. Donner `title` pour l'insérer quand même, ou `plain: true`."), nil)
            }
            avertissement = "La page n'a pas pu être lue : la carte n'a que le titre donné."
        }
        // La vignette et l'icône, rangées à côté du document comme depuis l'éditeur ; si le
        // téléchargement échoue, la vignette garde son adresse web, l'icône est laissée.
        var vignette: String?, icone: String?
        if !simple, let p {
            let document = racine.appendingPathComponent(chemin(r))
            let site = LienWeb.site(nil, adresse: u)
            if a["thumbnail"]?.booleenOuNil != false, let i = p.image, let v = URL(string: i) {
                vignette = i
                if let octets = try? await URLSession.shared.data(from: v).0 {
                    let nom = tr("vignette") + " " + site
                    let rangee = await Task.detached(priority: .userInitiated) { () -> String? in
                        guard let jpeg = LienWeb.reduire(octets) else { return nil }
                        return try? ImageChoisie.copier(jpeg, nom: nom, ext: "jpg", aCoteDe: document, racine: racine)
                    }.value
                    if let rangee { vignette = rangee }
                }
            }
            if a["favicon"]?.booleenOuNil != false, let i = LienWeb.icone(p, adresse: u),
               let (octets, reponse) = try? await URLSession.shared.data(from: i),
               (reponse as? HTTPURLResponse).map({ $0.statusCode < 400 }) ?? true,
               let png = LienWeb.reduire(octets, cote: 64, png: true) {
                let nom = "favicon " + site
                icone = await Task.detached(priority: .userInitiated) {
                    try? ImageChoisie.copier(png, nom: nom, ext: "png", aCoteDe: document, racine: racine)
                }.value ?? i.absoluteString
            }
        }
        let bloc = carte(u, p, m, a, vignette: vignette, icone: icone)
        if let refus = refusMarkdown(bloc) { return (MCP.erreurOutil(refus), nil) }
        var plus: [String: Any] = ["markdown": bloc, "kind": simple ? "plain" : genre(m)]
        if let p { plus["title"] = LienWeb.titre(p, adresse: u) }
        if let avertissement { plus["warning"] = avertissement }
        return await inserer(vault, a, bloc: bloc, sorte: "link", plus: plus)
    }

    // MARK: - Les liens web d'un document (mdviewer_get_links)

    /// Les liens web d'un texte, dans l'ordre, sans doublon : l'adresse, le texte du lien, et
    /// `card` quand c'est une carte de « Lien internet… ». Les images n'y sont pas.
    nonisolated static func liensWeb(_ texte: String) -> [[String: Any]] {
        let re = try! NSRegularExpression(pattern: #"(?<!!)\[((?:\\.|[^\]\\\n])*)\]\((https?://[^)\s]+)\)"#)
        var vus = Set<String>(), liens: [[String: Any]] = []
        var cartes = Set<String>()
        for ligne in texte.split(separator: "\n") where ligne.hasPrefix("> **[") {
            let l = String(ligne)
            if let m = re.firstMatch(in: l, range: NSRange(l.startIndex..., in: l)), let a = Range(m.range(at: 2), in: l) {
                cartes.insert(String(l[a]))
            }
        }
        for m in re.matches(in: texte, range: NSRange(texte.startIndex..., in: texte)) {
            guard let t = Range(m.range(at: 1), in: texte), let a = Range(m.range(at: 2), in: texte) else { continue }
            let titre = String(texte[t]), adresse = String(texte[a])
            guard !titre.hasPrefix("!["), !vus.contains(adresse) else { continue }
            // Le lecteur audio d'une carte (🎧 Écouter…) n'est pas un lien de plus.
            if adresse.range(of: #"\.(mp3|m4a|aac|ogg|oga|opus|wav)([?#]|$)"#, options: [.regularExpression, .caseInsensitive]) != nil,
               !cartes.contains(adresse) { continue }
            vus.insert(adresse)
            var l: [String: Any] = ["url": adresse, "text": titre.replacingOccurrences(of: #"\\(.)"#, with: "$1", options: .regularExpression)]
            l["card"] = cartes.contains(adresse)
            liens.append(l)
        }
        return liens
    }
}
