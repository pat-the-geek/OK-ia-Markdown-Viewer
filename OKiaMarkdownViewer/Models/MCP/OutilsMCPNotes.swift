import Foundation

/// 1.7 — Les notes pour l'assistant (Patrick, 13/12/2026, après l'analyse des concurrents : Twain MD
/// ancre des commentaires dans le texte pour répondre à l'agent). L'utilisateur pose une note sur
/// un passage, avec l'outil « Note pour l'assistant » du mode Annoter (`Annotation.note`) ;
/// l'assistant la lit (`mdviewer_list_notes`), fait la retouche, puis la marque traitée avec une
/// courte réponse (`mdviewer_resolve_note`). L'utilisateur voit la note passer au vert, et lit la
/// réponse en la touchant.
///
/// Les notes se lisent dans le fichier lui-même (le bloc des annotations, `AnnotationsIntegrees`) :
/// lui seul les garde quand l'assistant a déjà réécrit le texte — la clé des annotations locales,
/// faite du contenu, a alors changé. Les annotations locales du Mac complètent, pour un fichier où
/// l'app n'a pas pu écrire.
extension OutilsMCPCoffre {

    static let outilsNotes: [MCP.Outil] = [
        MCP.Outil("mdviewer_list_notes", "Les notes pour l'assistant",
                  "Les notes que l'utilisateur a posées pour l'assistant sur des passages de ses documents (« raccourcis ce paragraphe », « vérifie ce chiffre », « ajoute une source ») : le document, le passage visé (`passage`), la note, et son état — open (à traiter, par défaut), done (traitée) ou all. Pour chaque note à traiter : faire ce qu'elle demande, sur ce passage (mdviewer_update_document, ou les outils mdviewer_editor_* si le document est ouvert dans l'éditeur), puis mdviewer_resolve_note. Ne modifie rien.",
                  proprietes: ["path": .texte("Ne garder que ce document (chemin depuis la racine du coffre)."),
                               "folder": .texte("Ne garder que ce dossier."),
                               "status": .texte("open (à traiter, par défaut), done (traitées) ou all."),
                               "limit": .entier("Nombre de notes par page.", defaut: 50),
                               "cursor": .texte("La suite d'une page précédente (`next_cursor`).")]),
        MCP.Outil("mdviewer_resolve_note", "Marquer une note traitée",
                  "Marque une note pour l'assistant comme traitée, une fois ce qu'elle demande fait (ou s'il n'y a rien à faire), si md Viewer l'autorise (can_edit_documents dans mdviewer_vault_info). `reply` : une ou deux phrases, dans la langue de l'utilisateur, qu'il lit en touchant la note dans md Viewer — ce qui a été fait, ou pourquoi rien ne l'a été. La note reste sur son passage, en vert, avec l'avant (en rouge) et l'après (en vert) quand le passage a été réécrit : md Viewer les retrouve dans les révisions, ou `new_passage` les donne. Le texte du document ne change pas. `status: open` la rouvre.",
                  proprietes: ["path": .texte("Le chemin du document."),
                               "id": .texte("L'identifiant de la note (mdviewer_list_notes)."),
                               "reply": .texte("La réponse à l'utilisateur, en une ou deux phrases."),
                               "new_passage": .texte("Facultatif : le texte qui remplace maintenant le passage visé, s'il a été réécrit. Sans lui, md Viewer le retrouve dans les révisions du document."),
                               "status": .texte("done (par défaut) ou open.")],
                  requis: ["path", "id", "reply"], ecrit: true, idempotent: true),
    ]

    static let nomsNotes: Set<String> = ["mdviewer_resolve_note"]

    // MARK: - Lire les notes

