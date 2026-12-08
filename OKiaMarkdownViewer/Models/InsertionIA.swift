import Foundation
import NaturalLanguage
import os
#if canImport(FoundationModels)
import FoundationModels
#endif

// 1.7 — « Écrire avec Apple Intelligence » dans l'éditeur, et par Siri (Patrick, 8/12/2026 :
// « ajoute la bio de Napoléon, insère un tableau markdown de 3 lignes et 4 colonnes, insère un
// diagramme mermaid qui représente un magic quadrant »).
//
// Le modèle de l'appareil comprend la demande et remplit une structure ; le code écrit le Markdown.
// Un tableau a donc toujours les dimensions demandées et un diagramme Mermaid se rend toujours : le
// modèle ne tape ni barres verticales ni syntaxe Mermaid.
//
// ⛔ Uniquement `SystemLanguageModel.default`, jamais Private Cloud Compute (décision du 25/10/2026).

enum InsertionIA {
    /// Ce qui a été inséré, pour la réponse de Siri.
    struct Resultat: Sendable {
        var markdown: String
        var resume: String
    }

    enum Erreur: LocalizedError {
        case indisponible, vide, echec
        var errorDescription: String? {
            switch self {
            case .indisponible: tr("Apple Intelligence n’est pas disponible sur cet appareil.")
            case .vide: tr("Dites ce qu’il faut insérer.")
            case .echec: tr("Le texte n’a pas pu être rédigé. Reformulez la demande ou réessayez.")
            }
        }
    }

    static var disponible: Bool {
        #if canImport(FoundationModels) && !os(tvOS)
        if case .available = SystemLanguageModel.default.availability { return true }
        #endif
        return false
    }

    /// Le Markdown à insérer pour `demande`. `contexte` : le titre du document et le passage du
    /// curseur, pour qu'un « tableau des villes » prenne celles du document.
    static func generer(_ demande: String, contexte: String) async throws -> Resultat {
        let d = demande.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !d.isEmpty else { throw Erreur.vide }
        #if canImport(FoundationModels) && !os(tvOS)
        guard disponible else { throw Erreur.indisponible }
        let c = String(contexte.prefix(1500))
        let genre = await comprendre(d)
        Logger(subsystem: "ch.ok-ia.markdownviewer", category: "insertion").info(
            "OKIA_INSERTION genre=\(String(describing: genre?.genre), privacy: .public) lignes=\(genre?.lignes ?? -1) colonnes=\(genre?.colonnes ?? -1) sujet=\(genre?.aUnSujet ?? false)")
        let r: Resultat?
        switch genre?.genre {
        case .tableau?: r = await tableau(d, c, genre!)
        case .quadrant?: r = await quadrant(d, c)
        case .flux?: r = await flux(d, c)
        case .chronologie?: r = await chronologie(d, c)
        default: r = await texte(d, c)
        }
        guard let r, !r.markdown.isEmpty else { throw Erreur.echec }
        return r
        #else
        throw Erreur.indisponible
        #endif
    }

    // MARK: Le Markdown, écrit par le code

