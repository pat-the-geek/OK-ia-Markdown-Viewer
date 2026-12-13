import Foundation
import Testing

/// 1.7 — Les champs de formulaire : `Libellé:: valeur`, la valeur dans la syntaxe classique des
/// « Markdown Forms ». Lus, remplis dans le fichier, insérés.
@Suite("Champs de formulaire")
struct ChampsFormulaireTests {
    let doc = """
    ---
    titre: Inscription
    auteur:: pas un champ
    ---
    # Inscription

    Nom:: ___
    - **Prénom**:: Jean
    Date d'arrivée:: AAAA-MM-JJ
    Départ:: 2026-12-20
    Heure:: HH:MM
    Personnes:: 2
    Repas:: (x) viande ( ) végétarien
    Pays:: {Suisse, (France), Italie}
    > J'accepte les conditions:: [ ]

    ```cpp
    Code:: std::vector
    ```
    Utilise std::vector pour la liste.
    | Colonne:: | B |
    ## Titre:: pas un champ
    [Lien](https://exemple.ch):: non
    """

    @Test("chaque sorte se reconnaît à sa valeur")
    func sortes() {
        let c = ChampsFormulaire.champs(doc)
        #expect(c.map(\.libelle) == ["Nom", "**Prénom**", "Date d'arrivée", "Départ", "Heure", "Personnes", "Repas",
                                     "Pays", "J'accepte les conditions"])
        #expect(c.map(\.sorte) == [.texte, .texte, .date, .date, .heure, .nombre, .choix, .liste, .caseACocher])
        #expect(c.map(\.valeur) == ["", "Jean", "", "2026-12-20", "", "2", "viande", "France", ""])
        #expect(c[6].options == ["viande", "végétarien"])
        #expect(c[7].options == ["Suisse", "France", "Italie"])
    }

    @Test("une réponse s'écrit à sa place, le reste du fichier ne bouge pas")
    func remplir() throws {
        let t = try #require(ChampsFormulaire.remplir(doc, rang: 0, libelle: "Nom", reponse: "Dupont"))
        #expect(t.contains("\nNom:: Dupont\n"))
        #expect(t.components(separatedBy: "\n").count == doc.components(separatedBy: "\n").count)
        #expect(ChampsFormulaire.remplir(doc, rang: 1, libelle: "**Prénom**", reponse: "")?.contains("- **Prénom**:: ___") == true)
        #expect(ChampsFormulaire.remplir(doc, rang: 2, libelle: "Date d'arrivée", reponse: "2026-12-24")?.contains("Date d'arrivée:: 2026-12-24") == true)
        #expect(ChampsFormulaire.remplir(doc, rang: 3, libelle: "Départ", reponse: "")?.contains("Départ:: AAAA-MM-JJ") == true)
        #expect(ChampsFormulaire.remplir(doc, rang: 6, libelle: "Repas", reponse: "végétarien")?.contains("Repas:: ( ) viande (x) végétarien") == true)
        #expect(ChampsFormulaire.remplir(doc, rang: 7, libelle: "Pays", reponse: "Italie")?.contains("Pays:: {Suisse, France, (Italie)}") == true)
        #expect(ChampsFormulaire.remplir(doc, rang: 7, libelle: "Pays", reponse: "")?.contains("Pays:: {Suisse, France, Italie}") == true)
        #expect(ChampsFormulaire.remplir(doc, rang: 8, libelle: "J'accepte les conditions", reponse: "x")?.contains("> J'accepte les conditions:: [x]") == true)
    }

    @Test("un fichier qui ne correspond plus à la page n'est pas touché")
    func refus() {
        #expect(ChampsFormulaire.remplir(doc, rang: 0, libelle: "Prénom", reponse: "x") == nil)
        #expect(ChampsFormulaire.remplir(doc, rang: 7, libelle: "Pays", reponse: "Japon") == nil)
        #expect(ChampsFormulaire.remplir(doc, rang: 9, libelle: "Code", reponse: "x") == nil)
    }

    @Test("la ligne insérée se relit comme le champ voulu")
    func inserer() {
        for sorte in ChampsFormulaire.Sorte.allCases {
            let l = ChampsFormulaire.ligne(sorte, libelle: "Pays", options: ["Suisse", "France, Monaco", "(Italie)"])
            let c = ChampsFormulaire.lire(l)?.champ
            #expect(c?.sorte == sorte, "\(sorte) : \(l)")
            #expect(c?.libelle == "Pays")
        }
        #expect(ChampsFormulaire.ligne(.liste, libelle: "Pays", options: ["Suisse", "France"]) == "Pays:: {Suisse, France}")
        #expect(ChampsFormulaire.ligne(.choix, libelle: "Repas", options: ["viande", "poisson"]) == "Repas:: ( ) viande ( ) poisson")
        #expect(ChampsFormulaire.ligne(.texte, libelle: "Nom :: ") == "Nom:: ___")
        #expect(ChampsFormulaire.ligne(.date, libelle: "Date", videDate: "YYYY-MM-DD") == "Date:: YYYY-MM-DD")
    }
}
