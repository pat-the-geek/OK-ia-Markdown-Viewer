import Foundation
import Testing

/// 1.7 — Le nom d'un document formé par ses champs : `filename_from: "{{Prénom}} {{Nom de famille}}"`
/// (Patrick, 16/12/2026).
@Suite("Nom depuis les champs")
struct NomDepuisChampsTests {
    let defaut: (String) -> Bool = { ["sans titre", "untitled"].contains(NomDepuisChamps.sansNumero($0).lowercased()) }

    func contact(_ prenom: String, _ nom: String, titre: String = "Nouveau contact") -> String {
        """
        ---
        titre: \(titre)
        type: contact
        filename_from: "{{Prénom}} {{Nom de famille}}"
        ---

        # \(titre)

        <!-- Les liens [[Prénom Nom]] y mèneront. -->

        - **Prénom**:: \(prenom)
        - **Nom de famille**:: \(nom)
        - **Rencontré le**:: AAAA-MM-JJ
        """
    }

    @Test func leMotifEtLeNom() {
        let t = contact("Claire", "Morel")
        #expect(NomDepuisChamps.motif(t) == "{{Prénom}} {{Nom de famille}}")
        #expect(NomDepuisChamps.nom(motif: "{{Prénom}} {{Nom de famille}}", texte: t) == "Claire Morel")
        // Casse, accents et gras du libellé ignorés.
        #expect(NomDepuisChamps.nom(motif: "{{prenom}} {{NOM DE FAMILLE}}", texte: t) == "Claire Morel")
    }

    @Test func unChampVideNeFormeRien() {
        #expect(NomDepuisChamps.nomPourFichier(base: "Nouveau contact", texte: contact("Claire", "___"), estDefaut: defaut) == nil)
        #expect(NomDepuisChamps.nom(motif: "{{Rencontré le}}", texte: contact("Claire", "Morel")) == nil)
        #expect(NomDepuisChamps.nom(motif: "{{Inconnu}}", texte: contact("Claire", "Morel")) == nil)
        #expect(NomDepuisChamps.nomPourFichier(base: "Nouveau contact", texte: "# Sans en-tête\n\nNom:: X", estDefaut: defaut) == nil)
    }

    @Test func leFichierSuitTantQueLeNomNEstPasChoisi() {
        // Le nom du modèle : il suit.
        #expect(NomDepuisChamps.nomPourFichier(base: "Nouveau contact", texte: contact("Claire", "Morel"), estDefaut: defaut) == "Claire Morel")
        #expect(NomDepuisChamps.nomPourFichier(base: "Nouveau contact 2", texte: contact("Claire", "Morel"), estDefaut: defaut) == "Claire Morel")
        // Une faute corrigée dans le prénom : le nom qu'il avait formé suit.
        #expect(NomDepuisChamps.nomPourFichier(base: "Clare Morel", texte: contact("Claire", "Morel", titre: "Clare Morel"), estDefaut: defaut) == "Claire Morel")
        // Déjà le bon nom, ou ce nom pris (« Claire Morel 2 ») : rien.
        #expect(NomDepuisChamps.nomPourFichier(base: "Claire Morel", texte: contact("Claire", "Morel", titre: "Claire Morel"), estDefaut: defaut) == nil)
        #expect(NomDepuisChamps.nomPourFichier(base: "Claire Morel 2", texte: contact("Claire", "Morel", titre: "Claire Morel"), estDefaut: defaut) == nil)
        // Un nom choisi à la main : jamais touché.
        #expect(NomDepuisChamps.nomPourFichier(base: "Claire (CFO)", texte: contact("Claire", "Morel", titre: "Claire Morel"), estDefaut: defaut) == nil)
    }

    @Test func letitreSuit() {
        let t = NomDepuisChamps.titresRepris(contact("Claire", "Morel"), nom: "Claire Morel", base: "Nouveau contact", estDefaut: defaut)
        #expect(t?.contains("titre: Claire Morel\n") == true)
        #expect(t?.contains("\n# Claire Morel\n") == true)
        #expect(t?.contains("Nouveau contact") == false)
        // Un titre choisi autrement reste.
        #expect(NomDepuisChamps.titresRepris(contact("Claire", "Morel", titre: "Mon amie"), nom: "Claire Morel",
                                             base: "Nouveau contact", estDefaut: defaut) == nil)
    }

    @Test func unNomDeFichierPropre() {
        #expect(NomDepuisChamps.nomDeFichier(" .Réunion: 16/12 ") == "Réunion - 16-12")
    }
}
