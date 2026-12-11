import Foundation
import ImageIO
import UIKit

/// 1.7 (1 sexies) — Une illustration de l'assistant dans un document (`mdviewer_insert_image`) :
/// un SVG (Claude dessine en code) ou une image PNG / JPEG en base64, rangée comme les images des
/// imports — par référence, `![texte][illustration-1]`, l'adresse `data:` en fin de document. Le
/// document reste un seul fichier ; l'éditeur replie la ligne `data:` en « ⟦image N⟧ ».
extension OutilsMCPCoffre {

    static let outilsImages: [MCP.Outil] = [
        MCP.Outil("mdviewer_insert_image", "Insérer une illustration",
                  "Insère une illustration produite par l'assistant dans un document du coffre, si md Viewer l'autorise (can_edit_documents) : `svg` (le code SVG, du XML bien formé — xmlns, « &amp; », « &lt; » ; un oubli courant est réparé, un SVG mal formé refusé —, 500 Ko au plus, sans script, sans attribut on…=, sans foreignObject ni lien externe) ou `image_base64` (un PNG ou un JPEG en base64 ; au-delà de 3 Mo, réduit à 2 000 px de large). `alt` est obligatoire : la description de l'image, lue par VoiceOver. L'image est rangée dans le document même (data: en fin de fichier). Où : comme mdviewer_insert_markdown (`after_section`, `after_text`, `position`). Rend le nouvel `etag`.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "alt": .texte("La description de l'image (obligatoire), une ligne."),
                               "svg": .texte("Le code SVG, <svg …>…</svg>."),
                               "image_base64": .texte("Ou : un PNG ou un JPEG en base64 (avec ou sans « data:image/…;base64, »)."),
                               "caption": .texte("Une légende sous l'image (facultatif)."),
                               "after_section": .texte("Insérer à la fin de cette section (titre ou numéro)."),
                               "after_text": .texte("Ou après le paragraphe qui contient ce passage exact et unique."),
                               "position": .texte("Ou start (sous le titre du document) ou end (par défaut)."),
                               "reason": .texte("Pourquoi, en une phrase : s'inscrit dans les révisions du document.")],
                  requis: ["path", "alt"], ecrit: true, idempotent: false),
    ]

    static let tailleMaxSVG = 500_000
    static let tailleMaxImage = 3_000_000

    /// Ce qui fait refuser un SVG, ou nil s'il est sain.
    nonisolated static func refusSVG(_ svg: String) -> String? {
        guard svg.utf8.count <= tailleMaxSVG else { return "Le SVG dépasse 500 Ko : il n'a pas été inséré." }
        let bas = svg.lowercased()
        guard bas.contains("<svg") else { return "Ce n'est pas un SVG (pas de <svg>)." }
        let interdits: [(String, String)] = [
            (#"<\s*script"#, "un <script>"),
            (#"\son[a-z]+\s*="#, "un attribut on…="),
            (#"<\s*foreignobject"#, "un <foreignObject>"),
            (#"(href|src)\s*=\s*["']\s*(https?:|//|javascript:|file:)"#, "un lien externe"),
            (#"@import"#, "un @import"),
            (#"url\(\s*["']?\s*(https?:|//)"#, "une adresse externe dans le style"),
            (#"<!entity|<!doctype"#, "une déclaration XML"),
        ]
        for (motif, quoi) in interdits where bas.range(of: motif, options: .regularExpression) != nil {
            return "Le SVG contient \(quoi) : il n'a pas été inséré. Le redessiner sans."
        }
        return nil
    }

    /// 1.7 — Un SVG dans `<img>` doit être du XML strict, sinon rien ne s'affiche et l'image se
    /// retire, légende comprise (11/12/2026 : un document illustré par Codex, aucune des huit images
    /// visible). Réparé comme à la lecture (`svgRepare` de render.js) : `xmlns` ajouté, `&` nu,
    /// entités HTML (`&nbsp;`…) et `<` nu échappés ; CDATA et commentaires laissés tels quels.
    nonisolated static func svgRepare(_ svg: String) -> String {
        let morceaux = try! NSRegularExpression(pattern: #"<!\[CDATA\[[\s\S]*?\]\]>|<!--[\s\S]*?-->"#)
        let ns = svg as NSString
        var sortie = "", curseur = 0
        for m in morceaux.matches(in: svg, range: NSRange(location: 0, length: ns.length)) {
            sortie += echappe(ns.substring(with: NSRange(location: curseur, length: m.range.location - curseur)))
            sortie += ns.substring(with: m.range)
            curseur = m.range.location + m.range.length
        }
        sortie += echappe(ns.substring(from: curseur))
        guard let balise = sortie.range(of: #"<svg\b[^>]*>"#, options: [.regularExpression, .caseInsensitive]) else { return sortie }
        var attributs = String(sortie[balise].dropFirst(4).dropLast())
        if attributs.range(of: #"\sxmlns\s*="#, options: .regularExpression) == nil {
            attributs = #" xmlns="http://www.w3.org/2000/svg""# + attributs
        }
        if sortie.range(of: #"\bxlink:"#, options: .regularExpression) != nil,
           attributs.range(of: #"\sxmlns:xlink\s*="#, options: .regularExpression) == nil {
            attributs = #" xmlns:xlink="http://www.w3.org/1999/xlink""# + attributs
        }
        sortie.replaceSubrange(balise, with: "<svg" + attributs + ">")
        return sortie
    }

    private nonisolated static let entitesHTML: [String: Int] = [
        "nbsp": 160, "ensp": 8194, "emsp": 8195, "thinsp": 8201, "ndash": 8211, "mdash": 8212,
        "hellip": 8230, "lsquo": 8216, "rsquo": 8217, "sbquo": 8218, "ldquo": 8220, "rdquo": 8221,
        "bdquo": 8222, "laquo": 171, "raquo": 187, "middot": 183, "bull": 8226, "deg": 176,
        "times": 215, "divide": 247, "plusmn": 177, "minus": 8722, "le": 8804, "ge": 8805, "ne": 8800,
        "asymp": 8776, "rarr": 8594, "larr": 8592, "harr": 8596, "uarr": 8593, "darr": 8595,
        "rArr": 8658, "lArr": 8656, "hArr": 8660, "copy": 169, "reg": 174, "trade": 8482, "euro": 8364,
        "pound": 163, "yen": 165, "cent": 162, "sect": 167, "para": 182, "dagger": 8224, "check": 10003,
        "agrave": 224, "aacute": 225, "acirc": 226, "auml": 228, "ccedil": 231, "egrave": 232,
        "eacute": 233, "ecirc": 234, "euml": 235, "icirc": 238, "iuml": 239, "ocirc": 244, "ouml": 246,
        "ugrave": 249, "ucirc": 251, "uuml": 252, "Agrave": 192, "Eacute": 201, "Egrave": 200,
        "Ecirc": 202, "Ccedil": 199, "szlig": 223, "oelig": 339,
    ]

    private nonisolated static func echappe(_ t: String) -> String {
        let et = try! NSRegularExpression(pattern: #"&(?!(?:amp|lt|gt|quot|apos|#[0-9]+|#x[0-9a-fA-F]+);)(?:([A-Za-z][A-Za-z0-9]*);)?"#)
        let ns = t as NSString
        var sortie = "", curseur = 0
        for m in et.matches(in: t, range: NSRange(location: 0, length: ns.length)) {
            sortie += ns.substring(with: NSRange(location: curseur, length: m.range.location - curseur))
            if m.range(at: 1).location != NSNotFound {
                let nom = ns.substring(with: m.range(at: 1))
                sortie += entitesHTML[nom].map { "&#\($0);" } ?? "&amp;\(nom);"
            } else {
                sortie += "&amp;"
            }
            curseur = m.range.location + m.range.length
        }
        sortie += ns.substring(from: curseur)
        return sortie.replacingOccurrences(of: #"<(?![A-Za-z_:/!?])"#, with: "&lt;", options: .regularExpression)
    }

    /// Ce que le lecteur XML reproche au SVG, ou nil s'il est bien formé.
    nonisolated static func svgMalForme(_ svg: String) -> String? {
        let p = XMLParser(data: Data(svg.utf8))
        p.shouldResolveExternalEntities = false
        guard !p.parse() else { return nil }
        let pourquoi = p.parserError?.localizedDescription ?? "XML invalide"
        return "Le SVG n'est pas du XML bien formé (ligne \(p.lineNumber), colonne \(p.columnNumber) : \(pourquoi)) : il ne s'afficherait pas, il n'a pas été inséré. Fermer chaque balise, guillemets aux attributs."
    }

    /// Les octets d'un PNG ou d'un JPEG décodés et vérifiés ; réduits à 2 000 px de large au-delà
    /// de 3 Mo. Rend (octets, type MIME) ou le refus.
    nonisolated static func imageVerifiee(_ base64: String) -> Result<(Data, String), Refus> {
        var b = base64.trimmingCharacters(in: .whitespacesAndNewlines)
        if b.hasPrefix("data:"), let virgule = b.firstIndex(of: ",") { b = String(b[b.index(after: virgule)...]) }
        guard let octets = Data(base64Encoded: b, options: .ignoreUnknownCharacters), !octets.isEmpty else {
            return .failure(Refus(message: "`image_base64` ne se décode pas : il n'a pas été inséré."))
        }
        guard octets.count <= 40_000_000,
              let source = CGImageSourceCreateWithData(octets as CFData, nil),
              let type = CGImageSourceGetType(source) as String?,
              CGImageSourceCreateImageAtIndex(source, 0, nil) != nil else {
            return .failure(Refus(message: "L'image ne se lit pas (PNG ou JPEG attendu) : elle n'a pas été insérée."))
        }
        let mime: String
        switch type {
        case "public.png": mime = "image/png"
        case "public.jpeg": mime = "image/jpeg"
        default: return .failure(Refus(message: "Seuls le PNG et le JPEG sont acceptés (reçu : \(type))."))
        }
        guard octets.count > tailleMaxImage else { return .success((octets, mime)) }
        // Trop lourde : réduite à 2 000 px de large, en JPEG (en PNG si elle a de la transparence).
        guard let image = UIImage(data: octets) else {
            return .failure(Refus(message: "L'image ne se lit pas : elle n'a pas été insérée."))
        }
        let largeur = min(2000, image.size.width * image.scale)
        let echelle = largeur / max(1, image.size.width * image.scale)
        let taille = CGSize(width: (image.size.width * image.scale * echelle).rounded(),
                            height: (image.size.height * image.scale * echelle).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let alpha = image.cgImage.map { ![.none, .noneSkipFirst, .noneSkipLast].contains($0.alphaInfo) } ?? false
        format.opaque = !alpha
        let reduite = UIGraphicsImageRenderer(size: taille, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: taille))
        }
        let donnees = alpha ? reduite.pngData() : reduite.jpegData(compressionQuality: 0.85)
        guard let donnees, donnees.count <= tailleMaxImage * 2 else {
            return .failure(Refus(message: "L'image reste trop lourde même réduite : elle n'a pas été insérée."))
        }
        return .success((donnees, alpha ? "image/png" : "image/jpeg"))
    }

    /// Une étiquette `illustration-N` que le texte n'utilise pas encore.
    nonisolated static func etiquetteLibre(_ texte: String) -> String {
        var n = 1
        while texte.range(of: "[illustration-\(n)]", options: .caseInsensitive) != nil { n += 1 }
        return "illustration-\(n)"
    }

    static func insererImage(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        guard modificationAutorisee else { return (MCP.erreurOutil(lectureSeule ? refusLectureSeule : refusModification), nil) }
        let alt = (a["alt"]?.texteOuNil ?? "").components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        guard !alt.isEmpty else {
            return (MCP.erreurOutil("`alt` est obligatoire : décrire l'image en une ligne (VoiceOver la lit)."), nil)
        }
        let svg = a["svg"]?.texteOuNil?.trimmingCharacters(in: .whitespacesAndNewlines)
        let b64 = a["image_base64"]?.texteOuNil
        guard (svg?.isEmpty == false) != (b64?.isEmpty == false) else {
            return (MCP.erreurOutil("Donner soit `svg`, soit `image_base64`."), nil)
        }
        let adresse: String
        if let svg, !svg.isEmpty {
            if let refus = refusSVG(svg) { return (MCP.erreurOutil(refus), nil) }
            let repare = svgRepare(svg)
            if let faute = svgMalForme(repare) { return (MCP.erreurOutil(faute), nil) }
            adresse = "data:image/svg+xml;base64," + Data(repare.utf8).base64EncodedString()
        } else {
            let v = await Task.detached(priority: .userInitiated) { imageVerifiee(b64 ?? "") }.value
            switch v {
            case .failure(let e): return (MCP.erreurOutil(e.message), nil)
            case .success(let (octets, mime)): adresse = "data:\(mime);base64," + octets.base64EncodedString()
            }
        }
        let brut = a["path"]?.texteOuNil ?? ""
        guard let r = resoudre(vault, brut), r.downloaded, let racine = await vault.racineHorsFil() else {
            return (introuvable(vault, brut), nil)
        }
        let c = chemin(r)
        let section = a["after_section"]?.texteOuNil ?? a["after_section"]?.entierOuNil.map(String.init)
        let passage = a["after_text"]?.texteOuNil
        let position = (a["position"]?.texteOuNil ?? "end").lowercased()
        guard ["start", "end"].contains(position) else { return (MCP.erreurOutil("`position` vaut start ou end."), nil) }
        if section?.isEmpty == false && passage?.isEmpty == false {
            return (MCP.erreurOutil("Donner soit `after_section`, soit `after_text`, pas les deux."), nil)
        }
        let ou = Emplacement(apresSection: section.flatMap { $0.isEmpty ? nil : $0 },
                             apresTexte: passage.flatMap { $0.isEmpty ? nil : $0 },
                             auDebut: position == "start")
        let texteAlt = alt.replacingOccurrences(of: "[", with: "(").replacingOccurrences(of: "]", with: ")")
        let legende = a["caption"]?.texteOuNil?.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "*", with: "\\*")
        let plafond = tailleMaxAjout
        let revision = RevisionsDocument.Nouvelle(qui: .assistant, nom: AuteurEcriture.nom, geste: .ajout,
                                                  raison: a["reason"]?.texteOuNil, passages: true)
        let r2 = await ecrireDocument(racine: racine, chemin: c, etag: nil, revision: revision) { actuel in
            guard actuel.utf8.count + adresse.utf8.count <= plafond else {
                return .failure(Refus(message: "Le document dépasserait 5 Mo : l'image n'a pas été insérée."))
            }
            let etiquette = etiquetteLibre(actuel)
            var bloc = "![\(texteAlt)][\(etiquette)]"
            if let legende, !legende.isEmpty { bloc += "\n\n*\(legende)*" }
            return placer(bloc, dans: actuel, ou: ou).map { place in
                var t = place.texte
                while t.hasSuffix("\n") { t.removeLast() }
                return t + "\n\n[\(etiquette)]: " + adresse + "\n"
            }
        }
        switch r2 {
        case .failure(let e): return (MCP.erreurOutil(e.message), nil)
        case .success(var res):
            relireLeCoffre(vault)
            res["uri"] = uri(c)
            res["inserted"] = "image"
            res["note"] = "Inséré. L'image est rangée dans le document (data: en fin de fichier) ; mdviewer_get_document la montre en « [image : texte] »."
            return (MCP.contenu(res), c)
        }
    }
}
