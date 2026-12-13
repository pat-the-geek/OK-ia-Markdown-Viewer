import Foundation

// 1.7 — Les formulaires (Patrick, 13/12/2026 : « pense à d'autres éléments qui permettrait de faire
// un formulaire (champs à saisir texte, date picker, et autre », « liste à choix », « regarde sur
// github si il existe déjà une norme »).
//
// Aucune norme : ni CommonMark ni GFM n'ont de champs, hors des cases `- [ ]`. L'écriture combine
// les deux conventions les plus répandues — le champ à la façon de Dataview (Obsidian), `Libellé::
// valeur`, la valeur dans la syntaxe classique des « Markdown Forms » (`___`, `(x) a ( ) b`,
// `{a, (b), c}`) :
//
//     Nom:: ___
//     Date d'arrivée:: AAAA-MM-JJ
//     Heure:: HH:MM
//     Personnes:: 2
//     Repas:: (x) viande ( ) végétarien
//     Pays:: {Suisse, (France), Italie}
//     J'accepte les conditions:: [ ]
//
// Le fichier se lit tel quel partout ; la réponse s'écrit dans le texte (`Nom:: Jean`,
// `Date d'arrivée:: 2026-12-20`), où les assistants la lisent et la remplissent par MCP. Le lecteur
// montre un vrai contrôle par champ (`render.js`, `transformChamps` et `poserChamps`) et l'écrit
// dans le fichier, comme les cases à cocher (`CasesACocher`). La page et l'app comptent les champs
// dans le même ordre, sur les mêmes lignes (`LignesDuDocument`).
enum ChampsFormulaire {
    enum Sorte: String, CaseIterable, Sendable {
        case texte, nombre, date, heure, caseACocher = "case", choix, liste
    }

    struct Champ: Equatable {
        var libelle: String
        var valeur: String
        var sorte: Sorte
        /// Les choix d'un choix unique ou d'une liste.
        var options: [String] = []
        /// Le choix retenu (vide : aucun).
        var retenu: String = ""
    }

