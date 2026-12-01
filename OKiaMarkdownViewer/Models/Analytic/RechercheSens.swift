import Foundation
import NaturalLanguage
#if canImport(FoundationModels)
import FoundationModels
#endif

/// 1.6 — La recherche par le sens (TACHES-1.6.md, « Dix fonctions de plus », point 1 ; option
/// Analytic) : « hausse des prix » trouve aussi « augmentation », « renchérissement », « inflation ».
///
/// **Pourquoi pas un index de vecteurs** (mesuré le 30/11/2026 sur ce Mac) : les vecteurs que
/// l'appareil sait calculer pour un passage (`NLEmbedding` par phrase, `NLContextualEmbedding`
/// moyenné, même centrés sur la moyenne du coffre) ne départagent pas les sujets — « vaccination
/// contre la grippe » tombait plus près de la météo que de tout le reste — et coûtaient de 14 à
/// 26 ms par passage (plus de dix minutes pour 3 000 notes, et des dizaines de Mo d'index).
///
/// À la place, **la requête s'étend** :
/// - chaque mot qui porte le sens reçoit ses voisins (`NLEmbedding` des mots, sur l'appareil,
///   instantané) : en français, anglais, allemand, espagnol, italien et portugais ;
/// - si l'appareil a Apple Intelligence, quelques expressions proches de la requête entière
///   (« coût de la vie » → « pouvoir d'achat »). Jamais pour un assistant branché par MCP.
///
/// Un document n'a plus besoin de porter tous les mots : il compte pour chacun la meilleure de ses
/// variantes (le mot lui-même vaut 1, un voisin moins), pondérée par sa rareté dans le coffre. Rien
/// n'est indexé ni écrit : la base locale (`BaseCoffre`) choisit les candidats et donne les raretés
/// du coffre entier ; seuls les textes des candidats sont lus.
enum RechercheSens {

    /// Une forme cherchée : le mot de la requête (poids 1) ou l'un de ses voisins.
    struct Variante: Sendable, Hashable {
        let texte: String
        let poids: Double
        /// Le mot de la requête lui-même : cherché n'importe où, comme la recherche par les mots ;
        /// un voisin, seulement au début d'un mot (« élu » ne trouve pas « relu »).
        let exact: Bool
    }

    /// Un terme de la requête et ses variantes, lui-même en tête.
    struct Terme: Sendable {
        let texte: String
        let variantes: [Variante]
        var voisins: [String] { variantes.filter { !$0.exact }.map(\.texte) }
    }

    /// Les langues dont l'appareil connaît les voisins des mots.
    static let langues: [NLLanguage] = [.french, .english, .german, .spanish, .italian, .portuguese]

    // MARK: - Les voisins des mots

    private static let verrou = NSLock()
    nonisolated(unsafe) private static var plongements: [NLLanguage: NLEmbedding] = [:]
    /// Une langue sans vecteurs, et quand : juste après le lancement, le système peut ne pas les
    /// rendre encore (vu au simulateur) ; on réessaie au bout de vingt secondes, pas à chaque mot.
    nonisolated(unsafe) private static var absents: [NLLanguage: Date] = [:]

    private static func plongement(_ l: NLLanguage) -> NLEmbedding? {
        verrou.lock(); defer { verrou.unlock() }
        if let e = plongements[l] { return e }
        if let quand = absents[l], Date().timeIntervalSince(quand) < 20 { return nil }
        guard let e = NLEmbedding.wordEmbedding(for: l) else { absents[l] = Date(); return nil }
        absents[l] = nil
        plongements[l] = e
        return e
    }

    /// Les langues probables d'une requête, parmi celles qui ont des voisins ; une requête courte
    /// se reconnaît mal : la langue de l'app (ou des documents) s'y ajoute.
    static func languesProbables(_ texte: String, aussi: [String] = []) -> [NLLanguage] {
        let r = NLLanguageRecognizer()
        r.languageConstraints = langues
        r.processString(texte)
        var choisies = Array(r.languageHypotheses(withMaximum: 2)
            .filter { $0.value >= 0.25 }
            .sorted { $0.value > $1.value }
            .map(\.key))
        for code in aussi {
            let l = NLLanguage(String(code.split(separator: "-").first ?? Substring(code)).lowercased())
            if langues.contains(l), !choisies.contains(l) { choisies.append(l) }
        }
        return choisies
    }