    /// Un tableau aux dimensions demandées : l'en-tête, puis `lignes` lignes de `colonnes` cellules.
    nonisolated static func tableauMarkdown(entetes: [String], lignes: [[String]], nbLignes: Int, nbColonnes: Int) -> String {
        func cellule(_ s: String) -> String {
            s.replacingOccurrences(of: "|", with: "/").replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespaces)
        }
        func ajuste(_ l: [String], _ remplir: (Int) -> String) -> [String] {
            (0..<nbColonnes).map { i in i < l.count ? cellule(l[i]) : remplir(i) }
        }
        let tete = ajuste(entetes) { "\(tr("Colonne")) \($0 + 1)" }
        var s = "| " + tete.joined(separator: " | ") + " |\n"
        s += "|" + String(repeating: " --- |", count: nbColonnes) + "\n"
        for i in 0..<nbLignes {
            let l = ajuste(i < lignes.count ? lignes[i] : []) { _ in " " }
            s += "| " + l.joined(separator: " | ") + " |\n"
        }
        return s.trimmingCharacters(in: .newlines)
    }

    /// La ligne sous l'en-tête d'un tableau écrit par le modèle : « | — | — | » (un tiret long, que le
    /// modèle écrit volontiers) n'est pas un séparateur pour Markdown, le tableau ne se rendrait pas.
    nonisolated static func separateursRepares(_ md: String) -> String {
        md.components(separatedBy: "\n").map { ligne in
            let t = ligne.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("|"), t.hasSuffix("|"), t.count > 2,
                  t.contains(where: { "—–".contains($0) }),
                  t.allSatisfy({ "|:-—– ".contains($0) }) else { return ligne }
            let cellules = t.dropFirst().dropLast().split(separator: "|", omittingEmptySubsequences: false)
            return "|" + cellules.map { c -> String in
                let c = c.trimmingCharacters(in: .whitespaces)
                return " " + (c.hasPrefix(":") ? ":" : "") + "---" + (c.count > 1 && c.hasSuffix(":") ? ":" : "") + " |"
            }.joined()
        }.joined(separator: "\n")
    }

    /// Un libellé Mermaid sûr partout, pas seulement dans md Viewer (Patrick, 8/12/2026 : « pas
    /// d'accents ou caractères spéciaux ») : le Mermaid 11 de l'app accepte « é », « & », « ' »,
    /// mais le fichier est aussi lu ailleurs (GitHub, Obsidian, un Mermaid plus ancien).
    /// Gardés : lettres et chiffres ASCII, lettres des écritures non latines (japonais, russe…,
    /// qui n'ont pas d'équivalent ASCII), l'apostrophe, le tiret et le point. Les lettres latines
    /// accentuées perdent leur accent (é → e, œ → oe) ; tout le reste devient une espace.
    nonisolated static func mermaidSur(_ s: String) -> String {
        var sortie = ""
        for c in s.replacingOccurrences(of: "-->", with: " ") {
            if c.isASCII {
                sortie.append(c.isLetter || c.isNumber || "'-.".contains(c) ? c : " ")
            } else if "’ʼ‘".contains(c) {
                sortie.append("'")
            } else if let latin = Self.latinSansAccent(c) {
                sortie += latin
            } else {
                sortie.append(c.isLetter || c.isNumber ? c : " ")
            }
        }
        let t = sortie.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        // Un libellé fait d'un tiret ou d'un point seuls ne veut rien dire.
        return t.trimmingCharacters(in: CharacterSet(charactersIn: "'-. "))
    }

    /// « é » → « e », « œ » → « oe », « ß » → « ss » : une lettre latine accentuée en ASCII ; nil
    /// pour une lettre d'une autre écriture (le « й » russe reste « й »).
    nonisolated private static func latinSansAccent(_ c: Character) -> String? {
        guard let v = c.unicodeScalars.first?.value,
              (0x00C0...0x024F).contains(v) || (0x1E00...0x1EFF).contains(v) else { return nil }
        let speciaux: [Character: String] = ["œ": "oe", "Œ": "Oe", "æ": "ae", "Æ": "Ae", "ß": "ss",
                                             "ø": "o", "Ø": "O", "đ": "d", "Đ": "D", "ł": "l", "Ł": "L",
                                             "ı": "i", "þ": "th", "ð": "d"]
        if let r = speciaux[c] { return r }
        let r = String(c).applyingTransform(.stripDiacritics, reverse: false) ?? ""
        return r.allSatisfy({ $0.isASCII && $0.isLetter }) && !r.isEmpty ? r : " "
    }

    /// Les accents ôtés d'un bloc Mermaid que le modèle aurait écrit lui-même dans un texte :
    /// seules les lettres latines accentuées changent, la syntaxe reste telle quelle.
    nonisolated static func blocsMermaidSansAccents(_ md: String) -> String {
        var lignes = md.components(separatedBy: "\n")
        var dedans = false
        for i in lignes.indices {
            let t = lignes[i].trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("```") { dedans = !dedans && t.lowercased().hasPrefix("```mermaid"); continue }
            guard dedans else { continue }
            lignes[i] = String(lignes[i].map { c -> String in
                if "’ʼ‘".contains(c) { return "'" }
                return latinSansAccent(c) ?? String(c)
            }.joined())
        }
        return lignes.joined(separator: "\n")
    }

    nonisolated static func quadrantMarkdown(titre: String, xBas: String, xHaut: String, yBas: String, yHaut: String,
                                             quadrants: [String], points: [(String, Double, Double)]) -> String {
        var s = "```mermaid\nquadrantChart\n"
        if !titre.isEmpty { s += "  title \(mermaidSur(titre))\n" }
        s += "  x-axis \(mermaidSur(xBas)) --> \(mermaidSur(xHaut))\n"
        s += "  y-axis \(mermaidSur(yBas)) --> \(mermaidSur(yHaut))\n"
        for (i, q) in quadrants.prefix(4).enumerated() where !q.isEmpty {
            s += "  quadrant-\(i + 1) \(mermaidSur(q))\n"
        }
        for (nom, x, y) in points {
            let n = mermaidSur(nom)
            guard !n.isEmpty else { continue }
            let fx = String(format: "%.2f", min(0.98, max(0.02, x)))
            let fy = String(format: "%.2f", min(0.98, max(0.02, y)))
            s += "  \(n): [\(fx), \(fy)]\n"
        }
        return s + "```"
    }

    // MARK: Le modèle de l'appareil

    #if canImport(FoundationModels) && !os(tvOS)
    private static let regles = """
    Write in the same language as the request. Never invent precise numbers, dates or quotations \
    you are not sure of; prefer fewer, well-known facts.
    """

    private static func session(_ consigne: String) -> LanguageModelSession {
        LanguageModelSession(model: SystemLanguageModel.default, instructions: consigne + "\n" + regles)
    }

    private static func appel<T: Sendable>(_ secondes: Double = 90, _ f: @escaping @Sendable () async throws -> T) async -> T? {
        try? await avecDelaiMaxFond(secondes, f)
    }

    private static func comprendre(_ d: String) async -> GenreInsertion? {
        await appel(40) {
            let s = session("""
            You sort a request to insert something into a Markdown document. Choose the kind: \
            "tableau" for a table; "quadrant" for a quadrant chart or a magic quadrant; "flux" for a \
            flowchart, a process or a decision diagram; "chronologie" for a timeline diagram; \
            "texte" for everything else (a biography, a paragraph, a list, a summary). \
            Give the number of rows and columns only if the request says them.
            """)
            return try await s.respond(to: d, generating: GenreInsertion.self).content
        }
    }

    private static func invite(_ d: String, _ c: String) -> String {
        let r = c.isEmpty ? "Request: \(d)" : "Request: \(d)\n\nThe document, for context (use it only if the request refers to it):\n\(c)"
        // Le modèle laissait en anglais les étiquettes courtes (« low --> high ») d'une demande en
        // français : la langue est nommée.
        return r + "\n\nWrite every text and label in \(langue(d))."
    }

    /// La langue de la demande, en anglais (« French ») ; celle de l'app si la demande est trop courte.
    private static func langue(_ d: String) -> String {
        let r = NLLanguageRecognizer()
        r.processString(d)
        guard let l = r.dominantLanguage, l != .undetermined,
              let code = Locale(identifier: l.rawValue).language.languageCode?.identifier,
              let nom = Locale(identifier: "en").localizedString(forLanguageCode: code) else {
            return AppLanguage.nomAnglais(LangueIA.code)
        }
        return nom
    }

    private static func texte(_ d: String, _ c: String) async -> Resultat? {
        let i = invite(d, c)
        let brut = await appel {
            let s = session("""
            You write a passage to insert into a Markdown document, as asked. Answer with the \
            Markdown passage only: no preamble, no comment, no closing question. Keep it under 300 \
            words unless asked otherwise. Use "##" headings only if the passage has several parts. \
            No code block and no diagram.
            """)
            return try await s.respond(to: i, options: GenerationOptions(maximumResponseTokens: 900)).content
        }
        guard var t = brut?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        // Un bloc ```markdown … ``` autour de tout : on l'ôte.
        if t.hasPrefix("```"), t.hasSuffix("```") {
            t = t.components(separatedBy: "\n").dropFirst().dropLast().joined(separator: "\n")
        }
        return Resultat(markdown: blocsMermaidSansAccents(separateursRepares(t)),
                        resume: tr("C’est inséré dans le document."))
    }

    private static func tableau(_ d: String, _ c: String, _ g: GenreInsertion) async -> Resultat? {
        let nbL = min(30, max(1, g.lignes > 0 ? g.lignes : 3))
        let nbC = min(10, max(1, g.colonnes > 0 ? g.colonnes : 3))
        var entetes: [String] = []
        var lignes: [[String]] = []
        if g.aUnSujet {
            let i = invite(d, c) + "\nThe table has exactly \(nbC) columns and \(nbL) rows below the header."
            if let t = await appel(90, {
                let s = session("You fill a table to insert into a Markdown document. Each cell is short.")
                return try await s.respond(to: i, generating: TableauGenere.self).content
            }) {
                entetes = t.entetes
                lignes = t.lignes.map(\.cellules)
            }
        }
        let md = tableauMarkdown(entetes: entetes, lignes: lignes, nbLignes: nbL, nbColonnes: nbC)
        return Resultat(markdown: md, resume: tr("Un tableau de %lld lignes et %lld colonnes est inséré.", nbL, nbC))
    }

    private static func quadrant(_ d: String, _ c: String) async -> Resultat? {
        // Sans le document : le modèle y prenait les lignes d'une liste (« premier point ») pour des
        // éléments à placer. Sans éléments dans la demande, des repères « Élément N » à renommer.
        let i = invite(d, "")
        let q = await appel {
            let s = session("""
            You design a quadrant chart (like a magic quadrant) to insert into a document. \
            The x axis goes from low (left) to high (right), the y axis from low (bottom) to high \
            (top). Quadrant 1 is top right, 2 top left, 3 bottom left, 4 bottom right. \
            For a classic magic quadrant: x is completeness of vision, y is ability to execute, \
            quadrant 1 Leaders, 2 Challengers, 3 Niche players, 4 Visionaries. \
            Axis labels say what the axis measures at each end (for example "Weak vision" and \
            "Strong vision"), never just "low" and "high". \
            Points: only the products, companies or items the request names; none otherwise. \
            A quadrant name is never a point.
            """)
            return try await s.respond(to: i, generating: QuadrantGenere.self).content
        }
        // Sans le modèle, le magic quadrant classique.
        // « Magic Quadrant » est un nom propre : le modèle le traduisait en « Quadrille magique ».
        let titre = d.range(of: "magic quadrant", options: [.caseInsensitive]) != nil ? "Magic Quadrant"
            : (q?.titre ?? "Magic Quadrant")
        let quadrants = q.map { [$0.quadrant1, $0.quadrant2, $0.quadrant3, $0.quadrant4] }
            ?? ["Leaders", "Challengers", "Niche players", "Visionaries"]
        // Un point n'est gardé que si la demande le nomme : sans cela, le modèle plaçait les noms des
        // quadrants, les lignes d'une liste du document, ou des entreprises inventées.
        let demande = d.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        var points = (q?.points ?? [])
            .filter { p in
                let n = p.nom.trimmingCharacters(in: .whitespaces)
                    .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                return n.count > 1 && demande.contains(n)
            }
            .prefix(12).map { ($0.nom, $0.x, $0.y) }
        if points.isEmpty {
            // Des repères à renommer, un par quadrant : rien d'inventé.
            points = [(tr("Élément %lld", 1), 0.75, 0.78), (tr("Élément %lld", 2), 0.3, 0.7),
                      (tr("Élément %lld", 3), 0.25, 0.25), (tr("Élément %lld", 4), 0.7, 0.3)]
        }
        let md = quadrantMarkdown(titre: titre,
                                  xBas: q?.axeXBas ?? "Low", xHaut: q?.axeXHaut ?? "High",
                                  yBas: q?.axeYBas ?? "Low", yHaut: q?.axeYHaut ?? "High",
                                  quadrants: quadrants, points: Array(points))
        return Resultat(markdown: md, resume: tr("Un diagramme en quadrants est inséré."))
    }

    private static func flux(_ d: String, _ c: String) async -> Resultat? {
        let i = invite(d, c)
        guard let f = await appel(90, {
            let s = session("""
            You design a flowchart to insert into a document: 3 to 10 short steps, and the links \
            between them (from one step number to another, with an optional short label).
            """)
            return try await s.respond(to: i, generating: FluxGenere.self).content
        }), !f.etapes.isEmpty else { return nil }
        var s = "```mermaid\nflowchart TD\n"
        for (n, e) in f.etapes.prefix(15).enumerated() {
            s += "  N\(n + 1)[\"\(mermaidSur(e))\"]\n"
        }
        let nb = min(15, f.etapes.count)
        var liens = f.liens.filter { (1...nb).contains($0.de) && (1...nb).contains($0.vers) && $0.de != $0.vers }
        if liens.isEmpty { liens = (1..<max(1, nb)).map { LienGenere(de: $0, vers: $0 + 1, texte: "") } }
        for l in liens.prefix(25) {
            let t = mermaidSur(l.texte)
            s += t.isEmpty ? "  N\(l.de) --> N\(l.vers)\n" : "  N\(l.de) -->|\(t)| N\(l.vers)\n"
        }
        return Resultat(markdown: s + "```", resume: tr("Un diagramme de flux est inséré."))
    }

    private static func chronologie(_ d: String, _ c: String) async -> Resultat? {
        let i = invite(d, c)
        guard let t = await appel(90, {
            let s = session("""
            You design a timeline to insert into a document: 3 to 12 periods in order, each with \
            one or two short events. Only well-known facts.
            """)
            return try await s.respond(to: i, generating: ChronologieGeneree.self).content
        }), !t.periodes.isEmpty else { return nil }
        var s = "```mermaid\ntimeline\n"
        if !t.titre.isEmpty { s += "  title \(mermaidSur(t.titre))\n" }
        for p in t.periodes.prefix(15) {
            let quand = mermaidSur(p.quand)
            let quoi = p.evenements.prefix(3).map(mermaidSur).filter { !$0.isEmpty }
            guard !quand.isEmpty, !quoi.isEmpty else { continue }
            s += "  \(quand) : " + quoi.joined(separator: " : ") + "\n"
        }
        return Resultat(markdown: s + "```", resume: tr("Une chronologie est insérée."))
    }
    #endif
}

