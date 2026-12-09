import Foundation
import UniformTypeIdentifiers

/// 1.7 — Un fichier glissé depuis Fichiers ou le Finder, ou copié puis collé : un PDF, un document
/// Word, un autre document Markdown… Il devient un lien : vers lui s'il est dans le coffre, sinon
/// vers sa copie dans `fichiers/` à côté du document.
struct FichierDepot: Sendable {
    /// Le nom, sans l'extension : le texte du lien.
    var nom: String
    var ext: String
    /// Le fichier là où il est, quand il a pu être lu en place : lié tel quel s'il est dans le coffre.
    var original: URL?
    /// Une copie à nous (dossier temporaire), à ranger à côté du document s'il n'est pas du coffre.
    var copie: URL

    /// La copie temporaire ne sert plus.
    func oublierCopie() {
        try? FileManager.default.removeItem(at: copie.deletingLastPathComponent())
    }
}

enum FichierDepose {
    /// Ce qui se lit comme du texte, pas comme un fichier : une sélection copiée ou glissée.
    private nonisolated static let textes: Set<String> = [
        UTType.plainText.identifier, UTType.utf8PlainText.identifier, UTType.utf16PlainText.identifier,
        UTType.utf16ExternalPlainText.identifier, UTType.text.identifier, UTType.url.identifier,
    ]
    /// Du texte riche (Notes, une page web, Pages) : il se colle en texte.
    private nonisolated static let riches: [UTType] = [.rtf, .rtfd, .flatRTFD, .html, .webArchive]

    /// Le type du fichier porté, s'il en porte un.
    private nonisolated static func typeFichier(_ p: NSItemProvider) -> String? {
        let ids = p.registeredTypeIdentifiers
        guard !ids.contains(where: { id in riches.contains { UTType(id)?.conforms(to: $0) == true } }) else { return nil }
        let fichier = ids.first { id in
            guard !textes.contains(id), let t = UTType(id), !t.isDynamic,
                  !t.conforms(to: .directory), !t.conforms(to: .fileURL) else { return false }
            return t.conforms(to: .data) || t.conforms(to: .content)
        }
        if let fichier { return fichier }
        return ids.contains(UTType.fileURL.identifier) ? UTType.fileURL.identifier : nil
    }

    /// Un fichier, pas une image (choix « lien ou intégrée », `ImageRecue`), un lien web
    /// (`LienDepose`) ni du texte. Il a un nom (ce que Fichiers et le Finder donnent), ou c'est
    /// l'adresse d'un fichier.
    nonisolated static func estFichier(_ p: NSItemProvider) -> Bool {
        if p.hasItemConformingToTypeIdentifier(UTType.image.identifier) { return false }
        if p.hasItemConformingToTypeIdentifier(UTType.url.identifier),
           !p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) { return false }
        guard let id = typeFichier(p) else { return false }
        return p.suggestedName != nil || id == UTType.fileURL.identifier
    }

    /// Lit le fichier dans une copie à nous ; `fin` est appelé hors du fil principal.
    nonisolated static func charger(_ p: NSItemProvider, fin: @escaping @Sendable (FichierDepot?) -> Void) {
        guard let id = typeFichier(p) else { fin(nil); return }
        let suggere = p.suggestedName

        // Copie `u` (accessible le temps de l'appel) dans un dossier temporaire à nous.
        let copier: @Sendable (URL, Bool) -> FichierDepot? = { u, enPlace in
            let ouvert = u.startAccessingSecurityScopedResource()
            defer { if ouvert { u.stopAccessingSecurityScopedResource() } }
            var ext = u.pathExtension
            if ext.isEmpty { ext = UTType(id)?.preferredFilenameExtension ?? "" }
            var nom = u.deletingPathExtension().lastPathComponent
            // Une copie fournie par l'app d'origine porte un nom de passage : le nom suggéré.
            if let suggere, !suggere.isEmpty, !enPlace || !nom.contains(where: \.isLetter) {
                nom = (suggere as NSString).deletingPathExtension
            }
            let dossier = FileManager.default.temporaryDirectory
                .appendingPathComponent("depots", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            let cible = dossier.appendingPathComponent(ext.isEmpty ? nom : nom + "." + ext)
            var copie: URL?
            NSFileCoordinator().coordinate(readingItemAt: u, options: [], error: nil) { c in
                do {
                    try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
                    try FileManager.default.copyItem(at: c, to: cible)
                    copie = cible
                } catch {}
            }
            guard let copie else { return nil }
            return FichierDepot(nom: nom, ext: ext, original: enPlace ? u : nil, copie: copie)
        }

        if id == UTType.fileURL.identifier {
            _ = p.loadObject(ofClass: URL.self) { u, _ in
                guard let u, u.isFileURL else { fin(nil); return }
                fin(copier(u, true))
            }
            return
        }
        if p.hasRepresentationConforming(toTypeIdentifier: id, fileOptions: .openInPlace) {
            p.loadInPlaceFileRepresentation(forTypeIdentifier: id) { u, enPlace, _ in
                guard let u else { fin(nil); return }
                fin(copier(u, enPlace))
            }
            return
        }
        p.loadFileRepresentation(forTypeIdentifier: id) { u, _ in
            guard let u else { fin(nil); return }
            fin(copier(u, false))
        }
    }
}
