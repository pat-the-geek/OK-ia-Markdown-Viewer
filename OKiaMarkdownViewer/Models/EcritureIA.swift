import Foundation
import NaturalLanguage

// 1.7 (1 ter) — Écrire avec l'IA de l'appareil : ce que le code fait lui-même, autour du modèle.
// Trouver les consignes `<!-- ia: … -->` et leur section, envelopper une formule KaTeX, poser un
// titre et un chapeau, relire (phrases trop longues, mots répétés, mots doublés). Sans modèle, donc
// testable et identique sur tous les appareils ; le modèle ne fait que rédiger.

/// Une consigne écrite dans le document : `<!-- ia: résumer la section en trois phrases -->`.
/// Exécutée sur demande ; elle disparaît quand sa proposition est acceptée (le texte rédigé prend sa
/// place). C'est la généralisation de l'import, qui rédige déjà ce que demandent les commentaires.
enum ConsignesIA {
    struct Consigne: Equatable {
        /// Le commentaire entier, dans le texte (unités UTF-16).
        let plage: NSRange
        /// Ce qui est demandé.
        let demande: String
        /// La section où elle est écrite (du titre qui la précède au titre suivant de même niveau ou
        /// plus haut), sans les consignes : le contexte du modèle, et la source des faits.
        let section: String
    }

