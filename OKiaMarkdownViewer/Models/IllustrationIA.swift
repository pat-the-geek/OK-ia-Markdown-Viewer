import Foundation
import os
#if canImport(FoundationModels)
import FoundationModels
#endif

// 1.7 — Illustrer un document avec Apple Intelligence (Patrick, 13/12/2026 : « une illustration
// svg générée par le LLM intégré : en haut du document pour tout le texte ou avant ou après le
// texte sélectionné. Option pcc proposée »).
//
// Sur l'appareil : le modèle lit le texte et choisit une scène, une palette et une légende ; le
// code dessine (`DessinIllustration`). Avec Private Cloud Compute (option du document, éteinte
// par défaut) : le modèle dessine lui-même le SVG, vérifié comme ceux des assistants (pas de
// script, pas de lien, du XML bien formé) ; refusé, trop lent, sans réseau ou au-delà du quota,
// le dessin se refait sur l'appareil.

enum IllustrationIA {
    struct Proposition: Sendable {
        /// `data:image/svg+xml;base64,…`
        var adresse: String
        /// Ce que montre l'image, pour VoiceOver.
        var description: String
        var legende: String
        var parPCC = false
        /// L'option était active, mais le dessin s'est fait sur l'appareil.
        var replie = false
        /// Le modèle n'a pas répondu : la scène vient des mots du texte, la légende de son titre.
        var parMots = false
    }

    /// Le texte lu par le modèle : de quoi saisir le sujet, sans dépasser sa fenêtre.
    static let longueurTexte = 2500
    static let longueurTextePCC = 8000

    static func dessiner(_ texte: String, pcc: Bool, graine: UInt64) async throws -> Proposition {
        let t = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { throw InsertionIA.Erreur.vide }
        #if canImport(FoundationModels) && !os(tvOS)
        let nuageVoulu = pcc && OptionPCC.disponible
        guard InsertionIA.disponible || nuageVoulu else { throw InsertionIA.Erreur.indisponible }
        let journal = Logger(subsystem: "ch.ok-ia.markdownviewer", category: "illustration")
        if nuageVoulu && !OptionPCC.quotaAtteint {
            if let p = await libre(String(t.prefix(longueurTextePCC))) {
                journal.info("OKIA_ILLUSTRATION pcc=true parPCC=true")
                return p
            }
            journal.error("OKIA_ILLUSTRATION repli sur l'appareil")
        }
        var p = InsertionIA.disponible ? await composee(String(t.prefix(longueurTexte)), graine: graine) : nil
        if p == nil { p = parMots(t, graine: graine) }
        guard var p else { throw InsertionIA.Erreur.echec }
        p.replie = nuageVoulu
        journal.info("OKIA_ILLUSTRATION pcc=\(pcc) parPCC=false replie=\(p.replie)")
        return p
        #else
        throw InsertionIA.Erreur.indisponible
        #endif
    }

    /// Ce que montre une scène dessinée par le code.
    static func description(_ s: DessinIllustration.Scene) -> String {
        let quoi: String
        switch s {
        case .paysage: quoi = tr("des collines sous le soleil")
        case .montagnes: quoi = tr("des montagnes enneigées sous le soleil")
        case .ville: quoi = tr("les immeubles d’une ville")
        case .vagues: quoi = tr("des vagues sous le soleil")
        case .reseau: quoi = tr("un réseau de points reliés")
        case .croissance: quoi = tr("des barres qui montent, reliées par une courbe")
        case .cosmos: quoi = tr("une planète à anneau parmi les étoiles")
        case .idees: quoi = tr("trois cercles qui se croisent, entourés de formes")
        }
        return tr("Illustration : %@", quoi)
    }

    static func adresse(_ svg: String) -> String {
        "data:image/svg+xml;base64," + Data(svg.utf8).base64EncodedString()
    }

    /// Le SVG écrit par un modèle, réparé et vérifié ; nil s'il est refusé.
    nonisolated static func svgVerifie(_ brut: String) -> String? {
        guard let debut = brut.range(of: "<svg", options: .caseInsensitive),
              let fin = brut.range(of: "</svg>", options: [.caseInsensitive, .backwards]),
              debut.lowerBound < fin.lowerBound else { return nil }
        let svg = String(brut[debut.lowerBound..<fin.upperBound])
        guard svg.utf8.count <= 60_000, OutilsMCPCoffre.refusSVG(svg) == nil,
              svg.range(of: #"<\s*image\b"#, options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        let repare = OutilsMCPCoffre.svgRepare(svg)
        guard OutilsMCPCoffre.fauteXML(repare) == nil else { return nil }
        return repare
    }

    /// Sans le modèle : la scène d'après les mots, la légende d'après le premier titre du texte.
    static func parMots(_ t: String, graine: UInt64) -> Proposition {
        let (scene, palette) = DessinIllustration.choixParMots(t)
        let lignes = t.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        let titre = lignes.first { $0.hasPrefix("#") }.map { $0.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces) }
            ?? lignes.first { !$0.isEmpty }.map { l -> String in
                guard l.count > 60 else { return l }
                let debut = l.prefix(60)
                return (debut.lastIndex(of: " ").map { String(debut[..<$0]) } ?? String(debut)) + "…"
            } ?? ""
        return Proposition(adresse: adresse(DessinIllustration.svg(scene, palette, graine: graine)),
                           description: description(scene), legende: legendePropre(titre), parMots: true)
    }