    /// Les formes d'un mot dont on cherche les voisins : lui-même, son lemme (« rising » → « rise »)
    /// donné par l'étiqueteur, et, sans lui, les formes anglaises en -ing et -ed ramenées à leur base.
    static func formes(_ bas: String, lemme: String?, anglais: Bool) -> [String] {
        var f = [bas]
        if let lemme, !lemme.isEmpty { f.append(lemme.lowercased()) }
        for suffixe in ["ing", "ed"] where anglais && bas.count > suffixe.count + 2 && bas.hasSuffix(suffixe) {
            let base = String(bas.dropLast(suffixe.count))
            f += [base + "e", base]
        }
        var vus = Set<String>()
        return f.filter { vus.insert($0).inserted }
    }

    /// Les mots de sens contraire, que les plongements rangent tout près l'un de l'autre parce qu'ils
    /// vivent dans les mêmes phrases : « hausse » avait pour voisin « baisse », et une recherche par
    /// le sens ramenait les documents qui disent l'inverse (recette MCP du 2/12/2026). Des racines
    /// pliées (sans casse ni accents), dans les six langues de la recherche par le sens ; un mot
    /// d'un côté ne prend aucun voisin de l'autre.
    private static let oppositions: [([String], [String])] = [
        // La hausse et la baisse.
        (["hausse", "augment", "croiss", "progress", "monte", "montee", "relev", "bond", "flamb", "envol",
          "rise", "rising", "rose", "increas", "grow", "growth", "gain", "climb", "surg", "soar", "jump", "rall",
          "anstieg", "steig", "zunahm", "zunehm", "wachs", "erhoh",
          "aument", "subid", "alza", "crecim", "crec", "cresc", "rialz", "salit", "alta"],
         ["baisse", "diminu", "recul", "chute", "decroiss", "recess", "rezession", "recesion", "repli", "effondr", "contract", "degringol", "plong",
          "fall", "fell", "declin", "decreas", "drop", "loss", "lose", "losing", "lost", "shrink", "slump", "plung", "tumbl", "sink",
          "ruckgang", "sink", "abnahm", "abnehm", "verlust", "senk",
          "bajad", "baja", "caid", "descens", "reduc", "calo", "ribass", "discesa", "riduz", "baixa", "queda", "descid"]),
        // Acheter et vendre.
        (["achat", "achet", "buy", "bought", "kauf", "compra", "acquist"],
         ["vente", "vend", "sell", "sold", "verkauf", "venta", "vendit", "venda"]),
        // Gagner et perdre.
        (["gagn", "victoire", "win", "won", "gewinn", "sieg", "gana", "vitt", "vinc", "vitor"],
         ["perd", "defaite", "lose", "lost", "verlier", "niederlag", "perdi", "sconfitt", "derrota"]),
        // Le positif et le négatif, l'optimisme et le pessimisme.
        (["positi", "optimis", "favorabl", "success", "reussi", "erfolg", "exito", "succes", "sucesso"],
         ["negati", "pessimis", "defavorabl", "failur", "echec", "fail", "misserfolg", "fracas", "fallim"]),
        // Le plus et le moins.
        (["maximum", "maxima", "meilleur", "best", "better", "mieux", "hochst", "mejor", "miglior", "melhor"],
         ["minimum", "minima", "pire", "worst", "worse", "schlecht", "peor", "peggior", "pior"]),
    ]

    /// `a` et `b` (pliés) sont-ils de sens contraire ?
    static func contraires(_ a: String, _ b: String) -> Bool {
        func dans(_ mot: String, _ racines: [String]) -> Bool {
            racines.contains { r in mot == r || (r.count >= 4 && mot.hasPrefix(r)) }
        }
        for (un, autre) in oppositions {
            if (dans(a, un) && dans(b, autre)) || (dans(a, autre) && dans(b, un)) { return true }
        }
        return false
    }

