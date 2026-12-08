import Foundation

/// 1.7 — Lire et poser une propriété dans l'en-tête YAML d'un document (`---` … `---`), sans
/// toucher au reste. Sert aux couleurs des diagrammes (`diagram-colors`), gardées dans le fichier
/// (Patrick, 8/12/2026). Sans dépendance : les tests de l'éditeur le compilent tel quel.
enum EnteteYAML {
    /// La valeur d'une propriété de l'en-tête YAML (« cle: valeur », guillemets ôtés), nil sans elle.
    nonisolated static func propriete(_ cle: String, dans entete: String?) -> String? {
        guard let entete else { return nil }
        for ligne in entete.components(separatedBy: "\n") where ligne.hasPrefix(cle + ":") {
            let v = ligne.dropFirst(cle.count + 1).trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            return v.isEmpty ? nil : v
        }
        return nil
    }

    /// L'en-tête avec `cle: valeur` posée (remplacée si elle y est, ajoutée à la fin sinon), ou
    /// ôtée si `valeur` est nil. Sans en-tête, il en crée un (suivi d'une ligne vide) ; un en-tête
    /// devenu vide disparaît.
    nonisolated static func avec(_ entete: String?, cle: String, valeur: String?) -> String? {
        var lignes: [String] = []
        // Les fins de ligne après le `---` final, gardées telles quelles (une ligne vide avant le
        // texte reste) ; un en-tête nouveau est suivi d'une ligne vide.
        var suffixe = "\n\n"
        if let entete, entete.hasPrefix("---") {
            var l = entete.components(separatedBy: "\n")
            var n = 0
            while l.last == "" { l.removeLast(); n += 1 }
            guard l.count >= 2 else { return entete }
            lignes = Array(l.dropFirst().dropLast())
            suffixe = String(repeating: "\n", count: max(1, n))
        } else if valeur == nil {
            return entete
        }
        let k = lignes.firstIndex { $0.hasPrefix(cle + ":") }
        switch (k, valeur) {
        case let (k?, v?): lignes[k] = cle + ": " + v
        case let (nil, v?): lignes.append(cle + ": " + v)
        case let (k?, nil): lignes.remove(at: k)
        case (nil, nil): break
        }
        if lignes.isEmpty { return nil }
        return "---\n" + lignes.joined(separator: "\n") + "\n---" + suffixe
    }
}