    private static let motif = try! NSRegularExpression(
        pattern: #"<!--[ \t]*(?:ia|IA|ai|AI)[ \t]*:[ \t]*([\s\S]*?)[ \t]*-->"#)

    /// Toutes les consignes du texte, hors blocs de code.
    static func toutes(dans texte: String) -> [Consigne] {
        let ns = texte as NSString
        let code = plagesDeCode(texte)
        return motif.matches(in: texte, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            guard !code.contains(where: { NSLocationInRange(m.range.location, $0) }) else { return nil }
            let demande = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !demande.isEmpty else { return nil }
            return Consigne(plage: m.range, demande: demande, section: section(de: m.range, dans: texte))
        }
    }

    /// La consigne du curseur ; sinon la première après lui ; sinon la première du document.
    static func trouver(dans texte: String, curseur: Int) -> Consigne? {
        let l = toutes(dans: texte)
        return l.first { NSLocationInRange(curseur, $0.plage) || NSMaxRange($0.plage) == curseur }
            ?? l.first { $0.plage.location >= curseur }
            ?? l.first
    }

    /// La section qui contient `plage`, sans aucune consigne.
    static func section(de plage: NSRange, dans texte: String) -> String {
        let ns = texte as NSString
        var lignes: [(NSRange, Int)] = []   // chaque ligne et son niveau de titre (0 si ce n'en est pas un)
        var enCode = false
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: [.byLines, .substringNotRequired]) { _, r, _, _ in
            let l = ns.substring(with: r)
            let t = l.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("```") || t.hasPrefix("~~~") { enCode.toggle() }
            lignes.append((r, enCode ? 0 : niveauDeTitre(l)))
        }
        guard let ici = lignes.lastIndex(where: { $0.0.location <= plage.location }) else { return "" }
        var debut = 0, niveau = 0
        if let t = lignes[...ici].lastIndex(where: { $0.1 > 0 }) { debut = t; niveau = lignes[t].1 }
        var fin = lignes.count
        if let s = lignes[(ici + 1)...].firstIndex(where: { $0.1 > 0 && (niveau == 0 || $0.1 <= niveau) }) { fin = s }
        let a = lignes[debut].0.location
        let b = fin < lignes.count ? lignes[fin].0.location : ns.length
        let brut = ns.substring(with: NSRange(location: a, length: b - a))
        return motif.stringByReplacingMatches(in: brut, range: NSRange(location: 0, length: (brut as NSString).length),
                                              withTemplate: "")
            .replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func niveauDeTitre(_ ligne: String) -> Int {
        var n = 0
        for c in ligne { if c == "#" { n += 1 } else { break } }
        guard (1...6).contains(n) else { return 0 }
        let reste = ligne.dropFirst(n)
        return reste.isEmpty || reste.first == " " ? n : 0
    }

    /// Les blocs de code clôturés (```), où rien n'est une consigne ni une phrase à relire.
    static func plagesDeCode(_ texte: String) -> [NSRange] {
        guard let re = try? NSRegularExpression(pattern: #"(?m)^[ \t]*(```|~~~)[^\n]*\n[\s\S]*?^[ \t]*\1[^\n]*$"#) else { return [] }
        return re.matches(in: texte, range: NSRange(location: 0, length: (texte as NSString).length)).map(\.range)
    }
}

/// Une formule dite en mots, rendue en KaTeX (point 16 : `$…$` dans une ligne, `$$…$$` en bloc).
enum FormuleIA {
    /// Le LaTeX que rend le modèle, débarrassé de ce qui l'entoure (```latex, $, \( \), \[ \]).
    static func nettoyer(_ brut: String) -> String {
        var t = brut.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("```") {
            t = t.components(separatedBy: "\n").dropFirst().filter { !$0.hasPrefix("```") }.joined(separator: "\n")
        }
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        for (a, b) in [("$$", "$$"), ("\\[", "\\]"), ("\\(", "\\)"), ("$", "$")] where t.hasPrefix(a) && t.hasSuffix(b) && t.count > a.count + b.count {
            t = String(t.dropFirst(a.count).dropLast(b.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            break
        }
        // Une seule formule : la première ligne non vide si le modèle en a ajouté d'autres.
        if !t.contains("\\begin"), let l = t.components(separatedBy: "\n").first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
            t = l.trimmingCharacters(in: .whitespaces)
        }
        return t
    }

    /// `$…$` au milieu d'une phrase ; `$$…$$` sur ses propres lignes quand la sélection était un
    /// paragraphe à elle seule.
    static func envelopper(_ latex: String, bloc: Bool) -> String {
        bloc ? "$$\n\(latex)\n$$" : "$\(latex)$"
    }

    /// La sélection est-elle un paragraphe à elle seule (le début et la fin d'une ligne) ?
    static func estUnParagraphe(_ plage: NSRange, dans texte: String) -> Bool {
        let ns = texte as NSString
        let avant = plage.location == 0 || ns.substring(with: NSRange(location: plage.location - 1, length: 1)) == "\n"
        let fin = NSMaxRange(plage)
        let apres = fin >= ns.length || ns.substring(with: NSRange(location: fin, length: 1)) == "\n"
        return avant && apres
    }

    /// La formule et son explication, une phrase après elle : dans la ligne pour `$…$`, en dessous
    /// pour un bloc.
    static func avecExplication(_ passage: String, _ phrase: String) -> String {
        let p = passage.trimmingCharacters(in: .whitespacesAndNewlines)
        let e = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !e.isEmpty else { return p }
        return p.hasSuffix("$$") || p.hasSuffix("```") ? p + "\n\n" + e : p + " — " + e
    }
}

/// Un titre, un sous-titre et un chapeau, posés au-dessus du passage ; un titre déjà en tête du
/// passage est remplacé, à son niveau.
enum TitreIA {
    static func poser(sur passage: String, titre: String, sousTitre: String, chapeau: String, niveau n: Int = 1) -> String {
        var lignes = passage.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n")
        var niveau = min(6, max(1, n))
        if let p = lignes.first, ConsignesIA.niveauDeTitre(p) > 0 {
            niveau = ConsignesIA.niveauDeTitre(p)
            lignes.removeFirst()
            while lignes.first?.trimmingCharacters(in: .whitespaces).isEmpty == true { lignes.removeFirst() }
        }
        func propre(_ s: String) -> String {
            s.trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "#*_\"«» "))
                .replacingOccurrences(of: "\n", with: " ")
        }
        var r = String(repeating: "#", count: niveau) + " " + propre(titre)
        if !propre(sousTitre).isEmpty { r += "\n\n*" + propre(sousTitre) + "*" }
        let c = chapeau.trimmingCharacters(in: .whitespacesAndNewlines)
        if !c.isEmpty { r += "\n\n**" + c.replacingOccurrences(of: "**", with: "") + "**" }
        let reste = lignes.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return reste.isEmpty ? r : r + "\n\n" + reste
    }
}

extension TitreIA {
    /// Le niveau d'un titre posé à `position` : un cran sous le dernier titre qui précède (hors blocs
    /// de code) ; `#` en tête d'un document sans titre.
    static func niveau(a position: Int, dans texte: String) -> Int {
        let ns = texte as NSString
        let avant = ns.substring(to: min(position, ns.length))
        var dernier = 0, enCode = false
        for l in avant.components(separatedBy: "\n") {
            let t = l.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("```") || t.hasPrefix("~~~") { enCode.toggle(); continue }
            if !enCode, ConsignesIA.niveauDeTitre(l) > 0 { dernier = ConsignesIA.niveauDeTitre(l) }
        }
        return min(6, dernier + 1)
    }
}

/// La relecture faite par le code : les phrases trop longues, les mots répétés de près, les mots
/// doublés (« le le »). Le modèle n'y ajoute que les incohérences (deux dates pour un même fait).
enum Relecture {
    enum Genre: String, Equatable { case phraseLongue, repetition, motDouble, incoherence }

