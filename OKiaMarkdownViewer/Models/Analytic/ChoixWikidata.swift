import Foundation

/// Option Analytic (1.4) — le choix d'une fiche Wikidata quand on n'a QUE le nom.
///
/// fornews choisit avec le contexte de ses articles ; md Viewer, lui, n'envoie que le nom. Le choix
/// de fornews (`WikimediaService.choisir`) retenait alors trop souvent un homonyme obscur : « NASA »
/// → un genre de plantes, écarté, puis la filiale ferroviaire du Land de Saxe-Anhalt ; « Elysée »
/// → une salle des fêtes d'Ostende ; « Washington » → l'État (Patrick, B89, 25/10/2026).
///
/// Ce qui marche sans contexte : parmi les fiches dont le nom correspond exactement et dont la
/// nature est possible, la plus ANCIENNE — le plus petit numéro Q. Les fiches créées tôt sont les
/// sujets connus : Q23548 (NASA), Q188190 (palais de l'Élysée), Q61 (Washington, D.C.), Q37230
/// (CIA). Les règles de fornews restent : correspondance exacte (`exactsFiables`), fiches sans sujet
/// écartées, nature impossible écartée.
enum ChoixWikidata {

    /// Les candidats possibles, du plus ancien au plus récent. `natures` donne les classes (P31)
    /// d'un candidat qui n'en a pas dans la réponse de recherche.
    static func candidats(_ candidats: [WikidataCandidat], nom: String, type: TypeEntite,
                          typeFiable: Bool) -> [WikidataCandidat] {
        let exacts = retenus(WikimediaService.exactsFiables(candidats, valeur: nom), nom: nom, type: type, typeFiable: typeFiable)
        guard exacts.isEmpty, type == .org || type == .product else { return exacts }
        // Une marque s'écrit souvent plus court que sa fiche : « Mercedes » pour Mercedes-Benz, qui
        // n'est pas une correspondance exacte. Pour une organisation ou un produit seulement, une fiche
        // dont le nom COMMENCE par le sien, suivi d'un tiret ou d'une espace (Patrick, B90).
        let cle = KeywordMatcher.normalize(nom)
        let composes = candidats.filter { c in
            let l = KeywordMatcher.normalize(c.label)
            return l.hasPrefix(cle + "-") || l.hasPrefix(cle + " ")
        }
        return retenus(composes, nom: nom, type: type, typeFiable: typeFiable)
    }

    private static func retenus(_ liste: [WikidataCandidat], nom: String, type: TypeEntite,
                                typeFiable: Bool) -> [WikidataCandidat] {
        liste
            .filter { c in
                WikimediaService.natureImpossible(type: type, p31: c.instanceOf, p279: [],
                                                  noms: [nom], libelles: [c.label], alias: [c.label]) == nil
            }
            .filter { c in tientLeGenre(c, type: type, typeFiable: typeFiable) }
            .sorted { numero($0) < numero($1) }
    }

    /// Le genre de l'entité tient-il ? Sans contexte, c'est la seule garde contre l'homonyme :
    /// - une personne doit être un être humain (P31 = Q5) ;
    /// - un lieu doit être un lieu pour la table de fornews (`typeDepuisP31` → gpe ou loc) —
    ///   « Ryad » tombait sur un établissement scolaire marocain (Patrick, B89) ;
    /// - un genre donné par le document (rapport fornews) n'est pas contredit.
    /// Un candidat sans classes connues (`instanceOf` vide) n'est pas jugé. Le genre « autre »
    /// (repli par majuscules) n'impose rien : Wikidata le donnera.
    static func tientLeGenre(_ c: WikidataCandidat, type: TypeEntite, typeFiable: Bool) -> Bool {
        guard !c.instanceOf.isEmpty else { return true }
        let deduit = WikimediaService.typeDepuisP31(c.instanceOf)
        switch type {
        case .person:
            return c.instanceOf.contains("Q5") && !decritUnLieu(c.description)
        case .gpe, .loc:
            // Au moins une classe de lieu connue : une ville a souvent plusieurs classes (commune,
            // capitale, grande ville…) et `typeDepuisP31`, qui exige l'unanimité, s'abstenait —
            // Paris tombait alors sur Paris (Texas). Sans aucune classe de lieu connue, on
            // s'abstient : mieux vaut pas de fiche qu'une école marocaine pour « Ryad ».
            // Un lac, un sommet, une rivière dont la classe manque à la table se reconnaissent à
            // leur description : le Léman est un « lac glaciaire » (Q211302), et « Lake Geneva »
            // tombait sur une localité de Floride (captures Mac, 31/10/2026).
            return c.instanceOf.contains { [.gpe, .loc].contains(WikimediaService.typeParP31[$0]) }
                || decritUnLieuNaturel(c.description)
        case .autre:
            // Le repli par majuscules ne sait pas ce qu'il a trouvé : Wikidata le dira. Lui interdire
            // les lieux renvoyait « États-Unis » vers un pays de Star Trek (essai du 25/10).
            return true
        default:
            // Une organisation, un produit, une œuvre n'est jamais un lieu — ni par sa classe, ni par
            // sa description : « Mercedes » tombait sur une commune des Philippines, « La Liberté »
            // sur la statue de New York (Patrick, B90).
            if deduit == .gpe || deduit == .loc || decritUnLieu(c.description) { return false }
            guard typeFiable, let t = deduit else { return true }
            return compatibles(type, t)
        }
    }