    static func listerNotes(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        var rapports = vault.reports.filter { $0.downloaded && dansDossier($0, a["folder"]?.texteOuNil) && !ProtectionAssistants.exclu($0) }
        if let p = a["path"]?.texteOuNil {
            guard let r = resoudre(vault, p), r.downloaded else { return introuvable(vault, p) }
            rapports = [r]
        }
        guard let racine = await vault.racineHorsFil() else {
            return MCP.contenu(["notes": [] as [Any], "note": "Aucun coffre n'est choisi dans md Viewer."])
        }
        let statut = (a["status"]?.texteOuNil ?? "open").lowercased()
        guard ["open", "done", "all"].contains(statut) else {
            return MCP.erreurOutil("`status` : open, done ou all.")
        }
        let chemins = rapports.map { (chemin($0), $0.modified.timeIntervalSince1970) }
        let toutes = await Task.detached(priority: .userInitiated) { NotesDuCoffre.lire(racine: racine, documents: chemins) }.value
        let choisies = toutes.filter { n in
            statut == "all" || (statut == "open" ? n.annotation.traitee == nil : n.annotation.traitee != nil)
        }
        let limite = min(max(a["limit"]?.entierOuNil ?? 50, 1), 200)
        let debut = min(max(Int(a["cursor"]?.texteOuNil ?? "") ?? 0, 0), choisies.count)
        let page = Array(choisies[debut..<min(debut + limite, choisies.count)])
        var titres: [String: String] = [:]
        for c in Set(page.map(\.chemin)) {
            if let r = resoudre(vault, c) { titres[c] = await titre(r, racine: racine) }
        }
        let iso = ISO8601DateFormatter()
        let lignes: [[String: Any]] = page.map { n in
            let a = n.annotation
            var d: [String: Any] = ["path": n.chemin, "title": titres[n.chemin] ?? (n.chemin as NSString).lastPathComponent,
                                    "id": a.id, "note": a.note ?? "", "status": a.traitee == nil ? "open" : "done",
                                    "date": iso.string(from: a.date)]
            let passage = a.ancre.exact.trimmingCharacters(in: .whitespacesAndNewlines)
            if !passage.isEmpty { d["passage"] = String(passage.prefix(2000)) }
            if let t = a.traitee { d["resolved_at"] = iso.string(from: t) }
            if let q = a.traiteePar { d["resolved_by"] = q }
            if let r = a.reponse { d["reply"] = r }
            if let v = a.avant { d["before"] = String(v.prefix(2000)) }
            if let v = a.apres { d["after"] = String(v.prefix(2000)) }
            return d
        }
        var r: [String: Any] = ["notes": lignes, "total": choisies.count]
        if debut + page.count < choisies.count { r["next_cursor"] = String(debut + page.count) }
        if choisies.isEmpty {
            r["note"] = statut == "open" ? "Aucune note à traiter dans ces documents."
                                         : "Aucune note pour l'assistant dans ces documents."
        }
        return MCP.contenu(r)
    }

    // MARK: - Marquer une note traitée

    static func resoudreNote(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        guard modificationAutorisee else { return (MCP.erreurOutil(lectureSeule ? refusLectureSeule : refusModification), nil) }
        let brut = a["path"]?.texteOuNil ?? ""
        guard let r = resoudre(vault, brut), r.downloaded, let racine = await vault.racineHorsFil() else {
            return (introuvable(vault, brut), nil)
        }
        guard let id = a["id"]?.texteOuNil, !id.isEmpty else { return (MCP.erreurOutil("Paramètre « id » manquant."), nil) }
        let reponse = (a["reply"]?.texteOuNil ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rouvrir = (a["status"]?.texteOuNil ?? "done").lowercased() == "open"
        guard rouvrir || !reponse.isEmpty else {
            return (MCP.erreurOutil("Paramètre « reply » manquant : une ou deux phrases pour l'utilisateur."), nil)
        }
        let c = chemin(r)
        let qui = AuteurEcriture.nom
        let nouveau = a["new_passage"]?.texteOuNil
        let resultat = await Task.detached(priority: .userInitiated) {
            NotesDuCoffre.marquer(racine: racine, chemin: c, id: id, traitee: !rouvrir,
                                  par: qui, reponse: String(reponse.prefix(1000)), nouveau: nouveau)
        }.value
        switch resultat {
        case .failure(let e): return (MCP.erreurOutil(e.message), nil)
        case .success(let fait):
            // Les annotations locales du Mac suivent le fichier, et un lecteur ouvert sur ce document
            // les relit (la note y change de couleur).
            await MainActor.run { NotesDuCoffre.suivre(fait) }
            relireLeCoffre(vault)
            return (MCP.contenu(["path": c, "id": id, "status": rouvrir ? "open" : "done",
                                 "note": rouvrir ? "La note est de nouveau à traiter."
                                                 : "Note marquée traitée : l'utilisateur la voit en vert, et lit la réponse en la touchant."]), c)
        }
    }
}

/// Les notes pour l'assistant des documents du coffre, lues dans leurs fichiers.
enum NotesDuCoffre {

