import Foundation

// 1.7 — Le Markdown d'un modèle préparé par Apple Intelligence (`ModeleIA`) : écrit par le code, à
// partir de ce que le modèle de langue a rempli. À part, pour les tests (cible TestsEditeur).
enum ModeleEcrit {
    /// Un nom de fichier sûr : une ligne, sans barre oblique ni point au début, 60 caractères au plus.
    nonisolated static func nomDeFichier(_ nom: String, sinon: String) -> String {
        func propre(_ s: String) -> String {
            var t = s.components(separatedBy: .newlines).joined(separator: " ")
                .replacingOccurrences(of: "/", with: " ").replacingOccurrences(of: "\\", with: " ")
                .replacingOccurrences(of: ":", with: " ")
                .split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
            while let p = t.first, p == "." || p == " " || p == "#" { t.removeFirst() }
            return String(t.prefix(60)).trimmingCharacters(in: .whitespaces)
        }
        let n = propre(nom)
        if !n.isEmpty { return n.prefix(1).uppercased() + n.dropFirst() }
        let s = propre(sinon)
        return s.isEmpty ? tr("Modèle") : s.prefix(1).uppercased() + s.dropFirst()
    }

    nonisolated static func markdown(but: String, champs: [(String, ChampsFormulaire.Sorte)],
                                     sections: [(String, String)]) -> String {
        func commentaire(_ s: String) -> String {
            let t = s.replacingOccurrences(of: "-->", with: "→").replacingOccurrences(of: "<!--", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? "" : "<!-- \(t) -->\n"
        }
        func ligne(_ s: String) -> String {
            s.components(separatedBy: .newlines).joined(separator: " ")
                .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "#:*")))
        }
        var s = "---\ntitre: {{title}}\ndate: {{date}}\n---\n\n# {{title}}\n\n"
        s += commentaire(but)
        let lesChamps = champs.compactMap { (l, sorte) -> String? in
            // Le libellé d'un champ ne commence ni par `-`, `#`, `[`… ni ne contient `::` (`ChampsFormulaire.motif`).
            var libelle = ligne(l).replacingOccurrences(of: "::", with: " ").replacingOccurrences(of: "`", with: "")
            while let p = libelle.first, "-+>[| ".contains(p) { libelle.removeFirst() }
            libelle = String(libelle.prefix(60)).trimmingCharacters(in: .whitespaces)
            guard !libelle.isEmpty else { return nil }
            let vide: String
            switch sorte {
            case .date: vide = tr("AAAA-MM-JJ")
            case .heure: vide = tr("HH:MM")
            case .caseACocher: vide = "[ ]"
            default: vide = "___"
            }
            return "- \(libelle):: \(vide)"
        }
        if !lesChamps.isEmpty { s += (s.hasSuffix("-->\n") ? "\n" : "") + lesChamps.joined(separator: "\n") + "\n" }
        for (titre, conseil) in sections {
            let t = ligne(titre)
            guard !t.isEmpty else { continue }
            s += "\n## \(t)\n\n" + commentaire(conseil)
        }
        return s
    }
}
