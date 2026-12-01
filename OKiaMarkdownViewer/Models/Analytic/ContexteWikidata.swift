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
        "stadt", "staat", "gemeinde", "ciudad", "estado", "municipio", "citta", "stato", "comune"]

    static func mots(_ plie: String) -> Set<String> {
        Set(plie.split { !$0.isLetter }.lazy.filter { $0.count >= 4 }.map(String.init)).subtracting(creux)
    }

    /// Combien de mots de la description du candidat le texte porte, hors ceux du nom cherché
    /// (« Redmond » ne départage pas deux Redmond).
    func score(_ c: WikidataCandidat, nom: String) -> Int {
        guard !mots.isEmpty, let d = c.description, !d.isEmpty else { return 0 }
        let duNom = Self.mots(KeywordMatcher.normalize(nom))
        return Self.mots(KeywordMatcher.normalize(d)).subtracting(duNom).filter(mots.contains).count
    }

    /// Parmi des candidats rangés du plus ancien au plus récent (`ChoixWikidata.candidats`), celui
    /// que le texte désigne le mieux ; à égalité, le premier — le plus ancien.
    func choisir(_ candidats: [WikidataCandidat], nom: String) -> WikidataCandidat? {
        guard let premier = candidats.first else { return nil }
        guard candidats.count > 1, !mots.isEmpty else { return premier }
        var meilleur = premier, meilleurScore = score(premier, nom: nom)
        for c in candidats.dropFirst() {
            let s = score(c, nom: nom)
            if s > meilleurScore { meilleur = c; meilleurScore = s }
        }
        return meilleur
    }
}
