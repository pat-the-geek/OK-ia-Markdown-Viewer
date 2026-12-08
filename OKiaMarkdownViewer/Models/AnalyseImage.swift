import Foundation
import ImageIO
import Vision
#if canImport(FoundationModels)
import FoundationModels
#endif

// 1.7 — « Décrire l'image » dans l'éditeur (Patrick, 8/12/2026 : « détecte le contenu de l'image
// par LLM et propose un libellé d'image adapté »). Ce que montre l'image, et un libellé pour son
// `![…]` : le texte de remplacement que lisent VoiceOver, les lecteurs et les assistants.
//
// ⛔ Uniquement `SystemLanguageModel.default`, le modèle de l'appareil — jamais Private Cloud
// Compute (décision du 25/10/2026, comme l'import) : l'image ne quitte pas l'appareil.
//
// Trois niveaux, selon l'appareil :
// - iOS / macOS 27 avec un modèle qui voit (`.vision`) : le modèle regarde l'image, aidé de ce que
//   Vision y a reconnu (objets, texte) ;
// - Apple Intelligence sans la vue : le modèle rédige à partir de ce que Vision a reconnu, sans
//   rien ajouter ;
// - sans Apple Intelligence : ce que Vision a reconnu, tel quel.

/// Ce qu'on sait d'une image.
struct ContenuImage: Sendable, Equatable {
    enum Source: Sendable, Equatable {
        /// Le modèle de l'appareil a regardé l'image.
        case modeleVoit
        /// Le modèle a rédigé à partir des objets et du texte reconnus par Vision.
        case modeleDApresVision
        /// Vision seul, sans Apple Intelligence.
        case visionSeul
    }

    var libelle: String
    var description: String
    /// Le texte lu dans l'image (une capture d'écran, une affiche), tel que Vision l'a lu.
    var texteLu: String
    /// Les objets reconnus par Vision (identifiants anglais de sa taxonomie).
    var objets: [String]
    var source: Source
}

enum AnalyseImage {
    enum Erreur: LocalizedError {
        case illisible
        var errorDescription: String? { tr("Cette image ne peut pas être analysée.") }
    }

    /// Vision hors du pool de Swift Concurrency (B123) : une requête bloque son fil.
    private static let file = DispatchQueue(label: "ch.ok-ia.analyse-image", qos: .userInitiated)

    /// Le libellé et la description de l'image, dans la langue des réponses d'Apple Intelligence.
    static func decrire(_ octets: Data) async throws -> ContenuImage {
        guard let reduite = await Task.detached(priority: .userInitiated, operation: {
            vignette(octets).map(SendableCGImage.init)
        }).value else { throw Erreur.illisible }
        let cg = reduite.cg
        let (objets, texteLu) = await vision(cg)
        #if canImport(FoundationModels) && !os(tvOS)
        if case .available = SystemLanguageModel.default.availability {
            if #available(iOS 27.0, macOS 27.0, *),
               SystemLanguageModel.default.capabilities.contains(.vision),
               let r = await regarder(cg, objets: objets, texteLu: texteLu) {
                return ContenuImage(libelle: r.libelle, description: r.description, texteLu: texteLu,
                                    objets: objets, source: .modeleVoit)
            }
            if !objets.isEmpty || !texteLu.isEmpty, let r = await rediger(objets: objets, texteLu: texteLu) {
                return ContenuImage(libelle: r.libelle, description: r.description, texteLu: texteLu,
                                    objets: objets, source: .modeleDApresVision)
            }
        }
        #endif
        return sansModele(objets: objets, texteLu: texteLu)
    }

