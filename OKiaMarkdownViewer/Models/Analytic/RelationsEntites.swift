import Foundation
import CryptoKit
#if canImport(FoundationModels)
import FoundationModels
#endif

/// 1.6 — Les relations entre les entités d'un document, lues par le modèle de langue de l'appareil,
/// pour le diagramme de la section « Entités » (`Web/entites-graphe.js`). Patrick, 6/12/2026 :
/// « peux-tu utiliser le llm local pour ceci ? ».
///
/// Le diagramme se dessine d'abord sans elles (deux noms cités dans un même paragraphe) ; les
/// relations arrivent ensuite et nomment les liens (« finance », « siège à »). Rien ne quitte
/// l'appareil. Une relation n'est gardée que si ses deux noms sont dans la liste du document.
///
/// Gardées par document (l'empreinte des noms et du texte), en mémoire et dans les caches : le
/// modèle ne relit pas le même document à chaque ouverture.
enum RelationsEntites {

    struct Relation: Codable, Sendable, Equatable {
        let a: String
        let b: String
        let r: String
    }

    /// Le texte lu par appel, et le nombre d'appels au plus : un long rapport se lit en trois
    /// morceaux, pas davantage (chacun prend des secondes).
    private static let morceauxMax = 3

    @MainActor private static var memoire: [String: [Relation]] = [:]

    private static var dossier: URL {
        let d = (try? FileManager.default.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        return d.appendingPathComponent("RelationsEntites", isDirectory: true)
    }

    private static func empreinte(_ entites: [String], _ texte: String) -> String {
        // « v2 » : la version des consignes ; la changer relit les documents déjà lus.
        let d = SHA256.hash(data: Data(("v2\u{1E}" + entites.joined(separator: "\u{1F}") + "\u{1E}" + texte).utf8))
        return d.prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    /// Les relations du texte entre ces noms ; nil si le modèle de l'appareil n'est pas disponible.
    @MainActor
    static func relations(texte: String, entites: [String], langue: String) async -> [Relation]? {
        let noms = Array(entites.prefix(60))
        guard noms.count >= 2, !texte.isEmpty else { return [] }
        let cle = empreinte(noms, texte)
        if let r = memoire[cle] { return r }
        let fichier = dossier.appendingPathComponent(cle + ".json")
        if let d = try? Data(contentsOf: fichier), let r = try? JSONDecoder().decode([Relation].self, from: d) {
            memoire[cle] = r
            return r
        }
        #if canImport(FoundationModels) && !os(tvOS)
        guard DisponibiliteAppleIntelligence().messageIndisponibilite == nil else { return nil }
        let r = await Task.detached(priority: .userInitiated) {
            await lire(texte: texte, noms: noms, langue: langue)
        }.value
        guard let r else { return nil }
        memoire[cle] = r
        try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(r) { try? d.write(to: fichier, options: .atomic) }
        return r
        #else
        return nil
        #endif
    }

    // MARK: - Le modèle

    #if canImport(FoundationModels) && !os(tvOS)
    private static let consignes = """
        Tu lis un document et une liste de noms qui y figurent. Tu donnes les relations que le \
        document établit explicitement entre deux de ces noms : qui fait quoi à qui, qui appartient \
        à quoi, qui se trouve où. N'invente rien : une relation doit être dite dans le texte. \
        Recopie chaque nom exactement comme dans la liste. La relation est une étiquette courte, \
        un à trois mots, un verbe de préférence (« finance », « siège à », « étudie », « juge »), \
        dans la langue demandée : jamais un bout de phrase recopié, jamais « que » ni « et ».
        """

    /// nil : le modèle a échoué ou dépassé son délai à chaque morceau.
    private static func lire(texte: String, noms: [String], langue: String) async -> [Relation]? {
        let liste = noms.joined(separator: " ; ")
        let budget = max(1_500, BudgetContexteLLM.budgetEntree(motsReponseAttendus: 350,
                                                              instructions: consignes + liste) - liste.count)
        let morceaux = decouper(texte, taille: budget).prefix(morceauxMax)
        var toutes: [Relation] = []
        var reponses = 0
        for m in morceaux {
            let session = LanguageModelSession(instructions: consignes)
            let prompt = """
                Langue des relations : \(LangueHelper.nomCible(langue)).
                Noms : \(liste)

                Document :
                \(m)
                """
            do {
                let res = try await avecDelaiMaxFond(75) {
                    try await session.respond(to: prompt, generating: ResultatRelations.self).content
                }
                reponses += 1
                toutes += res.relations.compactMap { rel in
                    guard let a = retrouver(rel.a, dans: noms), let b = retrouver(rel.b, dans: noms), a != b else { return nil }
                    let r = rel.relation.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
                    // Une étiquette, pas une phrase : trois mots et vingt-six caractères au plus.
                    let mots = r.split(whereSeparator: { $0.isWhitespace }).count
                    guard !r.isEmpty, r.count <= 26, mots <= 3 else { return nil }
                    return Relation(a: a, b: b, r: r)
                }
            } catch {
                continue
            }
        }
        guard reponses > 0 else { return nil }
        // Une relation par paire : la première dite.
        var vues = Set<String>()
        return toutes.filter { r in
            let k = [r.a, r.b].sorted().joined(separator: "\u{1F}")
            return vues.insert(k).inserted
        }
    }

    /// Des morceaux d'au plus `taille` caractères, coupés entre deux paragraphes.
    private static func decouper(_ texte: String, taille: Int) -> [String] {
        var morceaux: [String] = [], courant = ""
        for p in texte.components(separatedBy: "\n") where !p.isEmpty {
            if courant.count + p.count + 1 > taille, !courant.isEmpty {
                morceaux.append(courant); courant = ""
            }
            courant += (courant.isEmpty ? "" : "\n") + String(p.prefix(taille))
        }
        if !courant.isEmpty { morceaux.append(courant) }
        return morceaux
    }
    #endif

    /// Le nom de la liste que le modèle a voulu dire : le même aux accents et à la casse près, ou
    /// le seul qui le contienne (« Nations unies » pour « Organisation des Nations unies »).
    static func retrouver(_ nom: String, dans noms: [String]) -> String? {
        func plier(_ s: String) -> String {
            s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let p = plier(nom)
        guard p.count >= 2 else { return nil }
        if let n = noms.first(where: { plier($0) == p }) { return n }
        let proches = noms.filter { let q = plier($0); return q.contains(p) || (p.contains(q) && q.count >= 3) }
        return proches.count == 1 ? proches[0] : nil
    }
}

#if canImport(FoundationModels) && !os(tvOS)
@Generable
struct RelationGeneree {
    @Guide(description: "Le premier nom, recopié exactement depuis la liste.")
    var a: String
    @Guide(description: "Le second nom, recopié exactement depuis la liste.")
    var b: String
    @Guide(description: "La relation de a vers b, une étiquette d’un à trois mots (« finance », « dirige », « siège à », « rachète »).")
    var relation: String
}

@Generable
struct ResultatRelations {
    @Guide(description: "Les relations dites par le document entre deux noms de la liste, au plus vingt-cinq, les plus importantes d'abord.")
    var relations: [RelationGeneree]
}
#endif
