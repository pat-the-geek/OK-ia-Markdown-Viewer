import Foundation

/// 1.6 — Garder des documents à l'abri des assistants (TACHES-1.6.md, « Dix fonctions de plus »,
/// point 8 ; comme DEVONthink 4.3) : des dossiers du coffre exclus, et des motifs masqués avant
/// qu'un assistant lise quoi que ce soit.
///
/// - **Exclus** : un document d'un dossier exclu (ou de ses sous-dossiers) n'est ni lu, ni cherché,
///   ni listé par le serveur MCP, ni proposé par « Envoyer à un assistant », ni inscrit dans l'index
///   du coffre expliqué. Pour un assistant, il n'existe pas ; les entités qu'il est seul à citer non
///   plus.
/// - **Masqués** : les adresses courriel, les numéros de téléphone, les IBAN et les mots choisis
///   deviennent « [masqué] » dans tout ce que le serveur rend (outils, ressources, messages) et dans
///   le dossier d'« Envoyer à un assistant ». `vault_info` dit ce qui est exclu, jamais ce qui est
///   masqué.
///
/// Les réglages sont ceux de l'appareil (`UserDefaults`), lus de n'importe quel fil.
enum ProtectionAssistants {
    static let cleDossiers = "okia.assistants.dossiersExclus"
    static let cleCourriels = "okia.assistants.masquerCourriels"
    static let cleTelephones = "okia.assistants.masquerTelephones"
    static let cleIBAN = "okia.assistants.masquerIBAN"
    /// Les mots à masquer, séparés par des virgules ou des retours à la ligne.
    static let cleMots = "okia.assistants.motsMasques"

    static let marque = "[masqué]"

    // MARK: - Les dossiers exclus

    nonisolated static var dossiersExclus: [String] {
        (UserDefaults.standard.stringArray(forKey: cleDossiers) ?? [])
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")) }
            .filter { !$0.isEmpty }
    }

    nonisolated static func ecrireDossiers(_ d: [String]) {
        let propres = d.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")) }.filter { !$0.isEmpty }
        UserDefaults.standard.set(Array(Set(propres)).sorted(), forKey: cleDossiers)
    }

    /// Un chemin depuis la racine du coffre (« Clients/2026/a.md ») est-il dans un dossier exclu ?
    nonisolated static func exclu(chemin: String) -> Bool {
        let dossiers = dossiersExclus
        guard !dossiers.isEmpty else { return false }
        let c = chemin.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")).precomposedStringWithCanonicalMapping
        return dossiers.contains { d in
            let d = d.precomposedStringWithCanonicalMapping
            return c == d || c.hasPrefix(d + "/")
        }
    }

    nonisolated static func exclu(_ r: VaultReport) -> Bool {
        exclu(chemin: r.subfolder.isEmpty ? r.name : r.subfolder + "/" + r.name)
    }

    /// Un identifiant de l'index (celui d'un rapport, « sous-dossier/nom » ; « coffre:… » ; un
    /// document analysé, « analyse:… », jamais exclu : il n'est pas dans le coffre).
    nonisolated static func exclu(id: String) -> Bool {
        guard !id.hasPrefix("analyse:") else { return false }
        let brut = id.hasPrefix("coffre:") ? String(id.dropFirst("coffre:".count)) : id
        return exclu(chemin: brut)
    }

    // MARK: - Le masquage

    nonisolated static var motsMasques: [String] {
        (UserDefaults.standard.string(forKey: cleMots) ?? "")
            .split(whereSeparator: { $0 == "," || $0 == "\n" || $0 == ";" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.count >= 2 }
    }

    nonisolated static var masquageActif: Bool {
        let d = UserDefaults.standard
        return d.bool(forKey: cleCourriels) || d.bool(forKey: cleTelephones) || d.bool(forKey: cleIBAN) || !motsMasques.isEmpty
    }

    /// Le texte, ses courriels, téléphones, IBAN et mots choisis remplacés par « [masqué] ».
    nonisolated static func masquer(_ texte: String) -> String {
        let d = UserDefaults.standard
        var t = texte
        if d.bool(forKey: cleCourriels) {
            t = t.replacingOccurrences(of: #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#,
                                       with: marque, options: .regularExpression)
        }
        if d.bool(forKey: cleIBAN) {
            // Deux lettres, deux chiffres, puis des groupes : « CH93 0076 2011 6238 5295 7 ».
            t = t.replacingOccurrences(of: #"\b[A-Z]{2}\d{2}(?: ?[A-Z0-9]{4}){2,7}(?: ?[A-Z0-9]{1,4})?\b"#,
                                       with: marque, options: .regularExpression)
        }
        if d.bool(forKey: cleTelephones) {
            // International (+41, 0041) ou national commençant par 0 (« 021 555 12 34 ») : pas une
            // date (« 2026-11-29 »), pas un nombre décimal ; le point d'une fin de phrase ne l'empêche pas.
            t = t.replacingOccurrences(of: #"(?<![\w.])(?:\+|00)\d{1,3}(?:[ .\-]?\(?\d{1,4}\)?){2,5}\d(?![\w])"#,
                                       with: marque, options: .regularExpression)
            t = t.replacingOccurrences(of: #"(?<![\w.])0\d{1,2}(?:[ .\-/]?\d{2,3}){3,4}(?!\w|\.\d)"#,
                                       with: marque, options: .regularExpression)
        }
        for mot in motsMasques { t = masquerMot(mot, dans: t) }
        return t
    }

    /// Les chaînes d'un objet JSON (dictionnaires et tableaux parcourus), les clés laissées telles
    /// quelles.
    nonisolated static func masquerValeurs(_ v: Any) -> Any {
        switch v {
        case let s as String: return masquer(s)
        case let d as [String: Any]: return d.mapValues { masquerValeurs($0) }
        case let a as [Any]: return a.map { masquerValeurs($0) }
        default: return v
        }
    }

    /// Un mot entier, sans tenir compte de la casse ni des accents.
    nonisolated private static func masquerMot(_ mot: String, dans texte: String) -> String {
        var t = texte
        var debut = t.startIndex
        while let r = t.range(of: mot, options: [.caseInsensitive, .diacriticInsensitive], range: debut..<t.endIndex) {
            let avant = r.lowerBound > t.startIndex ? t[t.index(before: r.lowerBound)] : " "
            let apres = r.upperBound < t.endIndex ? t[r.upperBound] : " "
            if avant.isLetter || avant.isNumber || apres.isLetter || apres.isNumber {
                debut = r.upperBound
                continue
            }
            t.replaceSubrange(r, with: marque)
            debut = t.index(r.lowerBound, offsetBy: marque.count, limitedBy: t.endIndex) ?? t.endIndex
        }
        return t
    }
}