    /// Les voisins d'un mot dans ces langues, les plus proches d'abord.
    static func voisins(_ mot: String, langues: [NLLanguage], lemme: String? = nil, maximum: Int = 6) -> [Variante] {
        let bas = mot.lowercased()
        let plie = Self.plier(bas)
        var vus: Set<String> = [plie]
        var trouves: [(String, Double)] = []
        for l in langues {
            guard let e = plongement(l) else { continue }
            // Un pluriel absent du vocabulaire : son singulier.
            var cles = formes(bas, lemme: lemme, anglais: l == .english).filter { e.contains($0) }
            if !e.contains(bas), bas.count > 4, let der = bas.last, der == "s" || der == "x", e.contains(String(bas.dropLast())) {
                cles.append(String(bas.dropLast()))
            }
            for cle in cles {
            for (v, d) in e.neighbors(for: cle, maximumCount: 12) where d <= 0.95 {
                let p = Self.plier(v)
                // Trop court pour être cherché sans bruit, ou déjà trouvé par le mot lui-même.
                guard v.count >= 4, !p.contains(plie), !plie.contains(p),
                      v.allSatisfy({ $0.isLetter || $0 == "-" || $0 == "'" }),
                      !Self.contraires(plie, p), vus.insert(p).inserted else { continue }
                trouves.append((v, d))
            }
            }
        }
        return trouves.sorted { $0.1 < $1.1 }.prefix(maximum).map { v, d in
            Variante(texte: v, poids: min(0.6, max(0.25, 0.9 - 0.55 * d)), exact: false)
        }
    }

    /// Les termes d'une requête : les expressions entre guillemets telles quelles ; parmi les mots,
    /// ceux qui portent le sens (noms, verbes, adjectifs, noms propres, nombres), et les voisins des
    /// noms, verbes et adjectifs. `expressions` : les expressions proches données par Apple
    /// Intelligence, chacune un terme à elle seule… sans compter dans la couverture de la requête.
    static func termes(_ requete: String, languesAussi: [String] = [], expressions: [String] = []) -> [Terme] {
        let bruts = RechercheCoffre.termes(requete)
        guard !bruts.isEmpty else { return [] }
        let langues = languesProbables(requete, aussi: languesAussi)
        // La nature de chaque mot, dans la requête entière.
        var natures: [String: NLTag] = [:]
        var lemmes: [String: String] = [:]
        let tagger = NLTagger(tagSchemes: [.lexicalClass, .lemma])
        tagger.string = requete
        tagger.enumerateTags(in: requete.startIndex..<requete.endIndex, unit: .word, scheme: .lexicalClass,
                             options: [.omitWhitespace, .omitPunctuation]) { tag, r in
            let mot = String(requete[r]).lowercased()
            if let tag { natures[mot] = tag }
            if let lemme = tagger.tag(at: r.lowerBound, unit: .word, scheme: .lemma).0?.rawValue { lemmes[mot] = lemme }
            return true
        }
        let pleins: Set<NLTag> = [.noun, .verb, .adjective, .otherWord, .number]
        // Les mots outils n'ont pas de voisins utiles. Seul, un mot se classe mal (« vaccin » pris
        // pour une préposition) : une requête d'un mot est toujours étendue.
        let outils: Set<NLTag> = [.preposition, .determiner, .pronoun, .conjunction, .particle,
                                  .classifier, .interjection, .number]
        var termes: [Terme] = []
        for (rang, t) in bruts.enumerated() {
            let simple = !t.contains(" ")
            let nature = natures[t.lowercased()]
            // Les mots outils (« des », « the ») ne cherchent rien ; une expression, toujours. Sans
            // étiqueteur pour la langue : les mots de trois lettres en minuscules (« BNS » reste).
            if simple, let nature, !pleins.contains(nature), t.count < 5 { continue }
            if simple, nature == nil, t.count <= 3, t == t.lowercased(), bruts.count > 1 { continue }
            var variantes = [Variante(texte: t, poids: 1, exact: true)]
            // Un nom propre au milieu d'une requête (« Berset ») reste tel quel ; le premier mot,
            // que le clavier met souvent en majuscule, non.
            let propre = (t.first?.isUppercase ?? false) && rang > 0
            if simple, t.count >= 3, !propre, bruts.count == 1 || !(nature.map(outils.contains) ?? false) {
                let lemme = lemmes[t.lowercased()]
                var v = voisins(t, langues: langues, lemme: lemme)
                // Une requête courte se reconnaît mal : un mot sans voisin dans les langues
                // probables les prend dans les autres langues qui le connaissent.
                if v.isEmpty { v = voisins(t, langues: Self.langues.filter { !langues.contains($0) }, lemme: lemme) }
                variantes += v
            }
            termes.append(Terme(texte: t, variantes: variantes))
        }
        // Que des mots outils : tels quels.
        if termes.isEmpty { termes = bruts.map { Terme(texte: $0, variantes: [Variante(texte: $0, poids: 1, exact: true)]) } }
        let dejaVus = Set(termes.flatMap { $0.variantes.map { plier($0.texte) } })
        let proches = expressions.filter { !dejaVus.contains(plier($0)) }
        if !proches.isEmpty {
            termes.append(Terme(texte: "", variantes: proches.map { Variante(texte: $0, poids: 0.6, exact: false) }))
        }
        return termes
    }

