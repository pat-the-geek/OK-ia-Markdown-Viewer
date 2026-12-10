import Foundation

/// 1.6 — Départager des homonymes Wikidata par le document lui-même (recette MCP du 1/12/2026).
///
/// `ChoixWikidata` retient, parmi les fiches dont le nom correspond exactement, la plus ANCIENNE :
/// c'est ce qui rend NASA, l'Élysée ou Washington (D.C.) sans contexte. Mais une ville homonyme
/// peut être plus ancienne que la ville connue : « Redmond » rendait Redmond (Utah, Q129984) au lieu
/// de Redmond (Washington, Q223718), « Mountain View » la ville de l'Arkansas, « Tesla » l'unité de
/// mesure plutôt que le constructeur.
///
/// Le document tranche : la description courte de chaque fiche (« ville de l'État de Washington,
/// aux États-Unis », « ville américaine de l'État de Californie », « constructeur de véhicules
/// électriques ») porte des mots que le texte qui la cite porte aussi. Le compte se fait sur
/// l'appareil — rien de plus ne part vers Wikidata : seul le nom est cherché, comme avant. À
/// égalité, la plus ancienne reste.
struct ContexteWikidata: Sendable {
    /// Les mots du texte, pliés (sans casse ni accents), de quatre lettres et plus.
    let mots: Set<String>

    static let vide = ContexteWikidata(mots: [])

    init(mots: Set<String>) { self.mots = mots }

    /// Les mots d'un ou plusieurs textes. Un très long document ne compte que ses 200 000 premiers
    /// caractères : assez pour le sujet, sans charger la mémoire.
    init(textes: [String]) {
        var tous = Set<String>()
        for t in textes { tous.formUnion(Self.mots(KeywordMatcher.normalize(String(t.prefix(200_000))))) }
        self.mots = tous
    }

    var estVide: Bool { mots.isEmpty }

    /// Des mots qui ne disent rien du sujet, dans les langues de l'app et en anglais.
    private static let creux: Set<String> = [
        "dans", "pour", "avec", "sans", "sont", "plus", "leur", "leurs", "cette", "entre", "depuis",
        "ainsi", "aussi", "comme", "dont", "elle", "elles", "nous", "vous", "tout", "tous", "toute",
        "with", "from", "that", "this", "their", "which", "into", "also", "were", "have",
        "eine", "einer", "einem", "eines", "oder", "nicht", "sich", "fuer", "durch",
        "para", "como", "pero", "sobre", "della", "delle", "degli", "nella", "sono",
        // Les mots de structure des fiches de lieu : toutes les villes en portent, et « État », si
        // fréquent dans un texte, faisait préférer l'État de Washington à la capitale (Q61).
        "ville", "villes", "etat", "etats", "unis", "pays", "capitale", "commune", "comte", "region",
        "province", "canton", "municipalite", "localite", "etablissement", "humain", "situee", "situe",
        "city", "town", "state", "states", "united", "country", "county", "capital", "municipality",
        "stadt", "staat", "gemeinde", "ciudad", "estado", "municipio", "citta", "stato", "comune",
        // Un village homonyme ne doit rien à son nom de catégorie ; « était », « fut » ne disent rien.
        "village", "villages", "hameau", "quartier", "dorf", "pueblo", "frazione",
        "etait", "etaient", "avait", "lorsqu", "lorsque", "alors", "apres", "avant"]

    static func mots(_ plie: String) -> Set<String> {
        Set(plie.split { !$0.isLetter }.lazy.filter { $0.count >= 4 }.map(String.init)).subtracting(creux)
    }

    /// Ce que le texte doit à la description du candidat, hors les mots du nom cherché (« Redmond »
    /// ne départage pas deux Redmond) : un nom propre en commun (« Washington », « Californie »)
    /// vaut 2, un mot ordinaire (« véhicules », « avocat ») 1.
    func score(_ c: WikidataCandidat, nom: String) -> Int {
        guard !mots.isEmpty, let d = c.description, !d.isEmpty else { return 0 }
        let duNom = Self.mots(KeywordMatcher.normalize(nom))
        var vus = Set<String>(), total = 0
        for brut in d.split(whereSeparator: { !$0.isLetter }) where brut.count >= 4 {
            let mot = KeywordMatcher.normalize(String(brut))
            guard !Self.creux.contains(mot), !duNom.contains(mot), mots.contains(mot),
                  vus.insert(mot).inserted else { continue }
            total += brut.first?.isUppercase == true ? 2 : 1
        }
        return total
    }

    /// Une fiche d'un État ou d'un régime passé (« république de Chine de 1912 à 1949 », « ancienne
    /// commune ») ne gagne pas par le contexte : « république » et « Chine continentale » se lisaient
    /// dans tout article sur la Chine d'aujourd'hui.
    static func historique(_ description: String?) -> Bool {
        guard let d = description.map({ KeywordMatcher.normalize($0) }) else { return false }
        if d.range(of: #"\b1\d{3}\s*(a|-|–|to|bis|al)\s*(1\d{3}|20\d{2})\b"#, options: .regularExpression) != nil { return true }
        let mots = Set(d.split { !$0.isLetter }.map(String.init))
        return !mots.isDisjoint(with: ["ancien", "ancienne", "former", "ehemalige", "ehemaliger", "antiguo", "antigua", "antico", "antica"])
    }

    /// Parmi des candidats rangés du plus ancien au plus récent (`ChoixWikidata.candidats`), celui
    /// que le texte désigne le mieux. Le plus ancien ne cède qu'à un candidat qui marque au moins 2
    /// — un nom propre, ou deux mots — et plus que lui : un seul mot ordinaire en commun ne suffit
    /// pas (« village britannique » battait Washington, D.C., le 1/12/2026).
    /// 1.7 : et il cède seulement à 2 points d'écart. Un seul point, c'est souvent le même mot écrit
    /// en adjectif chez l'un et en nom propre chez l'autre : « ville suisse du canton du Tessin »
    /// (1) perdait contre « lac de Suisse et d'Italie » (2), et Lugano devenait le lac ; le CICR,
    /// « institution d'aide humanitaire suisse » (1), devenait son « bâtiment à Genève » (2)
    /// (tests MCP du 10/12/2026). Redmond, Mountain View, Tesla gagnent, eux, de 2 points ou plus.
    func choisir(_ candidats: [WikidataCandidat], nom: String) -> WikidataCandidat? {
        guard let premier = candidats.first else { return nil }
        guard candidats.count > 1, !mots.isEmpty else { return premier }
        let base = score(premier, nom: nom)
        var meilleur = premier, meilleurScore = base
        for c in candidats.dropFirst() where !Self.historique(c.description) {
            let s = score(c, nom: nom)
            if s > meilleurScore { meilleur = c; meilleurScore = s }
        }
        return meilleurScore >= 2 && meilleurScore >= base + 2 ? meilleur : premier
    }
}
