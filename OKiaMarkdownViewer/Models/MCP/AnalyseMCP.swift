import Foundation

/// 1.6 — L'analyse du coffre vue par le serveur MCP (spécification « md Viewer MCP, suivi et
/// déclenchement de l'analyse du coffre », 29/11/2026) : son état dans `mdviewer_vault_info` et dans
/// chaque réponse qui en dépend, `mdviewer_analysis_status`, et `mdviewer_run_analysis`, sous les
/// garde-fous de la section 3.3. Les documents restent en lecture seule : seul l'index de l'analyse
/// s'écrit.
extension OutilsMCPCoffre {

    // MARK: - Les dates

    /// « 2026-11-12T09:41:00+01:00 », à l'heure de l'appareil.
    static func iso(_ d: Date?) -> Any {
        guard let d else { return NSNull() }
        let f = ISO8601DateFormatter()
        f.timeZone = .current
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: d)
    }

    /// « 26 novembre » : les messages du serveur sont en français.
    static func jourEnLettres(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "d MMMM"
        return f.string(from: d)
    }

    static func heure(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }

    // MARK: - Les blocs d'état

    /// Le bloc `analysis` de `mdviewer_vault_info` et de `mdviewer_analysis_status`.
    static func blocAnalyse(_ vault: VaultStore) async -> [String: Any] {
        let analyse = AnalyseCoffre.partage
        let b = await analyse.bilan(vault)
        var r: [String: Any] = [
            "state": analyse.etatPublic(b),
            "last_full_run": iso(analyse.suivi.derniereComplete),
            "last_partial_run": iso(analyse.suivi.dernierePartielle),
            "duration_seconds": analyse.suivi.duree.map { Int($0.rounded()) as Any } ?? NSNull(),
            "analyzer_version": String(AnalyseCoffre.versionAnalyseur),
            "documents_analyzed": b.analyses,
            "documents_pending": b.enAttente.count,
            "documents_removed": b.retires.count,
            "entities": analyse.entites.count,
            "places": analyse.situees.count,
            "auto_mode": ModeAnalyse.courant.nomMCP,
            "can_trigger": analyse.peutEtreLanceeParAssistant(vault),
            "last_error": analyse.suivi.erreur.map { $0 as Any } ?? NSNull(),
        ]
        if let d = analyse.resultatsDu { r["as_of"] = jour(d) }
        // L'analyse couvre aussi les documents analysés hors du coffre (imports, fiches web) : le
        // compte de documents_pending peut dépasser celui du coffre.
        r["documents_in_scope"] = b.perimetre
        r["documents_outside_vault"] = b.horsCoffre
        if b.nonTelecharges > 0 { r["documents_not_downloaded"] = b.nonTelecharges }
        if let t = analyse.travail, t.etat == .enCours {
            r["job_id"] = t.id
            r["progress"] = ["done": t.fait, "total": t.total]
        }
        return r
    }

    /// Le bloc court des réponses qui dépendent de l'analyse (entités, lieux, point de la semaine).
    static func blocCourt(_ vault: VaultStore) async -> [String: Any] {
        let analyse = AnalyseCoffre.partage
        let b = await analyse.bilan(vault)
        return ["state": analyse.etatPublic(b),
                "as_of": analyse.resultatsDu.map { jour($0) as Any } ?? NSNull(),
                "documents_pending": b.enAttente.count]
    }

    /// Pourquoi il n'y a encore aucun résultat (section 2.4).
    static func messageSansResultats(_ vault: VaultStore) async -> String {
        let analyse = AnalyseCoffre.partage
        let b = await analyse.bilan(vault)
        switch analyse.etatPublic(b) {
        case "en_cours":
            let t = analyse.travail
            return "L'analyse est en cours (\(t?.fait ?? 0) documents sur \(t?.total ?? b.enAttente.count)). Les résultats arriveront avec mdviewer_analysis_status."
        case "en_erreur":
            return messageErreur() ?? "La dernière analyse a échoué."
        case "jamais":
            return "L'analyse du coffre n'a pas encore été faite. Elle se lance dans md Viewer (Analyse du coffre), ou avec mdviewer_run_analysis si l'app l'autorise."
        default:
            let quand = analyse.resultatsDu.map { " (du \(jourEnLettres($0)))" } ?? ""
            return "L'analyse du coffre\(quand) n'a trouvé aucune entité."
        }
    }

    /// « La dernière analyse a échoué le 26 novembre : … Les résultats affichés datent du 12 novembre. »
    static func messageErreur() -> String? {
        let analyse = AnalyseCoffre.partage
        guard let e = analyse.suivi.erreur else { return nil }
        var m = "La dernière analyse a échoué"
        if let le = analyse.suivi.erreurLe { m += " le \(jourEnLettres(le))" }
        m += " : \(e.hasSuffix(".") ? String(e.dropLast()) : e)."
        if !analyse.entites.isEmpty, let d = analyse.resultatsDu { m += " Les résultats affichés datent du \(jourEnLettres(d))." }
        return m
    }

    /// Le bloc court, et la note d'erreur s'il y en a une, ajoutés à une réponse.
    static func avecEtat(_ r: inout [String: Any], _ vault: VaultStore) async {
        r["analysis"] = await blocCourt(vault)
        if let e = messageErreur() { r["analysis_note"] = e }
    }

    // MARK: - Les mentions pas encore analysées

    /// Les documents en attente d'analyse qui citent ce nom, d'après leur texte (l'index de la
    /// recherche, sinon le fichier) : la fiche d'une entité n'en sait rien encore.
    static func mentionsNonAnalysees(_ nom: String, _ vault: VaultStore) async -> [[String: Any]] {
        let analyse = AnalyseCoffre.partage
        let b = await analyse.bilan(vault)
        guard !b.enAttente.isEmpty, !nom.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        let parId = Dictionary(vault.reports.map { ($0.id, $0) }, uniquingKeysWith: { x, _ in x })
        let racine = await vault.racineHorsFil()
        let choisis = b.enAttente.prefix(500).filter { !ProtectionAssistants.exclu(id: $0.id) }
        let cles = choisis.map { $0.id.hasPrefix("analyse:") ? $0.id : "coffre:" + $0.id }
        // Les textes que la base locale a gardés (`BaseCoffre`) : le fichier ne se lit pas toujours.
        let gardes = Dictionary(await RechercheCoffre.partage.charger(cles).map { ($0.id, $0.texte) },
                                uniquingKeysWith: { x, _ in x })
        var lus: [(String, String?, URL?)] = []
        for (d, cle) in zip(choisis, cles) {
            var url: URL?
            if d.id.hasPrefix("analyse:") { url = RechercheCoffre.urlAnalyse(d.id) }
            else if let r = parId[d.id], let racine { url = racine.appendingPathComponent(r.subfolder).appendingPathComponent(r.name) }
            lus.append((d.id, gardes[cle], url))
        }
        let trouves = await Task.detached(priority: .utility) { () -> [(String, Int)] in
            let acces = racine?.startAccessingSecurityScopedResource() ?? false
            defer { if acces { racine?.stopAccessingSecurityScopedResource() } }
            var r: [(String, Int)] = []
            for (id, texte, url) in lus {
                // Un document modifié : son texte d'aujourd'hui, pas celui que la recherche a gardé.
                guard let t = url.flatMap({ try? String(contentsOf: $0, encoding: .utf8) }) ?? texte else { continue }
                var n = 0
                var debut = t.startIndex
                while n < 50, let x = t.range(of: nom, options: [.caseInsensitive, .diacriticInsensitive], range: debut..<t.endIndex) {
                    n += 1; debut = x.upperBound
                }
                if n > 0 { r.append((id, n)) }
            }
            return r
        }.value
        return trouves.sorted { $0.1 > $1.1 }.prefix(20).map { ["path": AnalyseCoffre.chemin($0.0), "occurrences": $0.1] }
    }

    // MARK: - mdviewer_analysis_status

    static func statutAnalyse(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        let analyse = AnalyseCoffre.partage
        var r = await blocAnalyse(vault)
        if let id = a["job_id"]?.texteOuNil, !id.isEmpty {
            guard let t = analyse.travail, t.id == id else {
                let derniere = analyse.travail.map { " La dernière analyse porte le job_id « \($0.id) »." } ?? ""
                return MCP.erreurOutil("Aucune analyse ne porte le job_id « \(id) ».\(derniere)")
            }
            r["job_id"] = t.id
            r["job"] = job(t)
            r["started_at"] = iso(t.debut)
            r["progress"] = ["done": t.fait, "total": t.total]
            // L'état du travail suivi : en cours, annulé, en erreur ; terminé, celui du coffre.
            switch t.etat {
            case .enCours: r["state"] = "en_cours"
            case .annulee: r["state"] = "annulée"
            case .erreur: r["state"] = "en_erreur"
            case .terminee: break
            }
        }
        if a["include_pending"]?.booleenOuNil ?? true {
            let b = await analyse.bilan(vault)
            // Les documents d'un dossier exclu ne se nomment pas (1.6, `ProtectionAssistants`).
            let tous = (b.enAttente + b.retires).filter { !ProtectionAssistants.exclu(id: $0.id) }
            let limite = min(max(a["limit"]?.entierOuNil ?? 50, 1), 500)
            let debut = min(max(Int(a["cursor"]?.texteOuNil ?? "") ?? 0, 0), tous.count)
            let page = tous.dropFirst(debut).prefix(limite)
            r["pending"] = page.map { ["path": AnalyseCoffre.chemin($0.id), "reason": $0.raison.rawValue] }
            if debut + page.count < tous.count { r["next_cursor"] = String(debut + page.count) }
        }
        return MCP.contenu(r)
    }

    static func job(_ t: TravailAnalyse) -> [String: Any] {
        var j: [String: Any] = ["id": t.id, "state": t.etat.rawValue, "scope": t.portee, "origin": t.origine.rawValue,
                                "started_at": iso(t.debut), "progress": ["done": t.fait, "total": t.total]]
        if let f = t.fin {
            j["finished_at"] = iso(f)
            j["duration_seconds"] = Int(f.timeIntervalSince(t.debut).rounded())
            j["entities_added"] = t.ajoutees
            j["entities_modified"] = t.modifiees
            j["entities_removed"] = t.retirees
        }
        if let e = t.erreur { j["error"] = e }
        return j
    }

    // MARK: - mdviewer_run_analysis

    static func lancerAnalyse(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        let analyse = AnalyseCoffre.partage
        guard AchatAnalytic.partage.acces else {
            return MCP.erreurOutil("L'option Analytic n'est pas active dans md Viewer : l'analyse du coffre en dépend.")
        }
        guard AnalyseCoffre.assistantAutorise else {
            return MCP.erreurOutil("md Viewer n'autorise pas un assistant à lancer l'analyse du coffre. L'utilisateur l'active dans md Viewer : Réglages › Assistants (MCP) › « Autoriser un assistant à lancer l'analyse ». Sans cela, l'analyse se lance dans md Viewer (Analyse du coffre).")
        }
        guard vault.hasFolder else { return MCP.erreurOutil("Aucun coffre n'est choisi dans md Viewer.") }
        let scope = (a["scope"]?.texteOuNil ?? "pending").lowercased()
        // Une seule analyse à la fois : un second appel rend celle qui tourne, sans en lancer une autre.
        if let t = analyse.travail, t.etat == .enCours {
            var r = reponseLancement(t, documents: t.total)
            r["note"] = "Une analyse tourne déjà (lancée \(t.origine == .assistant ? "par un assistant" : "dans md Viewer")) : c'est elle qui est suivie, aucune autre n'est lancée. Suivre avec mdviewer_analysis_status et ce job_id."
            return MCP.contenu(r)
        }
        if let refus = AnalyseCoffre.refusBatterie { return MCP.erreurOutil(refus) }

        let portee: PorteeAnalyse
        var documents: Int
        switch scope {
        case "pending":
            let b = await analyse.bilan(vault, frais: true)
            if b.enAttente.isEmpty && b.retires.isEmpty {
                let quand = analyse.resultatsDu.map { " (\(jourEnLettres($0)))" } ?? ""
                return MCP.contenu(["state": "à_jour", "scope": "pending", "documents": 0,
                                    "note": "L'analyse est à jour\(quand)."])
            }
            portee = .enAttente
            documents = b.enAttente.count
        case "all":
            if let d = analyse.suivi.dernierToutAssistant, Date().timeIntervalSince(d) < 3600 {
                let suivant = d.addingTimeInterval(3600)
                return MCP.erreurOutil("L'analyse de tout le coffre a déjà été lancée à \(heure(d)) : la prochaine est possible à \(heure(suivant)). scope: pending reste libre, pour les documents en attente.")
            }
            let b = await analyse.bilan(vault, frais: true)
            portee = .tout
            documents = b.analyses + b.enAttente.filter { $0.raison == .nouveau }.count
        case "path":
            guard let p = a["path"]?.texteOuNil, !p.isEmpty else { return MCP.erreurOutil("Avec scope: path, donner « path » (le chemin du document depuis la racine du coffre).") }
            guard let r = resoudre(vault, p) else { return MCP.erreurOutil("« \(p) » n'est pas un document du coffre. Les chemins se lisent dans mdviewer_list_documents ou mdviewer_search.") }
            guard r.downloaded else { return MCP.erreurOutil("« \(p) » est encore dans iCloud, pas téléchargé sur cet appareil : il ne peut pas être analysé.") }
            portee = .documents([r.id], nom: "path")
            documents = 1
        case "folder":
            guard let f = a["folder"]?.texteOuNil, !f.isEmpty else { return MCP.erreurOutil("Avec scope: folder, donner « folder » (un dossier depuis la racine du coffre).") }
            let ids = Set(vault.reports.filter { $0.downloaded && dansDossier($0, f) }.map(\.id))
            guard !ids.isEmpty else { return MCP.erreurOutil("Aucun document téléchargé dans le dossier « \(f) ».") }
            portee = .documents(ids, nom: "folder")
            documents = ids.count
        default:
            return MCP.erreurOutil("« scope » vaut pending, all, path ou folder.")
        }

        guard let t = analyse.lancer(portee, origine: .assistant, vault: vault) else {
            return MCP.erreurOutil("L'analyse n'a pas pu être lancée.")
        }
        if case .tout = portee {
            analyse.suivi.dernierToutAssistant = Date()
            analyse.suivi.ecrire()
        }
        // Attendre la fin, jusqu'à `wait_seconds`.
        let attente = Double(min(max(a["wait_seconds"]?.entierOuNil ?? 0, 0), 60))
        let limite = Date().addingTimeInterval(attente)
        while Date() < limite, analyse.travail?.id == t.id, analyse.travail?.etat == .enCours {
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
        guard let fini = analyse.travail, fini.id == t.id, fini.etat != .enCours else {
            if let total = analyse.travail?.total, total > 0 { documents = total }
            return MCP.contenu(reponseLancement(analyse.travail ?? t, documents: documents))
        }
        var r: [String: Any] = ["job_id": fini.id, "scope": fini.portee, "documents": fini.total, "job": job(fini)]
        switch fini.etat {
        case .terminee: r["state"] = analyse.etatPublic(await analyse.bilan(vault, frais: true))
        case .annulee: r["state"] = "annulée"
        case .erreur: r["state"] = "en_erreur"; r["note"] = messageErreur() ?? ""
        case .enCours: r["state"] = "en_cours"
        }
        r["entities_added"] = fini.ajoutees
        r["entities_modified"] = fini.modifiees
        r["entities_removed"] = fini.retirees
        return MCP.contenu(r)
    }

    private static func reponseLancement(_ t: TravailAnalyse, documents: Int) -> [String: Any] {
        let parDocument = AnalyseCoffre.partage.suivi.secondesParDocument ?? 3
        return ["job_id": t.id, "state": "en_cours", "scope": t.portee, "documents": documents,
                "estimated_seconds": Int((Double(documents) * parDocument).rounded(.up)),
                "note": "Suivre avec mdviewer_analysis_status et ce job_id."]
    }
}
