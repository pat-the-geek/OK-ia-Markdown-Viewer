import Foundation

// Les statistiques d'un document (1.7).
//
// Patrick, 12/12/2026 : « Fais le panneau statistiques mais très visuel ». On compte ce qu'on lit :
// ni la syntaxe Markdown, ni les blocs que l'app cache (révisions, annotations, notes de l'orateur),
// ni l'en-tête YAML. Le code, les diagrammes, les cartes et les formules sont comptés à part : ce
// sont des objets du document, pas des mots qu'on lit.
//
// Sans UI ni `tr()` : le calcul tourne hors du fil principal, sur de gros documents.

struct StatistiquesDocument: Sendable, Equatable {
    // Le texte
    var mots = 0
    var caracteres = 0
    var caracteresSansEspaces = 0
    var phrases = 0
    var paragraphes = 0
    var lignes = 0
    var motsDifferents = 0
    /// Les mots des paragraphes, pour la longueur moyenne d'une phrase.
    var motsDesPhrases = 0

    // De quoi il est fait : les mots par genre de bloc.
    var motsParagraphes = 0
    var motsListes = 0
    var motsCitations = 0
    var motsTableaux = 0
    var motsTitres = 0

    // La structure
    var titres = [Int](repeating: 0, count: 6)
    var elementsDeListe = 0
    var taches = 0
    var tachesFaites = 0
    var citations = 0
    var encadres = 0
    var notes = 0

    // Les objets
    var tableaux = 0
    /// Les photos et images bitmap (PNG, JPEG, HEIC, GIF…).
    var images = 0
    /// Les illustrations vectorielles : une image `.svg`, `data:image/svg+xml`, ou un `<svg>` écrit
    /// dans le document (Patrick, 12/12/2026 : « distinguer les illustrations SVG des images »).
    var illustrationsSVG = 0
    var liens = 0
    var diagrammes = 0
    var cartes = 0
    var formules = 0
    var separateurs = 0
    var diapositives: Int { separateurs > 0 ? separateurs + 1 : 0 }

    /// Le code, par étiquette (« swift », « » sans langage) : ses blocs et ses lignes, dans l'ordre
    /// d'apparition.
    var code: [(etiquette: String, blocs: Int, lignes: Int)] = []

    /// Les mots de chaque section (titres de niveau 1 et 2), dans l'ordre du document.
    var sections: [(titre: String, mots: Int)] = []

    var minutesLecture: Double { Double(mots) / 230 }
    var minutesParole: Double { Double(mots) / 150 }
    var motsParPhrase: Double { phrases > 0 ? Double(motsDesPhrases) / Double(phrases) : 0 }

    static func == (a: Self, b: Self) -> Bool {
        a.mots == b.mots && a.caracteres == b.caracteres && a.lignes == b.lignes && a.titres == b.titres
            && a.code.map(\.etiquette) == b.code.map(\.etiquette) && a.sections.map(\.titre) == b.sections.map(\.titre)
    }
}

enum CalculStatistiques {
    private enum Genre { case paragraphe, liste, citation, tableau, titre }

