import Foundation
import Testing
import UniformTypeIdentifiers

/// 1.7 — Le glisser-déposer d'un fichier dans l'éditeur (`FichierDepose`) : ce qui est un fichier
/// (lien vers lui ou vers sa copie), et ce qui reste une image, un lien web ou du texte.

/// Un fichier d'essai, dans un dossier temporaire à lui.
private func fichierEssai(_ nom: String, contenu: String = "essai") throws -> URL {
    let dossier = FileManager.default.temporaryDirectory
        .appendingPathComponent("essai-depot-" + UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
    let u = dossier.appendingPathComponent(nom)
    try Data(contenu.utf8).write(to: u)
    return u
}

/// Ce que Fichiers ou le Finder donnent : le fichier, son type, son nom.
private func fournisseur(_ u: URL) -> NSItemProvider {
    let p = NSItemProvider(contentsOf: u)!
    p.suggestedName = u.lastPathComponent
    return p
}

@Test func unPDFEstUnFichier() throws {
    let u = try fichierEssai("Rapport annuel.pdf")
    #expect(FichierDepose.estFichier(fournisseur(u)))
}

@Test func unDocumentWordEstUnFichier() throws {
    let u = try fichierEssai("Compte rendu.docx")
    #expect(FichierDepose.estFichier(fournisseur(u)))
}

@Test func unAutreMarkdownEstUnFichier() throws {
    let u = try fichierEssai("Notes.md", contenu: "# Notes")
    #expect(FichierDepose.estFichier(fournisseur(u)))
}

@Test func uneImageResteUneImage() throws {
    let u = try fichierEssai("photo.png")
    #expect(!FichierDepose.estFichier(fournisseur(u)))
}

@Test func duTexteResteDuTexte() {
    let p = NSItemProvider(object: "un passage copié" as NSString)
    #expect(!FichierDepose.estFichier(p))
}

@Test func unLienWebResteUnLien() {
    let p = NSItemProvider(object: URL(string: "https://ok-ia.ch")! as NSURL)
    p.suggestedName = "OK-ia"
    #expect(!FichierDepose.estFichier(p))
}

@Test func duTexteRicheResteDuTexte() {
    let p = NSItemProvider()
    p.suggestedName = "Note"
    p.registerDataRepresentation(forTypeIdentifier: UTType.rtf.identifier, visibility: .all) { fin in
        fin(Data("{\\rtf1 essai}".utf8), nil); return nil
    }
    p.registerDataRepresentation(forTypeIdentifier: UTType.pdf.identifier, visibility: .all) { fin in
        fin(Data("%PDF".utf8), nil); return nil
    }
    #expect(!FichierDepose.estFichier(p))
}

@Test func leFichierEstCopieAvecSonNom() async throws {
    let u = try fichierEssai("Rapport annuel.pdf", contenu: "%PDF-1.7 essai")
    let recu: FichierDepot? = await withCheckedContinuation { suite in
        FichierDepose.charger(fournisseur(u)) { suite.resume(returning: $0) }
    }
    let f = try #require(recu)
    #expect(f.nom == "Rapport annuel")
    #expect(f.ext == "pdf")
    #expect(try Data(contentsOf: f.copie) == Data("%PDF-1.7 essai".utf8))
    f.oublierCopie()
    #expect(!FileManager.default.fileExists(atPath: f.copie.path))
}
