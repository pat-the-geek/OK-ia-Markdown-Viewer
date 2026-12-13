import Foundation
import WebKit

/// 1.7 (TACHES-1.7.md, point 1 sexies) — Insérer dans un document du coffre, par un assistant :
/// du Markdown (`mdviewer_insert_markdown`) ou un diagramme Mermaid (`mdviewer_insert_mermaid`).
///
/// Patrick, 13/11/2026 : « il y aura une fonction MCP pour insérer dans le document du code
/// Markdown et des diagrammes mermaid ». Les deux commandes les plus courantes d'une séance où
/// l'on construit un document avec Claude. Le texte est vérifié avant d'entrer, et un diagramme
/// est validé par Mermaid lui-même : en cas d'erreur, rien n'est écrit, et l'assistant reçoit le
/// message de Mermaid pour corriger. Jamais un bloc cassé dans le document.
///
/// Même interrupteur que la modification (« Autoriser un assistant à modifier et supprimer des
/// documents »), même chemin d'écriture (`ecrireDocument`) : le texte d'avant dans l'historique des
/// versions, les annotations gardées, l'opération au journal.
extension OutilsMCPCoffre {

    static let outilsInsertion: [MCP.Outil] = [
        MCP.Outil("mdviewer_insert_markdown", "Insérer du Markdown dans un document",
                  "Insère du Markdown écrit par l'assistant (paragraphes, titres, listes, tableaux, citations, liens, blocs ```mermaid) dans un document du coffre, sans toucher au reste, si md Viewer l'autorise (can_edit_documents dans mdviewer_vault_info). Où : `after_section` (le titre d'une section, ou son numéro dans mdviewer_get_outline : à la fin de la section, sous-sections comprises), `after_text` (un passage exact et unique : après le paragraphe qui le contient), ou `position` start (sous le titre du document) ou end (par défaut). Vérifié avant d'entrer : pas d'en-tête YAML, pas de bloc d'annotations, ni <script>, ni attribut on…=, ni lien javascript: ; chaque bloc ```mermaid est validé par Mermaid. Refusé avec la raison, rien n'est écrit. Pour construire un document long, insérer section par section. Rend le nouvel `etag`.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "markdown": .texte("Le Markdown à insérer."),
                               "after_section": .texte("Insérer à la fin de cette section (titre ou numéro)."),
                               "after_text": .texte("Ou après le paragraphe qui contient ce passage exact."),
                               "position": .texte("Ou start (sous le titre du document) ou end (par défaut)."),
                               "etag": .texte("Facultatif : l'`etag` rendu par mdviewer_get_document ; refusé si le document a changé depuis."),
                               "reason": .texte(raisonDescription)],
                  requis: ["path", "markdown"], ecrit: true, idempotent: false),
        MCP.Outil("mdviewer_insert_mermaid", "Insérer un diagramme Mermaid dans un document",
                  "Insère un diagramme Mermaid écrit par l'assistant (organigramme, séquence, Gantt, frise, carte mentale, xychart, pie, quadrantChart, sankey…) dans un document du coffre, en bloc ```mermaid, si md Viewer l'autorise (can_edit_documents dans mdviewer_vault_info). Le code est validé par Mermaid avant d'entrer, avec les réparations du lecteur de md Viewer (étiquettes de xychart sans guillemets, noms accentués d'un sankey). En cas d'erreur, rien n'est écrit et l'outil rend le message de Mermaid : corriger et renvoyer. Où : comme mdviewer_insert_markdown (`after_section`, `after_text`, `position`). Les chiffres d'un diagramme doivent venir d'une source que l'assistant cite. Rend le nouvel `etag`.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "code": .texte("Le code Mermaid, sans les ``` (ils sont ajoutés)."),
                               "caption": .texte("Facultatif : une légende sous le diagramme, en italique."),
                               "after_section": .texte("Insérer à la fin de cette section (titre ou numéro)."),
                               "after_text": .texte("Ou après le paragraphe qui contient ce passage exact."),
                               "position": .texte("Ou start (sous le titre du document) ou end (par défaut)."),
                               "etag": .texte("Facultatif : l'`etag` rendu par mdviewer_get_document."),
                               "reason": .texte(raisonDescription)],
                  requis: ["path", "code"], ecrit: true, idempotent: false),
    ]

    static let nomsInsertion: Set<String> = ["mdviewer_insert_markdown", "mdviewer_insert_mermaid"]

    /// Où insérer, tel que l'assistant l'a dit.
    struct Emplacement: Sendable {
        var apresSection: String?
        var apresTexte: String?
        var auDebut = false
    }

    // MARK: - Les outils

    static func insererMarkdown(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        let markdown = a["markdown"]?.texteOuNil ?? ""
        guard !markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return (MCP.erreurOutil("Paramètre « markdown » manquant."), nil)
        }
        if let refus = refusMarkdown(markdown) { return (MCP.erreurOutil(refus), nil) }
        // Les diagrammes du texte, validés un par un : un seul cassé, rien n'entre.
        for (k, code) in blocsMermaid(markdown).enumerated() {
            if let e = await ValidationMermaid.erreur(code) {
                return (MCP.erreurOutil("Le diagramme Mermaid n° \(k + 1) du texte ne se dessine pas : rien n'a été écrit.\n\(e)"), nil)
            }
        }
        return await inserer(vault, a, bloc: markdown, sorte: "markdown")
    }

    static func insererMermaid(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        var code = (a["code"]?.texteOuNil ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        // Un assistant qui envoie le bloc entier, ``` compris : on garde l'intérieur.
        if code.hasPrefix("```") {
            var lignes = code.components(separatedBy: "\n")
            lignes.removeFirst()
            if lignes.last?.trimmingCharacters(in: .whitespaces).hasPrefix("```") == true { lignes.removeLast() }
            code = lignes.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !code.isEmpty else { return (MCP.erreurOutil("Paramètre « code » manquant."), nil) }
        guard !code.contains("```") else { return (MCP.erreurOutil("Le code Mermaid contient ``` : un seul diagramme, sans bloc dans le bloc."), nil) }
        guard code.utf8.count <= 200_000 else { return (MCP.erreurOutil("Le diagramme dépasse 200 Ko : il n'a pas été inséré."), nil) }
        if let refus = refusMarkdown(code) { return (MCP.erreurOutil(refus), nil) }
        switch await ValidationMermaid.verifier(code) {
        case .refus(let e):
            return (MCP.erreurOutil("Mermaid refuse ce diagramme : rien n'a été écrit. Corriger le code et renvoyer.\n\(e)"), nil)
        case .bon(let repare):
            code = repare
        }
        var bloc = "```mermaid\n" + code + "\n```"
        if let legende = a["caption"]?.texteOuNil?.trimmingCharacters(in: .whitespacesAndNewlines), !legende.isEmpty {
            let uneLigne = legende.components(separatedBy: .newlines).joined(separator: " ")
                .replacingOccurrences(of: "*", with: "\\*")
            bloc += "\n\n*" + uneLigne + "*"
        }
        return await inserer(vault, a, bloc: bloc, sorte: "mermaid")
    }

    /// Le chemin commun : autorisation, document, emplacement, écriture.
    static func inserer(_ vault: VaultStore, _ a: [String: MCP.Valeur], bloc: String, sorte: String,
                        plus: [String: Any] = [:]) async -> (Data, String?) {
        guard modificationAutorisee else { return (MCP.erreurOutil(lectureSeule ? refusLectureSeule : refusModification), nil) }
        let brut = a["path"]?.texteOuNil ?? ""
        guard let r = resoudre(vault, brut), r.downloaded, let racine = await vault.racineHorsFil() else {
            return (introuvable(vault, brut), nil)
        }
        let c = chemin(r)
        let section = a["after_section"]?.texteOuNil ?? a["after_section"]?.entierOuNil.map(String.init)
        let passage = a["after_text"]?.texteOuNil
        let position = (a["position"]?.texteOuNil ?? "end").lowercased()
        if section?.isEmpty == false && passage?.isEmpty == false {
            return (MCP.erreurOutil("Donner soit `after_section`, soit `after_text`, pas les deux."), nil)
        }
        guard ["start", "end"].contains(position) else {
            return (MCP.erreurOutil("`position` vaut start ou end."), nil)
        }
        let ou = Emplacement(apresSection: section.flatMap { $0.isEmpty ? nil : $0 },
                             apresTexte: passage.flatMap { $0.isEmpty ? nil : $0 },
                             auDebut: position == "start")
        let etag = a["etag"]?.texteOuNil.flatMap { $0.isEmpty ? nil : $0 }
        let ajout = bloc
        let plafond = tailleMaxAjout
        let revision = RevisionsDocument.Nouvelle(qui: .assistant, nom: AuteurEcriture.nom, geste: .ajout,
                                                  raison: a["reason"]?.texteOuNil, passages: true)
        let r2 = await ecrireDocument(racine: racine, chemin: c, etag: etag, revision: revision) { actuel in
            guard actuel.utf8.count + ajout.utf8.count <= plafond else {
                return .failure(Refus(message: "Le document dépasserait 5 Mo : rien n'a été inséré."))
            }
            return placer(ajout, dans: actuel, ou: ou).map { $0.texte }
        }
        switch r2 {
        case .failure(let e): return (MCP.erreurOutil(e.message), nil)
        case .success(var res):
            relireLeCoffre(vault)
            res["uri"] = uri(c)
            res["inserted"] = sorte
            res["note"] = "Inséré. Le texte d'avant est dans l'historique des versions de md Viewer ; le reste du document n'a pas changé."
            for (k, v) in plus { res[k] = v }
            return (MCP.contenu(res), c)
        }
    }

    // MARK: - Vérifier le texte

    /// Ce qui n'entre pas dans un document par un assistant, avec la raison ; nil si rien.
    nonisolated static func refusMarkdown(_ t: String) -> String? {
        if t.contains(AnnotationsIntegrees.entete) {
            return "Le texte contient un bloc d'annotations de md Viewer (<!-- md-viewer-annotations) : il est réservé à l'app. Rien n'a été écrit."
        }
        let debut = t.drop(while: { $0 == "\n" || $0 == "\r" || $0 == " " })
        if debut.hasPrefix("---\n") || debut.hasPrefix("---\r\n"),
           debut.dropFirst(4).contains("\n---") {
            return "Le texte commence par un en-tête YAML : un en-tête ne s'insère pas au milieu d'un document. Rien n'a été écrit."
        }
        let motifs: [(String, String)] = [
            (#"<\s*script\b"#, "<script>"),
            (#"<\s*iframe\b"#, "<iframe>"),
            (#"<[A-Za-z][^>]*\son[A-Za-z]+\s*="#, "un attribut on…="),
            (#"javascript\s*:"#, "un lien javascript:"),
        ]
        for (motif, nom) in motifs where t.range(of: motif, options: [.regularExpression, .caseInsensitive]) != nil {
            return "Le texte contient \(nom) : md Viewer ne l'accepte pas d'un assistant. Rien n'a été écrit."
        }
        return nil
    }

    /// Les blocs ```mermaid d'un texte Markdown.
    nonisolated static func blocsMermaid(_ t: String) -> [String] {
        var blocs: [String] = []
        var courant: [Substring]?
        for ligne in t.split(separator: "\n", omittingEmptySubsequences: false) {
            let l = ligne.trimmingCharacters(in: .whitespaces)
            if courant == nil, l.lowercased().hasPrefix("```mermaid") { courant = []; continue }
            if courant != nil, l.hasPrefix("```") { blocs.append(courant!.joined(separator: "\n")); courant = nil; continue }
            courant?.append(ligne)
        }
        return blocs
    }

    // MARK: - Où insérer

    /// Le texte avec le bloc inséré à l'emplacement demandé, et le numéro de la ligne où il
    /// commence ; ou le refus. Le reste du texte n'est pas touché, à part les lignes vides
    /// autour du bloc.
    /// Où commence le bloc des définitions de référence de la fin du texte (lignes « [x]: … » et
    /// lignes vides entre elles) ; la fin du texte s'il n'y en a pas.
    nonisolated static func debutDesDefinitions(_ corps: String) -> String.Index {
        let re = try! NSRegularExpression(pattern: #"^ {0,3}\[[^\]\n]+\]:[ \t]*\S"#)
        var i = corps.endIndex, debut = corps.endIndex, definitions = 0
        while i > corps.startIndex {
            let debutLigne = corps[..<i].lastIndex(of: "\n").map { corps.index(after: $0) } ?? corps.startIndex
            let ligne = String(corps[debutLigne..<i])
            if ligne.trimmingCharacters(in: .whitespaces).isEmpty {
            } else if re.firstMatch(in: ligne, range: NSRange(ligne.startIndex..., in: ligne)) != nil {
                definitions += 1; debut = debutLigne
            } else { break }
            if debutLigne == corps.startIndex { break }
            i = corps.index(before: debutLigne)
        }
        return definitions > 0 ? debut : corps.endIndex
    }

    nonisolated static func placer(_ bloc: String, dans texte: String, ou: Emplacement) -> Result<(texte: String, ligne: Int), Refus> {
        let corps = OutilsMCPCoffre.separerEntete(texte).corps
        let entete = String(texte.prefix(texte.count - corps.count))
        var point: String.Index
        if let s = ou.apresSection {
            let t = OutilsMCPCoffre.titres(corps)
            func plier(_ x: String) -> String { x.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
            let k: Int? = Int(s).flatMap { $0 >= 1 && $0 <= t.count ? $0 - 1 : nil }
                ?? t.firstIndex { plier($0.titre) == plier(s) }
                ?? t.firstIndex { plier($0.titre).contains(plier(s)) }
            guard let k else {
                return .failure(Refus(message: "Section « \(s) » introuvable : rien n'a été écrit. Le plan se lit avec mdviewer_get_outline."))
            }
            point = t[(k + 1)...].first { $0.niveau <= t[k].niveau }?.debut ?? corps.endIndex
        } else if let p = ou.apresTexte {
            let n = corps.components(separatedBy: p).count - 1
            guard n == 1, let r = corps.range(of: p) else {
                return .failure(Refus(message: n == 0
                    ? "`after_text` ne se trouve pas dans le document (il doit être exact) : rien n'a été écrit."
                    : "`after_text` se trouve \(n) fois dans le document : l'allonger pour qu'il soit unique. Rien n'a été écrit."))
            }
            // Après le paragraphe qui contient la fin du passage : jusqu'à la ligne vide suivante.
            point = corps.range(of: "\n\n", range: r.upperBound..<corps.endIndex).map { corps.index(after: $0.lowerBound) }
                ?? corps.endIndex
        } else if ou.auDebut {
            // Sous le titre du document, s'il ouvre le texte ; sinon tout en haut, sous l'en-tête.
            var i = corps.startIndex
            while i < corps.endIndex, corps[i] == "\n" || corps[i] == "\r" { i = corps.index(after: i) }
            if corps[i...].hasPrefix("# ") {
                point = corps[i...].firstIndex(of: "\n").map { corps.index(after: $0) } ?? corps.endIndex
            } else {
                point = corps.startIndex
            }
        } else {
            point = corps.endIndex
        }
        // Les définitions d'images de la fin (« [illustration-1]: data:… », celles des imports)
        // restent la fin : ce qui s'ajoute au bout du texte passe avant elles.
        let finDuTexte = debutDesDefinitions(corps)
        if point > finDuTexte { point = finDuTexte }
        let avant = String(corps[..<point]).replacingOccurrences(of: #"[ \t\r\n]+$"#, with: "", options: .regularExpression)
        let apres = String(corps[point...]).replacingOccurrences(of: #"^[\r\n]+"#, with: "", options: .regularExpression)
        let propre = bloc.trimmingCharacters(in: .newlines)
        var nouveau = avant.isEmpty ? "" : avant + "\n\n"
        let ligne = (entete + nouveau).components(separatedBy: "\n").count
        nouveau += propre + "\n"
        if !apres.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { nouveau += "\n" + apres }
        if !nouveau.hasSuffix("\n") { nouveau += "\n" }
        return .success((entete + nouveau, ligne))
    }
}

/// Le code Mermaid validé par Mermaid lui-même, dans une page cachée qui charge le moteur du
/// lecteur (`galerie-mermaid.html`, donc `render.js`) : les mêmes réparations qu'à l'affichage
/// (`reparerXychart`, `reparerSankey`), puis `mermaid.parse`. Une seule page, libérée après une
/// minute sans usage ; dix secondes au plus par diagramme.
@MainActor
enum ValidationMermaid {
    private static var page: WKWebView?
    private static var prete = false
    private static var liberation: Task<Void, Never>?

    enum Verdict {
        /// Bon ; avec le code à écrire : les étiquettes d'un xychart mises entre guillemets, pour
        /// qu'il se dessine aussi ailleurs (GitHub, Obsidian), pas seulement dans md Viewer.
        case bon(String)
        case refus(String)
    }

    static func verifier(_ code: String) async -> Verdict {
        guard let page = await pagePrete() else { return .refus("La validation de Mermaid n'a pas pu démarrer dans md Viewer.") }
        liberation?.cancel()
        defer {
            liberation = Task {
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled else { return }
                ValidationMermaid.page = nil
                ValidationMermaid.prete = false
            }
        }
        let script = """
            const t = (window.OKIA && window.OKIA._tests) || {};
            let src = code;
            if (t.reparerXychart) src = t.reparerXychart(src);
            if (t.reparerSankey) { const s = t.reparerSankey(src); if (s) src = s.src; }
            const xy = t.reparerXychart ? t.reparerXychart(code) : code;
            try {
              const ok = await mermaid.parse(src);
              return JSON.stringify(ok === false ? {e: 'Mermaid ne reconnaît pas ce diagramme.'} : {e: '', xy: xy});
            } catch (e) {
              return JSON.stringify({e: String((e && (e.message || e.str)) || e || 'Erreur Mermaid')});
            }
            """
        let resultat: String? = await withCheckedContinuation { (suite: CheckedContinuation<String?, Never>) in
            let une = UneReponse(suite)
            Task { @MainActor in
                let r = try? await page.callAsyncJavaScript(script, arguments: ["code": code], in: nil, contentWorld: .page) as? String
                une.donner(r)
            }
            Task {
                try? await Task.sleep(for: .seconds(10))
                une.donner(nil)
            }
        }
        guard let resultat,
              let json = try? JSONSerialization.jsonObject(with: Data(resultat.utf8)) as? [String: String] else {
            return .refus("Mermaid n'a pas répondu à temps : rien n'a été écrit, réessayer.")
        }
        let e = json["e"] ?? ""
        // Le message de Mermaid, sans sa pile : la ligne fautive et ce qui était attendu.
        if !e.isEmpty { return .refus(String(e.prefix(1200))) }
        return .bon(json["xy"] ?? code)
    }

    /// Le message de Mermaid si le code ne se dessine pas ; nil s'il est bon.
    static func erreur(_ code: String) async -> String? {
        if case .refus(let e) = await verifier(code) { return e }
        return nil
    }

    private static func pagePrete() async -> WKWebView? {
        if let page, prete { return page }
        guard let fichier = Bundle.main.url(forResource: "galerie-mermaid", withExtension: "html", subdirectory: "Web") else { return nil }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        // `render.js` montre ses réparations aux tests seulement (`OKIA._tests`) : cette page-ci
        // les demande, avant que le script ne se charge.
        configuration.userContentController.addUserScript(
            WKUserScript(source: "window.OKIA_TESTS = true;", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let p = WKWebView(frame: CGRect(x: 0, y: 0, width: 16, height: 16), configuration: configuration)
        page = p
        let chargee = Chargement()
        p.navigationDelegate = chargee
        p.loadFileURL(fichier, allowingReadAccessTo: fichier.deletingLastPathComponent())
        let ok = await chargee.attendre()
        p.navigationDelegate = nil
        prete = ok
        return ok ? p : nil
    }

    private final class UneReponse: @unchecked Sendable {
        private var suite: CheckedContinuation<String?, Never>?
        private let verrou = NSLock()
        init(_ suite: CheckedContinuation<String?, Never>) { self.suite = suite }
        func donner(_ r: String?) {
            verrou.lock(); let s = suite; suite = nil; verrou.unlock()
            s?.resume(returning: r)
        }
    }

    private final class Chargement: NSObject, WKNavigationDelegate {
        private var suite: CheckedContinuation<Bool, Never>?
        private var fini: Bool?
        func attendre() async -> Bool {
            if let fini { return fini }
            return await withCheckedContinuation { suite = $0 }
        }
        private func finir(_ ok: Bool) {
            guard fini == nil else { return }
            fini = ok
            suite?.resume(returning: ok)
            suite = nil
        }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finir(true) }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finir(false) }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finir(false) }
    }
}
