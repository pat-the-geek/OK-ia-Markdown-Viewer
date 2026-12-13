import Foundation

// 1.7 — Une case à cocher touchée dans le lecteur se coche (ou se décoche) dans le fichier
// (Patrick, 13/12/2026 : « si je clique sur la checkbox est-ce que cela l'active ou désactive ? »,
// puis « et donc, modifie le document »).
//
// La page numérote les cases dans l'ordre du document (`render.js`, `poserCases`) et envoie, avec
// le rang de la case touchée, le début du texte de son point. Le fichier relit ses cases dans le
// même ordre — celles d'une liste de tâches GFM (`- [ ] texte`, `1. [x] texte`, dans une citation
// aussi), hors de l'en-tête YAML, des blocs de code et des commentaires HTML — et ne touche à la
// case que si son texte commence comme celui de la page : un fichier qui ne correspond plus n'est
// pas modifié.
enum CasesACocher {
    /// Une case d'une liste de tâches : la puce, puis `[ ]` ou `[x]`, suivi d'un blanc ou de la fin.
    private static let motif = try? NSRegularExpression(
        pattern: #"^[ \t]*(?:>[ \t]?)*[ \t]*(?:[-*+]|\d{1,9}[.)])[ \t]+\[([ xX])\](?=[ \t]|$)"#)

    /// `texte` avec la case `rang` (0 pour la première du document) cochée ou décochée. Nil si elle
    /// ne se retrouve pas, ou si son texte ne commence pas comme `indice` (celui que montre la page).
    static func basculer(_ texte: String, rang: Int, coche: Bool, indice: String) -> String? {
        guard rang >= 0, let motif else { return nil }
        var lignes = texte.components(separatedBy: "\n")
        var n = 0
        var dansEnTete = lignes.first?.trimmingCharacters(in: .whitespaces) == "---"
        var cloture: (Character, Int)?
        var dansCommentaire = false
        for (i, ligne) in lignes.enumerated() {
            if dansEnTete {
                let l = ligne.trimmingCharacters(in: .whitespaces)
                if i > 0, l == "---" || l == "..." { dansEnTete = false }
                continue
            }
            // Un bloc de code (« ``` » ou « ~~~ », dans une citation aussi) : ses lignes ne sont pas
            // des cases.
            let nue = ligne.drop { $0 == " " || $0 == "\t" || $0 == ">" }
            if let (c, longueur) = cloture {
                let suite = nue.prefix { $0 == c }.count
                if suite >= longueur, nue.dropFirst(suite).allSatisfy({ $0 == " " || $0 == "\t" }) { cloture = nil }
                continue
            }
            if let c = nue.first, c == "`" || c == "~" {
                let suite = nue.prefix { $0 == c }.count
                if suite >= 3 { cloture = (c, suite); continue }
            }
            if dansCommentaire {
                if ligne.contains("-->") { dansCommentaire = false }
                continue
            }
            if nue.hasPrefix("<!--") {
                if !ligne.contains("-->") { dansCommentaire = true }
                continue
            }
            let ns = ligne as NSString
            guard let m = motif.firstMatch(in: ligne, range: NSRange(location: 0, length: ns.length)) else { continue }
            if n == rang {
                let suite = ns.substring(from: m.range.location + m.range.length)
                guard commencePareil(suite, indice) else { return nil }
                lignes[i] = ns.replacingCharacters(in: m.range(at: 1), with: coche ? "x" : " ")
                return lignes.joined(separator: "\n")
            }
            n += 1
        }
        return nil
    }

    /// Les lettres et les chiffres, sans casse ni accents : le Markdown de la ligne (`**gras**`,
    /// un lien) ne compte pas.
    private static func lettres(_ t: String) -> [Character] {
        Array(t.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .filter { $0.isLetter || $0.isNumber })
    }

    /// Les premières lettres de `indice` se retrouvent, dans l'ordre, dans la ligne (un lien y ajoute
    /// son adresse).
    private static func commencePareil(_ ligne: String, _ indice: String) -> Bool {
        let attendu = lettres(indice).prefix(12)
        guard !attendu.isEmpty else { return true }
        var i = attendu.startIndex
        for c in lettres(ligne) where c == attendu[i] {
            i = attendu.index(after: i)
            if i == attendu.endIndex { return true }
        }
        return false
    }
}