    private static func re(_ p: String) -> NSRegularExpression? { try? NSRegularExpression(pattern: p) }
    nonisolated(unsafe) private static let commentaires = re(#"<!--[\s\S]*?-->"#)
    nonisolated(unsafe) private static let enteteYAML = re(#"\A---\r?\n[\s\S]*?\r?\n(---|\.\.\.)[ \t]*(\r?\n|\z)"#)
    nonisolated(unsafe) private static let image = re(#"!\[([^\]]*)\]\([^)]*\)|<img\b[^>]*>"#)
    nonisolated(unsafe) private static let lien = re(#"\[([^\]]+)\]\([^)]+\)"#)
    nonisolated(unsafe) private static let lienSeul = re(#"(?<!!)\[[^\]]+\]\([^)]+\)"#)
    nonisolated(unsafe) private static let lienAuto = re(#"<https?://[^>\s]+>|(?<![(<\]"'=])\bhttps?://[^\s)<>\]]+"#)
    nonisolated(unsafe) private static let wiki = re(#"\[\[([^\]|]+)(\|([^\]]+))?\]\]"#)
    nonisolated(unsafe) private static let marqueListe = re(#"^\s*([-*+]|\d{1,9}[.)])\s+"#)
    nonisolated(unsafe) private static let tache = re(#"^\s*([-*+]|\d{1,9}[.)])\s+\[([ xX])\]\s"#)
    nonisolated(unsafe) private static let separateurTableau = re(#"^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$"#)
    nonisolated(unsafe) private static let noteDefinie = re(#"^\[\^[^\]]+\]:"#)
    nonisolated(unsafe) private static let regle = re(#"^\s{0,3}((-\s*){3,}|(\*\s*){3,}|(_\s*){3,})$"#)
    nonisolated(unsafe) private static let baliseHTML = re(#"<[^>]+>"#)
    nonisolated(unsafe) private static let ponctuationMarkdown = re(#"[*_~`#>|]+|\[[ xX]\]|\[\^[^\]]+\]"#)

    nonisolated static func calculer(_ brut: String) -> StatistiquesDocument {
        var s = StatistiquesDocument()
        var texte = brut.replacingOccurrences(of: "\r\n", with: "\n")
        texte = remplacer(commentaires, dans: texte, par: "")
        texte = remplacer(enteteYAML, dans: texte, par: "")
        while texte.hasSuffix("\n") || texte.hasSuffix(" ") { texte.removeLast() }
        while texte.hasPrefix("\n") { texte.removeFirst() }

        let lignes = texte.isEmpty ? [] : texte.components(separatedBy: "\n")
        s.lignes = lignes.count

        var parGenre: [Genre: [String]] = [:]
        var phrasesTexte: [String] = []
        var tout: [String] = []
        var cloture: String?          // la clôture du bloc de code ouvert (``` ou ~~~)
        var etiquette = ""
        var dansFormule = false
        var dansSVG = false
        var dansParagraphe = false
        var dansCitation = false
        var paragrapheCourant: [String] = []
        var sectionTitre: String?
        var sectionMots = 0
        var sections: [(String, Int)] = []
        var ordreCode: [String] = []
        var blocsCode: [String: (Int, Int)] = [:]

        func finParagraphe() {
            if !paragrapheCourant.isEmpty { phrasesTexte.append(paragrapheCourant.joined(separator: " ")) }
            paragrapheCourant = []
            dansParagraphe = false
        }
        func ajouter(_ ligne: String, _ g: Genre) {
            let lisible = lisible(ligne)
            guard !lisible.isEmpty else { return }
            parGenre[g, default: []].append(lisible)
            tout.append(lisible)
            sectionMots += compter(lisible)
        }
        func fermerSection() {
            if let t = sectionTitre { sections.append((t, sectionMots)) }
            else if sectionMots > 0 { sections.append(("", sectionMots)) }
        }

        for (i, ligne) in lignes.enumerated() {
            let net = ligne.trimmingCharacters(in: .whitespaces)

            // Un bloc de code ouvert : ses lignes sont du code, jusqu'à la clôture.
            if let c = cloture {
                if net.hasPrefix(c), net.allSatisfy({ $0 == c.first }) { cloture = nil; continue }
                if !["mermaid", "leaflet", "math"].contains(etiquette) {
                    blocsCode[etiquette, default: (0, 0)].1 += 1
                }
                continue
            }
            // Un <svg> écrit dans le document : une illustration, pas du texte.
            if dansSVG {
                if net.range(of: "</svg>", options: .caseInsensitive) != nil { dansSVG = false }
                continue
            }
            if dansFormule {
                if net.hasSuffix("$$") { dansFormule = false }
                continue
            }
            if net.hasPrefix("```") || net.hasPrefix("~~~") {
                finParagraphe(); dansCitation = false
                let marque = String(net.prefix { $0 == net.first })
                cloture = marque
                etiquette = String(net.dropFirst(marque.count).trimmingCharacters(in: .whitespaces)
                    .split(whereSeparator: { $0 == " " || $0 == "{" }).first ?? "").lowercased()
                switch etiquette {
                case "mermaid": s.diagrammes += 1
                case "leaflet": s.cartes += 1
                case "math", "latex", "katex": etiquette = "math"; s.formules += 1
                default:
                    if blocsCode[etiquette] == nil { ordreCode.append(etiquette) }
                    blocsCode[etiquette, default: (0, 0)].0 += 1
                }
                continue
            }
            if net.hasPrefix("$$") {
                finParagraphe()
                s.formules += 1
                if !(net.count > 2 && net.hasSuffix("$$") && net.count >= 4) { dansFormule = true }
                continue
            }
            if net.isEmpty { finParagraphe(); dansCitation = false; continue }

            // Les images et les liens, où qu'ils soient hors du code.
            for m in correspondances(image, net) {
                if m.range(of: "svg", options: .caseInsensitive) != nil { s.illustrationsSVG += 1 } else { s.images += 1 }
            }
            if net.range(of: "<svg", options: .caseInsensitive) != nil {
                s.illustrationsSVG += 1
                finParagraphe()
                if net.range(of: "</svg>", options: .caseInsensitive) == nil { dansSVG = true }
                continue
            }
            s.liens += nombre(lienSeul, net) + nombre(lienAuto, net) + nombre(wiki, net)

            if let h = titre(net) {
                finParagraphe(); dansCitation = false
                s.titres[h.niveau - 1] += 1
                if h.niveau <= 2 {
                    fermerSection()
                    sectionTitre = lisible(h.texte)
                    sectionMots = 0
                }
                ajouter(h.texte, .titre)
                continue
            }
            if correspond(regle, net) {
                finParagraphe(); dansCitation = false
                s.separateurs += 1
                continue
            }
            if net.hasPrefix(">") {
                finParagraphe()
                if !dansCitation {
                    dansCitation = true
                    if net.replacingOccurrences(of: " ", with: "").hasPrefix(">[!") { s.encadres += 1 } else { s.citations += 1 }
                }
                let contenu = net.drop { $0 == ">" || $0 == " " }
                if contenu.hasPrefix("[!") {
                    // « > [!NOTE] Titre » : le genre ne se lit pas, le titre si.
                    if let fin = contenu.firstIndex(of: "]") { ajouter(String(contenu[contenu.index(after: fin)...]), .citation) }
                } else {
                    ajouter(String(contenu), .citation)
                    paragrapheCourant.append(lisible(String(contenu)))
                    phrasesTexte.append(paragrapheCourant.joined(separator: " ")); paragrapheCourant = []
                }
                continue
            }
            dansCitation = false
            if correspond(separateurTableau, net), net.contains("-"), i > 0, lignes[i - 1].contains("|") {
                s.tableaux += 1
                continue
            }
            if net.hasPrefix("|") || (net.contains("|") && i + 1 < lignes.count && correspond(separateurTableau, lignes[i + 1]) && lignes[i + 1].contains("-")) {
                finParagraphe()
                ajouter(net.replacingOccurrences(of: "|", with: " "), .tableau)
                continue
            }
            if correspond(noteDefinie, net) {
                finParagraphe()
                s.notes += 1
                if let fin = net.range(of: "]:") { ajouter(String(net[fin.upperBound...]), .paragraphe) }
                continue
            }
            if let m = marqueListe?.firstMatch(in: ligne, range: NSRange(ligne.startIndex..., in: ligne)),
               let r = Range(m.range, in: ligne) {
                finParagraphe()
                s.elementsDeListe += 1
                if let t = tache?.firstMatch(in: ligne, range: NSRange(ligne.startIndex..., in: ligne)),
                   let x = Range(t.range(at: 2), in: ligne) {
                    s.taches += 1
                    if ligne[x] != " " { s.tachesFaites += 1 }
                }
                ajouter(String(ligne[r.upperBound...]), .liste)
                continue
            }
            // De la prose : une suite de lignes forme un paragraphe. Une image seule n'en est pas un.
            if lisible(net).isEmpty { continue }
            if !dansParagraphe { s.paragraphes += 1; dansParagraphe = true }
            ajouter(net, .paragraphe)
            paragrapheCourant.append(lisible(net))
        }
        finParagraphe()
        fermerSection()

        s.motsParagraphes = (parGenre[.paragraphe] ?? []).reduce(0) { $0 + compter($1) }
        s.motsListes = (parGenre[.liste] ?? []).reduce(0) { $0 + compter($1) }
        s.motsCitations = (parGenre[.citation] ?? []).reduce(0) { $0 + compter($1) }
        s.motsTableaux = (parGenre[.tableau] ?? []).reduce(0) { $0 + compter($1) }
        s.motsTitres = (parGenre[.titre] ?? []).reduce(0) { $0 + compter($1) }
        s.mots = s.motsParagraphes + s.motsListes + s.motsCitations + s.motsTableaux + s.motsTitres

        let lisibleEntier = tout.joined(separator: "\n")
        s.caracteres = lisibleEntier.count
        s.caracteresSansEspaces = lisibleEntier.unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.contains($0) }.count

        var vocabulaire = Set<String>()
        lisibleEntier.enumerateSubstrings(in: lisibleEntier.startIndex..., options: .byWords) { m, _, _, _ in
            if let m { vocabulaire.insert(m.lowercased()) }
        }
        s.motsDifferents = vocabulaire.count

        // Passage par passage : entre deux paragraphes, Foundation compterait une phrase vide.
        for p in phrasesTexte {
            p.enumerateSubstrings(in: p.startIndex..., options: .bySentences) { m, _, _, _ in
                if let m, m.contains(where: \.isLetter) { s.phrases += 1 }
            }
            s.motsDesPhrases += compter(p)
        }

        s.code = ordreCode.map { ($0, blocsCode[$0]?.0 ?? 0, blocsCode[$0]?.1 ?? 0) }
        s.sections = sections.filter { $0.1 > 0 || !$0.0.isEmpty }
        return s
    }

    // MARK: - Outils

    nonisolated private static func compter(_ t: String) -> Int {
        var n = 0
        t.enumerateSubstrings(in: t.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in n += 1 }
        return n
    }

    /// Ce qu'on lit d'une ligne : l'image disparaît, le lien garde son texte, la syntaxe s'en va.
    nonisolated private static func lisible(_ ligne: String) -> String {
        var t = remplacer(image, dans: ligne, par: "")
        t = remplacer(wiki, dans: t, par: "$1")
        t = remplacer(lien, dans: t, par: "$1")
        t = remplacer(lienAuto, dans: t, par: "")
        t = remplacer(baliseHTML, dans: t, par: " ")
        t = remplacer(ponctuationMarkdown, dans: t, par: " ")
        return t.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    nonisolated private static func titre(_ net: String) -> (niveau: Int, texte: String)? {
        let n = net.prefix { $0 == "#" }.count
        guard (1...6).contains(n) else { return nil }
        let reste = net.dropFirst(n)
        guard reste.isEmpty || reste.first == " " || reste.first == "\t" else { return nil }
        var t = reste.trimmingCharacters(in: .whitespaces)
        while t.hasSuffix("#") { t.removeLast() }
        return (n, t.trimmingCharacters(in: .whitespaces))
    }

    nonisolated private static func remplacer(_ r: NSRegularExpression?, dans t: String, par modele: String) -> String {
        guard let r else { return t }
        return r.stringByReplacingMatches(in: t, range: NSRange(t.startIndex..., in: t), withTemplate: modele)
    }

    nonisolated private static func nombre(_ r: NSRegularExpression?, _ t: String) -> Int {
        r?.numberOfMatches(in: t, range: NSRange(t.startIndex..., in: t)) ?? 0
    }

    nonisolated private static func correspondances(_ r: NSRegularExpression?, _ t: String) -> [Substring] {
        guard let r else { return [] }
        return r.matches(in: t, range: NSRange(t.startIndex..., in: t)).compactMap { Range($0.range, in: t).map { t[$0] } }
    }

    nonisolated private static func correspond(_ r: NSRegularExpression?, _ t: String) -> Bool {
        r?.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) != nil
    }
}
