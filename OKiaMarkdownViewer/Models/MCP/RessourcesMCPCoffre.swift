import Foundation

/// 1.6 — Les ressources MCP du coffre (TACHES-1.6.md, point B bis) : chaque document du coffre est
/// une ressource `mdviewer://coffre/{chemin}`, chaque entité de l'analyse une ressource
/// `mdviewer://entite/{qid ou nom}`. Un client qui sait joindre une ressource à la conversation
/// (Claude Desktop, VS Code) parcourt ainsi le coffre comme des fichiers, sans appeler d'outil.
///
/// Les mêmes règles que les outils : seuls les documents que le coffre liste se lisent ; le bloc des
/// annotations est retiré et les images `data:` deviennent « [image nom : texte] » ; rien ne s'écrit.
@MainActor
enum RessourcesMCPCoffre {

    static let prefixeDocument = "mdviewer://coffre/"
    static let prefixeEntite = "mdviewer://entite/"

    /// Au-delà, le document est coupé : la suite se lit avec `mdviewer_get_document`.
    private static let tailleMax = 400_000
    private static let parPage = 100

    // MARK: - Les adresses

    /// Les caractères gardés tels quels dans un segment d'adresse (RFC 3986, « unreserved »).
    nonisolated private static let nonReserves = CharacterSet(charactersIn:
        "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")

    nonisolated static func uriDocument(_ chemin: String) -> String {
        prefixeDocument + chemin.split(separator: "/", omittingEmptySubsequences: true)
            .map { String($0).addingPercentEncoding(withAllowedCharacters: nonReserves) ?? String($0) }
            .joined(separator: "/")
    }

    nonisolated static func uriEntite(_ cle: String) -> String {
        prefixeEntite + (cle.addingPercentEncoding(withAllowedCharacters: nonReserves) ?? cle)
    }

    /// Ce qui suit `prefixe`, décodé, sans la requête ni le fragment ; nil si l'adresse n'est pas
    /// de ce genre.
    nonisolated static func reste(_ uri: String, apres prefixe: String) -> String? {
        guard uri.lowercased().hasPrefix(prefixe) else { return nil }
        var r = String(uri.dropFirst(prefixe.count))
        if let i = r.firstIndex(where: { $0 == "?" || $0 == "#" }) { r = String(r[..<i]) }
        let segments = r.split(separator: "/", omittingEmptySubsequences: true)
            .map { $0.removingPercentEncoding ?? String($0) }
        return segments.isEmpty ? nil : segments.joined(separator: "/")
    }

    // MARK: - resources/list, resources/templates/list

    /// Les documents du coffre téléchargés sur l'appareil, du plus récent au plus ancien, par pages
    /// de cent (`nextCursor`).
    static func lister(curseur: String?) async -> [String: Any] {
        let vault = VaultStore.partage
        let disponibles = vault.reports.filter { $0.downloaded && !ProtectionAssistants.exclu($0) }
        let debut = min(max(Int(curseur ?? "") ?? 0, 0), disponibles.count)
        let page = disponibles[debut..<min(debut + parPage, disponibles.count)]
        let racine = await vault.racineHorsFil()
        var ressources: [[String: Any]] = []
        for r in page {
            let c = OutilsMCPCoffre.chemin(r)
            ressources.append([
                "uri": uriDocument(c),
                "name": c,
                "title": await OutilsMCPCoffre.titre(r, racine: racine),
                "mimeType": typeMime(c),
            ])
        }
        var res: [String: Any] = ["resources": ressources]
        if debut + page.count < disponibles.count { res["nextCursor"] = String(debut + page.count) }
        return res
    }

    static let modeles: [[String: Any]] = [
        ["uriTemplate": prefixeDocument + "{+path}",
         "name": "document",
         "title": "Un document du coffre",
         "description": "Un document du coffre, par son chemin depuis la racine (celui que rendent mdviewer_list_documents et mdviewer_search). Le bloc des annotations est retiré, les images intégrées deviennent « [image : texte] ».",
         "mimeType": "text/markdown"],
        ["uriTemplate": prefixeEntite + "{name}",
         "name": "entity",
         "title": "Une entité du coffre",
         "description": "La fiche d'une personne, organisation, lieu… trouvé par l'analyse du coffre, par son identifiant Wikidata (Q…) ou son nom : la même que mdviewer_get_entity.",
         "mimeType": "application/json"],
    ]

    nonisolated private static func typeMime(_ chemin: String) -> String {
        switch (chemin as NSString).pathExtension.lowercased() {
        case "txt", "text": return "text/plain"
        default: return "text/markdown"
        }
    }

    // MARK: - resources/read

    /// Le contenu d'une ressource, le document lu (pour le journal), ou un message d'erreur.
    static func lire(_ uri: String) async -> (contenu: [String: Any]?, document: String?, erreur: String?) {
        if let brut = reste(uri, apres: prefixeDocument) {
            let vault = VaultStore.partage
            guard let r = OutilsMCPCoffre.resoudre(vault, brut) else {
                return (nil, nil, "« \(brut) » n'est pas un document du coffre.")
            }
            guard r.downloaded else {
                return (nil, nil, "« \(brut) » est encore dans iCloud, pas téléchargé sur cet appareil.")
            }
            guard let (_, texte) = await OutilsMCPCoffre.texteDocument(vault, brut) else {
                return (nil, nil, "« \(brut) » ne se lit pas (fichier illisible ou absent).")
            }
            let c = OutilsMCPCoffre.chemin(r)
            var propre = await Task.detached { OutilsMCPCoffre.nettoyer(texte, notes: true) }.value
            if propre.count > tailleMax {
                propre = String(propre.prefix(tailleMax))
                    + "\n\n[… document coupé à \(tailleMax) caractères : la suite se lit avec mdviewer_get_document, path « \(c) », cursor « \(tailleMax) ».]\n"
            }
            return (["uri": uriDocument(c), "mimeType": typeMime(c), "text": ProtectionAssistants.masquer(propre)], c, nil)
        }
        if let cle = reste(uri, apres: prefixeEntite) {
            let qid = cle.range(of: #"^[Qq][0-9]+$"#, options: .regularExpression) != nil ? cle.uppercased() : nil
            let f = await OutilsMCPCoffre.ficheEntite(nom: qid == nil ? cle : nil, qid: qid)
            guard let fiche = f.fiche else { return (nil, nil, f.erreur) }
            let json = (try? JSONSerialization.data(withJSONObject: ProtectionAssistants.masquerValeurs(fiche), options: [.sortedKeys, .withoutEscapingSlashes, .prettyPrinted]))
                .map { String(decoding: $0, as: UTF8.self) } ?? "{}"
            return (["uri": uri, "mimeType": "application/json", "text": json], nil, nil)
        }
        return (nil, nil, "Adresse inconnue : \(uri). Les ressources du coffre commencent par \(prefixeDocument) ou \(prefixeEntite).")
    }
}