    struct Remarque: Equatable, Identifiable {
        let genre: Genre
        /// Ce qui est montré dans le texte (unités UTF-16).
        let plage: NSRange
        let extrait: String
        let detail: String
        var id: String { "\(genre.rawValue)-\(plage.location)-\(plage.length)" }
    }

    /// Au-delà, une phrase se lit mal à voix haute comme à l'écran.
    static let motsMax = 35
    /// Deux fois le même mot à moins de tant de mots d'écart.
    static let ecartRepetition = 12

    static func remarques(_ texte: String) -> [Remarque] {
        let lisible = masquer(texte)
        let ns = lisible as NSString
        var r: [Remarque] = []
        let tout = lisible.startIndex..<lisible.endIndex

        // Les phrases.
        let phrases = NLTokenizer(unit: .sentence)
        phrases.string = lisible
        phrases.enumerateTokens(in: tout) { plage, _ in
            let mots = compterMots(lisible[plage])
            if mots > motsMax {
                let p = NSRange(plage, in: lisible)
                let e = ns.substring(with: p).trimmingCharacters(in: .whitespacesAndNewlines)
                r.append(Remarque(genre: .phraseLongue, plage: p, extrait: e,
                                  detail: tr("Phrase de %d mots : coupez-la en deux ?", mots)))
            }
            return true
        }

        // Les mots.
        let jetons = NLTokenizer(unit: .word)
        jetons.string = lisible
        var mots: [(String, NSRange)] = []
        jetons.enumerateTokens(in: tout) { plage, _ in
            let m = String(lisible[plage])
            if m.contains(where: \.isLetter) { mots.append((m.lowercased(), NSRange(plage, in: lisible))) }
            return true
        }
        var signales = Set<Int>()
        // Un paragraphe (ligne vide) ou un titre remet la fenêtre à zéro : reprendre le mot du titre
        // dans la phrase qui suit est normal.
        var debutParagraphe = 0
        for (i, (m, p)) in mots.enumerated() {
            if i > 0, entreDeux(ns, mots[i - 1].1, p).contains("\n\n") { debutParagraphe = i }
            // Mot doublé : « le le », « que que ».
            if i > 0, mots[i - 1].0 == m, entreDeux(ns, mots[i - 1].1, p).allSatisfy({ $0 == " " }) {
                let tout = NSUnionRange(mots[i - 1].1, p)
                r.append(Remarque(genre: .motDouble, plage: tout, extrait: ns.substring(with: tout),
                                  detail: tr("Mot doublé")))
                signales.insert(i)
                continue
            }
            // Répétition : un mot de six lettres au moins, repris de près.
            guard m.count >= 6, !signales.contains(i) else { continue }
            let debut = max(debutParagraphe, i - ecartRepetition)
            if let j = mots[debut..<i].lastIndex(where: { $0.0 == m }), !signales.contains(j) {
                let tout = NSUnionRange(mots[j].1, p)
                r.append(Remarque(genre: .repetition, plage: p, extrait: ns.substring(with: tout),
                                  detail: tr("« %@ » répété de près", String(ns.substring(with: p)))))
                signales.insert(i)
            }
        }
        return r.sorted { $0.plage.location < $1.plage.location }
    }

    /// Le texte où ce qui n'est pas de la prose est remplacé par des blancs de même longueur (les
    /// positions restent celles du texte) : blocs de code, code dans la ligne, commentaires, adresses
    /// des liens, images repliées, en-tête YAML, lignes de tableau, syntaxe des titres et des listes.
    static func masquer(_ texte: String) -> String {
        let m = NSMutableString(string: texte)
        func blanchir(_ r: NSRange) {
            let s = m.substring(with: r)
            m.replaceCharacters(in: r, with: String(s.utf16.map { $0 == 10 ? "\n" : " " }.joined()))
        }
        let motifs = [
            #"(?s)\A---\n.*?\n---[ \t]*(?:\n|\z)"#,           // en-tête YAML
            #"(?m)^[ \t]*(```|~~~)[^\n]*\n[\s\S]*?^[ \t]*\1[^\n]*$"#,
            #"<!--[\s\S]*?-->"#,
            #"`[^`\n]+`"#,
            #"\$\$[\s\S]*?\$\$"#,
            #"⟦[^⟧]*⟧"#,
            #"\]\([^)\n]*\)"#,                               // adresse d'un lien
            #"https?://\S+"#,
            #"(?m)^[ \t]*\|.*$"#,                            // lignes de tableau
        ]
        for p in motifs {
            guard let re = try? NSRegularExpression(pattern: p) else { continue }
            for r in re.matches(in: m as String, range: NSRange(location: 0, length: m.length)).reversed() { blanchir(r.range) }
        }
        // Un titre ou un élément de liste finit une phrase : un point invisible n'est pas possible,
        // mais une ligne vide l'est. La syntaxe elle-même devient blanche.
        // Les titres entiers : ce sont des étiquettes, pas des phrases.
        if let re = try? NSRegularExpression(pattern: #"(?m)^[ \t]*#{1,6} .*$"#) {
            for r in re.matches(in: m as String, range: NSRange(location: 0, length: m.length)).reversed() { blanchir(r.range) }
        }
        if let re = try? NSRegularExpression(pattern: #"(?m)^[ \t]*([-*+] |\d+[.)] |> )"#) {
            for r in re.matches(in: m as String, range: NSRange(location: 0, length: m.length)).reversed() { blanchir(r.range(at: 1)) }
        }
        return m as String
    }

