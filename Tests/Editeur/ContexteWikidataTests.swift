import Foundation
import Testing

/// 1.7 — Le document départage les homonymes Wikidata (`ContexteWikidata`), avec les vraies fiches
/// rendues par Wikidata. Le plus ancien candidat ne cède qu'à 2 points d'écart (tests MCP du
/// 10/12/2026 : Lugano devenait le lac, le CICR son bâtiment).

private let voyage = """
# Voyage d'essai en Suisse romande et alémanique
Le 14 mars 2025, Marie Curie et Albert Einstein ont visité Genève, puis Lausanne et Zurich.
Henri Dunant les attendait au siège du Comité international de la Croix-Rouge.
Guillaume-Henri Dufour les a rejoints à Bâle le 1er août 2025, puis à Lugano le 12 septembre 2025.
"""

@Test func luganoResteLaVille() {
    let c = ContexteWikidata(textes: [voyage])
    let candidats = [
        WikidataCandidat(id: "Q7024", label: "Lugano", description: "ville suisse du canton du Tessin"),
        WikidataCandidat(id: "Q14418", label: "lac de Lugano", description: "lac de Suisse et d’Italie", matchText: "Lugano"),
    ]
    #expect(c.choisir(candidats, nom: "Lugano")?.id == "Q7024")
}

@Test func leCICRResteLInstitution() {
    let c = ContexteWikidata(textes: [voyage])
    let candidats = [
        WikidataCandidat(id: "Q5987345", label: "Comité international de la Croix-Rouge",
                         description: "institution d'aide humanitaire suisse"),
        WikidataCandidat(id: "Q29479487", label: "Comité International de la Croix-Rouge",
                         description: "batiment à Genève"),
    ]
    #expect(c.choisir(candidats, nom: "Comité international de la Croix-Rouge")?.id == "Q5987345")
}

@Test func leDocumentDepartageEncoreRedmondEtTesla() {
    let microsoft = ContexteWikidata(textes: ["Microsoft, dont le siège est à Redmond, dans l'État de Washington, a annoncé…"])
    let redmond = [
        WikidataCandidat(id: "Q129984", label: "Redmond", description: "ville de l'Utah, aux États-Unis"),
        WikidataCandidat(id: "Q223718", label: "Redmond", description: "ville de l'État de Washington, aux États-Unis"),
    ]
    #expect(microsoft.choisir(redmond, nom: "Redmond")?.id == "Q223718")
    let voitures = ContexteWikidata(textes: ["Tesla livre plus de véhicules électriques que prévu ce trimestre."])
    let tesla = [
        WikidataCandidat(id: "Q163343", label: "tesla", description: "unité de mesure de l'induction magnétique"),
        WikidataCandidat(id: "Q478214", label: "Tesla", description: "constructeur de véhicules électriques"),
    ]
    #expect(voitures.choisir(tesla, nom: "Tesla")?.id == "Q478214")
}

@Test func unSeulMotOrdinaireNeSuffitPas() {
    let c = ContexteWikidata(textes: ["Un village britannique a reçu la délégation à Washington."])
    let washington = [
        WikidataCandidat(id: "Q61", label: "Washington", description: "capitale des États-Unis"),
        WikidataCandidat(id: "Q1000", label: "Washington", description: "village britannique"),
    ]
    #expect(c.choisir(washington, nom: "Washington")?.id == "Q61")
}
