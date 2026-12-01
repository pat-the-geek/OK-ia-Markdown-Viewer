import Foundation

/// 1.6 — Des classes Wikidata (P31) que la table de fornews (`WikimediaService.typeParP31`, relevée
/// sur son corpus et qu'on ne modifie pas ici) ne connaît pas. Consultées seulement quand elle
/// s'abstient.
///
/// Patrick, 1/12/2026 : « Congrès », corrigé en « Congrès des États-Unis » (Q11268, seule classe :
/// parlement bicaméral), restait rangé parmi les « Autres ».
enum GenresWikidata {

    /// Des institutions : parlements, gouvernements, ministères, agences, tribunaux, banques
    /// centrales, armées, polices. Libellés vérifiés sur Wikidata le 1/12/2026.
    static let organisations: Set<String> = [
        "Q11204",    // assemblée législative
        "Q35749",    // parlement
        "Q189445",   // parlement bicaméral
        "Q637846",   // chambre haute
        "Q1752939",  // agence indépendante du gouvernement des États-Unis
        "Q7188",     // gouvernement
        "Q640506",   // gouvernement (autre classe)
        "Q192350",   // ministère
        "Q2659904",  // organisation gouvernementale
        "Q41487",    // tribunal
        "Q190752",   // cour suprême
        "Q66344",    // banque centrale
        "Q176799",   // unité militaire
        "Q35535",    // police
        "Q17149090", // organisation armée
    ]

    /// Le genre que ces classes désignent, ou nil.
    static func genre(_ instanceOf: [String]) -> TypeEntite? {
        instanceOf.contains(where: organisations.contains) ? .org : nil
    }

    /// La table de fornews, puis ce complément.
    static func genreDepuisP31(_ instanceOf: [String]) -> TypeEntite? {
        WikimediaService.typeDepuisP31(instanceOf) ?? genre(instanceOf)
    }
}