    /// Où est, dans `texte`, l'extrait que cite le modèle : tel quel, sans la casse, sinon par ses
    /// premiers mots (le modèle recopie rarement une phrase entière à la lettre).
    static func retrouver(_ extrait: String, dans texte: String) -> NSRange? {
        let ns = texte as NSString
        let e = extrait.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"«»“”.…")))
        guard e.count >= 2 else { return nil }
        for o: NSString.CompareOptions in [[], [.caseInsensitive, .diacriticInsensitive]] {
            let r = ns.range(of: e, options: o)
            if r.location != NSNotFound { return r }
        }
        let mots = e.split(whereSeparator: \.isWhitespace)
        for n in [6, 4, 3] where mots.count > n {
            let debut = mots.prefix(n).joined(separator: " ")
            let r = ns.range(of: debut, options: [.caseInsensitive, .diacriticInsensitive])
            if r.location != NSNotFound {
                // Jusqu'à la fin de la phrase.
                let reste = NSRange(location: NSMaxRange(r), length: ns.length - NSMaxRange(r))
                let fin = ns.rangeOfCharacter(from: CharacterSet(charactersIn: ".!?\n"), range: reste)
                return NSRange(location: r.location, length: (fin.location == NSNotFound ? ns.length : NSMaxRange(fin)) - r.location)
            }
        }
        return nil
    }

    private static func compterMots(_ s: Substring) -> Int {
        s.split(whereSeparator: { $0.isWhitespace }).filter { $0.contains(where: \.isLetter) || $0.contains(where: \.isNumber) }.count
    }

    private static func entreDeux(_ ns: NSString, _ a: NSRange, _ b: NSRange) -> String {
        let d = NSMaxRange(a)
        return d < b.location ? ns.substring(with: NSRange(location: d, length: b.location - d)) : ""
    }
}

/// 1.7 (1 ter) — Écrire une présentation : une diapositive, ses notes, son découpage. Les notes de
/// l'orateur sont les commentaires `<!-- … -->` de la diapositive, sauf les repères (`okia:…`) et
/// les consignes (`ia: …`), comme dans `presentation.js`.
enum DiapositiveIA {
    private static let motifNote = try! NSRegularExpression(
        pattern: #"<!--(?![ \t]*(?:okia|ia|IA|ai|AI)[ \t]*:)([\s\S]*?)-->"#)

    /// Le texte montré et les notes d'une diapositive.
    static func separer(_ diapo: String) -> (corps: String, notes: String) {
        let ns = diapo as NSString
        let code = ConsignesIA.plagesDeCode(diapo)
        var notes: [String] = []
        let m = NSMutableString(string: diapo)
        for r in motifNote.matches(in: diapo, range: NSRange(location: 0, length: ns.length)).reversed()
        where !code.contains(where: { NSLocationInRange(r.range.location, $0) }) {
            notes.insert(ns.substring(with: r.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines), at: 0)
            m.replaceCharacters(in: r.range, with: "")
        }
        let corps = (m as String).replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (corps, notes.filter { !$0.isEmpty }.joined(separator: "\n\n"))
    }

    /// La diapositive et ses notes, en commentaire à la fin (`--` ne vit pas dans un commentaire).
    static func avecNotes(_ corps: String, _ notes: String) -> String {
        let c = corps.trimmingCharacters(in: .whitespacesAndNewlines)
        let n = notes.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "--", with: "—")
        guard !n.isEmpty else { return c }
        return (c.isEmpty ? "" : c + "\n\n") + "<!--\n" + n + "\n-->"
    }

