import Foundation

/// 1.7 (1 sexies, lot 4) — Les diapositives d'un diaporama, écrites par un assistant : ajouter,
/// réécrire (texte et note de l'orateur), déplacer, retirer, masquer ; et lancer le diaporama depuis
/// une diapositive. Le découpage et la réécriture du fichier sont ceux du plan des diapositives de
/// `presentation.js` (`texteDuPlan`, `texteSuivi`), appelés dans JavaScriptCore : les notes restent
/// avec leur diapositive, l'en-tête YAML et les images de fin restent à leur place.
extension OutilsMCPCoffre {

    private static let champNumero = MCP.Champ.entier("Le numéro de la diapositive, à partir de 1, dans l'ordre du fichier (masquées comprises), comme mdviewer_get_slides.")
    private static let champRaison = MCP.Champ.texte("Pourquoi, en une phrase : s'inscrit dans les révisions du document.")

    static let outilsDiapositives: [MCP.Outil] = [
        MCP.Outil("mdviewer_slide_insert", "Ajouter une diapositive",
                  "Ajoute une diapositive à un diaporama du coffre (un document Markdown dont les diapositives sont séparées par ---), si md Viewer l'autorise (can_edit_documents). `after` : le numéro de la diapositive après laquelle l'ajouter (0 : en tête ; par défaut : à la fin). `markdown` : le texte de la diapositive (un titre ## puis quelques lignes ; pas de ligne ---) ; `notes` : la note de l'orateur, facultative. Deux colonnes : le repère <!-- okia:colonne --> entre les deux. Vérifié comme mdviewer_insert_markdown. Rend le plan du diaporama (numéro, titre, masquée) et le nouvel `etag`. Si le document est ouvert dans l'éditeur, l'utilisateur le voit arriver.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "after": .entier("Après cette diapositive (0 : en tête ; par défaut, à la fin)."),
                               "markdown": .texte("Le texte de la diapositive, sans ligne ---."),
                               "notes": .texte("La note de l'orateur (facultatif)."),
                               "reason": champRaison],
                  requis: ["path", "markdown"], ecrit: true, idempotent: false),
        MCP.Outil("mdviewer_slide_update", "Réécrire une diapositive",
                  "Réécrit le texte d'une diapositive (`markdown`), sa note de l'orateur (`notes` ; vide : la note est retirée), ou les deux, si md Viewer l'autorise (can_edit_documents). Une diapositive masquée le reste. Rend le plan et le nouvel `etag`.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "number": champNumero,
                               "markdown": .texte("Le nouveau texte de la diapositive, sans ligne --- (facultatif)."),
                               "notes": .texte("La nouvelle note de l'orateur (facultatif ; vide pour la retirer)."),
                               "reason": champRaison],
                  requis: ["path", "number"], ecrit: true),
        MCP.Outil("mdviewer_slide_move", "Déplacer une diapositive",
                  "Déplace une diapositive à une autre place du diaporama, avec sa note, si md Viewer l'autorise (can_edit_documents). `to` : sa nouvelle place (1 : en tête). Rend le plan et le nouvel `etag`.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "number": champNumero,
                               "to": .entier("Sa nouvelle place, à partir de 1."),
                               "reason": champRaison],
                  requis: ["path", "number", "to"], ecrit: true),
        MCP.Outil("mdviewer_slide_delete", "Retirer une diapositive",
                  "Retire une diapositive du diaporama, avec sa note, si md Viewer l'autorise (can_edit_documents). Les images qu'elle définissait restent en fin de document pour les autres. Pour seulement la cacher pendant la présentation : mdviewer_slide_hide. Rend le plan et le nouvel `etag`.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "number": champNumero, "reason": champRaison],
                  requis: ["path", "number"], ecrit: true, idempotent: false),
        MCP.Outil("mdviewer_slide_hide", "Masquer ou montrer une diapositive",
                  "Masque une diapositive (elle reste dans le fichier, le diaporama la saute) ou la montre de nouveau (`hidden` faux), si md Viewer l'autorise (can_edit_documents). Rend le plan et le nouvel `etag`.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "number": champNumero,
                               "hidden": .booleen("Vrai pour masquer (par défaut), faux pour montrer."),
                               "reason": champRaison],
                  requis: ["path", "number"], ecrit: true),
        MCP.Outil("mdviewer_present", "Lancer le diaporama",
                  "Lance le diaporama d'un document du coffre dans md Viewer, depuis une diapositive (« lance la présentation à la diapo 3 »), si md Viewer l'autorise (can_edit_documents) : le document s'ouvre dans l'éditeur s'il ne l'est pas, puis le diaporama démarre en plein écran. Une diapositive masquée : la suivante.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "from": .entier("La diapositive de départ, à partir de 1 (par défaut : la première).")],
                  requis: ["path"], ecrit: true),
    ]

    static let nomsDiapositives: Set<String> = ["mdviewer_slide_insert", "mdviewer_slide_update", "mdviewer_slide_move",
                                                 "mdviewer_slide_delete", "mdviewer_slide_hide"]

    // MARK: - Le plan, par presentation.js

    /// Une diapositive du plan : titre et état masqué.
    nonisolated static func planDiaporama(_ md: String) -> [(titre: String, masquee: Bool)]? {
        guard let l = DecoupageDiaporama.appeler("_planDuTexte", [md]) as? [[String: Any]] else { return nil }
        return l.map { ($0["titre"] as? String ?? "", ($0["masquee"] as? Bool) ?? false) }
    }

    /// Le plan rendu à l'assistant.
    nonisolated static func planJSON(_ md: String) -> [[String: Any]] {
        (planDiaporama(md) ?? []).enumerated().map { i, d in
            var x: [String: Any] = ["number": i + 1, "title": d.titre]
            if d.masquee { x["hidden"] = true }
            return x
        }
    }

    /// Une ligne --- hors des blocs de code : elle couperait la diapositive en deux.
    nonisolated static func contientSeparateur(_ md: String) -> Bool {
        var dansBloc = false
        for ligne in md.components(separatedBy: "\n") {
            let l = ligne.trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("```") || l.hasPrefix("~~~") { dansBloc.toggle(); continue }
            if !dansBloc, l.count >= 3, l.allSatisfy({ $0 == "-" }) { return true }
        }
        return false
    }

    enum GesteDiapositive: Sendable {
        case ajouter(apres: Int?, corps: String, notes: String?)
        case reecrire(numero: Int, corps: String?, notes: String?)
        case deplacer(numero: Int, vers: Int)
        case retirer(numero: Int)
        case masquer(numero: Int, masquee: Bool)
    }

    /// Le fichier `md` après le geste, ou le refus.
    nonisolated static func appliquer(_ g: GesteDiapositive, a md: String) -> Result<String, Refus> {
        guard let plan = planDiaporama(md) else {
            return .failure(Refus(message: "Le découpage du diaporama n'a pas pu se faire : rien n'a été écrit."))
        }
        let n = plan.count
        func hors(_ k: Int) -> Refus {
            Refus(message: n == 0 ? "Ce document n'a pas de diapositive."
                  : "Il n'y a pas de diapositive \(k) : le diaporama en a \(n). Rien n'a été écrit.")
        }
        var elements: [[String: Any]] = plan.enumerated().map { ["source": $0.offset, "masquee": $0.element.masquee] }
        func duPlan(_ e: [[String: Any]]) -> String? { DecoupageDiaporama.appeler("_texteDuPlan", [md, e]) as? String }
        /// Réécrit la diapositive `k` (0…) de `texte` : son corps et/ou sa note.
        func reecrire(_ texte: String, _ k: Int, corps: String?, notes: String?) -> String? {
            guard var suivi = DecoupageDiaporama.appeler("texteSuivi", [texte]) as? [[String: Any]], k < suivi.count else { return nil }
            var e = suivi[k]
            if let corps {
                let masquee = (e["masquee"] as? Bool) ?? false
                e["corps"] = masquee ? "<!-- okia:masquee -->\n" + corps : corps
            }
            if let notes { e["notes"] = notes }
            suivi[k] = e
            return DecoupageDiaporama.appeler("deTexteSuivi", [texte, suivi]) as? String
        }
        let resultat: String?
        switch g {
        case .ajouter(let apres, let corps, let notes):
            let k = min(max(0, apres ?? n), n)
            elements.insert(["source": NSNull(), "masquee": false], at: k)
            guard let md1 = duPlan(elements) else { resultat = nil; break }
            resultat = reecrire(md1, k, corps: corps, notes: notes ?? "")
        case .reecrire(let numero, let corps, let notes):
            guard (1...max(n, 1)).contains(numero), n > 0 else { return .failure(hors(numero)) }
            resultat = reecrire(md, numero - 1, corps: corps, notes: notes)
        case .deplacer(let numero, let vers):
            guard (1...max(n, 1)).contains(numero), n > 0 else { return .failure(hors(numero)) }
            let e = elements.remove(at: numero - 1)
            elements.insert(e, at: min(max(1, vers), n) - 1)
            resultat = duPlan(elements)
        case .retirer(let numero):
            guard (1...max(n, 1)).contains(numero), n > 0 else { return .failure(hors(numero)) }
            guard n > 1 else { return .failure(Refus(message: "C'est la seule diapositive du document : pour le retirer, mdviewer_delete_document.")) }
            elements.remove(at: numero - 1)
            resultat = duPlan(elements)
        case .masquer(let numero, let masquee):
            guard (1...max(n, 1)).contains(numero), n > 0 else { return .failure(hors(numero)) }
            elements[numero - 1]["masquee"] = masquee
            resultat = duPlan(elements)
        }
        guard let resultat else {
            return .failure(Refus(message: "Le diaporama n'a pas pu être réécrit : rien n'a été écrit."))
        }
        return .success(resultat)
    }

    // MARK: - Les outils

    static func ecrireDiapositive(_ nom: String, _ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        guard modificationAutorisee else { return (MCP.erreurOutil(lectureSeule ? refusLectureSeule : refusModification), nil) }
        let brut = a["path"]?.texteOuNil ?? ""
        guard let r = resoudre(vault, brut), r.downloaded, let racine = await vault.racineHorsFil() else {
            return (introuvable(vault, brut), nil)
        }
        let c = chemin(r)
        let numero = a["number"]?.entierOuNil ?? 0
        let corps = a["markdown"]?.texteOuNil.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let notes = a["notes"]?.texteOuNil.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let corps {
            if contientSeparateur(corps) {
                return (MCP.erreurOutil("Le texte contient une ligne --- : elle couperait la diapositive en deux. Une diapositive par appel (mdviewer_slide_insert pour chacune)."), nil)
            }
            if let refus = refusMarkdown(corps) { return (MCP.erreurOutil(refus), nil) }
            if let e = await mermaidCasse(corps) { return (MCP.erreurOutil(e), nil) }
        }
        if let notes, notes.contains("-->") {
            return (MCP.erreurOutil("La note ne peut pas contenir « --> » (elle est gardée dans un commentaire)."), nil)
        }
        let geste: GesteDiapositive
        let sorte: RevisionsDocument.Geste
        switch nom {
        case "mdviewer_slide_insert":
            guard let corps, !corps.isEmpty else { return (MCP.erreurOutil("Paramètre « markdown » manquant."), nil) }
            geste = .ajouter(apres: a["after"]?.entierOuNil, corps: corps, notes: notes)
            sorte = .ajout
        case "mdviewer_slide_update":
            guard corps != nil || notes != nil else { return (MCP.erreurOutil("Donner `markdown`, `notes`, ou les deux."), nil) }
            if corps?.isEmpty == true { return (MCP.erreurOutil("`markdown` est vide : pour retirer la diapositive, mdviewer_slide_delete."), nil) }
            geste = .reecrire(numero: numero, corps: corps, notes: notes)
            sorte = .retouche
        case "mdviewer_slide_move":
            guard let vers = a["to"]?.entierOuNil else { return (MCP.erreurOutil("Paramètre « to » manquant."), nil) }
            geste = .deplacer(numero: numero, vers: vers)
            sorte = .retouche
        case "mdviewer_slide_delete":
            geste = .retirer(numero: numero)
            sorte = .retouche
        default:
            geste = .masquer(numero: numero, masquee: a["hidden"]?.booleenOuNil ?? true)
            sorte = .retouche
        }
        let revision = RevisionsDocument.Nouvelle(qui: .assistant, nom: AuteurEcriture.nom, geste: sorte,
                                                  raison: a["reason"]?.texteOuNil, passages: true)
        let r2 = await ecrireDocument(racine: racine, chemin: c, etag: nil, revision: revision) { actuel in
            appliquer(geste, a: actuel)
        }
        switch r2 {
        case .failure(let e): return (MCP.erreurOutil(e.message), nil)
        case .success(var res):
            relireLeCoffre(vault)
            res["uri"] = uri(c)
            if let texte = await texteDocument(vault, c)?.1 {
                res["slides"] = await Task.detached(priority: .userInitiated) { planJSON(AnnotationsIntegrees.sans(texte)) }.value
            }
            res["note"] = res["changed"] as? Bool == true
                ? "Fait. Le texte d'avant est dans l'historique des versions de md Viewer ; mdviewer_editor_undo l'annule."
                : "Rien n'a changé."
            return (MCP.contenu(res), c)
        }
    }

    static func presenter(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        guard modificationAutorisee else { return (MCP.erreurOutil(lectureSeule ? refusLectureSeule : refusModification), nil) }
        let brut = a["path"]?.texteOuNil ?? ""
        guard let r = resoudre(vault, brut), r.downloaded, let racine = await vault.racineHorsFil() else {
            return (introuvable(vault, brut), nil)
        }
        let c = chemin(r)
        let u = r.url(dans: racine)
        // Le document dans l'éditeur, d'abord.
        if SessionEdition.ouverte(pour: u) == nil {
            let (reponse, _) = await ouvrirDansEditeur(vault, ["path": .texte(c)])
            if SessionEdition.ouverte(pour: u) == nil { return (reponse, nil) }
        }
        guard let s = SessionEdition.ouverte(pour: u) else { return (MCP.erreurOutil("Le document n'a pas pu s'ouvrir."), nil) }
        let complet = s.complet
        let debuts = await Task.detached(priority: .userInitiated) {
            (DecoupageDiaporama.appeler("_debutsDuPlan", [complet]) as? [NSNumber])?.map(\.intValue) ?? []
        }.value
        guard !debuts.isEmpty else { return (MCP.erreurOutil("Ce document n'a pas de diapositive."), nil) }
        let depuis = a["from"]?.entierOuNil ?? 1
        guard (1...debuts.count).contains(depuis) else {
            return (MCP.erreurOutil("Il n'y a pas de diapositive \(depuis) : le diaporama en a \(debuts.count)."), nil)
        }
        s.diaporamaDemande = debuts[depuis - 1]
        return (MCP.contenu(["path": c, "presenting": true, "from": depuis, "slides": debuts.count,
                             "note": "Le diaporama démarre en plein écran dans md Viewer. L'utilisateur le quitte d'un geste ; l'éditeur reprend ensuite."]), c)
    }
}