    /// Une ligne de champ : la puce ou la citation, le libellé, `::`, la valeur (après un blanc).
    /// Un libellé ne commence ni par un blanc, ni par `:`, `` ` ``, `>`, `[`, `-`, `+`, `#` ou `|`
    /// (un titre, un tableau, une case) ; `**Libellé**` en gras, oui ; `std::vector` n'est pas un champ (pas de blanc après).
    static let motif = try? NSRegularExpression(
        pattern: #"^([ \t]*(?:>[ \t]?)*[ \t]*(?:(?:[-*+]|\d{1,9}[.)])[ \t]+)?)([^\s:`>\[\-+#|][^:`\n]{0,79}?)::(?:[ \t]+(.*?))?[ \t]*$"#)

    /// Le champ d'une ligne, et la place de sa valeur dans la ligne (après `::`).
    static func lire(_ ligne: String) -> (champ: Champ, valeur: NSRange, fin: Int)? {
        guard let motif else { return nil }
        let ns = ligne as NSString
        guard let m = motif.firstMatch(in: ligne, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let libelle = ns.substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespaces)
        guard !libelle.isEmpty, !libelle.contains("]("), !libelle.lowercased().hasPrefix("http") else { return nil }
        let r = m.range(at: 3)
        let valeur = r.location == NSNotFound ? "" : ns.substring(with: r)
        let fin = NSMaxRange(m.range(at: 2)) + 2
        return (analyser(libelle: libelle, valeur: valeur), r, fin)
    }

    /// La sorte d'un champ, d'après sa valeur.
    static func analyser(libelle: String, valeur brute: String) -> Champ {
        let v = brute.trimmingCharacters(in: .whitespaces)
        var c = Champ(libelle: libelle, valeur: v, sorte: .texte)
        if v.isEmpty || v.range(of: #"^_{2,}$"#, options: .regularExpression) != nil {
            c.valeur = ""
        } else if v.range(of: #"^\[[ xX]\]$"#, options: .regularExpression) != nil {
            c.sorte = .caseACocher
            c.valeur = v.lowercased() == "[x]" ? "x" : ""
        } else if v.hasPrefix("("), let (options, retenu) = boutons(v), options.count >= 2 {
            c.sorte = .choix
            c.options = options
            c.retenu = retenu
            c.valeur = retenu
        } else if v.hasPrefix("{"), v.hasSuffix("}") {
            c.sorte = .liste
            for brut in v.dropFirst().dropLast().split(separator: ",") {
                var o = brut.trimmingCharacters(in: .whitespaces)
                if o.count > 2, o.hasPrefix("("), o.hasSuffix(")") {
                    o = String(o.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
                    if c.retenu.isEmpty { c.retenu = o }
                }
                if !o.isEmpty { c.options.append(o) }
            }
            c.valeur = c.retenu
        } else if v.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil {
            c.sorte = .date
        } else if v.range(of: #"^[^\d\s:]{4}-[^\d\s:]{2}-[^\d\s:]{2}$"#, options: .regularExpression) != nil {
            c.sorte = .date
            c.valeur = ""
        } else if v.range(of: #"^\d{1,2}:\d{2}$"#, options: .regularExpression) != nil {
            c.sorte = .heure
        } else if v.range(of: #"^[^\d\s:]{2}:[^\d\s:]{2}$"#, options: .regularExpression) != nil {
            c.sorte = .heure
            c.valeur = ""
        } else if v.range(of: #"^-?\d+(?:[.,]\d+)?$"#, options: .regularExpression) != nil {
            c.sorte = .nombre
        }
        return c
    }

    /// `(x) viande ( ) végétarien` → les choix et celui qui est retenu.
    private static func boutons(_ v: String) -> ([String], String)? {
        guard let re = try? NSRegularExpression(pattern: #"\(([ xX]?)\)[ \t]*([^()]*)"#) else { return nil }
        let ns = v as NSString
        var options: [String] = [], retenu = ""
        var fin = 0
        for m in re.matches(in: v, range: NSRange(location: 0, length: ns.length)) {
            guard m.range.location == fin || ns.substring(with: NSRange(location: fin, length: m.range.location - fin))
                .trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            let o = ns.substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespaces)
            guard !o.isEmpty else { return nil }
            options.append(o)
            if !ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces).isEmpty, retenu.isEmpty { retenu = o }
            fin = NSMaxRange(m.range)
        }
        guard fin == ns.length else { return nil }
        return (options, retenu)
    }

    /// Les champs du document, dans l'ordre.
    static func champs(_ texte: String) -> [Champ] {
        LignesDuDocument.lignes(texte).compactMap { lire($0.1)?.champ }
    }

    /// La valeur écrite d'un champ de cette sorte, avec cette réponse. `videDate` et `videHeure` :
    /// ce qu'écrit une date ou une heure effacée (« AAAA-MM-JJ », « HH:MM » dans la langue de l'app).
    static func valeurEcrite(_ c: Champ, reponse: String, videDate: String = "AAAA-MM-JJ", videHeure: String = "HH:MM") -> String {
        let r = reponse.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        switch c.sorte {
        case .texte, .nombre: return r.isEmpty ? "___" : r
        case .date: return r.isEmpty ? videDate : r
        case .heure: return r.isEmpty ? videHeure : r
        case .caseACocher: return r.isEmpty ? "[ ]" : "[x]"
        case .choix: return c.options.map { ($0 == r ? "(x) " : "( ) ") + $0 }.joined(separator: " ")
        case .liste: return "{" + c.options.map { $0 == r ? "(\($0))" : $0 }.joined(separator: ", ") + "}"
        }
    }

    /// `texte` avec le champ `rang` rempli de `reponse`. Nil si le champ ne se retrouve pas, si son
    /// libellé n'est plus `libelle`, ou si la réponse n'est pas un de ses choix.
    static func remplir(_ texte: String, rang: Int, libelle: String, reponse: String,
                        videDate: String = "AAAA-MM-JJ", videHeure: String = "HH:MM") -> String? {
        guard rang >= 0 else { return nil }
        var lignes = texte.components(separatedBy: "\n")
        var n = 0
        for (i, ligne) in LignesDuDocument.lignes(texte) {
            guard let (c, place, fin) = lire(ligne) else { continue }
            defer { n += 1 }
            guard n == rang else { continue }
            guard c.libelle == libelle.trimmingCharacters(in: .whitespaces) else { return nil }
            if [.choix, .liste].contains(c.sorte), !reponse.isEmpty, !c.options.contains(reponse) { return nil }
            let nouvelle = valeurEcrite(c, reponse: reponse, videDate: videDate, videHeure: videHeure)
            let ns = ligne as NSString
            let debut = ns.substring(to: fin)
            let apres = place.location == NSNotFound ? "" : ns.substring(from: NSMaxRange(place))
            lignes[i] = debut + " " + nouvelle + apres
            return lignes.joined(separator: "\n")
        }
        return nil
    }

    /// La ligne d'un nouveau champ (Insérer › Champ de formulaire…).
    static func ligne(_ sorte: Sorte, libelle: String, options: [String] = [],
                      videDate: String = "AAAA-MM-JJ", videHeure: String = "HH:MM") -> String {
        let l = libelle.components(separatedBy: .newlines).joined(separator: " ")
            .replacingOccurrences(of: "::", with: ":").trimmingCharacters(in: CharacterSet(charactersIn: ": \t"))
        let opts = options.map { $0.replacingOccurrences(of: ",", with: " ").replacingOccurrences(of: "(", with: "")
            .replacingOccurrences(of: ")", with: "").replacingOccurrences(of: "{", with: "").replacingOccurrences(of: "}", with: "")
            .trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let c = Champ(libelle: l, valeur: "", sorte: sorte, options: opts)
        let v: String
        switch sorte {
        case .nombre: v = "0"
        case .choix where opts.count < 2, .liste where opts.isEmpty: v = "___"
        default: v = valeurEcrite(c, reponse: "", videDate: videDate, videHeure: videHeure)
        }
        return (l.isEmpty ? "?" : l) + ":: " + v
    }
}

/// Les lignes d'un document où peut se trouver une case ou un champ : hors de l'en-tête YAML, des
/// blocs de code (« ``` » ou « ~~~ », dans une citation aussi) et des commentaires HTML. La page
/// (`render.js`, `lignesDuDocument`) suit les mêmes règles : leurs rangs se répondent.
enum LignesDuDocument {
    static func lignes(_ texte: String) -> [(Int, String)] {
        let lignes = texte.components(separatedBy: "\n")
        var r: [(Int, String)] = []
        var dansEnTete = lignes.first?.trimmingCharacters(in: .whitespaces) == "---"
        var cloture: (Character, Int)?
        var dansCommentaire = false
        for (i, ligne) in lignes.enumerated() {
            if dansEnTete {
                let l = ligne.trimmingCharacters(in: .whitespaces)
                if i > 0, l == "---" || l == "..." { dansEnTete = false }
                continue
            }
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
            r.append((i, ligne))
        }
        return r
    }
}