    /// Un paragraphe devenu diapositive : un titre, des puces ; le paragraphe lui-même devient ce
    /// qu'on dit (la note). `avant` / `apres` : il faut un `---` de ce côté pour en faire une
    /// diapositive à part.
    static func depuisParagraphe(titre: String, puces: [String], paragraphe: String,
                                 avant: Bool, apres: Bool) -> String {
        let t = titre.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "#*\"«» "))
        let p = puces.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "-•* ")) }
            .filter { !$0.isEmpty }
        var corps = "## " + t
        if !p.isEmpty { corps += "\n\n" + p.map { "- " + $0 }.joined(separator: "\n") }
        var r = avecNotes(corps, paragraphe)
        if avant { r = "---\n\n" + r }
        if apres { r += "\n\n---" }
        return r
    }

    /// Faut-il un `---` avant et après `plage` pour qu'elle devienne une diapositive à part ?
    static func bords(_ plage: NSRange, dans texte: String) -> (avant: Bool, apres: Bool) {
        let ns = texte as NSString
        let avant = ns.substring(to: min(plage.location, ns.length)).trimmingCharacters(in: .whitespacesAndNewlines)
        let apres = ns.substring(from: min(NSMaxRange(plage), ns.length)).trimmingCharacters(in: .whitespacesAndNewlines)
        let derniere = avant.components(separatedBy: "\n").last?.trimmingCharacters(in: .whitespaces) ?? ""
        let premiere = apres.components(separatedBy: "\n").first?.trimmingCharacters(in: .whitespaces) ?? ""
        return (!avant.isEmpty && derniere != "---", !apres.isEmpty && premiere != "---")
    }

    /// Une diapositive trop chargée, coupée en deux par le code : le titre en tête des deux (« … (suite) »
    /// sur la seconde), le contenu partagé à peu près par moitié — entre deux paragraphes ou deux
    /// puces, jamais dans un bloc de code ni dans un tableau —, les notes restent à la première, les
    /// repères (`okia:masquee`) sur les deux. Nil s'il n'y a qu'un bloc.
    static func couper(_ diapo: String) -> String? {
        let (corps, notes) = separer(diapo)
        var lignes = corps.components(separatedBy: "\n")
        // Les repères en tête (« <!-- okia:masquee --> »).
        var reperes: [String] = []
        while let l = lignes.first, l.trimmingCharacters(in: .whitespaces).hasPrefix("<!-- okia:") || l.trimmingCharacters(in: .whitespaces).isEmpty {
            if !l.trimmingCharacters(in: .whitespaces).isEmpty { reperes.append(l) }
            lignes.removeFirst()
        }
        var titre: String?
        if let l = lignes.first, ConsignesIA.niveauDeTitre(l) > 0 {
            titre = l
            lignes.removeFirst()
        }
        // Les unités : paragraphes, blocs (code, tableau, citation), puces d'une liste.
        struct Unite { var texte: String; var bloc: Int; var puce: Bool }
        var unites: [Unite] = []
        var bloc = 0, enCode = false, courant: [String] = [], puce = false
        func finir() {
            if !courant.isEmpty { unites.append(Unite(texte: courant.joined(separator: "\n"), bloc: bloc, puce: puce)) }
            courant = []; puce = false
        }
        for l in lignes {
            let t = l.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("```") || t.hasPrefix("~~~") { enCode.toggle(); courant.append(l); continue }
            if enCode { courant.append(l); continue }
            if t.isEmpty { finir(); bloc += 1; continue }
            let estPuce = l.range(of: #"^([-*+]|\d+[.)])[ \t]"#, options: .regularExpression) != nil
            if estPuce { finir(); puce = true }
            courant.append(l)
        }
        finir()
        guard unites.count >= 2 else { return nil }
        // La coupe la plus proche de la moitié du texte.
        let longueurs = unites.map { $0.texte.count }
        let total = longueurs.reduce(0, +)
        var meilleur = 1, ecart = Int.max, cumul = 0
        for k in 1..<unites.count {
            cumul += longueurs[k - 1]
            let e = abs(total - 2 * cumul)
            if e < ecart { ecart = e; meilleur = k }
        }
        func assembler(_ u: ArraySlice<Unite>) -> String {
            var r = "", precedent: Unite?
            for x in u {
                if let p = precedent { r += (p.puce && x.puce && p.bloc == x.bloc) ? "\n" : "\n\n" }
                r += x.texte
                precedent = x
            }
            return r
        }
        func diapositive(_ t: String?, _ contenu: String) -> String {
            (reperes + [t].compactMap { $0 }).joined(separator: "\n") + (reperes.isEmpty && t == nil ? "" : "\n\n") + contenu
        }
        let suite = titre.map { l -> String in
            let n = ConsignesIA.niveauDeTitre(l)
            let texte = String(l.dropFirst(n)).trimmingCharacters(in: .whitespaces)
            return String(repeating: "#", count: n) + " " + tr("%@ (suite)", texte)
        }
        let premiere = avecNotes(diapositive(titre, assembler(unites[..<meilleur])), notes)
        let seconde = diapositive(suite, assembler(unites[meilleur...]))
        return premiere + "\n\n---\n\n" + seconde
    }
}

