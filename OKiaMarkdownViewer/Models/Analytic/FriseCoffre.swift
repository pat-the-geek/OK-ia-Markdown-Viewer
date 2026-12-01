import Foundation
import NaturalLanguage

/// 1.6 — La frise chronologique (TACHES-1.6.md, « Dix fonctions de plus », point 3 ; conception
/// dans TACHES-1.7.md, point 7 ; option Analytic) : les dates citées dans les documents du coffre,
/// chacune avec sa phrase, son document et les entités de la même phrase.
///
/// - **Une date complète** (« le 12 mars 2026 », « 2026-11-13 ») : telle quelle (`NSDataDetector`).
/// - **Un jour sans année** (« le 12 mars ») : l'année du document.
/// - **Un mot relatif** (« hier », « demain ») : rapporté à la date du document, pas à aujourd'hui.
/// - **Une année seule** (« en 2019 ») : l'année entière.
/// Un jour de la semaine seul (« lundi ») ou une heure ne disent pas quand : laissés de côté.
///
/// Les textes sont ceux de la base locale du coffre (`BaseCoffre`, via `RechercheCoffre`) ; chaque
/// document n'est relu que s'il a changé. Ses événements sont gardés dans la base (table `frise`,
/// étape 6 de la base locale) : calculés une fois par modification, pas à chaque lancement. Rien ne
/// s'écrit dans le coffre.
enum FriseCoffre {

    enum Precision: String, Sendable, Codable { case jour, annee }

    struct Evenement: Identifiable, Sendable, Hashable, Codable {
        let id: String
        let date: Date
        let precision: Precision
        /// La date telle qu'écrite (« 12 mars 2026 ») : ce que le document cherchera une fois ouvert.
        let texteDate: String
        let phrase: String
        /// L'identifiant de la recherche du coffre (« coffre:… », « analyse:… »).
        let document: String
        let titre: String
        let dateDocument: Date
    }

    // MARK: - Le cache, document par document

    private final class Cache: @unchecked Sendable {
        let verrou = NSLock()
        var parDocument: [String: (modifie: Date, evenements: [Evenement])] = [:]
    }
    nonisolated(unsafe) private static let cache = Cache()

    /// Les événements de ces documents de la recherche : seuls ceux qui ont changé depuis le dernier
    /// calcul chargent leur texte de la base locale, cinquante à la fois (`BaseCoffre`) — un grand
    /// coffre ne tient plus en mémoire d'un bloc.
    static func evenements(_ fiches: [RechercheCoffre.Fiche]) async -> [Evenement] {
        cache.verrou.lock()
        var manquent = fiches.filter { cache.parDocument[$0.id]?.modifie != $0.modifie }
        cache.verrou.unlock()
        // 1.6 : ce que la base a gardé, à la même date de modification, n'est pas recalculé.
        if !manquent.isEmpty {
            let attendus = Dictionary(manquent.map { ($0.id, $0.modifie) }, uniquingKeysWith: { a, _ in a })
            let repris = await Task.detached(priority: .userInitiated) { () -> Set<String> in
                let decodeur = JSONDecoder()
                var repris = Set<String>()
                // Des événements calculés par une version antérieure : recalculés (une fois).
                guard UserDefaults.standard.integer(forKey: versionCle) == versionCalcul else {
                    UserDefaults.standard.set(versionCalcul, forKey: versionCle)
                    return repris
                }
                for (id, g) in BaseCoffre.partage.frise(Array(attendus.keys)) {
                    guard let m = attendus[id], abs(g.modifie.timeIntervalSince(m)) < 1,
                          let e = try? decodeur.decode([Evenement].self, from: g.donnees) else { continue }
                    cache.verrou.lock()
                    cache.parDocument[id] = (m, e)
                    cache.verrou.unlock()
                    repris.insert(id)
                }
                return repris
            }.value
            manquent.removeAll { repris.contains($0.id) }
            #if DEBUG
            print("[frise] repris de la base :", repris.count, "· à calculer :", manquent.count)
            #endif
        }
        let ids = manquent.map(\.id)
        for debut in stride(from: 0, to: ids.count, by: 50) {
            let lot = await RechercheCoffre.partage.charger(Array(ids[debut..<min(debut + 50, ids.count)]))
            await Task.detached(priority: .userInitiated) {
                _ = evenements(lot)
                // Dans la base, pour les lancements suivants.
                let encodeur = JSONEncoder()
                cache.verrou.lock()
                let lignes = lot.compactMap { d -> (id: String, modifie: Date, donnees: Data)? in
                    guard let g = cache.parDocument[d.id], let data = try? encodeur.encode(g.evenements) else { return nil }
                    return (d.id, g.modifie, data)
                }
                cache.verrou.unlock()
                BaseCoffre.partage.enregistrerFrise(lignes)
            }.value
            if Task.isCancelled { break }
        }
        return await Task.detached(priority: .userInitiated) { () -> [Evenement] in
            cache.verrou.lock()
            let gardes = fiches.compactMap { f in cache.parDocument[f.id].flatMap { $0.modifie == f.modifie ? $0.evenements : nil } }
            cache.verrou.unlock()
            return dedoublonner(gardes.flatMap { $0 })
        }.value
    }