    #if canImport(FoundationModels) && !os(tvOS)
    private static func composee(_ t: String, graine: UInt64) async -> Proposition? {
        let langue = InsertionIA.langue(t)
        let m: MotifIllustration? = await InsertionIA.$nuage.withValue(false) {
            await InsertionIA.appel(60) {
                let s = InsertionIA.session("""
                You choose an illustration for a text in a document: a scene, a colour palette and \
                a short caption. Pick the scene and palette whose mood best fits the subject of the \
                text.
                """)
                return try await s.respond(to: "The text:\n\(t)\n\nWrite the caption in \(langue).",
                                           generating: MotifIllustration.self).content
            }
        }
        guard let m else { return nil }
        let scene = DessinIllustration.Scene(rawValue: "\(m.scene)") ?? .idees
        let palette = DessinIllustration.Palette(rawValue: "\(m.palette)") ?? .papier
        let svg = DessinIllustration.svg(scene, palette, graine: graine)
        return Proposition(adresse: adresse(svg), description: description(scene),
                           legende: legendePropre(m.legende))
    }

    /// Le dessin libre de Private Cloud Compute ; nil s'il ne répond pas ou si le SVG est refusé.
    private static func libre(_ t: String) async -> Proposition? {
        guard #available(iOS 27.0, *) else { return nil }
        let langue = InsertionIA.langue(t)
        let r: IllustrationLibre? = await InsertionIA.$nuage.withValue(true) {
            try? await avecDelaiMaxFond(150) {
                let s = InsertionIA.session("""
                You are an illustrator for a magazine. You draw one flat, modern, colourful \
                illustration that evokes the subject of a text, as SVG code. \
                Rules: the root element is <svg xmlns="http://www.w3.org/2000/svg" \
                viewBox="0 0 1200 600" width="1200" height="600">; a background covers the whole \
                image; only rect, circle, ellipse, path, polygon, polyline, line, g, defs, \
                linearGradient, radialGradient and stop; no text or letters in the image; no \
                script, no image element, no foreignObject, no external link, no CSS. \
                Every tag is closed and every attribute is quoted. Under 15000 characters. \
                Compose it like a travel poster: a sky with a linear gradient fills the top; \
                the main subject of the text stands large in the centre, recognisable by its \
                shape; two or three layers of foreground (hills, ground, water, buildings) at the \
                bottom give depth, each lighter than the one in front of it. At most one sun or \
                moon, high in the sky. A harmonious palette of four to six colours; gradients \
                for volume; between 20 and 60 shapes.
                """)
                return try await s.respond(to: "The text:\n\(t)\n\nWrite the description and the caption in \(langue).",
                                           generating: IllustrationLibre.self).content
            }
        }
        guard let r, let svg = svgVerifie(r.svg) else { return nil }
        let d = r.description.trimmingCharacters(in: .whitespacesAndNewlines)
        return Proposition(adresse: adresse(svg),
                           description: d.isEmpty ? tr("Illustration") : d,
                           legende: legendePropre(r.legende), parPCC: true)
    }
    #endif

    private static func legendePropre(_ l: String) -> String {
        l.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " \"«»“”'.").union(.whitespaces))
    }
}

#if canImport(FoundationModels) && !os(tvOS)
@Generable
enum SceneIllustration {
    case paysage, montagnes, ville, vagues, reseau, croissance, cosmos, idees
}

@Generable
enum PaletteIllustration {
    case aube, ocean, foret, nuit, papier, ardoise
}

@Generable
struct MotifIllustration {
    @Guide(description: "The scene: paysage (hills, nature, countryside, rest, food), montagnes (mountains, effort, challenge, hiking), ville (city, business, society, politics, work), vagues (sea, travel, water, flow, holidays), reseau (network, technology, internet, data, relations, people), croissance (growth, economy, finance, results, statistics, progress), cosmos (space, science, research, discovery, future), idees (ideas, concepts, method, education, collaboration, anything else).")
    var scene: SceneIllustration
    @Guide(description: "The palette: aube (warm, sunrise, history, joy), ocean (blue, fresh, calm), foret (green, nature, health, environment), nuit (dark, night, mystery, depth), papier (warm orange paper, writing, culture, books), ardoise (neutral grey-blue, business, serious, technical).")
    var palette: PaletteIllustration
    @Guide(description: "A caption for the illustration: at most 10 words saying what the text is about, without quotation marks. Use only what the text says: add no place, date or fact.")
    var legende: String
}

@Generable
struct IllustrationLibre {
    @Guide(description: "The complete SVG code, from <svg to </svg>.")
    var svg: String
    @Guide(description: "One sentence describing what the illustration shows, for people who cannot see it.")
    var description: String
    @Guide(description: "A caption for the illustration: at most 10 words saying what the text is about, without quotation marks. Use only what the text says: add no place, date or fact.")
    var legende: String
}
#endif