// MARK: - Ce que le modèle remplit

#if canImport(FoundationModels) && !os(tvOS)
@Generable
struct GenreInsertion {
    @Generable
    enum Genre { case texte, tableau, quadrant, flux, chronologie }

    @Guide(description: "The kind of thing to insert.")
    var genre: Genre
    @Guide(description: "For a table: the number of rows the request asks for, 0 if it does not say.")
    var lignes: Int
    @Guide(description: "For a table: the number of columns the request asks for, 0 if it does not say.")
    var colonnes: Int
    @Guide(description: "True if the request says what the content is about (a subject, data); false for an empty table or a bare chart.")
    var aUnSujet: Bool
}

@Generable
struct LigneGeneree {
    @Guide(description: "The cells of the row, in column order.")
    var cellules: [String]
}

@Generable
struct TableauGenere {
    @Guide(description: "The column headers.")
    var entetes: [String]
    @Guide(description: "The rows below the header.")
    var lignes: [LigneGeneree]
}

@Generable
struct PointGenere {
    var nom: String
    @Guide(description: "Position from 0 (left) to 1 (right).", .range(0...1))
    var x: Double
    @Guide(description: "Position from 0 (bottom) to 1 (top).", .range(0...1))
    var y: Double
}

@Generable
struct QuadrantGenere {
    var titre: String
    @Guide(description: "Label of the low end of the x axis.")
    var axeXBas: String
    @Guide(description: "Label of the high end of the x axis.")
    var axeXHaut: String
    @Guide(description: "Label of the low end of the y axis.")
    var axeYBas: String
    @Guide(description: "Label of the high end of the y axis.")
    var axeYHaut: String
    @Guide(description: "Name of the top right quadrant.")
    var quadrant1: String
    @Guide(description: "Name of the top left quadrant.")
    var quadrant2: String
    @Guide(description: "Name of the bottom left quadrant.")
    var quadrant3: String
    @Guide(description: "Name of the bottom right quadrant.")
    var quadrant4: String
    @Guide(description: "Items placed in the chart; empty if the request and the document name none.")
    var points: [PointGenere]
}

@Generable
struct LienGenere {
    @Guide(description: "Number of the step the arrow starts from, counting from 1.")
    var de: Int
    @Guide(description: "Number of the step the arrow goes to, counting from 1.")
    var vers: Int
    @Guide(description: "A short label on the arrow, or empty.")
    var texte: String
}

@Generable
struct FluxGenere {
    @Guide(description: "The steps, a few words each.")
    var etapes: [String]
    var liens: [LienGenere]
}

@Generable
struct PeriodeGeneree {
    @Guide(description: "The date or period, short (a year, a decade).")
    var quand: String
    @Guide(description: "One or two short events.")
    var evenements: [String]
}

@Generable
struct ChronologieGeneree {
    var titre: String
    var periodes: [PeriodeGeneree]
}
#endif
