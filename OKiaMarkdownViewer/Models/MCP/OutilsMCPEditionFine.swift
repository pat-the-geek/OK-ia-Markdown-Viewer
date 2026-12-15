import Foundation
import UIKit

/// 1.7 (1 sexies, l'Atelier, lot 4) — l'édition fine du document ouvert dans l'éditeur, là où
/// l'utilisateur regarde : lire (`mdviewer_editor_read`), remplacer (`mdviewer_editor_replace`),
/// insérer (`mdviewer_editor_insert`), retirer (`mdviewer_editor_delete`) un passage désigné par la
/// sélection, le paragraphe du curseur, une section ou une citation ; et annuler la dernière
/// modification de l'assistant (`mdviewer_editor_undo`).
///
/// Le passage est trouvé dans le texte de l'éditeur (images repliées en « ⟦image N⟧ »), après avoir
/// enregistré ce que l'utilisateur vient de taper ; l'écriture passe par `ecrireDocument`, avec
/// l'`etag` de ce texte : si l'utilisateur tape entre-temps, elle est refusée, rien ne se perd.
extension OutilsMCPCoffre {

    private static let champPath = MCP.Champ.texte("Facultatif : le chemin du document, si plusieurs éditeurs sont ouverts.")
    private static let champTarget = MCP.Champ.texte("selection (la sélection de l'utilisateur), cursor_paragraph (la ligne ou le paragraphe de son curseur), section (avec `section`) ou text (avec `old_text`).")
    private static let champSection = MCP.Champ.texte("Avec target section : le titre de la section, ou son numéro dans le plan (sous-sections comprises).")
    private static let champOld = MCP.Champ.texte("Avec target text : le passage exact, présent une seule fois, tel que mdviewer_editor_read le rend.")
    private static let champReason = MCP.Champ.texte("Pourquoi, en une phrase : s'inscrit dans les révisions du document.")

    static let outilsEditionFine: [MCP.Outil] = [
        MCP.Outil("mdviewer_editor_read", "Lire le texte de l'éditeur",
                  "Le texte du document ouvert dans l'éditeur de md Viewer, tel que l'utilisateur le voit, ce qu'il vient de taper compris. `target` : selection (sa sélection), cursor_paragraph (la ligne de son curseur), section (avec `section`) ou all (par défaut : tout, par pages de 20 000 caractères avec `offset`). Sans l'en-tête YAML. Les images intégrées y sont des marques « ⟦image N⟧ » : les garder telles quelles dans un `new_text`. Rend aussi l'`etag`. Ne modifie rien.",
                  proprietes: ["target": .texte("selection, cursor_paragraph, section ou all (par défaut)."),
                               "section": champSection,
                               "offset": .entier("Avec target all : le caractère où commencer.", defaut: 0),
                               "path": champPath]),
        MCP.Outil("mdviewer_editor_replace", "Remplacer un passage dans l'éditeur",
                  "Remplace un passage du document ouvert dans l'éditeur de md Viewer, sous les yeux de l'utilisateur (le passage s'éclaire), si md Viewer l'autorise (can_edit_documents). Le passage : `target` selection (la sélection de l'utilisateur : « traduis la sélection »), cursor_paragraph (la ligne de son curseur : « corrige ce paragraphe »), section (avec `section` : la section entière, titre compris, que `new_text` doit donc porter) ou text (avec `old_text`). Les marques « ⟦image N⟧ » du passage doivent rester dans `new_text`. Refusé si l'utilisateur tape entre-temps : relire et recommencer. S'annule avec mdviewer_editor_undo. Rend le nouvel `etag`.",
                  proprietes: ["target": champTarget, "section": champSection, "old_text": champOld,
                               "new_text": .texte("Le texte qui le remplace (Markdown)."),
                               "reason": champReason, "path": champPath],
                  requis: ["target", "new_text"], ecrit: true, idempotent: false),
        MCP.Outil("mdviewer_editor_insert", "Insérer dans l'éditeur",
                  "Insère du Markdown dans le document ouvert dans l'éditeur de md Viewer, sous les yeux de l'utilisateur, si md Viewer l'autorise (can_edit_documents). `at` : after_cursor_paragraph (par défaut : en nouveau bloc, après le paragraphe du curseur, jusqu'à la ligne vide suivante), cursor (au curseur même, dans la ligne : quelques mots), after_selection (en nouveau bloc, après le paragraphe où finit la sélection), start (sous le titre du document) ou end ; ou bien `after_section` (titre ou numéro : à la fin de la section) ou `after_text` (un passage exact et unique). Vérifié comme mdviewer_insert_markdown : ni <script>, ni attribut on…=, chaque bloc ```mermaid validé par Mermaid. S'annule avec mdviewer_editor_undo. Rend le nouvel `etag`.",
                  proprietes: ["markdown": .texte("Le Markdown à insérer."),
                               "at": .texte("after_cursor_paragraph (par défaut), cursor, after_selection, start ou end."),
                               "after_section": .texte("Ou : à la fin de cette section (titre ou numéro)."),
                               "after_text": .texte("Ou : après le paragraphe qui contient ce passage exact et unique."),
                               "reason": champReason, "path": champPath],
                  requis: ["markdown"], ecrit: true, idempotent: false),
        MCP.Outil("mdviewer_editor_delete", "Retirer un passage dans l'éditeur",
                  "Retire un passage du document ouvert dans l'éditeur de md Viewer, désigné comme pour mdviewer_editor_replace (`target` selection, cursor_paragraph, section ou text avec `old_text`), si md Viewer l'autorise (can_edit_documents). Un passage qui contient une image intégrée (« ⟦image N⟧ ») n'est pas retiré. S'annule avec mdviewer_editor_undo. Rend le nouvel `etag`.",
                  proprietes: ["target": champTarget, "section": champSection, "old_text": champOld,
                               "reason": champReason, "path": champPath],
                  requis: ["target"], ecrit: true, idempotent: false),
        MCP.Outil("mdviewer_editor_undo", "Annuler la dernière modification de l'assistant",
                  "Annule la dernière modification que cet assistant a faite, par n'importe quel outil d'écriture, dans le document ouvert dans l'éditeur (ou dans le document `path`) : le passage écrit redevient celui d'avant, sous les yeux de l'utilisateur, et l'annulation s'inscrit dans les révisions. Rappeler l'outil annule la modification d'avant. Refusé si le passage a changé depuis ; l'historique des versions de md Viewer garde toujours le texte d'avant. Seulement les modifications faites depuis le lancement de md Viewer.",
                  proprietes: ["reason": champReason,
                               "path": .texte("Facultatif : un document du coffre ; sinon celui de l'éditeur.")],
                  ecrit: true, idempotent: false),
    ]