    nonisolated static func plier(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    // MARK: - La notation

    /// Ce que la base locale sait du coffre entier (`BaseCoffre.presences`) : la notation des seuls
    /// candidats garde les raretés de tout le coffre.
    struct Global: Sendable {
        let total: Double
        /// Pour chaque terme, chaque variante : combien de documents la portent.
        let presents: [[Int]]
        let longueurMoyenne: Double
    }

    /// Ce qu'un document porte des termes.
    struct Note: Sendable {
        let score: Double
        /// Les termes de la requête trouvés (par eux-mêmes ou un voisin).
        let couverts: Int
        let occurrences: Int
        /// La forme qui a le plus compté, pour l'extrait.
        let forme: Variante?
    }

    @inline(__always) private static func lettre(_ b: UInt8) -> Bool {
        (b >= 0x30 && b <= 0x39) || ((b | 0x20) >= 0x61 && (b | 0x20) <= 0x7A) || b >= 0x80 || b == 0x5F
    }

    /// Les occurrences d'une variante pliée dans un texte plié (au plus `limite`), au début d'un mot
    /// (« élection » ne trouve pas « sélection »). Un voisin ne doit pas être prolongé de plus de
    /// deux lettres (« market » trouve « markets », pas « marketing »).
    static func compter(_ aiguille: [UInt8], exact: Bool, dans foin: [UInt8], limite: Int = 50) -> Int {
        guard !aiguille.isEmpty, foin.count >= aiguille.count else { return 0 }
        return foin.withUnsafeBufferPointer { f -> Int in
            aiguille.withUnsafeBufferPointer { a -> Int in
                guard let fb = f.baseAddress, let ab = a.baseAddress else { return 0 }
                var n = 0
                var pos = 0
                while n < limite, pos + a.count <= f.count,
                      let p = memmem(fb + pos, f.count - pos, ab, a.count) {
                    let i = fb.distance(to: p.assumingMemoryBound(to: UInt8.self))
                    pos = i + 1
                    if i > 0, lettre(f[i - 1]), lettre(a[0]) { continue }
                    if !exact {
                        var fin = i + a.count, suite = 0
                        while fin < f.count, lettre(f[fin]), suite <= 2 { fin += 1; suite += 1 }
                        if suite > 2 { continue }
                    }
                    n += 1
                }
                return n
            }
        }
    }

    /// La première occurrence d'une variante dans le texte d'origine, avec les mêmes règles.
    static func premiere(_ v: Variante, dans texte: String) -> Range<String.Index>? {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        var debut = texte.startIndex
        while let r = texte.range(of: v.texte, options: options, range: debut..<texte.endIndex) {
            debut = r.upperBound
            let mot: (Character) -> Bool = { $0.isLetter || $0.isNumber || $0 == "_" }
            if r.lowerBound > texte.startIndex, mot(texte[texte.index(before: r.lowerBound)]),
               v.texte.first.map(mot) ?? false { continue }
            if v.exact { return r }
            if texte[r.upperBound...].prefix(3).prefix(while: mot).count > 2 { continue }
            return r
        }
        return nil
    }

    /// Note des documents (BM25) : pour chaque terme, la meilleure de ses variantes — son poids, sa
    /// rareté, ses occurrences rapportées à la longueur du document ; trouvée dans le titre, elle
    /// compte davantage. `titres` et `plies` (les textes pliés) vont ensemble.
    static func noter(_ termes: [Terme], titres: [String], plies: [[UInt8]], global: Global? = nil) -> [Note?] {
        guard !plies.isEmpty, !termes.isEmpty else { return [] }
        let aiguilles = termes.map { $0.variantes.map { Array(plier($0.texte).utf8) } }
        let titresPlies = titres.map { Array(plier($0).utf8) }
        // Pour chaque document, chaque terme, chaque variante : les occurrences ; -1 : le titre seul.
        var comptes: [[[Int]]] = []
        comptes.reserveCapacity(plies.count)
        var presents: [[Int]] = termes.map { [Int](repeating: 0, count: $0.variantes.count) }
        for (i, plie) in plies.enumerated() {
            var parTerme: [[Int]] = []
            for (k, t) in termes.enumerated() {
                var parVariante: [Int] = []
                for (j, v) in t.variantes.enumerated() {
                    var n = compter(aiguilles[k][j], exact: v.exact, dans: plie)
                    let titre = compter(aiguilles[k][j], exact: v.exact, dans: titresPlies[i], limite: 1) > 0
                    if n > 0 || titre { presents[k][j] += 1 }
                    if titre { n = -1 - n }
                    parVariante.append(n)
                }
                parTerme.append(parVariante)
            }
            comptes.append(parTerme)
        }
        // Les raretés du coffre entier quand la base les donne ; sinon, celles de ces documents.
        let total = max(global?.total ?? 0, Double(plies.count))
        if let g = global, g.presents.count == presents.count,
           zip(g.presents, presents).allSatisfy({ $0.count == $1.count }) {
            presents = zip(g.presents, presents).map { zip($0, $1).map(max) }
        }
        let longueurMoyenne = global?.longueurMoyenne ?? max(1, Double(plies.reduce(0) { $0 + $1.count }) / total)
        let k1 = 1.2, b = 0.75
        return comptes.enumerated().map { i, parTerme -> Note? in
            let norme = k1 * (1 - b + b * Double(plies[i].count) / longueurMoyenne)
            var score = 0.0, couverts = 0, occurrences = 0
            var meilleure: (Double, Variante)?
            for (k, t) in termes.enumerated() {
                var best = 0.0
                for (j, v) in t.variantes.enumerated() {
                    let brut = parTerme[k][j]
                    guard brut != 0 else { continue }
                    let titre = brut < 0
                    let n = Double(titre ? -1 - brut : brut)
                    let rarete = log(1 + (total - Double(presents[k][j]) + 0.5) / (Double(presents[k][j]) + 0.5))
                    let s = v.poids * rarete * ((n * (k1 + 1)) / (n + norme) + (titre ? 1 : 0))
                    occurrences += Int(n)
                    best = max(best, s)
                    if n > 0, meilleure.map({ s > $0.0 }) ?? true { meilleure = (s, v) }
                }
                if best > 0 { score += best; if !t.texte.isEmpty { couverts += 1 } }
            }
            guard score > 0 else { return nil }
            return Note(score: score, couverts: couverts, occurrences: occurrences, forme: meilleure?.1)
        }
    }

    // MARK: - Apple Intelligence

    @MainActor private static var gardees: [String: [String]] = [:]

    /// Jusqu'à huit mots ou expressions proches de la requête, par le modèle de l'appareil : vide
    /// sans Apple Intelligence, ou s'il tarde plus de trois secondes. Gardés pour la session.
    ///
    /// Le délai coupe vraiment : un groupe de tâches attend toutes les siennes avant de rendre la
    /// main, et le modèle ne s'arrête pas toujours à l'annulation — la recherche des passages
    /// attendait sa réponse entière (Patrick, 30/11/2026 : « La recherche des passages est trop
    /// longue »). La première réponse, du modèle ou de la minuterie, l'emporte ; l'autre est oubliée.
    @MainActor
    static func expressionsProches(_ requete: String) async -> [String] {
        let q = requete.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 3 else { return [] }
        if let g = gardees[q] { return g }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *), case .available = SystemLanguageModel.default.availability {
            let consigne = """
                Tu aides un moteur de recherche. Pour la recherche donnée, écris jusqu'à 8 mots ou \
                expressions courtes (1 à 3 mots) qui désignent la même chose ou un sujet très proche, \
                dans la même langue que la recherche. Un par ligne, sans numéro, sans explication, \
                sans reprendre la recherche elle-même.
                """
            let trouvees: [String]? = await withCheckedContinuation { (suite: CheckedContinuation<[String]?, Never>) in
                let une = UneSeuleFois(suite)
                let modele = Task.detached { () -> [String]? in
                    let session = LanguageModelSession(instructions: consigne)
                    guard let texte = try? await session.respond(to: q).content else { return nil }
                    return texte.components(separatedBy: .newlines)
                        .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "-•*·0123456789.) \t\"«»“”")) }
                        .filter { (3...40).contains($0.count) && $0.split(separator: " ").count <= 4 }
                }
                Task.detached { une.reprendre(await modele.value) }
                Task.detached {
                    try? await Task.sleep(for: .seconds(3))
                    modele.cancel()
                    une.reprendre(nil)
                }
            }
            let plie = plier(q)
            var vus = Set<String>()
            let propres = (trouvees ?? []).filter { plier($0) != plie && vus.insert(plier($0)).inserted }
            let liste = Array(propres.prefix(8))
            if trouvees != nil { gardees[q] = liste }
            return liste
        }
        #endif
        return []
    }
}

