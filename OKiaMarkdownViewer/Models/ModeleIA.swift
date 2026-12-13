import Foundation
import os
#if canImport(FoundationModels)
import FoundationModels
#endif

// 1.7 — Préparer un modèle avec Apple Intelligence, par Siri (Patrick, 13/12/2026 : « On pourra
// demander à Siri prépare un modèle pour ... », « depuis Siri avec pcc »).
//
// Comme l'insertion (`InsertionIA`), le modèle ne tape pas le Markdown : il remplit une structure —
// le nom du modèle, à quoi il sert, les champs à remplir en tête, les sections avec un conseil
// chacune — et le code écrit le modèle : l'en-tête `titre` / `date` en variables, les champs en
// formulaire (`Libellé:: ___`, `ChampsFormulaire`), les conseils en commentaires HTML (ils se voient
// dans l'éditeur, pas dans le lecteur, comme ceux du modèle « Prompt »). Le modèle se range dans le
// dossier « Modèles » du coffre, et se propose ensuite dans « Nouveau document » › « Mes modèles ».

enum ModeleIA {
    struct Resultat: Sendable {
        var nom: String
        var markdown: String
        var parPCC = false
        var replie = false
    }

    /// Le modèle demandé (« une fiche client », « le compte rendu d'une visite de chantier »).
    /// `pcc` : rédiger par Private Cloud Compute s'il est proposé, sinon sur l'appareil.
    static func preparer(_ demande: String, pcc: Bool) async throws -> Resultat {
        let d = demande.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !d.isEmpty else { throw InsertionIA.Erreur.vide }
        #if canImport(FoundationModels) && !os(tvOS)
        let nuageVoulu = pcc && OptionPCC.disponible
        guard InsertionIA.disponible || nuageVoulu else { throw InsertionIA.Erreur.indisponible }
        let trace = InsertionIA.Suivi()
        let enNuage = nuageVoulu && !OptionPCC.quotaAtteint
        if nuageVoulu && !enNuage { trace.replier() }
        let langue = InsertionIA.langue(d)
        let g: ModeleGenere? = await InsertionIA.$nuage.withValue(enNuage) {
            await InsertionIA.$suivi.withValue(trace) {
                await InsertionIA.appel(120) {
                    let s = InsertionIA.session("""
                    You design a reusable document template, as asked: the fields to fill in at the \
                    top (a name, a date, an amount…) and the sections of the document, each with a \
                    short tip saying what to write there. Fields and sections must suit the kind of \
                    document asked for. Do not fill anything in: this is an empty template.
                    """)
                    return try await s.respond(to: "Template requested: \(d)\n\nWrite every text in \(langue).",
                                               generating: ModeleGenere.self).content
                }
            }
        }
        guard let g, !g.sections.isEmpty else { throw InsertionIA.Erreur.echec }
        var r = Resultat(nom: ModeleEcrit.nomDeFichier(g.nom, sinon: d), markdown: markdown(g))
        r.replie = trace.replie
        r.parPCC = enNuage && !trace.replie
        Logger(subsystem: "ch.ok-ia.markdownviewer", category: "insertion").info(
            "OKIA_MODELE pcc=\(pcc) parPCC=\(r.parPCC) replie=\(r.replie) champs=\(g.champs.count) sections=\(g.sections.count)")
        return r
        #else
        throw InsertionIA.Erreur.indisponible
        #endif
    }

    #if canImport(FoundationModels) && !os(tvOS)
    /// Le Markdown du modèle, écrit par le code.
    static func markdown(_ g: ModeleGenere) -> String {
        ModeleEcrit.markdown(but: g.but,
                 champs: g.champs.map { ($0.libelle, $0.sorte.sorte) },
                 sections: g.sections.map { ($0.titre, $0.conseil) })
    }
    #endif

}

#if canImport(FoundationModels) && !os(tvOS)
@Generable
struct ModeleGenere {
    @Guide(description: "The name of the template, two to five words, without the word 'template' (e.g. 'Client sheet', 'Site visit report').")
    var nom: String
    @Guide(description: "One sentence: what the template is for.")
    var but: String
    @Guide(description: "The fields to fill in at the top of the document, if the kind of document has some (a name, a date, an amount, a yes/no). None for a free text.", .count(0...10))
    var champs: [ChampGenere]
    @Guide(description: "The sections of the document, in order.", .count(2...8))
    var sections: [SectionGeneree]
}

@Generable
struct ChampGenere {
    @Generable
    enum Sorte {
        case texte, nombre, date, heure, ouiNon

        var sorte: ChampsFormulaire.Sorte {
            switch self {
            case .texte: .texte
            case .nombre: .nombre
            case .date: .date
            case .heure: .heure
            case .ouiNon: .caseACocher
            }
        }
    }
    @Guide(description: "The label of the field, a few words.")
    var libelle: String
    @Guide(description: "What the field holds.")
    var sorte: Sorte
}

@Generable
struct SectionGeneree {
    @Guide(description: "The heading of the section, a few words.")
    var titre: String
    @Guide(description: "One short sentence telling the writer what to put in this section.")
    var conseil: String
}
#endif
