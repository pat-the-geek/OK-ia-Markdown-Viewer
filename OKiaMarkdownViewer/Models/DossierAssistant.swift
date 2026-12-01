import Foundation

/// 1.6 — « Envoyer à un assistant » (TACHES-1.6.md, point C ; pour tous, sur tous les appareils) :
/// des documents réunis en un seul fichier Markdown, avec le titre, l'emplacement et la date de
/// chacun, sans les images `data:` ni le bloc des annotations, et la taille estimée en mots.
///
/// Le fichier part par la feuille de partage (ChatGPT, Claude, Copilot…) ou se copie : c'est un
/// geste de l'utilisateur, jamais un envoi de md Viewer.
///
/// Les titres de chaque document descendent de deux niveaux (`#` devient `###`) : le dossier garde
/// un seul plan, que md Viewer lui-même affiche en sommaire si on l'y ouvre.
enum DossierAssistant {

    /// Un document à mettre dans le dossier.
    struct Source: Identifiable, Hashable, Sendable {
        enum Origine: Hashable, Sendable {
            /// Le document ouvert : son texte est déjà là.
            case texte(String)
            /// Un document du coffre, par son chemin depuis la racine.
            case coffre(String)
            /// Un document analysé (importé, fiche d'une page web).
            case fichier(URL)
            /// Un appareil relié : un document du Mac, par son identifiant. Sa copie reçue du Mac,
            /// sinon le texte que la base locale en garde (`ClientMac`).
            case mac(String)
        }
        let id: String
        let titre: String
        /// Où il se trouve : son chemin dans le coffre, ou son nom de fichier.
        let lieu: String
        let date: Date
        let origine: Origine
    }

    /// Le dossier prêt : son texte et sa taille.
    struct Resultat: Sendable {
        /// Le titre du dossier : celui du document quand il est seul.
        let titre: String
        let texte: String
        let mots: Int
        let documents: Int
    }

    // MARK: - D'où viennent les documents

    /// Un document d'après son identifiant : celui d'un rapport du coffre (`sous-dossier/nom`, avec
    /// ou sans `coffre:`) ou d'un document analysé (`analyse:chemin`).
    @MainActor static func source(id: String, titre: String?, date: Date?, vault: VaultStore) -> Source? {
        // 1.6, appareil relié : rien ne se lit dans le coffre de l'appareil (Patrick, 1/12/2026 :
        // « comment choisir plusieurs fichiers à envoyer à un agent ??? » — la liste restait vide).
        if ModeCoffre.courant == .client { return sourceDuMac(id: id, titre: titre, date: date) }
        if id.hasPrefix("analyse:") {
            guard let url = RechercheCoffre.urlAnalyse(id) else { return nil }
            let nom = (url.lastPathComponent as NSString).deletingPathExtension
            let modifie = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
            return Source(id: id, titre: titre ?? nom, lieu: tr("Documents analysés") + " · " + url.lastPathComponent,
                          date: date ?? modifie, origine: .fichier(url))
        }
        let rid = id.hasPrefix("coffre:") ? String(id.dropFirst("coffre:".count)) : id
        guard let r = vault.reports.first(where: { $0.id == rid }), r.downloaded,
              !ProtectionAssistants.exclu(r) else { return nil }
        let chemin = r.subfolder.isEmpty ? r.name : r.subfolder + "/" + r.name
        return Source(id: "coffre:" + rid, titre: titre ?? (r.name as NSString).deletingPathExtension,
                      lieu: chemin, date: date ?? r.modified, origine: .coffre(chemin))
    }

    /// Tous les documents du coffre téléchargés sur l'appareil, du plus récent au plus ancien :
    /// le choix dans le coffre.
    @MainActor static func sources(vault: VaultStore) -> [Source] {
        if ModeCoffre.courant == .client {
            return RechercheCoffre.partage.documents.values.sorted { $0.modifie > $1.modifie }
                .compactMap { sourceDuMac(id: $0.id, titre: nil, date: nil) }
        }
        // Les dossiers exclus des assistants ne se proposent pas (1.6, `ProtectionAssistants`).
        return vault.reports.filter { $0.downloaded && !ProtectionAssistants.exclu($0) }.map { r in
            let chemin = r.subfolder.isEmpty ? r.name : r.subfolder + "/" + r.name
            return Source(id: "coffre:" + r.id, titre: (r.name as NSString).deletingPathExtension,
                          lieu: chemin, date: r.modified, origine: .coffre(chemin))
        }
    }