/// 1.7 (1 quinquies) — Parler à l'IA : une phrase dite (ou tapée) devient une commande sur le
/// passage du curseur. Reconnue par des mots (français, anglais, allemand) : c'est sûr et immédiat,
/// là où le modèle classait « écris une note de l'orateur » en insertion. Ce qui n'est pas reconnu
/// part au modèle tel quel (`libre`) quand un passage est visé, sinon s'insère comme avant.
enum CommandeVocale {
    enum Cible: String, Equatable { case selection, phrase, paragraphe, section, diapositive, document }

    enum Action: Equatable {
        /// Une retouche du menu (`Retouche.rawValue` : ce fichier ne voit pas `Retouche`).
        case retouche(String)
        case deplacer(debut: Bool)
        case nouvelleDiapositive
        case inserer
        /// La phrase elle-même, appliquée au passage par le modèle.
        case libre
    }

    enum Reponse: Equatable { case garder, annuler }

    static func normaliser(_ s: String) -> String {
        " " + s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: #"[.,;:!?«»"]"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression) + " "
    }

    private static func dit(_ t: String, _ mots: [String]) -> Bool { mots.contains { t.contains($0) } }

    private static let motsDiapositive = ["diapositive", "diapo", " slide", " folie"]

    /// Le passage que la phrase désigne, s'il est nommé.
    static func cible(_ phrase: String) -> Cible? {
        let t = normaliser(phrase)
        if dit(t, ["selection", "auswahl", " selected", "markierte"]) { return .selection }
        if dit(t, ["cette phrase", "la phrase", "this sentence", "the sentence", "diesen satz", "den satz", "dieser satz"]) { return .phrase }
        if dit(t, ["paragraphe", "paragraph", "absatz", " passage", "ce texte", "this text", "diesen text"]) { return .paragraphe }
        if dit(t, ["section", "partie", "chapitre", "abschnitt", "kapitel"]) { return .section }
        if dit(t, motsDiapositive + ["celle-ci", "celle ci"]) { return .diapositive }
        if dit(t, ["document", "tout le texte", "whole text", "entire text", "dokument", "ganzen text"]) { return .document }
        if dit(t, [" ca ", " cela ", " ceci ", " ce ", " cet ", " cette ", " ces ", " this ", " that ", " these ", " das ",
                   " dies ", " diese ", " dieser ", " diesen ", " dieses "]) { return .selection }
        return nil
    }