    /// Les événements de ces documents, les plus anciens d'abord, sans doublon (la même phrase et la
    /// même date reprises d'un rapport à l'autre ne comptent qu'une fois : la plus ancienne mention).
    static func evenements(_ documents: [RechercheCoffre.Document]) -> [Evenement] {
        var tous: [Evenement] = []
        for d in documents {
            cache.verrou.lock()
            let garde = cache.parDocument[d.id]
            cache.verrou.unlock()
            if let garde, garde.modifie == d.modifie {
                tous += garde.evenements
                continue
            }
            let e = extraire(d)
            cache.verrou.lock()
            cache.parDocument[d.id] = (d.modifie, e)
            cache.verrou.unlock()
            tous += e
        }
        return dedoublonner(tous)
    }

    private static func dedoublonner(_ tous: [Evenement]) -> [Evenement] {
        let calendrier = Calendar(identifier: .gregorian)
        var vus = Set<String>()
        return tous.sorted { ($0.date, $0.dateDocument) < ($1.date, $1.dateDocument) }
            .filter { e in
                let jour = calendrier.dateComponents([.year, .month, .day], from: e.date)
                let cle = "\(jour.year ?? 0)-\(jour.month ?? 0)-\(jour.day ?? 0)|" + plier(e.phrase)
                return vus.insert(cle).inserted
            }
    }

    /// Ceux dont la phrase nomme l'entité (sans casse ni accents).
    static func filtrer(_ evenements: [Evenement], noms: [String]) -> [Evenement] {
        let cherches = noms.map(plier).filter { $0.count >= 2 }
        guard !cherches.isEmpty else { return evenements }
        return evenements.filter { e in
            let p = plier(e.phrase)
            return cherches.contains { p.contains($0) }
        }
    }

    /// La base régénérée : tout se recalcule.
    /// La version du calcul des événements : 2 depuis qu'un jour sans année prend l'occurrence la
    /// plus proche de la date du document (2/12/2026) ; 3 depuis que les liens d'images sont
    /// retirés des phrases (1/12/2026).
    nonisolated static let versionCalcul = 3
    nonisolated static let versionCle = "okia.frise.versionCalcul"

    static func oublier() {
        cache.verrou.lock()
        cache.parDocument = [:]
        cache.verrou.unlock()
    }