    /// Un document du Mac relié, d'après la liste que le Mac a envoyée (`RechercheCoffre.documents`).
    @MainActor static func sourceDuMac(id: String, titre: String?, date: Date?) -> Source? {
        let cle = id.hasPrefix("coffre:") || id.hasPrefix("analyse:") ? id : "coffre:" + id
        guard let f = RechercheCoffre.partage.documents[cle], !ProtectionAssistants.exclu(id: cle) else { return nil }
        return Source(id: cle, titre: titre ?? f.titre, lieu: lieuDuMac(cle), date: date ?? f.modifie, origine: .mac(cle))
    }

    /// « Clients/2026/a.md », ou « Documents analysés · a.md ».
    @MainActor static func lieuDuMac(_ id: String) -> String {
        if id.hasPrefix("analyse:") {
            return tr("Documents analysés") + " · " + (id as NSString).lastPathComponent
        }
        let brut = id.hasPrefix("coffre:") ? String(id.dropFirst("coffre:".count)) : id
        return brut.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    /// Le document ouvert dans le lecteur. Son emplacement dans le coffre s'il y est, sinon son nom.
    @MainActor static func source(document: MarkdownDocument, titre: String, vault: VaultStore) -> Source {
        var lieu = document.filename
        if let url = document.sourceURL?.standardizedFileURL, let racine = vault.resolveFolder()?.standardizedFileURL {
            let r = racine.path.hasSuffix("/") ? racine.path : racine.path + "/"
            if url.path.hasPrefix(r) { lieu = String(url.path.dropFirst(r.count)) }
        }
        let date = document.sourceURL.flatMap {
            try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        } ?? Date()
        return Source(id: "ouvert:" + document.id.uuidString,
                      titre: titre.isEmpty ? (document.filename as NSString).deletingPathExtension : titre,
                      lieu: lieu, date: date, origine: .texte(document.text))
    }

    // MARK: - Le dossier

    /// Réunit `sources` (dans cet ordre) ; hors du fil principal. `consigne` : une phrase pour
    /// l'assistant en tête du dossier.
    nonisolated static func construire(titre: String, sources: [Source], racine: URL?,
                                       consigne: Bool, langue: String) -> Resultat {
        let t = Textes.pour(langue)
        let dates = DateFormatter()
        dates.locale = Locale(identifier: langue)
        dates.dateStyle = .long
        dates.timeStyle = .none
        let iso = DateFormatter()
        iso.locale = Locale(identifier: "en_US_POSIX")
        iso.dateFormat = "yyyy-MM-dd"

        var corps: [(source: Source, titre: String, texte: String, mots: Int)] = []
        let acces = racine?.startAccessingSecurityScopedResource() ?? false
        defer { if acces { racine?.stopAccessingSecurityScopedResource() } }
        for s in sources {
            guard let brut = lire(s, racine: racine) else { continue }
            let (entete, texte) = OutilsMCPCoffre.separerEntete(AnnotationsIntegrees.sans(brut))
            let propre = sansMarquesInternes(OutilsMCPCoffre.nettoyer(texte, notes: true))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            // Le titre de l'en-tête, sinon le premier titre du document s'il est de premier niveau,
            // sinon le nom du fichier.
            let premier = OutilsMCPCoffre.titres(propre).first.flatMap { $0.niveau == 1 ? $0.titre : nil }
            let titreDoc = entete["titre"] ?? entete["title"] ?? premier ?? s.titre
            corps.append((s, titreDoc, propre, compterMots(propre)))
        }
        // Plusieurs documents : chacun sous son titre de section, son propre premier titre retiré
        // s'il le répète, les autres descendus de deux niveaux. Un seul : tel quel.
        if corps.count > 1 {
            corps = corps.map { c in (c.source, c.titre, descendreTitres(sansPremierTitre(c.texte, si: c.titre)), c.mots) }
        }
        let total = corps.reduce(0) { $0 + $1.mots }
        let titre = corps.count == 1 ? corps[0].titre : titre

        var md = "---\n"
        md += "title: \"\(titre.replacingOccurrences(of: "\"", with: "'"))\"\n"
        md += "created: \(iso.string(from: Date()))\n"
        md += "generator: md Viewer\n"
        md += "documents: \(corps.count)\n"
        md += "words: \(total)\n"
        md += "---\n\n"
        if corps.count > 1 { md += "# \(titre)\n\n" }
        let intro = corps.count == 1 ? t.introUn : t.intro
        md += intro.replacingOccurrences(of: "{N}", with: String(corps.count))
            .replacingOccurrences(of: "{DATE}", with: dates.string(from: Date()))
            .replacingOccurrences(of: "{M}", with: environ(total, langue: langue)) + "\n\n"
        if consigne { md += t.consigne + "\n\n" }
        if corps.count > 1 {
            md += "## \(t.lesDocuments)\n\n"
            for (k, c) in corps.enumerated() {
                md += "\(k + 1). \(c.titre) — `\(c.source.lieu)` — \(dates.string(from: c.source.date))\n"
            }
            md += "\n"
        }
        for (k, c) in corps.enumerated() {
            md += "---\n\n"
            if corps.count > 1 { md += "## \(k + 1). \(c.titre)\n\n" }
            md += "*\(t.source) : `\(c.source.lieu)` · \(dates.string(from: c.source.date)) · "
                + t.mots.replacingOccurrences(of: "{M}", with: environ(c.mots, langue: langue)) + "*\n\n"
            md += c.texte + "\n\n"
        }
        // Courriels, téléphones, IBAN et mots choisis masqués, comme pour le serveur MCP.
        return Resultat(titre: titre, texte: ProtectionAssistants.masquer(md), mots: total, documents: corps.count)
    }

    nonisolated private static func lire(_ s: Source, racine: URL?) -> String? {
        let url: URL
        switch s.origine {
        case .texte(let t): return t
        case .coffre(let chemin):
            guard let racine else { return nil }
            url = racine.appendingPathComponent(chemin)
        case .fichier(let u): url = u
        case .mac(let id):
            // La copie reçue du Mac (« pour lire sans le Mac »), sinon le texte de la base.
            if let u = ClientMac.cheminCache(id), let t = try? String(contentsOf: u, encoding: .utf8) { return t }
            return BaseCoffre.partage.textes([id]).first?.texte
        }
        var texte: String?
        var erreur: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &erreur) { u in
            texte = try? String(contentsOf: u, encoding: .utf8)
        }
        return texte
    }

    /// Les commentaires que l'app pose pour elle-même (diapositive masquée, consigne d'une
    /// conversion, repère de fornews) : pas des notes de l'orateur.
    nonisolated static func sansMarquesInternes(_ texte: String) -> String {
        texte.replacingOccurrences(of: #"<!--\s*(okia:|fornews:|consigne:\d)[^>]*?-->\n?"#, with: "",
                                   options: .regularExpression)
    }

    /// Le premier titre du document, s'il ouvre le texte et répète `titre`.
    nonisolated static func sansPremierTitre(_ texte: String, si titre: String) -> String {
        let fin = texte.firstIndex(of: "\n") ?? texte.endIndex
        let ligne = texte[..<fin]
        guard ligne.hasPrefix("#") else { return texte }
        let sansDieses = ligne.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)
        let plier: (String) -> String = { $0.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
        guard plier(sansDieses) == plier(titre) else { return texte }
        return String(texte[fin...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// `#` devient `###`, jusqu'à `######`, hors des blocs de code.
    nonisolated static func descendreTitres(_ texte: String) -> String {
        var dansBloc = false
        return texte.components(separatedBy: "\n").map { ligne -> String in
            let l = ligne.trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("```") || l.hasPrefix("~~~") { dansBloc.toggle(); return ligne }
            guard !dansBloc, ligne.hasPrefix("#") else { return ligne }
            let n = ligne.prefix(while: { $0 == "#" }).count
            guard n <= 6, ligne.dropFirst(n).first == " " else { return ligne }
            return String(repeating: "#", count: min(n + 2, 6)) + ligne.dropFirst(n)
        }.joined(separator: "\n")
    }

    /// Les mots, comme les compte le système (le japonais et le chinois compris).
    nonisolated static func compterMots(_ texte: String) -> Int {
        var n = 0
        texte.enumerateSubstrings(in: texte.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in n += 1 }
        return n
    }

    /// « 4 200 » : à la centaine près au-delà de mille, à la dizaine près en dessous.
    nonisolated static func environ(_ n: Int, langue: String) -> String {
        let arrondi = n >= 1000 ? (n + 50) / 100 * 100 : n >= 100 ? (n + 5) / 10 * 10 : n
        let f = NumberFormatter()
        f.locale = Locale(identifier: langue)
        f.numberStyle = .decimal
        return f.string(from: NSNumber(value: arrondi)) ?? String(arrondi)
    }

    /// Un nom de fichier sûr pour le dossier.
    nonisolated static func nomDeFichier(_ titre: String) -> String {
        let interdits = CharacterSet(charactersIn: "/\\:?%*|\"<>\n\r\t")
        let propre = titre.components(separatedBy: interdits).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        return String((propre.isEmpty ? "md Viewer" : propre).prefix(80)) + ".md"
    }
}