    static let nomsEditionFine: Set<String> = ["mdviewer_editor_replace", "mdviewer_editor_insert",
                                                "mdviewer_editor_delete", "mdviewer_editor_undo"]

    // MARK: - L'éditeur visé

    /// L'éditeur ouvert sur un document du coffre : celui de `path`, sinon le premier.
    private static func editeurVise(_ a: [String: MCP.Valeur]) -> Result<(SessionEdition, String), Refus> {
        let toutes = SessionEdition.toutes
        guard !toutes.isEmpty else {
            return .failure(Refus(message: "Aucun document n'est ouvert dans l'éditeur. mdviewer_open_document en ouvre un."))
        }
        let voulu = a["path"]?.texteOuNil.map { plier($0.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))) }
        let s: SessionEdition?
        if let voulu, !voulu.isEmpty {
            s = toutes.first { cheminDansCoffre($0.url).map(plier) == voulu }
                ?? toutes.first { cheminDansCoffre($0.url).map(plier)?.hasSuffix(voulu) == true }
        } else {
            s = toutes.first
        }
        guard let s else {
            let ouverts = toutes.map(nomPourAssistant).joined(separator: ", ")
            return .failure(Refus(message: "Ce document n'est pas ouvert dans l'éditeur (ouverts : \(ouverts)). mdviewer_open_document l'ouvre."))
        }
        guard let c = cheminDansCoffre(s.url) else {
            return .failure(Refus(message: "Le document ouvert dans l'éditeur n'est pas dans le coffre : les outils d'écriture ne l'atteignent pas."))
        }
        // 1.7 — un document d'un dossier exclu, ouvert par l'utilisateur : ni lu ni écrit.
        guard !ProtectionAssistants.exclu(chemin: c) else { return .failure(Refus(message: refusExclu)) }
        return .success((s, c))
    }

    /// Où écrire le document d'un éditeur : le fichier du coffre ; sur un Mac client (l'Atelier seul),
    /// sa copie en cache — l'écriture part ensuite au Mac qui garde le coffre (`ecrireDocument`).
    private static func fichierEcriture(_ s: SessionEdition, chemin c: String, _ vault: VaultStore) async -> (URL, String)? {
        if atelierSeul { return (s.url.deletingLastPathComponent(), s.url.lastPathComponent) }
        guard let racine = await vault.racineHorsFil() else { return nil }
        return (racine, c)
    }

    /// Ce que l'utilisateur vient de taper, enregistré ; refusé si l'éditeur est en conflit ou en erreur.
    private static func enregistrerAvant(_ s: SessionEdition) async -> Refus? {
        await s.enregistrer()
        switch s.etat {
        case .conflit: return Refus(message: "Le document a changé ailleurs pendant que l'utilisateur l'écrivait : l'éditeur lui demande quelle version garder. Rien n'a été écrit ; réessayer quand il a choisi.")
        case .erreur(let e): return Refus(message: "L'éditeur n'arrive pas à enregistrer (\(e)) : rien n'a été écrit.")
        default: return nil
        }
    }

    // MARK: - Le passage visé

    private static let marque = try! NSRegularExpression(pattern: #"⟦image \d+⟧"#)

    static func marquesImages(_ t: String) -> [String] {
        marque.matches(in: t, range: NSRange(t.startIndex..., in: t)).compactMap { Range($0.range, in: t).map { String(t[$0]) } }
    }

    /// Le passage désigné, dans le texte de l'éditeur (`corps`, images repliées), en unités UTF-16.
    private static func plage(_ s: SessionEdition, _ a: [String: MCP.Valeur]) -> Result<NSRange, Refus> {
        let corps = s.corps
        let ns = corps as NSString
        let cible = (a["target"]?.texteOuNil ?? "").lowercased()
        switch cible {
        case "selection":
            guard let tv = s.vueTexte else {
                return .failure(Refus(message: "L'éditeur n'est pas à l'écran : sa sélection n'est pas connue."))
            }
            let sel = tv.selectedRange
            guard sel.length > 0, NSMaxRange(sel) <= ns.length else {
                return .failure(Refus(message: "L'utilisateur n'a rien sélectionné dans l'éditeur. Rien n'a été écrit."))
            }
            return .success(sel)
        case "cursor_paragraph":
            guard let tv = s.vueTexte else {
                return .failure(Refus(message: "L'éditeur n'est pas à l'écran : son curseur n'est pas connu."))
            }
            let p = ns.paragraphRange(for: NSRange(location: min(tv.selectedRange.location, ns.length), length: 0))
            var r = p
            while r.length > 0, let u = UnicodeScalar(ns.character(at: NSMaxRange(r) - 1)),
                  CharacterSet.newlines.contains(u) { r.length -= 1 }
            guard !ns.substring(with: r).trimmingCharacters(in: .whitespaces).isEmpty else {
                return .failure(Refus(message: "Le curseur de l'utilisateur est sur une ligne vide. Rien n'a été écrit."))
            }
            return .success(r)
        case "section":
            guard let nom = a["section"]?.texteOuNil ?? a["section"]?.entierOuNil.map(String.init), !nom.isEmpty else {
                return .failure(Refus(message: "Avec target section, donner `section` (titre ou numéro)."))
            }
            let t = titres(corps)
            func p(_ x: String) -> String { x.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
            let k: Int? = Int(nom).flatMap { $0 >= 1 && $0 <= t.count ? $0 - 1 : nil }
                ?? t.firstIndex { p($0.titre) == p(nom) }
                ?? t.firstIndex { p($0.titre).contains(p(nom)) }
            guard let k else {
                return .failure(Refus(message: "Section « \(nom) » introuvable dans l'éditeur. Rien n'a été écrit."))
            }
            let fin = t[(k + 1)...].first { $0.niveau <= t[k].niveau }?.debut ?? corps.endIndex
            return .success(NSRange(t[k].debut..<fin, in: corps))
        case "text":
            guard let ancien = a["old_text"]?.texteOuNil, !ancien.isEmpty else {
                return .failure(Refus(message: "Avec target text, donner `old_text`."))
            }
            let n = corps.components(separatedBy: ancien).count - 1
            guard n == 1 else {
                return .failure(Refus(message: n == 0
                    ? "`old_text` ne se trouve pas dans l'éditeur (il doit être exact, retours à la ligne compris ; mdviewer_editor_read le donne). Rien n'a été écrit."
                    : "`old_text` se trouve \(n) fois dans l'éditeur : l'allonger pour qu'il soit unique. Rien n'a été écrit."))
            }
            return .success(ns.range(of: ancien))
        default:
            return .failure(Refus(message: "`target` vaut selection, cursor_paragraph, section ou text."))
        }
    }

    /// Une plage du texte de l'éditeur dans le fichier entier (sans les annotations) : ce que
    /// reçoit `ecrireDocument`. Une marque d'image coupée en deux : refusé.
    private static func dansFichier(_ s: SessionEdition, _ r: NSRange) -> Result<NSRange, Refus> {
        let passage = (s.corps as NSString).substring(with: r)
        let ouvertes = passage.components(separatedBy: "⟦").count - 1, fermees = passage.components(separatedBy: "⟧").count - 1
        guard ouvertes == fermees, ouvertes == marquesImages(passage).count else {
            return .failure(Refus(message: "Le passage coupe une image intégrée (« ⟦image N⟧ ») : l'étendre à toute la marque. Rien n'a été écrit."))
        }
        let a = s.positionDansFichier(r.location), b = s.positionDansFichier(NSMaxRange(r))
        return .success(NSRange(location: a, length: b - a))
    }

    // MARK: - Lire

    static func lireEditeur(_ a: [String: MCP.Valeur]) -> Data {
        let s: SessionEdition, c: String
        switch editeurVise(a) {
        case .failure(let e): return MCP.erreurOutil(e.message)
        case .success(let v): (s, c) = v
        }
        let ns = s.corps as NSString
        var d: [String: Any] = ["path": c, "etag": HistoriqueEdition.empreinte(s.complet)]
        let cible = (a["target"]?.texteOuNil ?? "all").lowercased()
        if cible == "all" {
            let page = 20_000
            let debut = min(max(0, a["offset"]?.entierOuNil ?? 0), ns.length)
            var fin = min(debut + page, ns.length)
            // Pas au milieu d'une paire UTF-16 ni d'une marque d'image.
            if fin < ns.length, CFStringIsSurrogateHighCharacter(ns.character(at: fin - 1)) { fin -= 1 }
            if let m = marque.firstMatch(in: s.corps, range: NSRange(location: max(0, fin - 20), length: min(40, ns.length - max(0, fin - 20)))),
               m.range.location < fin, NSMaxRange(m.range) > fin { fin = NSMaxRange(m.range) }
            d["text"] = ns.substring(with: NSRange(location: debut, length: fin - debut))
            d["offset"] = debut
            d["total_chars"] = ns.length
            if fin < ns.length { d["next_offset"] = fin }
            return MCP.contenu(d)
        }
        switch plage(s, a) {
        case .failure(let e): return MCP.erreurOutil(e.message)
        case .success(let r):
            let t = ns.substring(with: r)
            d["target"] = cible
            d["text"] = t
            d["chars"] = t.count
            return MCP.contenu(d)
        }
    }

    // MARK: - Remplacer, retirer

    static func remplacerDansEditeur(_ vault: VaultStore, _ a: [String: MCP.Valeur], retirer: Bool) async -> (Data, String?) {
        guard modificationAutorisee else { return (MCP.erreurOutil(lectureSeule ? refusLectureSeule : refusModification), nil) }
        let nouveau: String
        if retirer {
            nouveau = ""
        } else {
            guard let n = a["new_text"]?.texteOuNil else {
                return (MCP.erreurOutil("`new_text` manquant (pour retirer le passage : mdviewer_editor_delete)."), nil)
            }
            if let refus = refusMarkdown(n) { return (MCP.erreurOutil(refus), nil) }
            if let e = await mermaidCasse(n) { return (MCP.erreurOutil(e), nil) }
            nouveau = n
        }
        let s: SessionEdition, c: String
        switch editeurVise(a) {
        case .failure(let e): return (MCP.erreurOutil(e.message), nil)
        case .success(let v): (s, c) = v
        }
        guard let (racine, fichier) = await fichierEcriture(s, chemin: c, vault) else { return (introuvable(vault, c), nil) }
        if let refus = await enregistrerAvant(s) { return (MCP.erreurOutil(refus.message), nil) }

        // Le passage, dans le texte tel qu'il est enregistré à cet instant.
        let r: NSRange
        switch plage(s, a) {
        case .failure(let e): return (MCP.erreurOutil(e.message), nil)
        case .success(let p): r = p
        }
        let passage = (s.corps as NSString).substring(with: r)
        let images = marquesImages(passage)
        if retirer, !images.isEmpty {
            return (MCP.erreurOutil("Le passage contient \(images.count == 1 ? "une image intégrée" : "\(images.count) images intégrées") (\(images.joined(separator: ", "))) : il n'est pas retiré. Retirer le texte autour avec mdviewer_editor_replace, en gardant les marques."), nil)
        }
        let perdues = images.filter { !nouveau.contains($0) }
        guard perdues.isEmpty else {
            return (MCP.erreurOutil("`new_text` perdrait \(perdues.joined(separator: ", ")) : les marques d'images du passage restent dans le texte qui le remplace. Rien n'a été écrit."), nil)
        }
        let enFichier: NSRange
        switch dansFichier(s, r) {
        case .failure(let e): return (MCP.erreurOutil(e.message), nil)
        case .success(let p): enFichier = p
        }
        var remplacant = s.deplier(nouveau)
        // Une section remplacée : le texte qui suit reste séparé d'une ligne vide.
        if (a["target"]?.texteOuNil ?? "").lowercased() == "section" {
            let suite = NSMaxRange(r) < (s.corps as NSString).length
            remplacant = remplacant.trimmingCharacters(in: .newlines)
            remplacant += remplacant.isEmpty ? "" : (suite ? "\n\n" : "\n")
        }
        let etag = HistoriqueEdition.empreinte(s.complet)
        let revision = RevisionsDocument.Nouvelle(qui: .assistant, nom: AuteurEcriture.nom, geste: .retouche,
                                                  raison: a["reason"]?.texteOuNil, passages: true)
        let r2 = await ecrireDocument(racine: racine, chemin: fichier, etag: etag, revision: revision) { actuel in
            let ns = actuel as NSString
            guard NSMaxRange(enFichier) <= ns.length else {
                return .failure(Refus(message: "Le document a changé pendant l'écriture : relire avec mdviewer_editor_read."))
            }
            return .success(ns.replacingCharacters(in: enFichier, with: remplacant))
        }
        return rendre(vault, c, r2, note: retirer ? "Retiré." : "Remplacé.", refusEtag: true,
                      cle: racine.appendingPathComponent(fichier).cheminSansDisque)
    }

    // MARK: - Insérer

    static func insererDansEditeur(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        guard modificationAutorisee else { return (MCP.erreurOutil(lectureSeule ? refusLectureSeule : refusModification), nil) }
        let markdown = a["markdown"]?.texteOuNil ?? ""
        guard !markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return (MCP.erreurOutil("Paramètre « markdown » manquant."), nil)
        }
        if let refus = refusMarkdown(markdown) { return (MCP.erreurOutil(refus), nil) }
        if let e = await mermaidCasse(markdown) { return (MCP.erreurOutil(e), nil) }
        let section = a["after_section"]?.texteOuNil ?? a["after_section"]?.entierOuNil.map(String.init)
        let passage = a["after_text"]?.texteOuNil
        let at = (a["at"]?.texteOuNil ?? "after_cursor_paragraph").lowercased()
        guard ["after_cursor_paragraph", "cursor", "after_selection", "start", "end"].contains(at) else {
            return (MCP.erreurOutil("`at` vaut after_cursor_paragraph, cursor, after_selection, start ou end."), nil)
        }
        if section?.isEmpty == false && passage?.isEmpty == false {
            return (MCP.erreurOutil("Donner soit `after_section`, soit `after_text`, pas les deux."), nil)
        }
        let s: SessionEdition, c: String
        switch editeurVise(a) {
        case .failure(let e): return (MCP.erreurOutil(e.message), nil)
        case .success(let v): (s, c) = v
        }
        guard let (racine, fichier) = await fichierEcriture(s, chemin: c, vault) else { return (introuvable(vault, c), nil) }
        if let refus = await enregistrerAvant(s) { return (MCP.erreurOutil(refus.message), nil) }
        guard s.complet.utf8.count + markdown.utf8.count <= tailleMaxAjout else {
            return (MCP.erreurOutil("Le document dépasserait 5 Mo : rien n'a été inséré."), nil)
        }

        // Où : une section, un passage, le début ou la fin — comme mdviewer_insert_markdown ;
        // le curseur ou la sélection — une place du texte de l'éditeur.
        enum Ou: Sendable { case emplacement(Emplacement), bloc(Int), dansLaLigne(Int) }
        let ou: Ou
        if let section, !section.isEmpty {
            ou = .emplacement(Emplacement(apresSection: section))
        } else if let passage, !passage.isEmpty {
            ou = .emplacement(Emplacement(apresTexte: passage))
        } else if at == "start" || at == "end" {
            ou = .emplacement(Emplacement(auDebut: at == "start"))
        } else {
            guard let tv = s.vueTexte else {
                return (MCP.erreurOutil("L'éditeur n'est pas à l'écran : son curseur n'est pas connu. Utiliser `after_section`, `after_text` ou `at` start / end."), nil)
            }
            let ns = s.corps as NSString
            let sel = tv.selectedRange
            if at == "after_selection", sel.length == 0 {
                return (MCP.erreurOutil("L'utilisateur n'a rien sélectionné dans l'éditeur. Rien n'a été écrit."), nil)
            }
            var point = min(NSMaxRange(sel), ns.length)
            if at == "cursor" {
                // Pas au milieu d'une marque d'image.
                if let m = marque.matches(in: s.corps, range: NSRange(location: 0, length: ns.length))
                    .first(where: { $0.range.location < point && NSMaxRange($0.range) > point }) {
                    point = NSMaxRange(m.range)
                }
                ou = .dansLaLigne(s.positionDansFichier(point))
            } else {
                // Après le paragraphe : jusqu'à la ligne vide suivante.
                let suite = ns.range(of: "\n\n", range: NSRange(location: point, length: ns.length - point))
                point = suite.location == NSNotFound ? ns.length : suite.location + 1
                ou = .bloc(s.positionDansFichier(point))
            }
        }
        let etag = HistoriqueEdition.empreinte(s.complet)
        let ajout = s.deplier(markdown)
        let revision = RevisionsDocument.Nouvelle(qui: .assistant, nom: AuteurEcriture.nom, geste: .ajout,
                                                  raison: a["reason"]?.texteOuNil, passages: true)
        let r2 = await ecrireDocument(racine: racine, chemin: fichier, etag: etag, revision: revision) { actuel in
            switch ou {
            case .emplacement(let e):
                return placer(ajout, dans: actuel, ou: e).map { $0.texte }
            case .dansLaLigne(let o):
                let ns = actuel as NSString
                guard o <= ns.length else { return .failure(Refus(message: "Le document a changé pendant l'écriture : réessayer.")) }
                return .success(ns.replacingCharacters(in: NSRange(location: o, length: 0), with: ajout))
            case .bloc(let o):
                let ns = actuel as NSString
                guard o <= ns.length else { return .failure(Refus(message: "Le document a changé pendant l'écriture : réessayer.")) }
                return .success(placerBloc(ajout, dans: actuel, a: o))
            }
        }
        return rendre(vault, c, r2, note: "Inséré.", refusEtag: true,
                      cle: racine.appendingPathComponent(fichier).cheminSansDisque)
    }

    /// Le texte avec le bloc inséré à une place (UTF-16), séparé d'une ligne vide avant et après.
    nonisolated static func placerBloc(_ bloc: String, dans texte: String, a offset: Int) -> String {
        let ns = texte as NSString
        let o = min(max(0, offset), ns.length)
        let avant = ns.substring(to: o).replacingOccurrences(of: #"[ \t\r\n]+$"#, with: "", options: .regularExpression)
        let apres = ns.substring(from: o).replacingOccurrences(of: #"^[\r\n]+"#, with: "", options: .regularExpression)
        var nouveau = avant.isEmpty ? "" : avant + "\n\n"
        nouveau += bloc.trimmingCharacters(in: .newlines) + "\n"
        if !apres.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { nouveau += "\n" + apres }
        if !nouveau.hasSuffix("\n") { nouveau += "\n" }
        return nouveau
    }

    /// Un bloc ```mermaid du texte qui ne se dessine pas : le message ; nil si tous passent.
    static func mermaidCasse(_ t: String) async -> String? {
        for (k, code) in blocsMermaid(t).enumerated() {
            if let e = await ValidationMermaid.erreur(code) {
                return "Le diagramme Mermaid n° \(k + 1) du texte ne se dessine pas : rien n'a été écrit.\n\(e)"
            }
        }
        return nil
    }

    // MARK: - Annuler

    static func annulerAssistant(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        guard modificationAutorisee else { return (MCP.erreurOutil(lectureSeule ? refusLectureSeule : refusModification), nil) }
        let c: String
        let racine: URL, fichier: String
        if atelierSeul {
            // L'Atelier d'un Mac client : le document ouvert dans l'éditeur d'ici, sa copie en cache.
            let s: SessionEdition
            switch editeurVise(a) {
            case .failure(let e): return (MCP.erreurOutil(e.message), nil)
            case .success(let v): (s, c) = v
            }
            guard let f = await fichierEcriture(s, chemin: c, vault) else { return (introuvable(vault, c), nil) }
            (racine, fichier) = f
        } else {
            if let brut = a["path"]?.texteOuNil, !brut.isEmpty {
                guard let r = resoudre(vault, brut), r.downloaded else { return (introuvable(vault, brut), nil) }
                c = chemin(r)
            } else {
                switch editeurVise(a) {
                case .failure(let e): return (MCP.erreurOutil(e.message), nil)
                case .success(let v): c = v.1
                }
            }
            guard let r = await vault.racineHorsFil() else { return (introuvable(vault, c), nil) }
            (racine, fichier) = (r, c)
        }
        let cle = racine.appendingPathComponent(fichier).cheminSansDisque
        let auteur = AuteurEcriture.nom
        guard let e = EcrituresAssistants.derniere(cle: cle, auteur: auteur) else {
            let autre = EcrituresAssistants.derniere(cle: cle, auteur: nil, nImporteQui: true)?.auteur
            return (MCP.erreurOutil(autre.map { "La dernière modification d'un assistant dans ce document est de \(SessionEdition.nomCourt($0)) : seul celui qui l'a faite l'annule ici. L'utilisateur peut l'annuler dans les révisions du document." }
                ?? "Aucune modification de cet assistant à annuler dans ce document depuis le lancement de md Viewer. L'historique des versions de md Viewer garde les textes d'avant."), nil)
        }
        let revision = RevisionsDocument.Nouvelle(qui: .assistant, nom: auteur, geste: .annulation,
                                                  raison: a["reason"]?.texteOuNil, passages: true)
        let r2 = await ecrireDocument(racine: racine, chemin: fichier, etag: nil, revision: revision, annulable: false) { actuel in
            e.annuler(dans: actuel)
        }
        if case .success(let res) = r2, res["changed"] as? Bool == true { EcrituresAssistants.retirer(e) }
        return rendre(vault, c, r2, note: "Annulé : le passage est revenu à ce qu'il était.", refusEtag: false)
    }

    // MARK: - La réponse

    private static func rendre(_ vault: VaultStore, _ c: String, _ r: Result<[String: Any], Refus>, note: String,
                               refusEtag: Bool, cle: String? = nil) -> (Data, String?) {
        switch r {
        case .failure(let e):
            // L'`etag` de l'éditeur : le document a changé entre la lecture et l'écriture — un autre
            // assistant qui vient d'y écrire est nommé ; sinon, l'utilisateur a tapé, ou le texte est
            // arrivé d'un autre appareil (une fusion) : le message ne l'accuse plus à coup sûr.
            if refusEtag, e.message.contains("etag") {
                let relire = "rien n'a été écrit. Relire (mdviewer_editor_read ou mdviewer_editor_state) et recommencer."
                if let cle, let autre = EcrituresAssistants.autreRecent(cle: cle, auteur: AuteurEcriture.nom) {
                    return (MCP.erreurOutil("\(SessionEdition.nomCourt(autre)) vient de modifier ce document dans l'éditeur : \(relire)"), nil)
                }
                return (MCP.erreurOutil("Le document vient de changer dans l'éditeur (l'utilisateur y tape, ou un autre appareil y a écrit) : \(relire)"), nil)
            }
            return (MCP.erreurOutil(e.message), nil)
        case .success(var res):
            relireLeCoffre(vault)
            res["path"] = c
            res["uri"] = uri(c)
            res["note"] = res["changed"] as? Bool == true
                ? note + " L'utilisateur l'a vu arriver dans l'éditeur ; le texte d'avant est dans l'historique des versions de md Viewer."
                : "Rien n'a changé : le texte était déjà celui-là."
            return (MCP.contenu(res), c)
        }
    }
}

/// 1.7 — Les écritures des assistants depuis le lancement : le texte d'avant et celui d'après,
/// pour `mdviewer_editor_undo`. Trente au plus, les plus anciennes s'en vont ; un document de plus de
/// 2 Mo n'y est pas gardé.
enum EcrituresAssistants {
    /// Le passage changé, en lignes entières : ce qui part, ce qui arrive (pour une proposition).
    /// Les images en base64 y sont abrégées.
    nonisolated static func passages(avant: String, apres: String, plafond: Int = 3000) -> (String, String) {
        let a = Array(avant.utf16), b = Array(apres.utf16)
        var debut = 0
        while debut < a.count, debut < b.count, a[debut] == b[debut] { debut += 1 }
        var fa = a.count, fb = b.count
        while fa > debut, fb > debut, a[fa - 1] == b[fb - 1] { fa -= 1; fb -= 1 }
        // En lignes entières.
        while debut > 0, a[debut - 1] != 10 { debut -= 1 }
        // (sauf si le changement finit déjà en fin de ligne : un ajout de lignes entières).
        let finDeLigne = fa > debut ? a[fa - 1] == 10 : (fb > debut && b[fb - 1] == 10)
        if !finDeLigne {
            while fa < a.count, a[fa] != 10 { fa += 1; fb += 1 }
        }
        func texte(_ u: ArraySlice<UInt16>) -> String {
            var t = String(decoding: u, as: UTF16.self)
            t = t.replacingOccurrences(of: #"(data:[a-z/+.-]+;base64,)[A-Za-z0-9+/=]{40,}"#, with: "$1…", options: .regularExpression)
            return t.count > plafond ? String(t.prefix(plafond)) + "\n…" : t
        }
        return (texte(a[debut..<fa]), texte(b[debut..<fb]))
    }

    struct Ecriture: Sendable {
        let id: Int
        let cle: String
        let auteur: String?
        let avant: String
        let apres: String
        /// Quand elle a été écrite : un refus d'écriture peut nommer l'assistant qui vient d'écrire.
        var quand = Date()

        /// `texte` où le passage écrit redevient celui d'avant : tout le texte s'il n'a pas bougé
        /// depuis ; sinon le passage changé, retrouvé une seule fois.
        func annuler(dans texte: String) -> Result<String, OutilsMCPCoffre.Refus> {
            if texte == apres { return .success(avant) }
            let a = avant as NSString, b = apres as NSString
            var debut = 0
            while debut < a.length, debut < b.length, a.character(at: debut) == b.character(at: debut) { debut += 1 }
            var fin = 0
            while fin < a.length - debut, fin < b.length - debut,
                  a.character(at: a.length - 1 - fin) == b.character(at: b.length - 1 - fin) { fin += 1 }
            let ancien = a.substring(with: NSRange(location: debut, length: a.length - debut - fin))
            let ecrit = b.substring(with: NSRange(location: debut, length: b.length - debut - fin))
            // Le passage écrit, avec un peu de contexte de part et d'autre pour le trouver sûrement.
            let contexte = 40
            let gauche = b.substring(with: NSRange(location: max(0, debut - contexte), length: min(contexte, debut)))
            let droite = b.substring(with: NSRange(location: b.length - fin, length: min(contexte, fin)))
            let cherche = gauche + ecrit + droite
            let n = texte.components(separatedBy: cherche).count - 1
            guard !cherche.isEmpty, n == 1, let r = texte.range(of: cherche) else {
                return .failure(.init(message: n > 1
                    ? "Le passage écrit se trouve plusieurs fois dans le document : il n'est pas annulé d'ici. L'historique des versions de md Viewer garde le texte d'avant."
                    : "Le passage écrit a changé depuis : il n'est plus annulé d'ici. L'historique des versions de md Viewer garde le texte d'avant."))
            }
            return .success(texte.replacingCharacters(in: r, with: gauche + ancien + droite))
        }
    }

    nonisolated(unsafe) private static var liste: [Ecriture] = []
    nonisolated(unsafe) private static var compteur = 0
    private static let verrou = NSLock()
    static let maximum = 30

    nonisolated static func noter(cle: String, auteur: String?, avant: String, apres: String) {
        guard avant.utf16.count + apres.utf16.count <= 4_000_000 else { return }
        verrou.lock(); defer { verrou.unlock() }
        compteur += 1
        liste.append(Ecriture(id: compteur, cle: cle, auteur: auteur, avant: avant, apres: apres))
        if liste.count > maximum { liste.removeFirst(liste.count - maximum) }
    }

    /// L'assistant (un autre que `auteur`) qui a écrit dans ce document il y a moins de `secondes` :
    /// un refus d'écriture le nomme, plutôt que d'accuser l'utilisateur (15/12/2026).
    nonisolated static func autreRecent(cle: String, auteur: String?, secondes: TimeInterval = 15) -> String? {
        verrou.lock(); defer { verrou.unlock() }
        guard let e = liste.last(where: { $0.cle == cle }), let a = e.auteur, a != auteur,
              Date().timeIntervalSince(e.quand) < secondes else { return nil }
        return a
    }

    /// La dernière écriture de cet auteur dans ce document ; de n'importe quel assistant avec `nImporteQui`.
    nonisolated static func derniere(cle: String, auteur: String?, nImporteQui: Bool = false) -> Ecriture? {
        verrou.lock(); defer { verrou.unlock() }
        return liste.last { $0.cle == cle && (nImporteQui || $0.auteur == auteur) }
    }

    nonisolated static func retirer(_ e: Ecriture) {
        verrou.lock(); defer { verrou.unlock() }
        liste.removeAll { $0.id == e.id }
    }
}
