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
/// - `mdviewer_remove_link` retire une carte (ou défait un lien simple, son texte gardé) ; la
///   vignette et l'icône vont à la Corbeille si plus aucun document ne s'en sert.
///
/// Les liens d'un document se lisent avec mdviewer_get_links (`web_links`).
extension OutilsMCPCoffre {

    static let outilsLiens: [MCP.Outil] = [
        MCP.Outil("mdviewer_read_link", "Lire un lien internet",
                  "Ce que md Viewer sait d'une adresse web, comme « Insérer › Lien internet… » : le genre (`kind` : page, video, podcast, music, post), le titre, le service, l'auteur ou l'artiste, l'album, l'année, le nombre de titres, la durée, la vignette, le résumé, l'extrait audio. Pour une vidéo (YouTube, Vimeo), un épisode (Apple Podcasts, Spotify, fichier audio), un album ou un titre de musique (Apple Music, Spotify, Deezer, TIDAL, Qobuz, Bandcamp, YouTube Music) ou une publication (X, Mastodon, Bluesky), md Viewer demande au service lui-même ; sinon il lit la page. Rend aussi `markdown`, la carte prête à insérer (images par leur adresse web) : avec mdviewer_editor_insert, au curseur de l'utilisateur. N'écrit rien. Seule l'adresse part au service.",
                  proprietes: ["url": .texte("L'adresse, http ou https ; ou un document du coffre, par son `uri` (mdviewer://coffre/…).")],
                  requis: ["url"]),
        MCP.Outil("mdviewer_insert_link", "Insérer un lien internet",
                  "Insère une carte de lien dans un document du coffre, si md Viewer l'autorise (can_edit_documents dans mdviewer_vault_info) : la carte de « Insérer › Lien internet… » — vignette, titre, site (« Radiohead · Spotify · 1997 »), résumé ; un épisode ou un extrait de musique avec son lecteur audio. Dans le lecteur de md Viewer, une vidéo ou un album (Apple Music, Spotify, Deezer, TIDAL) y joue ; plusieurs cartes à la suite font une liste. La vignette et l'icône du site sont rangées à côté du document (dossier images) : la carte reste entière hors ligne. `title` et `summary` remplacent ceux du service ; `plain: true` insère un lien simple. Où : comme mdviewer_insert_markdown (`after_section`, `after_text`, `position`). Un document du coffre aussi (`url` : son `uri`, mdviewer://coffre/…, ou son chemin) : la carte de « Insérer › Lien internet › Document du coffre… » — son titre, sa vignette d'accueil (rangée à côté du document), ses premières lignes ; dans md Viewer, la toucher ouvre le document, qui voit la carte dans « Cité par ». Rend le nouvel `etag` et le Markdown inséré.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "url": .texte("L'adresse, http ou https ; ou le document du coffre à citer : son `uri` (mdviewer://coffre/…) ou son chemin."),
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
        // Patrick, 13/12/2026 : « Est-ce qu'il manque une fonction pour supprimer un lien ? »
        MCP.Outil("mdviewer_remove_link", "Retirer un lien internet",
                  "Retire un lien internet d'un document du coffre par son adresse (celle que mdviewer_get_links rend dans `web_links`), si md Viewer l'autorise (can_edit_documents) : une carte de lien part entière (vignette, titre, site, lecteur audio, résumé) ; un lien simple dans une phrase perd son lien, son texte reste. Le reste du document ne bouge pas. La vignette et l'icône de la carte, rangées à côté du document, vont à la Corbeille du Mac si aucun document du coffre ne s'en sert plus (`trashed_images` ; `kept_images` : encore citées ; `keep_images: true` pour tout garder). Signé dans les révisions ; mdviewer_editor_undo remet le texte (une image mise à la Corbeille s'y reprend). Rend le nouvel `etag`.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "url": .texte("L'adresse du lien, telle que mdviewer_get_links la rend (http, https, ou mdviewer://coffre/… pour la carte d'un document du coffre)."),
                               "keep_images": .booleen("Garder la vignette et l'icône dans le dossier du document (faux par défaut)."),
                               "etag": .texte("Facultatif : l'`etag` rendu par mdviewer_get_document."),
                               "reason": .texte(raisonDescription)],
                  requis: ["path", "url"], ecrit: true, idempotent: false),
    ]

    static let nomsLiens: Set<String> = ["mdviewer_insert_link", "mdviewer_remove_link"]

    // MARK: - Lire une adresse

    /// L'adresse donnée, si c'est une adresse web.
    private static func adresseWeb(_ a: [String: MCP.Valeur]) -> URL? {
        let t = (a["url"]?.texteOuNil ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let u = URL(string: t), let s = u.scheme?.lowercased(), ["http", "https"].contains(s), u.host != nil else { return nil }
        return u
    }

    /// 1.7 — Le document du coffre donné en `url` : son `uri` (mdviewer://coffre/…), ou, si `vault`
    /// est là, son chemin. Patrick, 15/12/2026 (un assistant, par MCP) : « les liens entre documents
    /// passent par des URI mdviewer://, tandis que mdviewer_insert_link crée des cartes pour des URL
    /// Web […] il faudrait que le MCP expose une fonction de carte interne ». La même carte que
    /// « Insérer › Lien internet › Document du coffre… ».
    private static func adresseCoffre(_ a: [String: MCP.Valeur], vault: VaultStore? = nil) -> URL? {
        let t = (a["url"]?.texteOuNil ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let u = URL(string: t), LienWeb.estLienCoffre(u) { return u }
        guard let vault, !t.isEmpty, !t.contains("://"), let r = resoudre(vault, t) else { return nil }
        let c = chemin(r)
        return URL(string: "mdviewer://coffre/" + (c.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? c))
    }

    /// Ce que md Viewer dit d'un document du coffre pour sa carte ; nil s'il est introuvable ou dans
    /// un dossier exclu des assistants (son titre et ses lignes n'en sortent pas).
    private static func lireCoffre(_ u: URL) async -> PageWeb? {
        guard !ProtectionAssistants.exclu(chemin: LienWeb.cheminCoffre(u).precomposedStringWithCanonicalMapping) else { return nil }
        return try? await LienWeb.lireCoffre(u)
    }

    private static let refusCoffre = "`url` : aucun document du coffre à cette adresse. Donner son `uri` (mdviewer://coffre/…, rendu par mdviewer_list_documents ou mdviewer_search) ou son chemin."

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
        if let u = adresseCoffre(a) {
            guard let p = await lireCoffre(u) else { return MCP.erreurOutil(refusCoffre) }
            if let i = p.image, let f = URL(string: i), f.isFileURL { try? FileManager.default.removeItem(at: f) }
            var d: [String: Any] = ["url": u.absoluteString, "kind": "document", "title": p.titre ?? "",
                                    "site": p.media ?? "md Viewer", "document": LienWeb.cheminCoffre(u)]
            if let r = p.description, !r.isEmpty { d["summary"] = r }
            d["markdown"] = carte(u, p, nil, a, vignette: nil, icone: nil)
            d["note"] = "Rien n'a été écrit. Pour l'insérer avec la vignette du document : mdviewer_insert_link. Le Markdown ci-dessus n'a pas la vignette (elle se range à côté du document où la carte entre)."
            return MCP.contenu(d)
        }
        guard let u = adresseWeb(a) else { return MCP.erreurOutil("`url` doit être une adresse web (http ou https), ou l'`uri` d'un document du coffre (mdviewer://coffre/…).") }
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
        if adresseWeb(a) == nil, let u = adresseCoffre(a, vault: vault) { return await insererCarteCoffre(vault, a, u) }
        guard let u = adresseWeb(a) else { return (MCP.erreurOutil("`url` doit être une adresse web (http ou https), ou un document du coffre (son `uri`, mdviewer://coffre/…, ou son chemin)."), nil) }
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

    /// La carte d'un document du coffre, comme « Document du coffre… » : sa vignette d'accueil rangée
    /// à côté du document où la carte entre, son titre, « md Viewer · dossier », ses premières lignes.
    private static func insererCarteCoffre(_ vault: VaultStore, _ a: [String: MCP.Valeur], _ u: URL) async -> (Data, String?) {
        let brut = a["path"]?.texteOuNil ?? ""
        guard let r = resoudre(vault, brut), r.downloaded, let racine = await vault.racineHorsFil() else {
            return (introuvable(vault, brut), nil)
        }
        guard let p = await lireCoffre(u) else { return (MCP.erreurOutil(refusCoffre), nil) }
        let simple = a["plain"]?.booleenOuNil == true
        var vignette: String?
        if let i = p.image, let f = URL(string: i), f.isFileURL {
            if !simple, a["thumbnail"]?.booleenOuNil != false, let octets = try? Data(contentsOf: f) {
                let document = racine.appendingPathComponent(chemin(r))
                let nom = tr("vignette") + " " + (p.titre ?? "document")
                vignette = await Task.detached(priority: .userInitiated) { () -> String? in
                    guard let jpeg = LienWeb.reduire(octets) else { return nil }
                    return try? ImageChoisie.copier(jpeg, nom: nom, ext: "jpg", aCoteDe: document, racine: racine)
                }.value
            }
            try? FileManager.default.removeItem(at: f)
        }
        let bloc = carte(u, p, nil, a, vignette: vignette, icone: nil)
        if let refus = refusMarkdown(bloc) { return (MCP.erreurOutil(refus), nil) }
        let plus: [String: Any] = ["markdown": bloc, "kind": simple ? "plain" : "document",
                                   "title": p.titre ?? "", "document": LienWeb.cheminCoffre(u)]
        return await inserer(vault, a, bloc: bloc, sorte: "link", plus: plus)
    }

    // MARK: - Retirer

    /// Le texte sans le lien : chaque carte vers l'adresse retirée (avec une ligne vide voisine),
    /// chaque lien simple remplacé par son texte ; les images locales des cartes retirées. nil si
    /// le texte n'a aucun lien vers cette adresse. `adresses` : les formes de l'adresse (telle
    /// quelle, encodée comme l'écrit la carte).
    nonisolated static func retirerLien(_ texte: String, adresses: Set<String>)
        -> (texte: String, cartes: Int, liensSimples: Int, images: [String])? {
        let lignes = texte.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let lien = try! NSRegularExpression(pattern: #"(?<!!)\[((?:\\.|[^\]\\\n])*)\]\(((?:https?|mdviewer)://[^)\s]+)\)"#)
        let image = try! NSRegularExpression(pattern: #"!\[[^\]\n]*\]\(([^)\s]+)\)"#)
        func vide(_ i: Int) -> Bool { i >= 0 && i < lignes.count && lignes[i].trimmingCharacters(in: .whitespaces).isEmpty }
        var retirer = Set<Int>(), images: [String] = [], cartes = 0
        var i = 0
        while i < lignes.count {
            guard lignes[i].hasPrefix(">") else { i += 1; continue }
            var j = i
            while j < lignes.count && lignes[j].hasPrefix(">") { j += 1 }
            // Une citation [i, j) : une carte si sa ligne de titre « > **[…](adresse)** » pointe là.
            let estCarte = lignes[i..<j].contains { l in
                guard l.hasPrefix("> **["), let m = lien.firstMatch(in: l, range: NSRange(l.startIndex..., in: l)),
                      let a = Range(m.range(at: 2), in: l) else { return false }
                return adresses.contains(String(l[a]))
            }
            if estCarte {
                cartes += 1
                for k in i..<j {
                    retirer.insert(k)
                    let l = lignes[k]
                    for m in image.matches(in: l, range: NSRange(l.startIndex..., in: l)) {
                        if let a = Range(m.range(at: 1), in: l), !l[a].contains("://"), !l[a].hasPrefix("data:") {
                            images.append(String(l[a]))
                        }
                    }
                }
                if vide(j) { retirer.insert(j) } else if vide(i - 1) { retirer.insert(i - 1) }
            }
            i = j
        }
        var simples = 0
        var sortie: [String] = []
        for k in lignes.indices where !retirer.contains(k) {
            var l = lignes[k]
            let ms = lien.matches(in: l, range: NSRange(l.startIndex..., in: l)).reversed()
            for m in ms {
                guard let a = Range(m.range(at: 2), in: l), adresses.contains(String(l[a])),
                      let t = Range(m.range(at: 1), in: l), !l[t].hasPrefix("!["), let tout = Range(m.range, in: l) else { continue }
                let texteDuLien = String(l[t]).replacingOccurrences(of: #"\\(.)"#, with: "$1", options: .regularExpression)
                l.replaceSubrange(tout, with: texteDuLien)
                simples += 1
            }
            sortie.append(l)
        }
        guard cartes + simples > 0 else { return nil }
        // Pas trois lignes vides de suite là où la carte était.
        let t = sortie.joined(separator: "\n").replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        return (t, cartes, simples, images)
    }

    static func retirerLienDuDocument(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        guard modificationAutorisee else { return (MCP.erreurOutil(lectureSeule ? refusLectureSeule : refusModification), nil) }
        let demande = (a["url"]?.texteOuNil ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard demande.hasPrefix("http://") || demande.hasPrefix("https://") || demande.hasPrefix("mdviewer://coffre/") else {
            return (MCP.erreurOutil("`url` : l'adresse du lien, telle que mdviewer_get_links la rend dans `web_links`."), nil)
        }
        let adresses: Set<String> = [demande, LienWeb.adresse(demande),
                                     demande.removingPercentEncoding.map { LienWeb.adresse($0) } ?? demande]
        let brut = a["path"]?.texteOuNil ?? ""
        guard let r = resoudre(vault, brut), r.downloaded, let racine = await vault.racineHorsFil() else {
            return (introuvable(vault, brut), nil)
        }
        let c = chemin(r)
        let etag = a["etag"]?.texteOuNil.flatMap { $0.isEmpty ? nil : $0 }
        let revision = RevisionsDocument.Nouvelle(qui: .assistant, nom: AuteurEcriture.nom, geste: .retouche,
                                                  raison: a["reason"]?.texteOuNil, passages: true)
        let bilan = Bilan()
        let r2 = await ecrireDocument(racine: racine, chemin: c, etag: etag, revision: revision) { actuel in
            let corps = separerEntete(actuel).corps
            let entete = String(actuel.prefix(actuel.count - corps.count))
            guard let x = retirerLien(corps, adresses: adresses) else {
                let liens = liensWeb(corps).compactMap { $0["url"] as? String }
                return .failure(Refus(message: liens.isEmpty
                    ? "\(c) n'a aucun lien internet : rien n'a été écrit."
                    : "Aucun lien vers \(demande) dans \(c) : rien n'a été écrit. Ses liens : \(liens.prefix(40).joined(separator: ", "))."))
            }
            bilan.poser(x.cartes, x.liensSimples, x.images)
            return .success(entete + x.texte)
        }
        switch r2 {
        case .failure(let e): return (MCP.erreurOutil(e.message), nil)
        case .success(var res):
            let (cartes, simples, images) = bilan.lire()
            var corbeille: [String] = [], gardees: [String] = [], sansCorbeille: [String] = []
            if !images.isEmpty {
                if a["keep_images"]?.booleenOuNil == true {
                    gardees = images
                } else {
                    let autres = vault.reports.filter { !ProtectionAssistants.exclu($0) }.map { chemin($0) }
                    (corbeille, gardees, sansCorbeille) = await Task.detached(priority: .userInitiated) {
                        jeterImages(images, document: c, racine: racine, documents: autres)
                    }.value
                }
            }
            relireLeCoffre(vault)
            res["uri"] = uri(c)
            res["removed_cards"] = cartes
            res["unlinked"] = simples
            if !corbeille.isEmpty { res["trashed_images"] = corbeille }
            if !gardees.isEmpty { res["kept_images"] = gardees }
            if !sansCorbeille.isEmpty {
                res["untrashed_images"] = sansCorbeille
                res["images_note"] = "Sans Corbeille sur cet appareil (seul le Mac en a une) : ces images, plus citées, restent dans le dossier du document."
            }
            res["note"] = "Retiré ; le reste du document n'a pas changé. mdviewer_editor_undo remet le texte"
                + (corbeille.isEmpty ? "." : " ; les images mises à la Corbeille s'y reprennent.")
            return (MCP.contenu(res), c)
        }
    }

    /// Ce que l'écriture a retiré, rendu par la fermeture d'écriture.
    private final class Bilan: @unchecked Sendable {
        private var valeur: (Int, Int, [String]) = (0, 0, [])
        private let verrou = NSLock()
        func poser(_ a: Int, _ b: Int, _ c: [String]) { verrou.lock(); valeur = (a, b, c); verrou.unlock() }
        func lire() -> (Int, Int, [String]) { verrou.lock(); defer { verrou.unlock() }; return valeur }
    }

    /// Met à la Corbeille les images d'une carte retirée qu'aucun document du coffre ne cite plus
    /// (le document même compris : deux cartes d'un site partagent son icône). Rend (jetées, gardées
    /// parce que citées ailleurs, gardées faute de Corbeille).
    nonisolated static func jeterImages(_ images: [String], document c: String, racine: URL,
                                        documents: [String]) -> ([String], [String], [String]) {
        let acces = racine.startAccessingSecurityScopedResource()
        defer { if acces { racine.stopAccessingSecurityScopedResource() } }
        let dossier = racine.appendingPathComponent(c).deletingLastPathComponent()
        let base = racine.standardizedFileURL.path + "/"
        var textes: [String]?
        var jetees: [String] = [], gardees: [String] = [], sansCorbeille: [String] = []
        for i in Array(Set(images)).sorted() {
            let fichier = dossier.appendingPathComponent(i.removingPercentEncoding ?? i).standardizedFileURL
            let nom = fichier.lastPathComponent
            guard fichier.path.hasPrefix(base), FileManager.default.fileExists(atPath: fichier.path),
                  ["jpg", "jpeg", "png", "webp", "gif"].contains(fichier.pathExtension.lowercased()) else { continue }
            if textes == nil {
                // Le texte visible seulement : les révisions cachées gardent le passage retiré, et
                // avec lui le nom des images.
                textes = documents.compactMap { d -> String? in
                    guard let t = try? String(contentsOf: racine.appendingPathComponent(d), encoding: .utf8) else { return nil }
                    let fins = ["<!-- md-viewer-revisions", "<!-- md-viewer-annotations"].compactMap { t.range(of: $0)?.lowerBound }
                    return fins.min().map { String(t[..<$0]) } ?? t
                }
            }
            let formes = [nom, nom.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? nom, LienWebNom.encoder(nom)]
            if textes!.contains(where: { t in formes.contains { t.contains($0) } }) {
                gardees.append(i)
                continue
            }
            // La Corbeille du Mac, jamais un effacement ; sans elle (iPhone, iPad), l'image reste.
            if (try? SuppressionDocument.mettreALaCorbeille(fichier)) != nil {
                jetees.append(i)
            } else {
                sansCorbeille.append(i)
            }
        }
        return (jetees, gardees, sansCorbeille)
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

/// Un nom de fichier encodé comme l'écrit une carte (espaces et parenthèses).
enum LienWebNom {
    nonisolated static func encoder(_ s: String) -> String {
        s.replacingOccurrences(of: " ", with: "%20").replacingOccurrences(of: "(", with: "%28").replacingOccurrences(of: ")", with: "%29")
    }
}
