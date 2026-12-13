import Foundation
import os
#if canImport(FoundationModels)
import FoundationModels
#endif

// 1.7, option Analytic — Les choix d'une liste ou d'un choix unique proposés par Apple Intelligence
// (Patrick, 13/12/2026 : « l'ai peut aussi aider à remplir (liste de pays par exemple). option
// pcc »). D'après le libellé du champ et le document : la liste d'usage, complète (les pays, les
// mois, les cantons). Avec Private Cloud Compute (l'option du document, éteinte par défaut), le
// modèle du serveur ; sans réseau, au-delà du quota ou trop lent, celui de l'appareil.
enum ChoixIA {
    struct Resultat: Sendable {
        var choix: [String]
        var parPCC = false
        /// L'option était active, mais la liste vient de l'appareil.
        var replie = false
    }

    /// Le document lu pour le contexte : de quoi saisir le sujet du formulaire.
    static let longueurContexte = 1500
    /// Au-delà, la liste n'est plus un choix (les pays du monde y tiennent).
    static let plafond = 250

    /// Le contexte sans les réponses des champs déjà là : le modèle de l'appareil recopiait les
    /// quatre pays d'un champ voisin au lieu de donner la liste entière.
    static func sansReponses(_ texte: String) -> String {
        texte.components(separatedBy: "\n").map { l in
            guard let c = ChampsFormulaire.lire(l)?.champ else { return l }
            return c.libelle + "::"
        }.joined(separator: "\n")
    }

    static let consigne = """
        You propose the options of a choice field in a form: a drop-down list or radio \
        buttons. Give the usual, complete set of options for the field label, in their \
        usual order (alphabetical for countries or languages, calendar order for months \
        or days, from low to high for levels). When the usual set is long, such as all \
        the countries of the world, give it in full. Each option is short, one to five \
        words, without numbering, quotation marks or explanation, and appears once. \
        The form is only context: never limit the options to the places, names or \
        values it mentions.
        """

    static func proposer(libelle: String, contexte: String, pcc: Bool) async throws -> Resultat {
        let l = libelle.replacingOccurrences(of: "*", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !l.isEmpty else { throw InsertionIA.Erreur.vide }
        #if canImport(FoundationModels) && !os(tvOS)
        let optionPCC = pcc && OptionPCC.disponible
        let nuage = optionPCC && !OptionPCC.quotaAtteint
        guard InsertionIA.disponible || nuage else { throw InsertionIA.Erreur.indisponible }
        let langue = InsertionIA.langue(l + "\n" + contexte.prefix(400))
        let doc = String(Self.sansReponses(contexte).prefix(longueurContexte))
        let suivi = InsertionIA.Suivi()
        let invite = "Field label: \(l)\n\nThe form, for context:\n\(doc)\n\nWrite the options in \(langue)."
        let r: ListeDeChoix? = await InsertionIA.$suivi.withValue(suivi) {
            await InsertionIA.$nuage.withValue(nuage) {
                await InsertionIA.appel(nuage ? 120 : 60) {
                    let s = InsertionIA.session(Self.consigne)
                    return try await s.respond(to: invite, generating: ListeDeChoix.self).content
                }
            }
        }
        // Les garde-fous de Private Cloud Compute refusent parfois une liste de pays entière (un
        // nom disputé) : l'appareil la donne quand même, et l'avis le dit (« n'a pas répondu »).
        var reponse = r
        if reponse == nil, nuage, !Task.isCancelled {
            suivi.replier()
            reponse = await InsertionIA.$nuage.withValue(false) {
                await InsertionIA.appel(60) {
                    let s = InsertionIA.session(Self.consigne)
                    return try await s.respond(to: invite, generating: ListeDeChoix.self).content
                }
            }
        }
        guard let r = reponse else { throw InsertionIA.Erreur.echec }
        var vus = Set<String>()
        let choix = r.choix.compactMap { brut -> String? in
            let c = brut.components(separatedBy: .newlines).joined(separator: " ")
                .replacingOccurrences(of: #"^\s*\d{1,3}[.)]\s+"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: CharacterSet(charactersIn: " \t\"«»“”'.-•*"))
            let cle = c.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            guard !c.isEmpty, c.count <= 60, vus.insert(cle).inserted else { return nil }
            return c
        }
        guard !choix.isEmpty else { throw InsertionIA.Erreur.echec }
        let parPCC = nuage && !suivi.replie
        Logger(subsystem: "ch.ok-ia.markdownviewer", category: "formulaire")
            .info("OKIA_CHOIX pcc=\(pcc) parPCC=\(parPCC) n=\(choix.count)")
        return Resultat(choix: Array(choix.prefix(plafond)), parPCC: parPCC, replie: optionPCC && !parPCC)
        #else
        throw InsertionIA.Erreur.indisponible
        #endif
    }
}

#if canImport(FoundationModels) && !os(tvOS)
@Generable
struct ListeDeChoix {
    @Guide(description: "The options of the choice field, in their usual order. Each is short, without numbering.",
           .maximumCount(250))
    var choix: [String]
}
#endif