    static func plier(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    // MARK: - L'extraction

    private static let relatifs: [String: Int] = [
        "avant-hier": -2, "hier": -1, "aujourd'hui": 0, "aujourd’hui": 0, "demain": 1, "après-demain": 2,
        "yesterday": -1, "today": 0, "tomorrow": 1,
        "vorgestern": -2, "gestern": -1, "heute": 0, "morgen": 1, "übermorgen": 2,
        "anteayer": -2, "ayer": -1, "hoy": 0, "mañana": 1, "pasado mañana": 2,
        "l'altro ieri": -2, "ieri": -1, "oggi": 0, "domani": 1, "dopodomani": 2,
        "anteontem": -2, "ontem": -1, "hoje": 0, "amanhã": 1,
        "eergisteren": -2, "gisteren": -1, "vandaag": 0, "overmorgen": 2,
    ]
    /// Les plus longs d'abord : « après-demain » avant « demain », « vorgestern » avant « gestern ».
    private static let relatifsOrdonnes = relatifs.sorted { $0.key.count > $1.key.count }

    private static let annee = try! NSRegularExpression(pattern: #"(?<![\d.,])(1[89]\d{2}|20\d{2}|21\d{2})(?![\d.,])"#)
    private static let anneeSeule = try! NSRegularExpression(
        pattern: #"(?i)\b(?:en|in|im|dans|depuis|dès|d'ici|since|seit|bis|desde|hasta|nel|dal|entro|em|até|sinds|tot)\s+((?:1[89]|20|21)\d{2})\b(?![./-]\d)"#)
    private static let heureSeule = try! NSRegularExpression(pattern: #"^\D*\d{1,2}\s*[:h]\s*\d{2}\D*$"#)

    /// 1.6 : une légende d'image ou un lien Markdown dans la phrase n'en laisse que le texte —
    /// « … Intelligence artificielle][img2] » restait dans la frise (recette MCP du 1/12/2026).
    static func sansLiensMarkdown(_ s: String) -> String {
        s.replacingOccurrences(of: #"!?\[([^\]]*)\]\[[^\]]*\]"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"!?\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"\]\[[A-Za-z0-9_-]*\]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"^\s*!?\["#, with: "", options: .regularExpression)
    }

    static func extraire(_ d: RechercheCoffre.Document) -> [Evenement] {
        let texte = d.texte
        guard !texte.isEmpty else { return [] }
        let ns = texte as NSString
        let tout = NSRange(location: 0, length: ns.length)
        let phrases = NLTokenizer(unit: .sentence)
        phrases.string = texte
        let calendrier = Calendar(identifier: .gregorian)
        let anneeDoc = calendrier.component(.year, from: d.date)
        var evenements: [Evenement] = []
        var vues = Set<NSRange>()

        func phrase(autour r: NSRange) -> String {
            guard let debut = Range(r, in: texte) else { return "" }
            let p = phrases.tokenRange(at: debut.lowerBound)
            var s = Self.sansLiensMarkdown(String(texte[p]))
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if s.count > 320 {
                // Une phrase très longue (un tableau aplati) : autour de la date.
                let centre = texte.distance(from: p.lowerBound, to: debut.lowerBound)
                let depart = max(0, min(centre - 140, s.count - 320))
                let a = s.index(s.startIndex, offsetBy: depart)
                let b = s.index(a, offsetBy: 320, limitedBy: s.endIndex) ?? s.endIndex
                s = (depart > 0 ? "…" : "") + s[a..<b] + (b < s.endIndex ? "…" : "")
            }
            return s
        }

        func ajouter(_ date: Date, _ precision: Precision, _ r: NSRange) {
            let an = calendrier.component(.year, from: date)
            guard (1800...2150).contains(an), !vues.contains(r) else { return }
            vues.insert(r)
            let p = phrase(autour: r)
            guard p.count >= 12 else { return }
            evenements.append(Evenement(id: d.id + "#\(r.location)", date: date, precision: precision,
                                        texteDate: ns.substring(with: r), phrase: p, document: d.id,
                                        titre: d.titre, dateDocument: d.date))
        }

        // Les dates que le système reconnaît.
        if let detecteur = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) {
            for m in detecteur.matches(in: texte, range: tout) {
                guard var date = m.date else { continue }
                let brut = ns.substring(with: m.range)
                let bas = brut.lowercased()
                let r = NSRange(location: 0, length: (brut as NSString).length)
                if annee.firstMatch(in: brut, range: r) != nil {
                    // Complète : telle quelle.
                } else if let decalage = relatifsOrdonnes.first(where: { bas.contains($0.key) })?.value {
                    // Relative : à partir de la date du document.
                    guard let rebase = calendrier.date(byAdding: .day, value: decalage, to: calendrier.startOfDay(for: d.date)) else { continue }
                    date = rebase
                } else if brut.rangeOfCharacter(from: .decimalDigits) != nil,
                          heureSeule.firstMatch(in: brut, range: r) == nil {
                    // Un jour sans année : l'occurrence la plus proche de la date du document. Écrit le
                    // 1er décembre, « le 1er janvier » est celui qui vient, pas celui d'onze mois plus
                    // tôt (recette MCP du 2/12/2026).
                    var c = calendrier.dateComponents([.month, .day], from: date)
                    let candidates: [Date] = [anneeDoc - 1, anneeDoc, anneeDoc + 1].compactMap { an in
                        c.year = an
                        return calendrier.date(from: c)
                    }
                    guard let d2 = candidates.min(by: { abs($0.timeIntervalSince(d.date)) < abs($1.timeIntervalSince(d.date)) }) else { continue }
                    date = d2
                } else {
                    continue   // « lundi », « à 10 h » : pas une date qu'on puisse placer
                }
                ajouter(date, .jour, m.range)
            }
        }
        // Les années seules (« en 2019 »), que le détecteur ne voit pas.
        for m in anneeSeule.matches(in: texte, range: tout) {
            let r = m.range(at: 1)
            guard let an = Int(ns.substring(with: r)),
                  !vues.contains(where: { NSIntersectionRange($0, m.range).length > 0 }),
                  let date = calendrier.date(from: DateComponents(year: an, month: 1, day: 1)) else { continue }
            ajouter(date, .annee, m.range)
        }
        return evenements
    }
}

/// Les dernières frises calculées, gardées le temps de la session : rouverte, la frise s'affiche
/// tout de suite et se met à jour sans roue (Patrick, 30/11/2026 : « Ne doit pas se recharger à
/// chaque affichage »). Le calcul continue si on quitte la frise, et deux demandes en même temps
/// n'en font qu'une.
@MainActor
final class MemoireFrise {
    static let partage = MemoireFrise()
    private var derniers: [String: [FriseCoffre.Evenement]] = [:]
    private var enCours: [String: Task<[FriseCoffre.Evenement], Never>] = [:]

    private static func cle(_ noms: [String]?) -> String { noms?.joined(separator: "\u{1F}") ?? "" }

    /// La dernière frise calculée pour ces noms (nil : tout le coffre), s'il y en a une.
    func derniere(noms: [String]?) -> [FriseCoffre.Evenement]? { derniers[Self.cle(noms)] }

    /// Relit les documents qui ont changé, puis la frise (seuls les documents changés sont relus).
    func calculer(noms: [String]?) async -> [FriseCoffre.Evenement] {
        let cle = Self.cle(noms)
        if let t = enCours[cle] { return await t.value }
        let t = Task { @MainActor () -> [FriseCoffre.Evenement] in
            let recherche = RechercheCoffre.partage
            await recherche.aJour(secondes: 60)
            let e = await FriseCoffre.evenements(Array(recherche.documents.values))
            return await Task.detached(priority: .userInitiated) {
                noms.map { FriseCoffre.filtrer(e, noms: $0) } ?? e
            }.value
        }
        enCours[cle] = t
        let resultat = await t.value
        enCours[cle] = nil
        derniers[cle] = resultat
        return resultat
    }
}

extension FriseCoffre.Evenement {
    /// La date à afficher : le jour, ou l'année seule.
    var libelleDate: String {
        switch precision {
        case .annee: return String(Calendar(identifier: .gregorian).component(.year, from: date))
        case .jour: return date.formatted(.dateTime.day().month(.wide).year().locale(Localization.shared.locale))
        }
    }
}