    /// Ce que la phrase demande. `selection` : un passage est sélectionné ; `diaporama` : le
    /// document est une présentation (sinon, rien ne vise une diapositive).
    static func action(_ phrase: String, selection: Bool, diaporama: Bool) -> Action {
        let t = normaliser(phrase)
        let nommee = cible(phrase)
        let diapo = diaporama && dit(t, motsDiapositive + ["celle-ci", "celle ci"])
        if diaporama, dit(t, ["deplace", " move ", "verschieb", "mets cette diapo", "put this slide"]) {
            if dit(t, ["a la fin", "en dernier", "to the end", "at the end", " last", "ans ende", "zum schluss", "nach hinten"]) { return .deplacer(debut: false) }
            if dit(t, ["au debut", "en premier", "en tete", "to the start", "to the beginning", " first", "an den anfang", "nach vorne"]) { return .deplacer(debut: true) }
        }
        if diaporama, dit(t, ["note de l'orateur", "notes de l'orateur", "pour l'orateur", "notes d'orateur", "speaker note",
                              "presenter note", "sprechernotiz", "rednernotiz", "fur den sprecher", "notes de presentation"]) {
            return .retouche("notesProposees")
        }
        if diaporama, dit(t, ["decoupe", " coupe ", "divise", " separe", " split", " teile", "aufteil", "en deux", "in two", "in zwei"]) {
            return .retouche("couper")
        }
        if diaporama, dit(t, ["en diapositive", "en diapo", "into a slide", "to a slide", "zu einer folie", "in eine folie", "als folie"])
            || (diapo && [.paragraphe, .phrase].contains(nommee)) {
            return .retouche("enDiapositive")
        }
        if diapo, dit(t, ["ajoute", " cree", "nouvelle", " add ", "create", " new ", " fug", "erstell", " neue", "insere", "insert"]) {
            return .nouvelleDiapositive
        }
        // Une phrase nominale (« un tableau de 3 lignes ») : une insertion, comme les exemples.
        let nominale = t.range(of: #"^ (un|une|des|a|an|some|ein|eine|einen) "#, options: .regularExpression) != nil
        let reecrire = dit(t, ["reecri", "rewrite", "umschreib", "reformule", "rephrase", "umformulier"])
        if !reecrire, nominale || dit(t, [" ecris", " redige", " ajoute", " insere", " write", " add ", " insert", " draft",
                                          " schreib", " fug", " erganz", " verfass"]) {
            return .inserer
        }
        let retouches: [(String, [String])] = [
            ("expliquerFormule", []),
            ("enFormule", ["en formule", "une formule", "la formule", "formula", "latex", " als formel", " eine formel", "in formel"]),
            ("plusFormel", ["formel", "formal", "soutenu", "professionnel", "professional"]),
            ("plusCourt", ["raccourci", "plus court", "resume", "condense", "abrege", "shorten", "shorter", "summari", "kurz"]),
            ("plusSimple", ["plus simple", "simplifie", "simpler", "simplify", "einfacher", "vereinfach"]),
            ("plusClair", ["plus clair", "clarifie", "clearer", "clarify", "klarer", "verstandlich"]),
            ("orthographe", ["orthographe", "fautes", "corrige", "spelling", "typo", "grammar", "grammaire", "rechtschreib",
                             "tippfehler", "korrigier"]),
            ("enTableau", ["tableau", " table", "tabelle"]),
            ("enDiagramme", ["diagramme", "diagram", "schema", "flowchart", "organigramme", "mermaid"]),
            ("depuisNotes", ["en prose", "en phrases", "a partir des notes", "depuis les notes", "depuis ces notes", "from notes",
                             "from these notes", "into prose", "into sentences", "full sentences", "in satze", "ganze satze", "fliesstext"]),
            ("enListe", ["liste", " list", "puces", "bullet", "aufzahlung"]),
            ("titreEtChapeau", ["titre", " title", "headline", "uberschrift", "titel", "chapeau"]),
        ]
        let expliquer = dit(t, ["explique", "explain", "erklar", "en mots", "in words", "in worten"])
            && dit(t, ["formule", "formula", "formel", "equation", "gleichung"])
        let trouvee = expliquer ? "expliquerFormule"
            : retouches.dropFirst().first { dit(t, $0.1) }?.0
        // Transformer un passage suppose qu'il y en a un : sélectionné, ou nommé.
        let passage = selection || nommee != nil
        if let trouvee, passage { return .retouche(trouvee) }
        return passage ? .libre : .inserer
    }

    /// « garde », « annule » : la réponse à une proposition. Nil : une autre demande (« encore plus court »).
    static func reponse(_ phrase: String) -> Reponse? {
        let t = normaliser(phrase)
        if dit(t, [" garde", " accepte", " remplace ", " valide", " ok ", " oui ", " parfait", " c'est bon", " keep", " accept", " yes ",
                   " apply", " behalt", " ubernehm", " ja ", " passt"]) { return .garder }
        if dit(t, [" annule", " non ", " laisse tomber", " refuse", " cancel", " no ", " discard", " abbrech", " nein ", " verwerf"]) { return .annuler }
        return nil
    }

    // MARK: Les passages

    /// Le passage visé dans `texte` (le corps de l'éditeur), sans les blancs du bord.
    static func plage(_ c: Cible, selection: NSRange, dans texte: String) -> NSRange {
        let ns = texte as NSString
        switch c {
        case .selection: return selection.length > 0 ? selection : paragraphe(a: selection.location, dans: texte)
        case .paragraphe: return paragraphe(a: selection.location, dans: texte)
        case .phrase: return phrase(a: selection.location, dans: texte)
        case .section: return section(a: selection.location, dans: texte)
        case .diapositive: return MiseEnPageDiapositive.plageDiapositive(dans: texte, curseur: selection.location)
        case .document: return rogner(NSRange(location: 0, length: ns.length), dans: ns)
        }
    }

    static func rogner(_ r: NSRange, dans ns: NSString) -> NSRange {
        var r = r
        let blancs = CharacterSet.whitespacesAndNewlines
        while r.length > 0, let u = UnicodeScalar(ns.character(at: r.location)), blancs.contains(u) { r.location += 1; r.length -= 1 }
        while r.length > 0, let u = UnicodeScalar(ns.character(at: NSMaxRange(r) - 1)), blancs.contains(u) { r.length -= 1 }
        return r
    }

    /// Le paragraphe du curseur : entre deux lignes vides. Sur une ligne vide, le précédent.
    static func paragraphe(a curseur: Int, dans texte: String) -> NSRange {
        let ns = texte as NSString
        var lignes: [NSRange] = []
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: [.byLines, .substringNotRequired]) { _, r, _, _ in
            lignes.append(r)
        }
        guard !lignes.isEmpty else { return NSRange(location: 0, length: 0) }
        let vide = { (r: NSRange) in ns.substring(with: r).trimmingCharacters(in: .whitespaces).isEmpty }
        let c = min(max(0, curseur), ns.length)
        var i = lignes.lastIndex { $0.location <= c } ?? 0
        while i > 0 && vide(lignes[i]) { i -= 1 }
        if vide(lignes[i]) { i = lignes.firstIndex { !vide($0) } ?? i }
        var debut = i, fin = i
        while debut > 0 && !vide(lignes[debut - 1]) { debut -= 1 }
        while fin < lignes.count - 1 && !vide(lignes[fin + 1]) { fin += 1 }
        return rogner(NSRange(location: lignes[debut].location, length: NSMaxRange(lignes[fin]) - lignes[debut].location), dans: ns)
    }