    /// Des mots qui désignent un lieu, dans les cinq langues de l'app et en anglais, en tête ou au
    /// cœur d'une description courte de Wikidata (« ville d'Uruguay », « municipalité des
    /// Philippines », « monument de la ville de New York »).
    static let motsDeLieu = ["ville", "commune", "municipalite", "localite", "village", "monument", "quartier",
                             "city", "town", "municipality", "village", "neighbourhood", "neighborhood",
                             "stadt", "gemeinde", "dorf", "ciudad", "municipio", "localidad", "pueblo",
                             "citta", "comune", "frazione", "province", "provincia", "region", "county"]

    static func decritUnLieu(_ description: String?) -> Bool {
        guard let d = description else { return false }
        let mots = Set(KeywordMatcher.normalize(d).split { !$0.isLetter }.map(String.init).prefix(6))
        return !mots.isDisjoint(with: motsDeLieu)
    }

    /// Des mots de lieux naturels et de châteaux, en tête d'une description courte de Wikidata
    /// (« lake in Switzerland and France », « Burg am Genfersee »), dans les langues latines de l'app.
    static let motsDeLieuNaturel = ["lake", "lac", "see", "lago", "meer", "mountain", "mount", "montagne", "berg",
                                    "monte", "montagna", "peak", "sommet", "gipfel", "pic", "pizzo", "river",
                                    "riviere", "fleuve", "fluss", "fiume", "rio", "rivier", "valley", "vallee",
                                    "tal", "valle", "glacier", "gletscher", "ghiacciaio", "glaciar", "island",
                                    "ile", "insel", "isola", "isla", "massif", "massiv", "massiccio", "range",
                                    "castle", "chateau", "schloss", "burg", "wasserburg", "castello", "castillo", "kasteel",
                                    "fortress", "forteresse", "festung"]

    static func decritUnLieuNaturel(_ description: String?) -> Bool {
        guard let d = description else { return false }
        let mots = Set(KeywordMatcher.normalize(d).split { !$0.isLetter }.map(String.init).prefix(4))
        return !mots.isDisjoint(with: motsDeLieuNaturel)
    }

    static func numero(_ c: WikidataCandidat) -> Int { Int(c.id.dropFirst()) ?? .max }

    /// 1.6 — Un pays nommé par son nom court : « Chine » est le libellé exact de la région culturelle
    /// (Q29520), et la République populaire (Q148) ne le porte qu'en alias, hors des correspondances
    /// exactes. L'État souverain (P31 = Q3624078) dont le nom CONTIENT celui-ci, s'il est le seul,
    /// actuel, et plus ancien que la fiche retenue — qui n'est pas déjà un État. « Corée » ou
    /// « Congo » (deux États chacun) restent tels quels.
    static func etatSouverain(_ candidats: [WikidataCandidat], nom: String,
                              choisi: WikidataCandidat?) -> WikidataCandidat? {
        let etat = "Q3624078"
        if let c = choisi, c.instanceOf.contains(etat) { return nil }
        let mots: (String) -> String = { s in
            " " + KeywordMatcher.normalize(s).split { !$0.isLetter && !$0.isNumber }.joined(separator: " ") + " "
        }
        let cle = mots(nom)
        guard cle.count > 3 else { return nil }
        let etats = candidats.filter { c in
            c.instanceOf.contains(etat) && mots(c.label).contains(cle)
                && !ContexteWikidata.historique(c.description ?? "")
        }
        guard etats.count == 1, let e = etats.first else { return nil }
        if let c = choisi, numero(e) > numero(c) { return nil }
        return e
    }

    /// Deux types qui ne se contredisent pas : le même, deux lieux (fornews ne départage pas une
    /// ville d'une région, cf. `doitCorriger`), ou une organisation et un produit — une enseigne est
    /// l'un et l'autre, et Wikidata rangeait Leroy Merlin en marque.
    static func compatibles(_ a: TypeEntite, _ b: TypeEntite) -> Bool {
        let familles: [Set<TypeEntite>] = [[.loc, .gpe], [.org, .product]]
        return a == b || familles.contains { $0.contains(a) && $0.contains(b) }
    }
}