    struct Trouvee: Sendable {
        let chemin: String
        let annotation: Annotation
    }

    /// Les notes de ces documents (chemin depuis la racine, date de modification), document par
    /// document dans l'ordre donné, chacune dans l'ordre où elle a été posée. Hors du fil principal.
    nonisolated static func lire(racine: URL, documents: [(String, Double)]) -> [Trouvee] {
        let acces = racine.startAccessingSecurityScopedResource()
        defer { if acces { racine.stopAccessingSecurityScopedResource() } }
        // Les annotations locales, par clé de document : une note que le fichier n'a pas pu recevoir.
        let locales = Dictionary(AnnotationsStore.toutes().map { ($0.cle, $0.annotations) }, uniquingKeysWith: { a, _ in a })
        var trouvees: [Trouvee] = []
        for (chemin, modifie) in documents {
            guard let lu = cache.lire(racine.appendingPathComponent(chemin), modifie: modifie) else { continue }
            var parId: [String: Annotation] = [:]
            for n in (locales[lu.cle] ?? []) where n.estNote { parId[n.id] = n }
            // Le fichier l'emporte : c'est lui que l'assistant a marqué.
            for n in lu.notes { parId[n.id] = n }
            for n in parId.values.sorted(by: { $0.date < $1.date }) {
                trouvees.append(Trouvee(chemin: chemin, annotation: n))
            }
        }
        return trouvees
    }

    /// Ce qu'une note marquée a changé : de quoi mettre à jour les annotations locales.
    struct Marquee: Sendable {
        let url: URL
        let texte: String
    }

    /// Marque la note `id` du fichier, traitée ou de nouveau à traiter. Hors du fil principal.
    nonisolated static func marquer(racine: URL, chemin: String, id: String, traitee: Bool,
                                    par qui: String?, reponse: String, nouveau: String? = nil) -> Result<Marquee, OutilsMCPCoffre.Refus> {
        let acces = racine.startAccessingSecurityScopedResource()
        defer { if acces { racine.stopAccessingSecurityScopedResource() } }
        let url = racine.appendingPathComponent(chemin)
        var resultat: Result<Marquee, OutilsMCPCoffre.Refus> = .failure(.init(message: "Le document ne se lit pas."))
        var erreur: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &erreur) { cible in
            guard let donnees = try? Data(contentsOf: cible), let texte = String(data: donnees, encoding: .utf8) else { return }
            guard var bloc = AnnotationsIntegrees.separer(texte).bloc,
                  let i = bloc.annotations.firstIndex(where: { $0.id == id && $0.estNote }) else {
                resultat = .failure(.init(message: "Aucune note « \(id) » dans ce document. Les notes et leurs identifiants se lisent avec mdviewer_list_notes."))
                return
            }
            let maintenant = Date()
            if traitee {
                bloc.annotations[i].traitee = maintenant
                bloc.annotations[i].traiteePar = qui
                bloc.annotations[i].reponse = reponse
                // L'avant et l'après, et la note rattachée au passage réécrit.
                let corps = AnnotationsIntegrees.separer(texte).texte
                if let (avant, apres) = avantApres(bloc.annotations[i], texte: texte, corps: corps, nouveau: nouveau) {
                    bloc.annotations[i].avant = avant
                    bloc.annotations[i].apres = apres
                    if let ancre = reancrer(bloc.annotations[i].ancre, apres: apres, corps: corps) {
                        bloc.annotations[i].ancre = ancre
                    }
                }
            } else {
                bloc.annotations[i].traitee = nil
                bloc.annotations[i].traiteePar = nil
                bloc.annotations[i].reponse = reponse.isEmpty ? nil : reponse
                bloc.annotations[i].avant = nil
                bloc.annotations[i].apres = nil
            }
            bloc.ecrit = maintenant
            guard let nouveau = AnnotationsIntegrees.remplacer(texte, par: bloc) else { return }
            do { try nouveau.write(to: cible, atomically: true, encoding: .utf8) } catch {
                resultat = .failure(.init(message: "Le document n'a pas pu être écrit : \(error.localizedDescription)"))
                return
            }
            resultat = .success(Marquee(url: url, texte: nouveau))
        }
        if let erreur { return .failure(.init(message: "Le document n'a pas pu être écrit : \(erreur.localizedDescription)")) }
        return resultat
    }

