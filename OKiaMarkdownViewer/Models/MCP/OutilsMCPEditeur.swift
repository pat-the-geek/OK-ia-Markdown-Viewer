import Foundation
import UIKit

/// 1.7 (1 sexies, l'Atelier) — l'éditeur de md Viewer, vu et ouvert par un assistant : ce qui est
/// ouvert (`mdviewer_editor_state`) et ouvrir un document du coffre dans l'éditeur
/// (`mdviewer_open_document`). Les écritures passent toujours par les outils du coffre
/// (`mdviewer_update_document`, `mdviewer_insert_markdown`…) : l'éditeur ouvert les reprend en direct
/// (`SessionEdition.reprendreEcritureAssistant`).
extension OutilsMCPCoffre {

    static let outilsEditeur: [MCP.Outil] = [
        MCP.Outil("mdviewer_editor_state", "Ce qui est ouvert dans l'éditeur",
                  "Le document ouvert dans l'éditeur de md Viewer, s'il y en a un : son chemin dans le coffre, son titre, s'il est enregistré, son `etag` (celui que vérifient mdviewer_update_document et mdviewer_insert_markdown ; ce que l'utilisateur vient de taper s'enregistre avant chaque écriture), la sélection de l'utilisateur, la section et le paragraphe où est son curseur. Pour écrire là où l'utilisateur regarde (« ici », « ce paragraphe », « la sélection »). Une image intégrée apparaît comme « ⟦image N⟧ ». Ne modifie rien.",
                  proprietes: [:]),
        MCP.Outil("mdviewer_open_document", "Ouvrir un document dans l'éditeur",
                  "Ouvre un document du coffre dans l'éditeur de md Viewer, à côté de l'assistant, pour que l'utilisateur voie chaque écriture arriver en direct (le passage touché s'éclaire). Si md Viewer l'autorise (can_edit_documents dans mdviewer_vault_info). Refusé si un autre document est déjà ouvert dans l'éditeur : l'utilisateur le ferme d'abord. Pour un nouveau document : mdviewer_create_document, puis l'ouvrir. Rend l'état de l'éditeur, comme mdviewer_editor_state.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre.")],
                  requis: ["path"], ecrit: true),
    ]

    // MARK: - L'état de l'éditeur

    static func etatEditeur() -> Data {
        let toutes = SessionEdition.toutes
        guard let s = toutes.first else {
            return MCP.contenu(["open": false,
                                "note": "Aucun document n'est ouvert dans l'éditeur. mdviewer_open_document en ouvre un."])
        }
        var d = decrire(s)
        let autres = toutes.dropFirst().map(nomPourAssistant)
        if !autres.isEmpty { d["other_editors"] = autres }
        return MCP.contenu(d)
    }

    /// Le nom d'un éditeur ouvert, tel qu'un assistant peut le voir : jamais celui d'un document exclu.
    static func nomPourAssistant(_ s: SessionEdition) -> String {
        guard let c = cheminDansCoffre(s.url) else { return s.nom }
        return ProtectionAssistants.exclu(chemin: c) ? "(un document exclu des assistants)" : c
    }

    static let refusExclu = "Le document ouvert dans l'éditeur est dans un dossier que l'utilisateur a exclu des assistants : il n'est ni lu ni écrit."

    /// Un éditeur ouvert, pour l'assistant.
    static func decrire(_ s: SessionEdition) -> [String: Any] {
        // 1.7 — un document d'un dossier exclu : rien de son nom, de son texte, de la sélection.
        if let c = cheminDansCoffre(s.url), ProtectionAssistants.exclu(chemin: c) {
            return ["open": true, "excluded": true, "note": refusExclu]
        }
        var d: [String: Any] = ["open": true, "file": s.nom]
        if let c = cheminDansCoffre(s.url) {
            d["path"] = c
            d["uri"] = uri(c)
        } else {
            d["outside_vault"] = true
            d["note"] = "Ce document n'est pas dans le coffre : les outils d'écriture ne l'atteignent pas."
        }
        // L'Atelier d'un Mac client : le coffre est ailleurs.
        if atelierSeul, let mac = ClientMac.partage.lien?.nomMac { d["vault_on"] = mac }
        d["title"] = EditionDocument.premierTitre(s.complet) ?? (s.nom as NSString).deletingPathExtension
        d["state"] = {
            switch s.etat {
            case .aJour: return "saved"
            case .modifie: return "modified"
            case .enregistrement: return "saving"
            case .conflit: return "conflict"
            case .erreur: return "error"
            }
        }()
        d["etag"] = HistoriqueEdition.empreinte(s.complet)
        d["chars"] = s.complet.count
        // 1.7 : « Montrer, puis appliquer ».
        if montrerAvant { d["shows_changes_before_applying"] = true }
        if let p = s.proposition { d["proposal"] = ["from": p.auteur ?? "", "waiting_for_user": true] }
        if let decision = s.derniereDecision { d["last_decision"] = decision }

        // La sélection et le curseur, dans le texte de l'éditeur (images repliées).
        let corps = s.corps
        let ns = corps as NSString
        guard let tv = s.vueTexte else { return d }
        let sel = tv.selectedRange
        let debut = min(max(0, sel.location), ns.length)
        let longueur = min(sel.length, ns.length - debut)
        if longueur > 0 {
            let texte = ns.substring(with: NSRange(location: debut, length: longueur))
            d["selection"] = ["text": couper(texte, 4000), "chars": texte.count]
        }
        let paragraphe = ns.paragraphRange(for: NSRange(location: debut, length: 0))
        let p = ns.substring(with: paragraphe).trimmingCharacters(in: .whitespacesAndNewlines)
        if !p.isEmpty { d["cursor_paragraph"] = couper(p, 1500) }
        let i = String.Index(utf16Offset: debut, in: corps)
        if let t = titres(corps).last(where: { $0.debut <= i }) {
            d["cursor_section"] = t.titre
        }
        return d
    }

    nonisolated private static func couper(_ s: String, _ max: Int) -> String {
        s.count > max ? String(s.prefix(max)) + "…" : s
    }

    /// Le chemin d'un fichier depuis la racine du coffre, s'il y est.
    static func cheminDansCoffre(_ u: URL) -> String? {
        // 1.7 — l'Atelier d'un Mac client : l'éditeur tient la copie en cache d'un document du Mac
        // qui garde le coffre ; son chemin est celui du document là-bas.
        if atelierSeul {
            guard let id = ClientMac.idDuCache(u), id.hasPrefix("coffre:") else { return nil }
            let c = String(id.dropFirst("coffre:".count))
            return c.hasPrefix("/") ? String(c.dropFirst()) : c
        }
        guard let r = VaultStore.partage.resolveFolder() else { return nil }
        let racine = r.cheminSansDisque + "/", p = u.cheminSansDisque
        guard p.hasPrefix(racine) else { return nil }
        return String(p.dropFirst(racine.count))
    }

    // MARK: - Ouvrir un document

    static func ouvrirDansEditeur(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        guard modificationAutorisee else { return (MCP.erreurOutil(lectureSeule ? refusLectureSeule : refusModification), nil) }
        let brut = a["path"]?.texteOuNil ?? ""
        if atelierSeul { return await ouvrirDocumentDuMac(brut) }
        guard let r = resoudre(vault, brut), r.downloaded, let racine = await vault.racineHorsFil() else {
            return (introuvable(vault, brut), nil)
        }
        let c = chemin(r)
        let u = r.url(dans: racine)
        if let s = SessionEdition.ouverte(pour: u) {
            var d = decrire(s)
            d["note"] = "Déjà ouvert dans l'éditeur."
            return (MCP.contenu(d), c)
        }
        if let autre = SessionEdition.toutes.first {
            let nom = nomPourAssistant(autre)
            return (MCP.erreurOutil("« \(nom) » est ouvert dans l'éditeur : l'utilisateur le ferme (Terminé) avant d'en ouvrir un autre. Rien n'a été ouvert."), nil)
        }
        guard let store = DocumentStore.actif ?? DocumentStore.principal else {
            return (MCP.erreurOutil("md Viewer n'a pas de fenêtre ouverte : l'utilisateur en ouvre une."), nil)
        }
        store.editionDemandee = u
        store.ouvrirRapportHorsFil(r)
        // L'éditeur s'ouvre une fois le document lu et affiché : quelques secondes au plus.
        for _ in 0..<40 {
            try? await Task.sleep(for: .milliseconds(250))
            if let s = SessionEdition.ouverte(pour: u) {
                var d = decrire(s)
                d["note"] = "Ouvert dans l'éditeur. Chaque écriture (mdviewer_update_document, mdviewer_insert_markdown, mdviewer_insert_mermaid) s'y verra en direct."
                return (MCP.contenu(d), c)
            }
        }
        return (MCP.contenu(["open": false, "path": c,
                             "note": "md Viewer ouvre le document, mais l'éditeur ne s'est pas encore montré (document en lecture seule, ou fenêtre en arrière-plan). Vérifier avec mdviewer_editor_state."]), c)
    }

    // MARK: - L'Atelier d'un Mac client (1.7)

    /// Ouvre dans l'éditeur d'ici un document du Mac qui garde le coffre : sa copie en cache, mise à
    /// jour par le Mac (`ClientMac.ouvrir`). Mêmes règles que sur le Mac : un seul éditeur à la fois.
    private static func ouvrirDocumentDuMac(_ brut: String) async -> (Data, String?) {
        let client = ClientMac.partage
        guard client.actif else {
            return (MCP.erreurOutil("Ce Mac n'est relié à aucun Mac qui garde un coffre : rien n'a été ouvert."), nil)
        }
        guard let id = client.idPourChemin(brut), let u = ClientMac.cheminCache(id) else {
            return (MCP.erreurOutil("« \(brut) » n'est pas dans le coffre de « \(client.lien?.nomMac ?? "Mac") » (ou la liste de ses documents n'est pas encore arrivée). Rien n'a été ouvert."), nil)
        }
        let c = cheminDansCoffre(u) ?? brut
        // Un dossier exclu par le Mac du coffre : pour un assistant, ce document n'existe pas.
        guard !ProtectionAssistants.exclu(chemin: c) else {
            return (MCP.erreurOutil("« \(brut) » n'est pas dans le coffre de « \(client.lien?.nomMac ?? "Mac") » (ou la liste de ses documents n'est pas encore arrivée). Rien n'a été ouvert."), nil)
        }
        if let s = SessionEdition.ouverte(pour: u) {
            var d = decrire(s)
            d["note"] = "Déjà ouvert dans l'éditeur."
            return (MCP.contenu(d), c)
        }
        if let autre = SessionEdition.toutes.first {
            let nom = nomPourAssistant(autre)
            return (MCP.erreurOutil("« \(nom) » est ouvert dans l'éditeur : l'utilisateur le ferme (Terminé) avant d'en ouvrir un autre. Rien n'a été ouvert."), nil)
        }
        guard let store = DocumentStore.actif ?? DocumentStore.principal else {
            return (MCP.erreurOutil("md Viewer n'a pas de fenêtre ouverte : l'utilisateur en ouvre une."), nil)
        }
        store.editionDemandee = u
        client.ouvrir(id, chercher: nil, store: store)
        // Le document vient du Mac s'il a changé : quelques secondes de plus.
        for _ in 0..<60 {
            try? await Task.sleep(for: .milliseconds(250))
            if let s = SessionEdition.ouverte(pour: u) {
                var d = decrire(s)
                d["note"] = "Ouvert dans l'éditeur de ce Mac. Chaque écriture (mdviewer_editor_replace, mdviewer_editor_insert, mdviewer_editor_delete) s'y verra en direct, puis partira au Mac qui garde le coffre."
                return (MCP.contenu(d), c)
            }
        }
        return (MCP.contenu(["open": false, "path": c,
                             "note": "md Viewer ouvre le document, mais l'éditeur ne s'est pas encore montré (le Mac qui garde le coffre tarde, ou la fenêtre est en arrière-plan). Vérifier avec mdviewer_editor_state."]), c)
    }
}