    /// L'image réduite à 1 024 px de côté, dans le bon sens : assez pour le modèle et Vision.
    nonisolated static func vignette(_ octets: Data, cote: Int = 1024) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(octets as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: cote,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// Les objets reconnus (les plus sûrs d'abord) et le texte lu.
    nonisolated static func vision(_ cg: CGImage) async -> (objets: [String], texte: String) {
        await withCheckedContinuation { suite in
            file.async {
                let classer = VNClassifyImageRequest()
                let lire = VNRecognizeTextRequest()
                lire.recognitionLevel = .accurate
                lire.usesLanguageCorrection = true
                lire.automaticallyDetectsLanguage = true
                let gestion = VNImageRequestHandler(cgImage: cg, options: [:])
                // Séparément : une requête qui échoue (la classification au simulateur) ne prive pas
                // de l'autre.
                try? gestion.perform([lire])
                try? gestion.perform([classer])
                let objets = (classer.results ?? [])
                    .filter { $0.confidence >= 0.3 }
                    .sorted { $0.confidence > $1.confidence }
                    .prefix(8)
                    .map { $0.identifier.replacingOccurrences(of: "_", with: " ") }
                let texte = (lire.results ?? [])
                    .compactMap { $0.topCandidates(1).first?.string.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                    .joined(separator: "\n")
                suite.resume(returning: (Array(objets), texte))
            }
        }
    }

    /// Sans Apple Intelligence : le début du texte lu, sinon les objets reconnus.
    nonisolated static func sansModele(objets: [String], texteLu: String) -> ContenuImage {
        let premiere = texteLu.split(separator: "\n").first.map(String.init) ?? ""
        let libelle = !premiere.isEmpty ? String(premiere.prefix(80))
            : objets.prefix(3).joined(separator: ", ")
        var description = ""
        if !objets.isEmpty { description = tr("Reconnu dans l’image : %@.", objets.joined(separator: ", ")) }
        return ContenuImage(libelle: libelle, description: description, texteLu: texteLu,
                            objets: objets, source: .visionSeul)
    }

    // MARK: Le modèle de l'appareil

    #if canImport(FoundationModels) && !os(tvOS)
    /// La langue des réponses, nommée en anglais pour la consigne (comme le résumé).
    private static var langue: String { AppLanguage.nomAnglais(LangueIA.code) }

    private static func consigne(voit: Bool) -> String {
        """
        You describe images for a Markdown document, in \(langue). Write only in \(langue).
        - "libelle": the alternative text of the image, as read by a screen reader: \
        a short noun phrase of 2 to 8 words that says what the image shows, \
        no final period, without "image of" or "photo of".
        - "description": one to three plain sentences on what the image shows: \
        the subject, the setting, anything notable, and what any visible text says.
        \(voit ? "Describe only what you can see in the image." : "You cannot see the image: use only the detected objects and the text read in it, and add nothing else.")
        Never invent names, places, dates or numbers that are not visible or given.
        """
    }

    /// Ce que Vision a trouvé, en indices pour le modèle.
    private static func indices(objets: [String], texteLu: String) -> String {
        var s = ""
        if !objets.isEmpty { s += "Objects detected by the device (may be wrong): \(objets.joined(separator: ", ")).\n" }
        if !texteLu.isEmpty { s += "Text read in the image:\n\(String(texteLu.prefix(1500)))\n" }
        return s
    }

    @available(iOS 27.0, macOS 27.0, *)
    private static func regarder(_ cg: CGImage, objets: [String], texteLu: String) async -> LibelleGenere? {
        let consigne = consigne(voit: true)
        let aide = indices(objets: objets, texteLu: texteLu)
        let image = SendableCGImage(cg)
        let r = try? await avecDelaiMaxFond(90) {
            let session = LanguageModelSession(model: SystemLanguageModel.default, instructions: consigne)
            let prompt = Prompt {
                "Describe this image and propose its alternative text."
                Attachment(image.cg)
                if !aide.isEmpty { aide }
            }
            return try await session.respond(to: prompt, generating: LibelleGenere.self).content
        }
        return r.nettoye
    }

    private static func rediger(objets: [String], texteLu: String) async -> LibelleGenere? {
        let consigne = consigne(voit: false)
        let aide = indices(objets: objets, texteLu: texteLu)
        let r = try? await avecDelaiMaxFond(60) {
            let session = LanguageModelSession(model: SystemLanguageModel.default, instructions: consigne)
            return try await session.respond(to: aide, generating: LibelleGenere.self).content
        }
        return r.nettoye
    }
    #endif
}

/// Un CGImage passé à la tâche du modèle (CGImage est immuable).
private struct SendableCGImage: @unchecked Sendable {
    let cg: CGImage
    init(_ cg: CGImage) { self.cg = cg }
}

#if canImport(FoundationModels) && !os(tvOS)
@Generable
struct LibelleGenere {
    @Guide(description: "The alternative text: a short noun phrase of 2 to 8 words, no final period.")
    var libelle: String
    @Guide(description: "One to three sentences on what the image shows.")
    var description: String
}

private extension Optional where Wrapped == LibelleGenere {
    /// Sans crochets ni point final (ils casseraient le `![…]`), et rien de vide.
    var nettoye: LibelleGenere? {
        guard var r = self else { return nil }
        r.libelle = r.libelle
            .replacingOccurrences(of: "[", with: "(").replacingOccurrences(of: "]", with: ")")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".\"«»“”")))
        // Une majuscule au début, comme une légende ; le reste tel quel (noms propres, sigles).
        if let premier = r.libelle.first { r.libelle = premier.uppercased() + r.libelle.dropFirst() }
        r.description = r.description.trimmingCharacters(in: .whitespacesAndNewlines)
        return r.libelle.isEmpty ? nil : r
    }
}
#endif