    /// L'avant et l'après d'une note traitée : le passage donné par l'assistant (`new_passage`), ou
    /// la dernière révision faite depuis la note dont le passage d'avant touche le passage visé.
    /// nil quand le passage n'a pas été réécrit.
    nonisolated static func avantApres(_ n: Annotation, texte: String, corps: String, nouveau: String?) -> (String, String)? {
        let vise = n.ancre.exact.trimmingCharacters(in: .whitespacesAndNewlines)
        if let nouveau, !nouveau.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // L'avant : la révision qui a écrit ce passage, sinon le passage visé.
            let r = RevisionsDocument.lire(texte)?.revisions.last { r in
                r.fin >= n.date && (r.apres.map { $0.contains(nouveau) || nouveau.contains($0) } ?? false)
            }
            return (r?.avant ?? vise, nouveau)
        }
        guard !vise.isEmpty, let journal = RevisionsDocument.lire(texte) else { return nil }
        let r = journal.revisions.filter { $0.fin >= n.date && $0.annule == nil }.last { r in
            guard let avant = r.avant, let apres = r.apres, avant != apres else { return false }
            return avant.contains(vise) || vise.contains(avant.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        guard let r, let avant = r.avant, let apres = r.apres else { return nil }
        return (avant, apres)
    }

    /// Le passage visé a disparu du texte : la note se rattache au passage écrit à sa place.
    nonisolated static func reancrer(_ ancre: AncreAnnotation, apres: String, corps: String) -> AncreAnnotation? {
        let vise = ancre.exact.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !corps.contains(vise) else { return nil }
        // Le texte d'après sans sa mise en forme Markdown la plus courante, sur une ligne, et pas plus
        // long qu'un passage qu'on surligne.
        var t = apres.replacingOccurrences(of: #"[*_`#>]+"#, with: "", options: .regularExpression)
        t = t.split(whereSeparator: \.isNewline).first.map(String.init) ?? t
        t = t.trimmingCharacters(in: .whitespaces)
        if t.count > 300 { t = String(t.prefix(300)) }
        guard !t.isEmpty else { return nil }
        return AncreAnnotation(exact: t, prefix: "", suffix: "")
    }

    /// Les annotations locales du document reprennent celles du fichier (traces PencilKit gardées,
    /// `AnnotationsStore.lire`), et un lecteur ouvert sur lui les relit.
    @MainActor
    static func suivre(_ m: Marquee) {
        let (texte, bloc) = AnnotationsIntegrees.separer(m.texte)
        let document = MarkdownDocument(filename: m.url.lastPathComponent, text: texte, sourceURL: m.url, integrees: bloc)
        let identite = IdentiteDocument(document)
        _ = AnnotationsStore.lire(identite, document: document)
        NotificationCenter.default.post(name: SynchroICloud.recu, object: nil,
                                        userInfo: ["genre": SynchroICloud.Genre.annotations.rawValue, "nom": identite.cle])
    }

    // MARK: - Les notes de chaque fichier, gardées tant qu'il ne change pas

    nonisolated private static let cache = CacheNotes()

    private final class CacheNotes: @unchecked Sendable {
        struct Lu { let cle: String; let notes: [Annotation] }
        private let verrou = NSLock()
        private var gardes: [String: (modifie: Double, lu: Lu)] = [:]

        /// La clé des annotations du fichier, et ses notes pour l'assistant. Un fichier de plus de
        /// 40 Mo n'est pas lu : ce n'est pas un document qu'on annote.
        func lire(_ url: URL, modifie: Double) -> Lu? {
            verrou.lock()
            let g = gardes[url.path]
            verrou.unlock()
            if let g, g.modifie == modifie { return g.lu }
            let taille = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            guard taille <= 40_000_000 else { return nil }
            var octets: Data?
            var erreur: NSError?
            NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &erreur) { u in
                octets = try? Data(contentsOf: u)
            }
            guard let octets else { return nil }
            let texte = MarkdownLoader.decode(octets)
            let notes = texte.contains(AnnotationsIntegrees.entete)
                ? (AnnotationsIntegrees.separer(texte).bloc?.annotations.filter(\.estNote) ?? []) : []
            let lu = Lu(cle: IdentiteDocument.cle(fichier: url, octets: octets), notes: notes)
            verrou.lock()
            gardes[url.path] = (modifie, lu)
            verrou.unlock()
            return lu
        }
    }
}