// MARK: - Dans la recherche du coffre

extension RechercheCoffre {
    /// La recherche par le sens : les documents qui portent le plus de termes de la requête (ou de
    /// leurs voisins), les plus pertinents d'abord ; à égalité, le plus récent.
    nonisolated static func chercher(termes: [RechercheSens.Terme], dans documents: [Document],
                                     global: RechercheSens.Global? = nil) -> [Resultat] {
        guard !termes.isEmpty, !documents.isEmpty else { return [] }
        let plies = documents.map { $0.plie.isEmpty ? Array(RechercheSens.plier($0.texte).utf8) : $0.plie }
        let notes = RechercheSens.noter(termes, titres: documents.map(\.titre), plies: plies, global: global)
        var trouves: [(Resultat, Int, Double)] = []
        for (d, note) in zip(documents, notes) {
            guard let note else { continue }
            let r = note.forme.flatMap { RechercheSens.premiere($0, dans: d.texte) }
            trouves.append((Resultat(id: d.id, source: d.source, titre: d.titre, date: d.date,
                                     occurrences: note.occurrences,
                                     extrait: r.map { extrait(d.texte, autour: $0) } ?? String(d.texte.prefix(160)),
                                     aChercher: r.map { String(d.texte[$0]) } ?? note.forme?.texte ?? termes[0].texte),
                            note.couverts, note.score))
        }
        return trouves.sorted { a, b in
            if a.1 != b.1 { return a.1 > b.1 }
            if a.2 != b.2 { return a.2 > b.2 }
            return a.0.date > b.0.date
        }.map(\.0)
    }
}

/// Une suite qui ne reprend qu'une fois : la première réponse l'emporte.
final class UneSeuleFois<T: Sendable>: @unchecked Sendable {
    private let verrou = NSLock()
    private var suite: CheckedContinuation<T, Never>?
    init(_ suite: CheckedContinuation<T, Never>) { self.suite = suite }
    func reprendre(_ valeur: T) {
        verrou.lock()
        let s = suite
        suite = nil
        verrou.unlock()
        s?.resume(returning: valeur)
    }
}
