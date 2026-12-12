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
        MCP.Outil("mdviewer_get_image", "Lire une image d'un document",
                  "Une image rangée dans un document du coffre (data:), par son nom : celui que mdviewer_get_document écrit dans « [image illustration-3 : texte] ». Un SVG : son code, et ce que le lecteur de md Viewer en fait (`display` : ok, adjusted — réparé ou mis à sa taille à l'affichage — ou broken, avec `notes`) ; `preview: true` y joint son rendu en image. Un PNG ou un JPEG : l'image même, réduite à 1 568 px au plus. Pour vérifier une illustration avant de la corriger. Lecture seule ; quand le masquage est actif, aucune image n'est jointe.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "image": .texte("Le nom de l'image, tel que mdviewer_get_document l'écrit (illustration-3, img2…)."),
                               "preview": .booleen("Un SVG : joindre aussi son rendu en image (faux par défaut).")],
                  requis: ["path", "image"]),
        // 1.7 (Patrick, 11/12/2026) : sans eux, corriger une illustration en empilait une nouvelle.
        MCP.Outil("mdviewer_replace_image", "Remplacer une image",
                  "Remplace une image d'un document du coffre par son nom (celui que mdviewer_get_document écrit dans « [image illustration-3 : texte] »), si md Viewer l'autorise (can_edit_documents) : même place, même nom, même légende ; seule l'image change. `svg` ou `image_base64`, aux mêmes règles que mdviewer_insert_image. `alt` (facultatif) remplace aussi la description. Pour corriger une illustration au lieu d'en insérer une nouvelle. Signé dans les révisions, annulable (mdviewer_editor_undo). Rend le nouvel `etag`.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "image": .texte("Le nom de l'image, tel que mdviewer_get_document l'écrit (illustration-3, img2…)."),
                               "svg": .texte("Le nouveau code SVG, <svg …>…</svg>."),
                               "image_base64": .texte("Ou : un PNG ou un JPEG en base64."),
                               "alt": .texte("Facultatif : la nouvelle description de l'image, une ligne."),
                               "reason": .texte("Pourquoi, en une phrase : s'inscrit dans les révisions du document.")],
                  requis: ["path", "image"], ecrit: true, idempotent: true),
        MCP.Outil("mdviewer_remove_image", "Retirer une image",
                  "Retire une image d'un document du coffre par son nom, si md Viewer l'autorise (can_edit_documents) : l'image là où le texte la montre, sa légende juste en dessous (« *…* ») et son adresse data: en fin de fichier. Le reste du texte ne bouge pas. Signé dans les révisions, annulable (mdviewer_editor_undo). Rend le nouvel `etag`.",
                  proprietes: ["path": .texte("Le chemin du document depuis la racine du coffre."),
                               "image": .texte("Le nom de l'image, tel que mdviewer_get_document l'écrit (illustration-3, img2…)."),
                               "reason": .texte("Pourquoi, en une phrase : s'inscrit dans les révisions du document.")],
                  requis: ["path", "image"], ecrit: true, idempotent: false),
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
        fauteXML(svg).map {
            "Le SVG n'est pas du XML bien formé (\($0)) : il ne s'afficherait pas, il n'a pas été inséré. Fermer chaque balise, guillemets aux attributs."
        }
    }

    nonisolated static func fauteXML(_ svg: String) -> String? {
        let p = XMLParser(data: Data(svg.utf8))
        p.shouldResolveExternalEntities = false
        guard !p.parse() else { return nil }
        return "ligne \(p.lineNumber), colonne \(p.columnNumber) : " + (p.parserError?.localizedDescription ?? "XML invalide")
    }

    // MARK: - Relire une image (1.7)

    /// Les images rangées par nom (« [nom]: data:… »), dans l'ordre du fichier. Sans expression
    /// régulière sur la ligne : une image embarquée tient sur des centaines de milliers de caractères.
    nonisolated static func imagesNommees(_ texte: String) -> [(nom: String, adresse: String)] {
        texte.split(separator: "\n", omittingEmptySubsequences: false).compactMap { ligne in
            definitionImage(ligne).map { (String($0.nom), String($0.adresse)) }
        }
    }

    /// Une ligne « [nom]: data:… » : son nom et son adresse, ou nil.
    nonisolated static func definitionImage(_ ligne: Substring) -> (nom: Substring, adresse: Substring)? {
        let espaces = ligne.prefix(while: { $0 == " " }).count
        guard espaces <= 3 else { return nil }
        let l = ligne.dropFirst(espaces)
        guard l.hasPrefix("["), let fin = l.firstIndex(of: "]"), l[l.index(after: fin)...].hasPrefix(":") else { return nil }
        var reste = l[l.index(fin, offsetBy: 2)...].drop(while: { $0 == " " || $0 == "\t" })
        if reste.hasPrefix("<") { reste = reste.dropFirst() }
        guard reste.hasPrefix("data:") else { return nil }
        return (l[l.index(after: l.startIndex)..<fin], reste.prefix(while: { $0 != " " && $0 != ">" && $0 != "\t" && $0 != "\r" }))
    }

    /// Le nom demandé par l'assistant, tel qu'il le recopie : « illustration-3 », « [image illustration-3] »…
    nonisolated static func nomDemande(_ a: [String: MCP.Valeur]) -> String {
        var demande = (a["image"]?.texteOuNil ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "[] "))
        if demande.lowercased().hasPrefix("image ") { demande = String(demande.dropFirst(6)).trimmingCharacters(in: .whitespaces) }
        if let deuxPoints = demande.range(of: " : ") { demande = String(demande[..<deuxPoints.lowerBound]) }
        return demande
    }

    /// Ce que le lecteur fait d'un SVG (`svgRepare` de render.js) : « ok », « adjusted » (réparé
    /// ou mis à sa taille à l'affichage) ou « broken » (rien ne s'affiche), et pourquoi.
    nonisolated static func diagnosticSVG(_ svg: String) -> (affichage: String, notes: [String]) {
        var notes: [String] = []
        var casse = false
        if let faute = fauteXML(svg) {
            if let encore = fauteXML(svgRepare(svg)) {
                casse = true
                notes.append("XML invalide (\(encore)) : le lecteur ne l'affiche pas.")
            } else {
                notes.append("XML invalide (\(faute)) : réparé à l'affichage (« & » ou « < » nus, entités HTML).")
            }
        }
        let balise = svg.range(of: #"<svg\b[^>]*>"#, options: [.regularExpression, .caseInsensitive]).map { String(svg[$0]) } ?? ""
        if balise.isEmpty {
            casse = true
            notes.append("Pas de balise <svg>.")
        } else {
            if balise.range(of: #"\sxmlns\s*="#, options: .regularExpression) == nil {
                notes.append("Pas de xmlns : ajouté à l'affichage.")
            }
            func valeur(_ nom: String) -> String? {
                guard let r = balise.range(of: #"\s"# + nom + #"\s*=\s*["']\s*[^"']*["']"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
                return balise[r].split(whereSeparator: { $0 == "\"" || $0 == "'" }).dropFirst().first.map { String($0).trimmingCharacters(in: .whitespaces) }
            }
            let enPixels = { (v: String?) -> Bool in v.map { $0.first.map { "0123456789.".contains($0) } == true && !$0.hasSuffix("%") } ?? false }
            if !(enPixels(valeur("width")) && enPixels(valeur("height"))) {
                notes.append(valeur("viewBox") != nil
                    ? "Pas de largeur et de hauteur en pixels : le lecteur lui donne celle du viewBox."
                    : "Ni taille en pixels ni viewBox : affiché en 300 × 150.")
            }
        }
        return (casse ? "broken" : notes.isEmpty ? "ok" : "adjusted", notes)
    }

    static func lireImage(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> Data {
        let brut = a["path"]?.texteOuNil ?? ""
        guard let (r, texte) = await texteDocument(vault, brut) else { return introuvable(vault, brut) }
        let demande = nomDemande(a)
        let images = await Task.detached(priority: .userInitiated) { imagesNommees(texte) }.value
        guard let image = images.first(where: { $0.nom.caseInsensitiveCompare(demande) == .orderedSame }) else {
            return MCP.erreurOutil(images.isEmpty
                ? "\(chemin(r)) n'a pas d'image rangée par nom (« [nom]: data:… »)."
                : "Pas d'image « \(demande) » dans \(chemin(r)). Ses images : \(images.prefix(60).map(\.nom).joined(separator: ", ")).")
        }
        guard let virgule = image.adresse.firstIndex(of: ",") else {
            return MCP.erreurOutil("L'adresse de l'image « \(image.nom) » est incomplète (pas de virgule après data:).")
        }
        let entete = image.adresse[..<virgule].lowercased()
        let charge = String(image.adresse[image.adresse.index(after: virgule)...])
        let type = String(entete.dropFirst(5).split(separator: ";").first ?? "")
        let octets: Data? = entete.hasSuffix(";base64")
            ? Data(base64Encoded: charge, options: .ignoreUnknownCharacters)
            : charge.removingPercentEncoding.map { Data($0.utf8) }
        guard let octets, !octets.isEmpty else {
            return MCP.erreurOutil("L'image « \(image.nom) » ne se décode pas : son base64 est abîmé. Le lecteur ne l'affiche pas.")
        }
        var res: [String: Any] = ["path": chemin(r), "uri": uri(chemin(r)), "image": image.nom, "type": type, "bytes": octets.count]
        let citation = try? NSRegularExpression(pattern: #"!\[([^\]\n]*)\]\["# + NSRegularExpression.escapedPattern(for: image.nom) + #"\]"#,
                                                options: .caseInsensitive)
        let ns = texte as NSString
        if let m = citation?.firstMatch(in: texte, range: NSRange(location: 0, length: ns.length)) {
            res["alt"] = ns.substring(with: m.range(at: 1))
        } else {
            res["note"] = "Aucun texte ne cite cette image (« ![texte][\(image.nom)] ») : elle ne s'affiche nulle part."
        }
        let joindre = !ProtectionAssistants.masquageActif
        if type == "image/svg+xml" {
            let code = String(decoding: octets, as: UTF8.self)
            let (affichage, notes) = await Task.detached(priority: .userInitiated) { diagnosticSVG(code) }.value
            res["display"] = affichage
            if !notes.isEmpty { res["notes"] = notes }
            res["svg"] = code.count > tailleMaxSVG ? String(code.prefix(tailleMaxSVG)) : code
            if code.count > tailleMaxSVG { res["truncated"] = true }
            guard a["preview"]?.booleenOuNil == true else { return MCP.contenu(res) }
            guard joindre else {
                res["preview"] = "Le masquage est actif : le rendu n'est pas joint."
                return MCP.contenu(res)
            }
            let adresse = "data:image/svg+xml;base64," + Data(svgRepare(code).utf8).base64EncodedString()
            guard affichage != "broken", let rendu = await RenduSVG.image(adresse, largeur: 1200),
                  let jpeg = rendu.jpegData(compressionQuality: 0.85) else {
                res["preview"] = "Le rendu a échoué : le SVG ne se dessine pas."
                return MCP.contenu(res)
            }
            return MCP.contenu(res, image: jpeg, type: "image/jpeg")
        }
        let apercu = await Task.detached(priority: .userInitiated) { () -> (Data, String, Int, Int)? in
            guard let source = CGImageSourceCreateWithData(octets as CFData, nil),
                  let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
            let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                           kCGImageSourceCreateThumbnailWithTransform: true,
                           kCGImageSourceThumbnailMaxPixelSize: 1568] as CFDictionary
            guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
            let ui = UIImage(cgImage: cg)
            if type == "image/png", let png = ui.pngData(), png.count <= 3_000_000 { return (png, "image/png", w, h) }
            return ui.jpegData(compressionQuality: 0.85).map { ($0, "image/jpeg", w, h) }
        }.value
        guard let (donnees, mime, w, h) = apercu else {
            return MCP.erreurOutil("L'image « \(image.nom) » (\(type)) ne se lit pas : le lecteur ne l'affiche pas.")
        }
        res["width"] = w
        res["height"] = h
        res["display"] = "ok"
        guard joindre else {
            res["preview"] = "Le masquage est actif : l'image n'est pas jointe."
            return MCP.contenu(res)
        }
        return MCP.contenu(res, image: donnees, type: mime)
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

    /// L'adresse `data:` de l'image que l'assistant envoie (`svg` ou `image_base64`), vérifiée.
    static func adresseImage(_ a: [String: MCP.Valeur]) async -> Result<String, Refus> {
        let svg = a["svg"]?.texteOuNil?.trimmingCharacters(in: .whitespacesAndNewlines)
        let b64 = a["image_base64"]?.texteOuNil
        guard (svg?.isEmpty == false) != (b64?.isEmpty == false) else {
            return .failure(Refus(message: "Donner soit `svg`, soit `image_base64`."))
        }
        if let svg, !svg.isEmpty {
            if let refus = refusSVG(svg) { return .failure(Refus(message: refus)) }
            let repare = svgRepare(svg)
            if let faute = svgMalForme(repare) { return .failure(Refus(message: faute)) }
            return .success("data:image/svg+xml;base64," + Data(repare.utf8).base64EncodedString())
        }
        return await Task.detached(priority: .userInitiated) { imageVerifiee(b64 ?? "") }.value
            .map { "data:\($0.1);base64," + $0.0.base64EncodedString() }
    }

    static func insererImage(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        guard modificationAutorisee else { return (MCP.erreurOutil(lectureSeule ? refusLectureSeule : refusModification), nil) }
        let alt = (a["alt"]?.texteOuNil ?? "").components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        guard !alt.isEmpty else {
            return (MCP.erreurOutil("`alt` est obligatoire : décrire l'image en une ligne (VoiceOver la lit)."), nil)
        }
        let adresse: String
        switch await adresseImage(a) {
        case .failure(let e): return (MCP.erreurOutil(e.message), nil)
        case .success(let x): adresse = x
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
            res["note"] = "Inséré. L'image est rangée dans le document (data: en fin de fichier) ; mdviewer_get_document la montre en « [image illustration-N : texte] », mdviewer_get_image la relit."
            return (MCP.contenu(res), c)
        }
    }

    // MARK: - Remplacer, retirer une image (1.7)

    /// Les endroits où le texte montre l'image `nom` (« ![texte][nom] »), sans tenir compte de la casse.
    nonisolated static func citations(de nom: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: #"!\[([^\]\n]*)\]\["# + NSRegularExpression.escapedPattern(for: nom) + #"\]"#,
                                 options: .caseInsensitive)
    }

    /// Le texte où l'image `nom` a une nouvelle adresse (et, si `alt`, une nouvelle description) ;
    /// nil si le document n'a pas d'image de ce nom.
    nonisolated static func remplacerImage(_ texte: String, nom: String, adresse: String, alt: String?) -> String? {
        var trouve = false
        var lignes = texte.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        for i in lignes.indices {
            let l = Substring(lignes[i])
            guard let d = definitionImage(l), d.nom.caseInsensitiveCompare(nom) == .orderedSame else { continue }
            let espaces = l.prefix(while: { $0 == " " })
            lignes[i] = "\(espaces)[\(d.nom)]: \(adresse)"
            trouve = true
        }
        guard trouve else { return nil }
        var sortie = lignes.joined(separator: "\n")
        if let alt, let re = citations(de: nom) {
            let ns = sortie as NSString
            for m in re.matches(in: sortie, range: NSRange(location: 0, length: ns.length)).reversed() {
                sortie = (sortie as NSString).replacingCharacters(in: m.range(at: 1), with: alt)
            }
        }
        return sortie
    }

    /// Le texte sans l'image `nom` : ses citations (un paragraphe qui n'est qu'elle part entier,
    /// avec la légende « *…* » juste en dessous), puis sa définition `data:`. nil si le document
    /// n'a pas d'image de ce nom.
    nonisolated static func retirerImage(_ texte: String, nom: String) -> String? {
        guard let re = citations(de: nom) else { return nil }
        let lignes = texte.split(separator: "\n", omittingEmptySubsequences: false)
        let vide = { (i: Int) -> Bool in i >= lignes.count || lignes[i].allSatisfy { $0 == " " || $0 == "\t" || $0 == "\r" } }
        let legende = { (i: Int) -> Bool in
            guard i < lignes.count else { return false }
            let t = lignes[i].trimmingCharacters(in: .whitespaces)
            return t.count > 2 && t.hasPrefix("*") && t.hasSuffix("*") && !t.hasPrefix("**")
        }
        var retirer = Set<Int>()
        var trouve = false
        var garder: [Int: String] = [:]
        for i in lignes.indices {
            if let d = definitionImage(lignes[i]) {
                guard d.nom.caseInsensitiveCompare(nom) == .orderedSame else { continue }
                trouve = true
                retirer.insert(i)
                if i > 0, vide(i - 1), vide(i + 1) { retirer.insert(i - 1) }
                continue
            }
            // Pas d'expression régulière sur une ligne data: d'images voisines (des centaines de Ko).
            guard lignes[i].count < 20_000, lignes[i].localizedCaseInsensitiveContains("][\(nom)]") else { continue }
            let ligne = String(lignes[i])
            let ns = ligne as NSString
            let ms = re.matches(in: ligne, range: NSRange(location: 0, length: ns.length))
            guard !ms.isEmpty else { continue }
            var reste = ligne
            for m in ms.reversed() { reste = (reste as NSString).replacingCharacters(in: m.range, with: "") }
            guard reste.trimmingCharacters(in: .whitespaces).isEmpty else {
                garder[i] = reste
                continue
            }
            // Une ligne qui n'était que l'image part entière ; un paragraphe qui n'était qu'elle,
            // avec sa légende juste en dessous et un blanc.
            retirer.insert(i)
            guard i == 0 || vide(i - 1) else { continue }
            if vide(i + 1), legende(i + 2), vide(i + 3) {
                retirer.formUnion([i + 1, i + 2])
                if i + 3 < lignes.count { retirer.insert(i + 3) }
            } else if vide(i + 1), i + 1 < lignes.count {
                retirer.insert(i + 1)
            }
        }
        guard trouve else { return nil }
        var sortie: [Substring] = []
        for i in lignes.indices where !retirer.contains(i) {
            if let g = garder[i] { sortie.append(Substring(g)) } else { sortie.append(lignes[i]) }
        }
        var t = sortie.joined(separator: "\n")
        if texte.hasSuffix("\n") && !t.hasSuffix("\n") { t += "\n" }
        return t
    }

    static func remplacerOuRetirerImage(_ vault: VaultStore, _ a: [String: MCP.Valeur], retirer: Bool) async -> (Data, String?) {
        guard modificationAutorisee else { return (MCP.erreurOutil(lectureSeule ? refusLectureSeule : refusModification), nil) }
        let nom = nomDemande(a)
        guard !nom.isEmpty else { return (MCP.erreurOutil("`image` : le nom de l'image, tel que mdviewer_get_document l'écrit (illustration-3…)."), nil) }
        let adresse: String
        if retirer {
            adresse = ""
        } else {
            switch await adresseImage(a) {
            case .failure(let e): return (MCP.erreurOutil(e.message), nil)
            case .success(let x): adresse = x
            }
        }
        let alt = a["alt"]?.texteOuNil.map {
            $0.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: "[", with: "(").replacingOccurrences(of: "]", with: ")")
        }.flatMap { $0.isEmpty ? nil : $0 }
        let brut = a["path"]?.texteOuNil ?? ""
        guard let r = resoudre(vault, brut), r.downloaded, let racine = await vault.racineHorsFil() else {
            return (introuvable(vault, brut), nil)
        }
        let c = chemin(r)
        let plafond = tailleMaxAjout
        let revision = RevisionsDocument.Nouvelle(qui: .assistant, nom: AuteurEcriture.nom, geste: .retouche,
                                                  raison: a["reason"]?.texteOuNil, passages: true)
        let r2 = await ecrireDocument(racine: racine, chemin: c, etag: nil, revision: revision) { actuel in
            let nouveau = retirer ? retirerImage(actuel, nom: nom) : remplacerImage(actuel, nom: nom, adresse: adresse, alt: alt)
            guard let nouveau else {
                let noms = imagesNommees(actuel).map(\.nom)
                return .failure(Refus(message: noms.isEmpty
                    ? "\(c) n'a pas d'image rangée par nom (« [nom]: data:… ») : rien n'a été écrit."
                    : "Pas d'image « \(nom) » dans \(c) : rien n'a été écrit. Ses images : \(noms.prefix(60).joined(separator: ", "))."))
            }
            guard nouveau.utf8.count <= plafond || nouveau.utf8.count <= actuel.utf8.count else {
                return .failure(Refus(message: "Le document dépasserait 5 Mo : l'image n'a pas été remplacée."))
            }
            return .success(nouveau)
        }
        switch r2 {
        case .failure(let e): return (MCP.erreurOutil(e.message), nil)
        case .success(var res):
            relireLeCoffre(vault)
            res["uri"] = uri(c)
            res["image"] = nom
            if retirer {
                res["removed"] = "image"
                res["note"] = "Retirée : l'image, sa légende et son adresse data:. mdviewer_editor_undo la remet."
            } else {
                res["replaced"] = "image"
                res["note"] = "Remplacée : même place, même nom, même légende. mdviewer_get_image la relit (preview: true pour en voir le rendu)."
            }
            return (MCP.contenu(res), c)
        }
    }
}
