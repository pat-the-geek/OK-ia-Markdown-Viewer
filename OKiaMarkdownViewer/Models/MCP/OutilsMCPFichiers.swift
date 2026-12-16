import Foundation

/// 1.7 (1 sexies) — Renommer ou déplacer un document du coffre, à la demande de l'utilisateur
/// (`mdviewer_move_document`). Jamais par-dessus un autre fichier ; jamais hors du coffre ;
/// l'historique des versions et les récents suivent le fichier, les annotations et les révisions
/// sont dedans.
extension OutilsMCPCoffre {

    static let outilsFichiers: [MCP.Outil] = [
        MCP.Outil("mdviewer_move_document", "Renommer ou déplacer un document",
                  "Renomme un document du coffre (`new_name`), le déplace dans un autre dossier du coffre (`folder`, créé s'il n'existe pas ; vide : la racine), ou les deux, à la demande de l'utilisateur et si md Viewer l'autorise (can_edit_documents). Jamais par-dessus un fichier existant ; l'extension reste. Refusé si le document est ouvert dans l'éditeur. Rend le nouveau `path`.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "new_name": .texte("Le nouveau nom, sans dossier (l'extension .md est gardée)."),
                               "folder": .texte("Le dossier de destination depuis la racine du coffre (« Projets/2026 » ; vide : la racine).")],
                  requis: ["path"], ecrit: true, idempotent: false),
    ]

    /// Un nom de fichier sûr : pas de séparateur, pas de point en tête, pas de caractère de contrôle.
    nonisolated static func nomPropre(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, t.count <= 200, !t.hasPrefix("."), !t.contains("/"), !t.contains(":"),
              t.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) else { return nil }
        return t
    }

    /// Un dossier sûr dans le coffre : des noms propres séparés par /, ni « . » ni « .. ».
    nonisolated static func dossierPropre(_ s: String) -> String? {
        let parties = s.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        var propres: [String] = []
        for p in parties {
            guard p != ".", p != "..", let n = nomPropre(p) else { return nil }
            propres.append(n)
        }
        return propres.joined(separator: "/")
    }

    static func deplacerDocument(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        guard modificationAutorisee else { return (MCP.erreurOutil(lectureSeule ? refusLectureSeule : refusModification), nil) }
        let brut = a["path"]?.texteOuNil ?? ""
        guard let r = resoudre(vault, brut), r.downloaded, let racine = await vault.racineHorsFil() else {
            return (introuvable(vault, brut), nil)
        }
        let c = chemin(r)
        let nouveauNom = a["new_name"]?.texteOuNil
        let dossierDemande = a["folder"]?.texteOuNil
        guard nouveauNom?.isEmpty == false || dossierDemande != nil else {
            return (MCP.erreurOutil("Donner `new_name`, `folder`, ou les deux."), nil)
        }
        let source = racine.appendingPathComponent(c)
        if SessionEdition.ouverte(pour: source) != nil {
            return (MCP.erreurOutil("Ce document est ouvert dans l'éditeur : l'utilisateur le ferme (Terminé) avant qu'il soit renommé ou déplacé. Rien n'a bougé."), nil)
        }
        let ext = source.pathExtension.isEmpty ? "md" : source.pathExtension
        var nom = source.deletingPathExtension().lastPathComponent
        if let n = nouveauNom, !n.isEmpty {
            var sans = n
            if (n as NSString).pathExtension.lowercased() == ext.lowercased() { sans = (n as NSString).deletingPathExtension }
            guard let p = nomPropre(sans) else {
                return (MCP.erreurOutil("Ce nom ne convient pas (ni /, ni :, ni point en tête). Rien n'a bougé."), nil)
            }
            nom = p
        }
        let dossier: String
        if let d = dossierDemande {
            guard let p = dossierPropre(d) else {
                return (MCP.erreurOutil("Ce dossier ne convient pas (ni .., ni :, ni point en tête). Rien n'a bougé."), nil)
            }
            dossier = p
        } else {
            dossier = (c as NSString).deletingLastPathComponent
        }
        let nouveau = (dossier.isEmpty ? "" : dossier + "/") + nom + "." + ext
        guard nouveau != c else { return (MCP.contenu(["path": c, "moved": false, "note": "Rien à changer."]), c) }

        let resultat = await Task.detached(priority: .userInitiated) { () -> Refus? in
            let acces = racine.startAccessingSecurityScopedResource()
            defer { if acces { racine.stopAccessingSecurityScopedResource() } }
            let cible = racine.appendingPathComponent(nouveau)
            // Seulement une différence de casse (« notes.md » → « Notes.md ») : le même fichier sur APFS.
            let memeFichier = nouveau.lowercased() == c.lowercased()
            if !memeFichier, FileManager.default.fileExists(atPath: cible.path) {
                return Refus(message: "« \(nouveau) » existe déjà dans le coffre : rien n'a bougé. Choisir un autre nom.")
            }
            do {
                try FileManager.default.createDirectory(at: cible.deletingLastPathComponent(), withIntermediateDirectories: true)
            } catch {
                return Refus(message: "Le dossier n'a pas pu être créé (\(error.localizedDescription)) : rien n'a bougé.")
            }
            var refus: Refus?
            var erreur: NSError?
            let coordination = NSFileCoordinator()
            coordination.coordinate(writingItemAt: source, options: .forMoving, writingItemAt: cible, options: .forReplacing,
                                    error: &erreur) { de, vers in
                do {
                    try FileManager.default.moveItem(at: de, to: vers)
                    coordination.item(at: de, didMoveTo: vers)
                } catch {
                    refus = Refus(message: "Le document n'a pas pu être déplacé (\(error.localizedDescription)) : il est toujours là.")
                }
            }
            if let erreur { return Refus(message: erreur.localizedDescription) }
            if refus == nil {
                // L'historique des versions est rangé sous l'empreinte du chemin : il suit le fichier.
                let ancien = HistoriqueEdition.dossier(source), suivant = HistoriqueEdition.dossier(cible)
                if FileManager.default.fileExists(atPath: ancien.path), !FileManager.default.fileExists(atPath: suivant.path) {
                    try? FileManager.default.moveItem(at: ancien, to: suivant)
                }
                // 1.7 : la version lue aussi (le bandeau « Depuis votre lecture… »).
                VersionsLues.suivre(de: source, vers: cible)
            }
            return refus
        }.value
        if let resultat { return (MCP.erreurOutil(resultat.message), nil) }
        let cible = racine.appendingPathComponent(nouveau)
        RenommagesCoffre.noter(de: source, vers: cible, racine: racine)
        if RecentFilesStore.partage.contient(url: source) {
            RecentFilesStore.partage.retirer(url: source)
            RecentFilesStore.partage.add(url: cible)
        }
        relireLeCoffre(vault)
        return (MCP.contenu(["from": c, "path": nouveau, "uri": uri(nouveau), "moved": true,
                             "note": "Fait. Les liens vers l'ancien nom dans d'autres documents ne sont pas réécrits."]), nouveau)
    }
}
