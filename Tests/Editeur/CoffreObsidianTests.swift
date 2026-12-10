import Foundation
import Testing

/// 1.7 — Les images d'un coffre Obsidian (`CoffreObsidian`) : `![[photo.png]]` retrouvée par son
/// nom, le dossier des pièces jointes des réglages d'Obsidian, la largeur, l'image introuvable.

/// Un coffre d'essai : `.obsidian/app.json` (avec ou sans dossier de pièces jointes), une note dans
/// `Notes/`, et des fichiers posés aux chemins donnés.
private func coffreEssai(piecesJointes: String?, fichiers: [String]) throws -> (racine: URL, note: URL) {
    let fm = FileManager.default
    let racine = fm.temporaryDirectory.appendingPathComponent("essai-obsidian-" + UUID().uuidString, isDirectory: true)
    try fm.createDirectory(at: racine.appendingPathComponent(".obsidian"), withIntermediateDirectories: true)
    let reglages = piecesJointes.map { #"{"attachmentFolderPath": "\#($0)"}"# } ?? "{}"
    try Data(reglages.utf8).write(to: racine.appendingPathComponent(".obsidian/app.json"))
    for chemin in fichiers + ["Notes/Note.md"] {
        let u = racine.appendingPathComponent(chemin)
        try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: u)
    }
    return (racine, racine.appendingPathComponent("Notes/Note.md"))
}

@Test func uneImageEstRetrouveeParSonNomDansToutLeCoffre() throws {
    let c = try coffreEssai(piecesJointes: nil, fichiers: ["Ailleurs/Profond/photo.png"])
    let t = CoffreObsidian.convertirInclusions("Voici ![[photo.png]].", document: c.note, coffre: c.racine)
    #expect(t == "Voici ![photo](../Ailleurs/Profond/photo.png).")
}

@Test func leDossierDesPiecesJointesPasseDabord() throws {
    let c = try coffreEssai(piecesJointes: "Pièces jointes", fichiers: ["Pièces jointes/a.jpg", "Autre/a.jpg"])
    #expect(CoffreObsidian.convertirInclusions("![[a.jpg]]", document: c.note, coffre: c.racine)
            == "![a](../Pi%C3%A8ces%20jointes/a.jpg)")
}

@Test func lesPiecesJointesALaCoteDeLaNote() throws {
    let c = try coffreEssai(piecesJointes: "./media", fichiers: ["Notes/media/b.png"])
    let pj = CoffreObsidian.dossierPiecesJointes(pour: c.note, obsidian: c.racine)
    #expect(pj?.standardizedFileURL.path == c.racine.appendingPathComponent("Notes/media").standardizedFileURL.path)
    #expect(CoffreObsidian.convertirInclusions("![[b.png|300]]", document: c.note, coffre: c.racine)
            == "![b|300](media/b.png)")
}

@Test func uneImageIntrouvableGardeSonNom() throws {
    let c = try coffreEssai(piecesJointes: nil, fichiers: [])
    #expect(CoffreObsidian.convertirInclusions("![[Ma photo.png|Légende]]", document: c.note, coffre: c.racine)
            == "![Légende](Ma%20photo.png)")
}

@Test func uneNoteIncluseEtLeCodeNeBougentPas() throws {
    let c = try coffreEssai(piecesJointes: nil, fichiers: ["photo.png"])
    let texte = "![[Autre note]]\n\n```\n![[photo.png]]\n```\n"
    #expect(CoffreObsidian.convertirInclusions(texte, document: c.note, coffre: c.racine) == texte)
}

@Test func leCoffreObsidianEstTrouveEnRemontant() throws {
    let c = try coffreEssai(piecesJointes: nil, fichiers: ["Notes/Sous/Plus/n.md"])
    let n = c.racine.appendingPathComponent("Notes/Sous/Plus/n.md")
    #expect(CoffreObsidian.racine(de: n, borne: nil)?.standardizedFileURL.path == c.racine.standardizedFileURL.path)
}
