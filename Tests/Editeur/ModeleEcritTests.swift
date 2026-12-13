import Foundation
import Testing

/// 1.7 — Le modèle préparé par Siri (« Prépare un modèle dans md Viewer ») : le Markdown est écrit par
/// le code, à partir de ce qu'Apple Intelligence a rempli. Les champs doivent se lire comme ceux d'un
/// formulaire, les conseils rester cachés au lecteur, l'en-tête garder ses variables.
@Suite("Modèle préparé par Apple Intelligence")
struct ModeleEcritTests {
    @Test func entete_champs_et_sections() {
        let md = ModeleEcrit.markdown(
            but: "Suivre un client.",
            champs: [("Nom du client", .texte), ("Date de la rencontre", .date), ("Heure", .heure),
                     ("Contrat signé", .caseACocher), ("Montant", .nombre)],
            sections: [("Objectifs", "Les objectifs du client."), ("## Suite", "")])
        #expect(md.hasPrefix("---\ntitre: {{title}}\ndate: {{date}}\n---\n\n# {{title}}\n\n<!-- Suivre un client. -->\n"))
        #expect(md.contains("- Nom du client:: ___\n- Date de la rencontre:: AAAA-MM-JJ\n- Heure:: HH:MM\n- Contrat signé:: [ ]\n- Montant:: ___\n"))
        #expect(md.contains("\n## Objectifs\n\n<!-- Les objectifs du client. -->\n"))
        // Le « ## » que le modèle aurait mis lui-même n'est pas doublé ; une section sans conseil reste.
        #expect(md.hasSuffix("\n## Suite\n\n"))
        // Chaque champ se lit comme un champ de formulaire, de la bonne sorte.
        let champs = md.components(separatedBy: "\n").compactMap { ChampsFormulaire.lire($0)?.champ }
        #expect(champs.map(\.libelle) == ["Nom du client", "Date de la rencontre", "Heure", "Contrat signé", "Montant"])
        #expect(champs.map(\.sorte) == [.texte, .date, .heure, .caseACocher, .texte])
    }

    @Test func textes_pieges() {
        let md = ModeleEcrit.markdown(
            but: "Fin --> ici <!-- et là",
            champs: [("- [Lien] a::b", .texte), ("", .texte)],
            sections: [("", "rien"), ("Titre\nsur deux lignes", "Un conseil")])
        // Un commentaire ne se ferme pas avant sa fin.
        #expect(md.contains("<!-- Fin → ici  et là -->"))
        // Un libellé qui commencerait par « - » ou « [ » ne serait pas un champ ; « :: » est ôté.
        #expect(md.contains("- Lien] a b:: ___"))
        #expect(!md.contains("::  ___"))
        // Une section sans titre est sautée ; un titre tient sur une ligne.
        #expect(!md.contains("rien"))
        #expect(md.contains("## Titre sur deux lignes\n"))
    }

    @Test func nom_de_fichier() {
        #expect(ModeleEcrit.nomDeFichier("fiche client", sinon: "x") == "Fiche client")
        #expect(ModeleEcrit.nomDeFichier("../Devis: 2027/agence", sinon: "x") == "Devis 2027 agence")
        #expect(ModeleEcrit.nomDeFichier("  ", sinon: "une fiche client") == "Une fiche client")
        #expect(ModeleEcrit.nomDeFichier("", sinon: "") == "Modèle")
        #expect(ModeleEcrit.nomDeFichier(String(repeating: "a", count: 100), sinon: "").count == 60)
    }
}
