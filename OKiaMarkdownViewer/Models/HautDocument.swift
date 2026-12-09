import Foundation

/// 1.7 — Le haut d'un document, ce que montre sa vignette (`RenduPage`) : chaque diagramme ou
/// formule de plus retarde la photo, et un rendu trop long est pris inachevé, sans ses diagrammes
/// (Patrick, 9/12/2026). La page s'arrête donc après quelques milliers de caractères ou avant le
/// troisième diagramme. Un bloc de code ouvert est refermé, l'en-tête YAML gardé entier, et les
/// définitions d'images (« [img3]: data:… », placées à la fin par l'import d'un Word ou d'un PDF)
/// sont gardées, sans quoi leurs images manquent.
enum HautDocument {
    static func texte(_ texte: String, caracteres: Int = 2_500, diagrammes: Int = 2) -> String {
        let lignes = texte.split(separator: "\n", omittingEmptySubsequences: false)
        var gardees: [Substring] = []
        var definitions: [Substring] = []
        var compte = 0, blocs = 0
        var cloture: Substring?          // la clôture du bloc de code ouvert (``` ou ~~~)
        var enTete = lignes.first.map { $0.trimmingCharacters(in: .whitespaces) == "---" } ?? false
        var coupe = false
        for (i, ligne) in lignes.enumerated() {
            let nue = ligne.drop(while: { $0 == " " })
            if coupe {
                if nue.hasPrefix("["), nue.contains("]: data:") { definitions.append(ligne) }
                continue
            }
            defer { if !coupe { gardees.append(ligne); compte += ligne.count + 1 } }
            if enTete {
                if i > 0, nue.trimmingCharacters(in: .whitespaces) == "---" { enTete = false }
                continue
            }
            if let c = cloture {
                if nue.hasPrefix(c) { cloture = nil }
                // Un bloc démesuré (un long listing) n'est pas gardé en entier.
                else if compte > caracteres * 4 { gardees.append(c); cloture = nil; coupe = true }
                continue
            }
            if nue.hasPrefix("```") || nue.hasPrefix("~~~") {
                let estDiagramme = nue.dropFirst(3).trimmingCharacters(in: .whitespaces)
                    .lowercased().hasPrefix("mermaid")
                if compte > caracteres || (estDiagramme && blocs >= diagrammes) { coupe = true; continue }
                if estDiagramme { blocs += 1 }
                cloture = nue.prefix(3)
            } else if compte > caracteres, !nue.isEmpty {
                coupe = true
            }
        }
        if let c = cloture { gardees.append(c) }
        return (gardees + definitions).joined(separator: "\n")
    }
}
