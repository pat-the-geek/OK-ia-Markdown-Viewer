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
// Private Cloud Compute en option (Patrick, 8/12/2026 : « Ajoute l'option pcc ») : il revient sur
// la décision du 25/10/2026 (« uniquement le modèle de l'appareil ») pour l'insertion seulement.
// Désactivé par défaut, activé document par document (`OptionPCC`), pour le bouton comme pour Siri.
// Sans réseau, au-delà du quota ou trop lent : la rédaction se refait sur l'appareil.
// Les autres fonctions (analyse, entités, « Décrire l'image ») restent sur l'appareil.

enum InsertionIA {
    /// Ce qui a été inséré, pour la réponse de Siri.
    struct Resultat: Sendable {
        var markdown: String
        var resume: String
        /// Rédigé par Private Cloud Compute (faux s'il a fallu se replier sur l'appareil).
        var parPCC = false
        /// L'option était active, mais la rédaction s'est faite sur l'appareil.
        var replie = false
    }

    enum Erreur: LocalizedError {
        case indisponible, vide, echec, tropLong, rienACouper
        var errorDescription: String? {
            switch self {
            case .indisponible: tr("Apple Intelligence n’est pas disponible sur cet appareil.")
            case .vide: tr("Dites ce qu’il faut insérer.")
            case .echec: tr("Le texte n’a pas pu être rédigé. Reformulez la demande ou réessayez.")
            case .tropLong: tr("La sélection est trop longue pour le modèle de l’appareil : retouchez-la par parties.")
            case .rienACouper: tr("Cette diapositive n’a qu’un bloc : il n’y a rien à découper.")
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
    /// `pcc` : l'option Private Cloud Compute du document (`OptionPCC`).
    static func generer(_ demande: String, contexte: String, pcc: Bool = false) async throws -> Resultat {
        let d = demande.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !d.isEmpty else { throw Erreur.vide }
        #if canImport(FoundationModels) && !os(tvOS)
        let nuageVoulu = pcc && OptionPCC.disponible
        guard disponible || nuageVoulu else { throw Erreur.indisponible }
        let trace = Suivi()
        // Quota déjà atteint : directement sur l'appareil.
        let enNuage = nuageVoulu && !OptionPCC.quotaAtteint
        if nuageVoulu && !enNuage { trace.replier() }
        var r = try await $nuage.withValue(enNuage) {
            try await $suivi.withValue(trace) { try await rediger(d, contexte) }
        }
        r.replie = trace.replie
        r.parPCC = enNuage && !trace.replie
        Logger(subsystem: "ch.ok-ia.markdownviewer", category: "insertion").info(
            "OKIA_INSERTION pcc=\(pcc) parPCC=\(r.parPCC) replie=\(r.replie)")
        return r
        #else
        throw Erreur.indisponible
        #endif
    }

    #if canImport(FoundationModels) && !os(tvOS)
    private static func rediger(_ d: String, _ contexte: String) async throws -> Resultat {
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
    }
    #endif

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
    nonisolated static func latinSansAccent(_ c: Character) -> String? {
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

    /// Vrai pendant une rédaction par Private Cloud Compute (hérité par les tâches de `appel`).
    @TaskLocal static var nuage = false
    @TaskLocal static var suivi: Suivi?

    /// Ce que la rédaction a dû faire : se replier sur l'appareil.
    final class Suivi: @unchecked Sendable {
        private let verrou = NSLock()
        private var _replie = false
        var replie: Bool { verrou.withLock { _replie } }
        func replier() { verrou.withLock { _replie = true } }
    }

    static func session(_ consigne: String) -> LanguageModelSession {
        let i = consigne + "\n" + regles
        if #available(iOS 27.0, *), nuage {
            return LanguageModelSession(model: PrivateCloudComputeLanguageModel(), instructions: i)
        }
        return LanguageModelSession(model: SystemLanguageModel.default, instructions: i)
    }

    static func appel<T: Sendable>(_ secondes: Double = 90, _ f: @escaping @Sendable () async throws -> T) async -> T? {
        guard nuage else { return try? await avecDelaiMaxFond(secondes, f) }
        do {
            return try await avecDelaiMaxFond(secondes, f)
        } catch {
            // Réseau, quota, service, ou trop lent : on refait sur l'appareil (et la suite aussi).
            guard !Task.isCancelled, horsDAtteinte(error) else { return nil }
            Logger(subsystem: "ch.ok-ia.markdownviewer", category: "insertion").error(
                "OKIA_INSERTION repli sur l'appareil : \(String(describing: error), privacy: .public)")
            suivi?.replier()
            return try? await $nuage.withValue(false) { try await avecDelaiMaxFond(secondes, f) }
        }
    }

    /// Une erreur de Private Cloud Compute lui-même, pas de la demande.
    private static func horsDAtteinte(_ e: Error) -> Bool {
        if e is DelaiDepasseErreur { return true }
        if #available(iOS 27.0, *), e is PrivateCloudComputeLanguageModel.Error { return true }
        return false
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

    static func invite(_ d: String, _ c: String) -> String {
        let r = c.isEmpty ? "Request: \(d)" : "Request: \(d)\n\nThe document, for context (use it only if the request refers to it):\n\(c)"
        // Le modèle laissait en anglais les étiquettes courtes (« low --> high ») d'une demande en
        // français : la langue est nommée.
        return r + "\n\nWrite every text and label in \(langue(d))."
    }

    /// La langue de la demande, en anglais (« French ») ; celle de l'app si la demande est trop courte.
    /// La langue des demandes de la personne, quand la demande faite au modèle les enrobe d'anglais
    /// (retouche d'un diagramme : « The diagram as it is now… »).
    @TaskLocal static var langueDesDemandes: String?

    static func langue(_ d: String) -> String {
        let r = NLLanguageRecognizer()
        r.processString(langueDesDemandes ?? d)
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

    static func quadrant(_ d: String, _ c: String) async -> Resultat? {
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

    static func flux(_ d: String, _ c: String) async -> Resultat? {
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

    static func chronologie(_ d: String, _ c: String) async -> Resultat? {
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
struct ExemplesGeneres {
    @Guide(description: "Two or three complete example answers, each different from the others.", .count(2...3))
    var exemples: [String]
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

// MARK: - Private Cloud Compute en option

/// L'option Private Cloud Compute de l'insertion, par document et sur cet appareil : désactivée par
/// défaut. Activée, la demande et le passage du curseur partent sur les serveurs Private Cloud
/// Compute d'Apple pour la rédaction.
enum OptionPCC {
    private static let cle = "insertionPCC.documents"

    private static func id(_ url: URL) -> String { url.standardizedFileURL.path }

    static func active(pour url: URL?) -> Bool {
        guard let url else { return false }
        return (UserDefaults.standard.stringArray(forKey: cle) ?? []).contains(id(url))
    }

    static func regler(_ actif: Bool, pour url: URL) {
        var l = Set(UserDefaults.standard.stringArray(forKey: cle) ?? [])
        if actif { l.insert(id(url)) } else { l.remove(id(url)) }
        UserDefaults.standard.set(l.sorted(), forKey: cle)
    }

    /// Private Cloud Compute est proposé à cet appareil (iOS 27, Apple Intelligence activé).
    ///
    /// ⛔ Il faut l'entitlement géré `com.apple.developer.private-cloud-compute`, accordé par Apple
    /// sur demande (programme Small Business, moins de 2 millions de premiers téléchargements).
    /// Sans lui, `isAvailable` répond quand même vrai, mais la première requête fait planter l'app
    /// (« Fatal error: Missing entitlement », vu au simulateur le 8/12/2026). L'option reste donc
    /// éteinte tant que la condition `PCC_AUTORISE` n'est pas posée dans project.yml, en même temps
    /// que l'entitlement dans iOS.entitlements et macOS.entitlements.
    static var disponible: Bool {
        #if PCC_AUTORISE && canImport(FoundationModels) && !os(tvOS)
        if #available(iOS 27.0, *) { return PrivateCloudComputeLanguageModel().isAvailable }
        #endif
        return false
    }

    static var quotaAtteint: Bool {
        #if PCC_AUTORISE && canImport(FoundationModels) && !os(tvOS)
        if #available(iOS 27.0, *) { return PrivateCloudComputeLanguageModel().quotaUsage.isLimitReached }
        #endif
        return false
    }

    static var quotaProche: Bool {
        #if PCC_AUTORISE && canImport(FoundationModels) && !os(tvOS)
        if #available(iOS 27.0, *), case .belowLimit(let b) = PrivateCloudComputeLanguageModel().quotaUsage.status {
            return b.isApproachingLimit
        }
        #endif
        return false
    }
}

// MARK: - Retoucher une sélection (TACHES-1.7, point 1 ter)

/// Les retouches d'une sélection de l'éditeur (option Analytic). Elles remplacent les outils
/// d'écriture du système (Writing Tools), coupés dans l'éditeur : ceux-ci peuvent passer par
/// Private Cloud Compute ou par l'extension ChatGPT, un réglage du système que l'app ne voit pas.
/// Ici, toujours le modèle de l'appareil, même quand l'option Private Cloud Compute du document est
/// active : elle ne vaut que pour l'insertion (décision du 8/12/2026).
enum Retouche: String, CaseIterable, Identifiable, Sendable {
    case plusCourt, plusClair, plusFormel, plusSimple, enListe, enTableau, orthographe
    /// 1.7 (1 ter) : quelques puces deviennent un paragraphe ; un titre, un sous-titre et un
    /// chapeau ; une formule dite en mots devient du KaTeX, et l'inverse ; une consigne
    /// `<!-- ia: … -->` écrite dans le document (pas dans le menu : elle a sa commande).
    case depuisNotes, titreEtChapeau, enFormule, expliquerFormule, consigne
    /// 1.7 (1 ter, présentation) : une liste en diagramme ; un paragraphe en diapositive ; les notes
    /// de l'orateur proposées ; une diapositive coupée en deux (par le code, sans modèle).
    case enDiagramme, enDiapositive, notesProposees, couper
    /// 1.7 (1 quinquies) : une demande dite, appliquée telle quelle au passage ; une diapositive
    /// neuve après celle du curseur. Pas dans les menus : elles viennent de la voix.
    case libre, nouvelleDiapositive
    /// 1.7 (le document prompt) : une consigne rendue précise ; des consignes dites en positif ;
    /// des exemples de la réponse attendue ; le prompt condensé sous sa limite (« version mini »).
    /// Dans le menu Prompt seulement.
    case plusPrecis, enPositif, exemples, versionMini

    var id: String { rawValue }

    /// Les retouches du menu Prompt.
    static var prompt: [Retouche] { [.plusPrecis, .enPositif, .exemples, .versionMini] }

    /// Les retouches d'une sélection, dans les menus.
    static var menu: [Retouche] {
        allCases.filter { ![.consigne, .enDiapositive, .notesProposees, .couper, .libre, .nouvelleDiapositive].contains($0)
            && !prompt.contains($0) }
    }

    var libelle: String {
        switch self {
        case .plusCourt: tr("Plus court")
        case .plusClair: tr("Plus clair")
        case .plusFormel: tr("Plus formel")
        case .plusSimple: tr("Plus simple")
        case .enListe: tr("En liste")
        case .enTableau: tr("En tableau")
        case .orthographe: tr("Corriger l’orthographe")
        case .depuisNotes: tr("Rédiger depuis des notes")
        case .titreEtChapeau: tr("Proposer un titre et un chapeau")
        case .enFormule: tr("En formule")
        case .expliquerFormule: tr("Expliquer la formule")
        case .consigne: tr("Consigne")
        case .enDiagramme: tr("En diagramme")
        case .enDiapositive: tr("Paragraphe en diapositive")
        case .notesProposees: tr("Proposer les notes de l’orateur")
        case .couper: tr("Découper cette diapositive")
        case .libre: tr("Demande")
        case .nouvelleDiapositive: tr("Nouvelle diapositive")
        case .plusPrecis: tr("Plus précis")
        case .enPositif: tr("Consignes en positif")
        case .exemples: tr("Proposer des exemples")
        case .versionMini: tr("Version mini")
        }
    }

    var symbole: String {
        switch self {
        case .plusCourt: "arrow.down.right.and.arrow.up.left"
        case .plusClair: "lightbulb"
        case .plusFormel: "briefcase"
        case .plusSimple: "leaf"
        case .enListe: "list.bullet"
        case .enTableau: "tablecells"
        case .orthographe: "textformat.abc"
        case .depuisNotes: "text.justify.leading"
        case .titreEtChapeau: "textformat.size"
        case .enFormule: "function"
        case .expliquerFormule: "text.bubble"
        case .consigne: "text.badge.checkmark"
        case .enDiagramme: "point.3.connected.trianglepath.dotted"
        case .enDiapositive: "rectangle.badge.plus"
        case .notesProposees: "quote.bubble"
        case .couper: "rectangle.split.2x1"
        case .libre: "waveform"
        case .nouvelleDiapositive: "rectangle.badge.plus"
        case .plusPrecis: "scope"
        case .enPositif: "plus.circle"
        case .exemples: "text.badge.star"
        case .versionMini: "arrow.down.right.and.arrow.up.left.circle"
        }
    }

    /// Le résultat est un bloc (liste, tableau) : il prend ses propres lignes.
    var estUnBloc: Bool {
        [.enListe, .enTableau, .depuisNotes, .titreEtChapeau, .consigne, .enDiagramme, .enDiapositive,
         .notesProposees, .couper, .nouvelleDiapositive, .exemples, .versionMini].contains(self)
    }

    /// Fait par le code seul : ni Apple Intelligence ni l'option.
    var sansModele: Bool { self == .couper }
}

extension InsertionIA {
    /// Ce que propose une retouche, et les chiffres qui n'étaient pas dans le passage.
    struct Proposition: Sendable {
        var texte: String
        var chiffresNouveaux: [String]
        /// Rédigée par Private Cloud Compute ; ou PCC était voulu et la retouche s'est faite sur
        /// l'appareil (réseau, quota).
        var parPCC = false
        var replie = false
    }

    /// Au-delà, le passage et sa réécriture ne tiennent plus dans la fenêtre du modèle.
    static let longueurMaxRetouche = 3000
    /// Avec Private Cloud Compute, dont la fenêtre est plus grande : un prompt entier.
    static let longueurMaxPCC = 12_000

    /// `bloc` : la formule est un paragraphe à elle seule (`$$…$$`). `consigne` : celle du
    /// document, exécutée sur sa section ; les chiffres sont alors vérifiés contre la section.
    static func retoucher(_ passage: String, _ r: Retouche, bloc: Bool = false, niveauTitre: Int = 1,
                          bords: (avant: Bool, apres: Bool) = (false, false),
                          consigne: ConsignesIA.Consigne? = nil, instruction: String? = nil,
                          contexte: String = "", pcc: Bool = false) async throws -> Proposition {
        let p = passage.trimmingCharacters(in: .whitespacesAndNewlines)
        // Une diapositive neuve n'a pas de passage : elle naît de la demande et du contexte.
        // Des exemples peuvent naître du prompt entier (`contexte`), sans passage sélectionné.
        guard !p.isEmpty || r == .nouvelleDiapositive || (r == .exemples && !contexte.isEmpty) else { throw Erreur.vide }
        if r == .couper {
            guard let t = DiapositiveIA.couper(p) else { throw Erreur.rienACouper }
            return Proposition(texte: t, chiffresNouveaux: [])
        }
        #if canImport(FoundationModels) && !os(tvOS)
        // 1.7 : les retouches du prompt peuvent passer par Private Cloud Compute, l'option du
        // document (Patrick, 13/12/2026 : « propose l'option pcc dans les outils d'assistance au
        // prompt »). Les autres restent sur l'appareil, quel que soit l'appelant.
        let nuageVoulu = pcc && Retouche.prompt.contains(r) && OptionPCC.disponible
        let enNuage = nuageVoulu && !OptionPCC.quotaAtteint
        let trace = Suivi()
        if nuageVoulu && !enNuage { trace.replier() }
        let maxi = enNuage ? longueurMaxPCC : longueurMaxRetouche
        guard p.count <= maxi else { throw Erreur.tropLong }
        guard disponible || enNuage else { throw Erreur.indisponible }
        let t: String? = await $nuage.withValue(enNuage) { await $suivi.withValue(trace) {
            switch r {
            case .consigne:
                guard let consigne else { return nil }
                return await executer(consigne)
            case .enFormule:
                guard let f = await formule(p) else { return nil }
                return FormuleIA.envelopper(f, bloc: bloc)
            case .expliquerFormule:
                guard let e = await explication(p) else { return nil }
                return FormuleIA.avecExplication(passage, e)
            case .titreEtChapeau:
                return await titre(p, niveau: niveauTitre)
            case .depuisNotes:
                return await depuisNotes(p)
            case .enDiagramme:
                return await $langueDesDemandes.withValue(p) {
                    await flux("A flowchart of these steps, in this order:\n" + p, "")?.markdown
                }
            case .enDiapositive:
                return await enDiapositive(p, bords)
            case .notesProposees:
                return await notesProposees(p)
            case .libre:
                guard let instruction else { return nil }
                return await appliquer(instruction, p)
            case .nouvelleDiapositive:
                guard let instruction else { return nil }
                return await nouvelleDiapositive(instruction, contexte)
            case .exemples:
                // Le prompt entier quand il est donné (le passage est alors le bloc vide à remplacer).
                return await exemples(contexte.isEmpty ? p : String(contexte.prefix(maxi)))
            case .versionMini:
                return await versionMini(p, limite: Int(instruction ?? "") ?? 0)
            default:
                return await retouche(p, r)
            }
        } }
        guard let t, !t.isEmpty else { throw Erreur.echec }
        // Une formule n'a pas de chiffres « inventés » : « au carré » devient « ^2 ».
        let source = r == .consigne ? (consigne?.section ?? p)
            : r == .nouvelleDiapositive ? contexte + "\n" + (instruction ?? "")
            : r == .libre ? p + "\n" + (instruction ?? "") : p
        // Des exemples inventent leurs chiffres : c'est leur rôle.
        let nouveaux = r == .enFormule || r == .exemples ? [] : chiffresAbsents(de: t, dans: source)
        return Proposition(texte: t, chiffresNouveaux: nouveaux, parPCC: enNuage && !trace.replie,
                           replie: nuageVoulu && trace.replie)
        #else
        throw Erreur.indisponible
        #endif
    }

    /// Les nombres de `t` qui ne sont pas dans `source` (« 1 200 », « 3,5 », « 2025 ») : le modèle
    /// de l'appareil ne doit rien ajouter, ce qu'il ajoute est montré. Les numéros d'une liste
    /// numérotée ne comptent pas.
    nonisolated static func chiffresAbsents(de t: String, dans source: String) -> [String] {
        let motif = "\\d+(?:[.,'’\u{00A0}\u{202F}]\\d+)*"
        guard let re = try? NSRegularExpression(pattern: motif) else { return [] }
        func trouves(_ s: String) -> [(brut: String, chiffres: String)] {
            let ns = s as NSString
            return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map {
                let b = ns.substring(with: $0.range)
                return (b, b.filter(\.isNumber))
            }
        }
        let connus = Set(trouves(source).map(\.chiffres))
        let sansNumeros = t.replacingOccurrences(of: #"(?m)^\s*\d+[.)]\s"#, with: "", options: .regularExpression)
        var vus = Set<String>(), r: [String] = []
        for c in trouves(sansNumeros) where !connus.contains(c.chiffres) && vus.insert(c.chiffres).inserted {
            r.append(c.brut)
        }
        return r
    }

    #if canImport(FoundationModels) && !os(tvOS)
    private static func retouche(_ p: String, _ r: Retouche) async -> String? {
        let l = langue(p)
        if r == .enTableau {
            guard let tab = await appel(90, {
                let s = session("""
                You turn a passage into a table for a Markdown document. Choose the columns from what \
                the passage compares. Each cell is short. Use only what the passage says.
                """)
                return try await s.respond(to: "Passage:\n\(p)\n\nWrite every header and cell in \(l).",
                                           generating: TableauGenere.self).content
            }) else { return nil }
            let lignes = tab.lignes.map(\.cellules).filter { !$0.isEmpty }
            guard !tab.entetes.isEmpty, !lignes.isEmpty else { return nil }
            return tableauMarkdown(entetes: tab.entetes, lignes: lignes, nbLignes: lignes.count,
                                   nbColonnes: tab.entetes.count)
        }
        let consigne: String = switch r {
        case .plusCourt: "You shorten a passage of a Markdown document to about half its length, keeping every fact that matters."
        case .plusClair: "You rewrite a passage of a Markdown document so that it is clearer: plain order, one idea per sentence."
        case .plusFormel: "You rewrite a passage of a Markdown document in a more formal, professional register."
        case .plusSimple: "You rewrite a passage of a Markdown document with simpler words and shorter sentences, for everyone."
        case .enListe: "You turn a passage of a Markdown document into a Markdown bulleted list (\"- \"), one idea per item."
        case .plusPrecis: "You rewrite instructions from a prompt written for an AI assistant so that they are precise and unambiguous: say exactly what to do, in what form, how long, and for whom, using only what the passage already implies. Keep the author's intent and every requirement. Keep the same structure (headings, lists, tags)."
        case .enPositif: "You rewrite instructions from a prompt written for an AI assistant so that each one says what to do instead of what to avoid (\"Write in flowing paragraphs\" rather than \"Do not use lists\"). Keep every requirement and its meaning; keep the same structure (lists, tags)."
        case .orthographe, .enTableau, .depuisNotes, .titreEtChapeau, .enFormule, .expliquerFormule, .consigne,
             .enDiagramme, .enDiapositive, .notesProposees, .couper, .libre, .nouvelleDiapositive, .exemples,
             .versionMini: "You correct the spelling, grammar and punctuation of a passage of a Markdown document. Change nothing else: same words, same order."
        }
        let garde = """
        Keep the Markdown formatting (links, bold, italics, code) as it is. Answer with the rewritten \
        passage only: no preamble, no comment, no quotation marks around it. Never add a fact, a \
        number, a name or a date that is not in the passage. Write in \(l).
        """
        let jetons = min(2000, max(300, p.count))
        let brut = await appel {
            let s = session(consigne + " " + garde)
            let options = r == .orthographe
                ? GenerationOptions(sampling: .greedy, maximumResponseTokens: jetons)
                : GenerationOptions(maximumResponseTokens: jetons)
            return try await s.respond(to: "Passage:\n" + p, options: options).content
        }
        guard var t = brut?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        if t.hasPrefix("```"), t.hasSuffix("```") {
            t = t.components(separatedBy: "\n").dropFirst().dropLast().joined(separator: "\n")
        }
        if let d = t.range(of: "Passage:", options: [.anchored, .caseInsensitive]) {
            t = String(t[d.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return separateursRepares(t)
    }

    /// 1.7 (le document prompt) — Deux ou trois exemples de la réponse que demande le prompt, chacun
    /// entre balises `<exemple>` (le nom de la balise dans la langue de l'app, comme le modèle
    /// « Prompt »). Des exemples variés guident mieux qu'une longue consigne.
    private static func exemples(_ p: String) async -> String? {
        let l = langue(p)
        guard let g = await appel(90, {
            let s = session("""
            You help write a prompt for an AI assistant. From the prompt below, write two or three short \
            examples of the answer it asks for: each one a complete, realistic answer in the requested \
            format, and each different from the others (another case, another length, another tone). \
            Write only the answers, without explanation.
            """)
            return try await s.respond(to: "Prompt:\n\(p)\n\nWrite the examples in \(l).",
                                       generating: ExemplesGeneres.self).content
        }) else { return nil }
        let balise = tr("exemple")
        let blocs = g.exemples.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.prefix(3)
        guard !blocs.isEmpty else { return nil }
        return blocs.map { "<\(balise)>\n\($0)\n</\(balise)>" }.joined(separator: "\n\n")
    }

    /// 1.7 (le document prompt) — Le prompt condensé sous sa limite (Patrick : le « prompt mini »
    /// de Siri, 3 650 caractères au plus) : le but, les faits, les exigences et le format restent ;
    /// les répétitions, les politesses et les explications partent. Sans limite, environ la moitié.
    private static func versionMini(_ p: String, limite: Int) async -> String? {
        let l = langue(p)
        // `limite` : la longueur visée pour ce passage (le menu Prompt la calcule d'après la
        // limite du document) ; sans elle, la moitié.
        let cible = limite > 0 ? min(limite, p.count) : max(80, p.count / 2)
        let brut = await appel {
            let s = session("""
            You condense a prompt written for an AI assistant to at most \(cible) characters. Keep its \
            goal, every fact, every name and number, every requirement and the output format. Drop \
            repetitions, politeness, explanations and anything said twice. Keep its Markdown structure \
            (headings, lists, tags such as <document>) and any {{variable}} as it is. Never add anything. \
            Answer with the condensed prompt only.
            """)
            return try await s.respond(to: "Prompt:\n\(p)\n\nWrite the condensed prompt in \(l).",
                                       options: GenerationOptions(maximumResponseTokens: min(2000, max(300, cible)))).content
        }
        guard var t = brut?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        if t.hasPrefix("```"), t.hasSuffix("```") {
            t = t.components(separatedBy: "\n").dropFirst().dropLast().joined(separator: "\n")
        }
        return separateursRepares(t)
    }

    /// Des notes en un paragraphe. La consigne générale (« the rewritten passage ») laissait la liste
    /// telle quelle : essayé avec `fm` le 10/12/2026.
    private static func depuisNotes(_ p: String) async -> String? {
        let l = langue(p)
        let brut = await appel {
            let s = session("""
            You write prose from an author's notes. Turn the notes into one paragraph of full \
            sentences: no list, no bullet, no heading. Use every note, in order. Add nothing that is \
            not in the notes: no fact, no example, no opinion, no conclusion. Answer with the \
            paragraph only.
            """)
            return try await s.respond(to: "Notes:\n\(p)\n\nWrite the paragraph in \(l).",
                                       options: GenerationOptions(maximumResponseTokens: min(1500, max(300, p.count * 2)))).content
        }
        let t = brut?.trimmingCharacters(in: .whitespacesAndNewlines)
        return t?.isEmpty == false ? separateursRepares(t!) : nil
    }

    /// Une demande dite, appliquée au passage (« remplace Rhône par Aar », « traduis en anglais »,
    /// « mets les chiffres en gras ») ; consigne essayée avec `fm` le 10/12/2026.
    private static func appliquer(_ instruction: String, _ p: String) async -> String? {
        let brut = await appel {
            let s = session("""
            You apply a spoken instruction to a passage of a Markdown document. Answer with the new \
            passage only, in Markdown: no preamble, no comment, no quotation marks around it. Keep \
            the language of the passage unless the instruction asks for another. Change only what \
            the instruction asks; never add a fact, a number, a name or a date that is not in the \
            passage or the instruction.
            """)
            return try await s.respond(to: "Instruction: \(instruction)\n\nPassage:\n\(p)",
                                       options: GenerationOptions(maximumResponseTokens: 1200)).content
        }
        guard var t = brut?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        if t.hasPrefix("```"), t.hasSuffix("```") {
            t = t.components(separatedBy: "\n").dropFirst().dropLast().joined(separator: "\n")
        }
        return separateursRepares(t)
    }

    /// Une diapositive neuve, d'après la demande et la diapositive du curseur ; elle se pose après
    /// elle, d'où le `---` en tête.
    private static func nouvelleDiapositive(_ demande: String, _ contexte: String) async -> String? {
        let l = langue(demande)
        guard let d = await appel(60, {
            let s = session("""
            You write one new presentation slide for a request: a short title and 2 to 5 short bullet \
            points of at most 10 words each. Use only facts from the request and the context; when \
            they give none, write general points without any number, name or date.
            """)
            return try await s.respond(to: "Request: \(demande)\n\nContext:\n\(contexte)\n\nWrite in \(l).",
                                       generating: DiapositiveGeneree.self).content
        }), !d.titre.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return DiapositiveIA.depuisParagraphe(titre: d.titre, puces: d.puces, paragraphe: "", avant: true, apres: false)
    }

    /// Un paragraphe en diapositive : un titre et des puces tirés de lui seul ; le paragraphe devient
    /// ce que l'orateur dit.
    private static func enDiapositive(_ p: String, _ bords: (avant: Bool, apres: Bool)) async -> String? {
        let l = langue(p)
        guard let d = await appel(60, {
            let s = session("""
            You turn a paragraph into one presentation slide: a short title and 2 to 5 short bullet \
            points of at most 10 words each, using only what the paragraph says.
            """)
            return try await s.respond(to: "Paragraph:\n\(p)\n\nWrite the title and the points in \(l).",
                                       generating: DiapositiveGeneree.self).content
        }), !d.titre.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return DiapositiveIA.depuisParagraphe(titre: d.titre, puces: d.puces, paragraphe: p,
                                              avant: bords.avant, apres: bords.apres)
    }

    /// Les notes de l'orateur d'une diapositive : ce qu'on dit en la montrant, deux à quatre
    /// phrases, vérifiées comme celles de la conversion (une phrase dont un nombre n'est pas sur la
    /// diapositive est écartée). Elles remplacent les notes qu'elle avait.
    private static func notesProposees(_ p: String) async -> String? {
        let (corps, _) = DiapositiveIA.separer(p)
        guard !corps.isEmpty else { return nil }
        let r = NLLanguageRecognizer()
        r.processString(corps)
        let code = r.dominantLanguage?.rawValue ?? LangueIA.code
        let l = langue(corps)
        let brut = await appel {
            let s = session("""
            You write the speaker notes for one presentation slide: what the presenter says while \
            showing it, in two to four natural spoken sentences that explain the slide, not repeat it \
            word for word. Use only what the slide says. Answer with the notes only: no heading, no \
            list, no preamble.
            """)
            return try await s.respond(to: "Slide:\n\(corps)\n\nWrite the notes in \(l).",
                                       options: GenerationOptions(maximumResponseTokens: 400)).content
        }
        guard let brut else { return nil }
        let titre = corps.components(separatedBy: "\n").first { ConsignesIA.niveauDeTitre($0) > 0 } ?? ""
        let (note, _) = ConvertisseurPresentation.noteVerifiee(brut, source: VerificationsPresentation.nombres(corps),
                                                               langue: code, titreSection: titre)
        guard !note.isEmpty else { return nil }
        return DiapositiveIA.avecNotes(corps, note)
    }

    /// Une formule dite en mots, en LaTeX pour KaTeX.
    private static func formule(_ p: String) async -> String? {
        let brut = await appel(60) {
            let s = session("""
            You turn a mathematical formula said in words (in any language) into LaTeX for KaTeX. \
            Answer with the LaTeX only, on one line: no dollar signs, no code block, no comment. \
            Examples: "la racine carrée de x au carré plus y au carré" -> \\sqrt{x^2 + y^2}; \
            "la somme de i égale 1 à n de i" -> \\sum_{i=1}^{n} i.
            """)
            return try await s.respond(to: p, options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 300)).content
        }
        guard let brut else { return nil }
        let f = FormuleIA.nettoyer(brut)
        return f.isEmpty ? nil : f
    }

    /// Une formule expliquée en une phrase, dans la langue de l'app.
    private static func explication(_ p: String) async -> String? {
        let l = AppLanguage.nomAnglais(LangueIA.code)
        let brut = await appel(60) {
            let s = session("""
            You explain a mathematical formula (LaTeX) in one plain sentence, for someone reading a \
            document. Say what it computes; no LaTeX, no preamble. Write in \(l).
            """)
            return try await s.respond(to: p, options: GenerationOptions(maximumResponseTokens: 200)).content
        }
        let t = brut?.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"«»"))
        return t?.isEmpty == false ? t : nil
    }

    /// Un titre, un sous-titre et un chapeau, tirés du passage seul.
    private static func titre(_ p: String, niveau: Int) async -> String? {
        let l = langue(p)
        guard let g = await appel(60, {
            let s = session("""
            You propose a title, a subtitle and a standfirst (a two-sentence summary placed under \
            the title) for a passage of a Markdown document. Use only what the passage says.
            """)
            return try await s.respond(to: "Passage:\n\(p)\n\nWrite them in \(l).",
                                       generating: TitreGenere.self).content
        }) else { return nil }
        guard !g.titre.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return TitreIA.poser(sur: p, titre: g.titre, sousTitre: g.sousTitre, chapeau: g.chapeau, niveau: niveau)
    }

    /// Ce que demande une consigne du document, rédigé d'après sa section seule.
    private static func executer(_ c: ConsignesIA.Consigne) async -> String? {
        let section = String(c.section.prefix(longueurMaxRetouche))
        let l = langue(section.isEmpty ? c.demande : section)
        let brut = await appel {
            let s = session("""
            You carry out an instruction its author left in a Markdown document, using only the \
            section it is in. Answer with the Markdown to put in place of the instruction only: no \
            preamble, no comment, no closing question, no heading unless asked. Never add a fact, a \
            number, a name or a date that is not in the section. No code block and no diagram.
            """)
            return try await s.respond(to: "Instruction: \(c.demande)\n\nSection:\n\(section)\n\nWrite in \(l).",
                                       options: GenerationOptions(maximumResponseTokens: 900)).content
        }
        guard var t = brut?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        if t.hasPrefix("```"), t.hasSuffix("```") {
            t = t.components(separatedBy: "\n").dropFirst().dropLast().joined(separator: "\n")
        }
        return separateursRepares(t)
    }

    /// Les incohérences d'un passage (deux dates, deux chiffres pour un même fait), chacune avec
    /// les mots exacts où elle se voit ; celles dont les mots ne sont pas dans le passage sont
    /// écartées. Rien (nil) si le modèle n'a pas répondu.
    static func incoherences(_ passage: String) async -> [(extrait: String, explication: String)]? {
        let p = String(passage.prefix(longueurMaxRetouche))
        guard disponible else { return nil }
        guard p.count > 40 else { return [] }
        let l = AppLanguage.nomAnglais(LangueIA.code)
        let g = await $nuage.withValue(false) {
            await appel(90) {
                let s = session("""
                You proofread a passage of a document for inconsistencies only: two different dates, \
                numbers or names given for the same fact, or a statement contradicted later. Report \
                only a real contradiction between two places of the passage, naming both values; do \
                not report a missing detail, style or spelling. Report nothing if there is none.
                """)
                return try await s.respond(to: "Passage:\n\(p)\n\nWrite each explanation in \(l).",
                                           generating: IncoherencesGenerees.self).content
            }
        }
        guard let g else { return nil }
        let r: [(extrait: String, explication: String)] = g.incoherences.compactMap { i in
            guard let plage = Relecture.retrouver(i.extrait, dans: p) else { return nil }
            return ((p as NSString).substring(with: plage), i.explication)
        }
        Logger(subsystem: "ch.ok-ia.markdownviewer", category: "insertion").info(
            "OKIA_RELECTURE incohérences : \(g.incoherences.count) proposées, \(r.count) retrouvées")
        return r
    }
    #endif
}

#if canImport(FoundationModels) && !os(tvOS)
@Generable
struct DiapositiveGeneree {
    @Guide(description: "A short slide title, without quotation marks.")
    var titre: String
    @Guide(description: "Two to five short bullet points, without bullet characters.", .count(2...5))
    var puces: [String]
}

@Generable
struct TitreGenere {
    @Guide(description: "A short title, without quotation marks.")
    var titre: String
    @Guide(description: "A subtitle of one line.")
    var sousTitre: String
    @Guide(description: "A standfirst of one or two sentences.")
    var chapeau: String
}

@Generable
struct IncoherenceGeneree {
    @Guide(description: "The exact words of the passage where the inconsistency shows, copied as they are.")
    var extrait: String
    @Guide(description: "One sentence saying what does not match.")
    var explication: String
}

@Generable
struct IncoherencesGenerees {
    @Guide(description: "The inconsistencies found; empty if there are none.")
    var incoherences: [IncoherenceGeneree]
}
#endif