    /// La phrase du curseur, dans son paragraphe.
    static func phrase(a curseur: Int, dans texte: String) -> NSRange {
        let p = paragraphe(a: curseur, dans: texte)
        let ns = texte as NSString
        let s = ns.substring(with: p)
        let d = NLTokenizer(unit: .sentence)
        d.string = s
        let c = min(max(0, curseur - p.location), (s as NSString).length)
        var r = NSRange(location: 0, length: (s as NSString).length)
        for t in d.tokens(for: s.startIndex..<s.endIndex) {
            let n = NSRange(t, in: s)
            if c >= n.location && c <= NSMaxRange(n) { r = n; break }
        }
        return rogner(NSRange(location: p.location + r.location, length: r.length), dans: ns)
    }

    /// La section du curseur, sans son titre : jusqu'au titre suivant de même niveau ou plus haut.
    static func section(a curseur: Int, dans texte: String) -> NSRange {
        let ns = texte as NSString
        let code = ConsignesIA.plagesDeCode(texte)
        var titres: [(r: NSRange, n: Int)] = []
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: .byLines) { l, r, _, _ in
            guard let l, !code.contains(where: { NSLocationInRange(r.location, $0) }) else { return }
            let n = ConsignesIA.niveauDeTitre(l)
            if n > 0 { titres.append((r, n)) }
        }
        let c = min(max(0, curseur), ns.length)
        guard let i = titres.lastIndex(where: { $0.r.location <= c }) else {
            let fin = titres.first?.r.location ?? ns.length
            return rogner(NSRange(location: 0, length: fin), dans: ns)
        }
        let debut = NSMaxRange(titres[i].r)
        let fin = titres[(i + 1)...].first { $0.n <= titres[i].n }?.r.location ?? ns.length
        return rogner(NSRange(location: debut, length: max(0, fin - debut)), dans: ns)
    }

    /// La diapositive du curseur déplacée au début ou à la fin du diaporama ; nil si elle y est déjà.
    static func deplacer(curseur: Int, debut: Bool, dans texte: String) -> String? {
        let ns = texte as NSString
        var morceaux: [String] = [], separateurs: [String] = []
        var depart = 0, dansCode = false, indice = 0
        let c = min(max(0, curseur), ns.length)
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: .byLines) { l, r, englobe, _ in
            let l = (l ?? "").trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("```") || l.hasPrefix("~~~") { dansCode.toggle(); return }
            guard !dansCode, l.range(of: #"^-{3,}$"#, options: .regularExpression) != nil else { return }
            morceaux.append(ns.substring(with: NSRange(location: depart, length: r.location - depart)))
            separateurs.append(l)
            if c >= NSMaxRange(englobe) { indice = morceaux.count }
            depart = NSMaxRange(englobe)
        }
        morceaux.append(ns.substring(from: depart))
        guard morceaux.count > 1 else { return nil }
        let cible = debut ? 0 : morceaux.count - 1
        guard indice != cible else { return nil }
        var m = morceaux.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let d = m.remove(at: indice)
        m.insert(d, at: cible)
        // Les blancs du début restent (le corps suit l'en-tête YAML, que l'éditeur tient à part).
        var r = String(texte.prefix { $0.isWhitespace }) + m[0]
        for (k, s) in separateurs.enumerated() { r += "\n\n" + s + "\n\n" + m[k + 1] }
        return r + (texte.hasSuffix("\n") ? "\n" : "")
    }
}
