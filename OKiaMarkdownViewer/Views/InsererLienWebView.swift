import SwiftUI
import UIKit

// 1.7 (Patrick, 13/12/2026 : « On ajoute une option pour insérer un lien internet avec option pour
// vignette et résumé du site ») — « Insérer › Lien internet… » : md Viewer lit la page (le même
// lecteur que la fiche de page web, `LecteurPageWeb`) pour en prendre le titre, l'image et la
// description. Sans vignette ni résumé, un lien simple dans la ligne ; avec, une carte de lien.

/// Ce que la feuille rend à l'éditeur.
struct LienWebChoisi {
    var adresse: URL
    var titre: String
    var site: String
    /// L'image de la page, sur le web ; l'éditeur la copie à côté d'un document du coffre.
    var vignette: URL?
    var resume: String?
    /// L'icône du site (sa favicon), devant son nom dans la carte.
    var icone: URL?
    /// Le fichier audio d'un épisode de podcast : un lecteur dans la carte.
    var audio: URL? = nil
    /// Ce son est l'extrait d'un titre de musique, pas un épisode.
    var extrait = false
}

/// La carte de lien en Markdown : une citation que le lecteur reconnaît (`poserCartesLiens`, dans
/// render.js) et pose en carte ; ailleurs (Obsidian, GitHub), une citation lisible, liens compris.
///
///     > [![Titre](vignette)](https://…)
///     >
///     > **[Titre](https://…)**
///     > ![|16](icône) *site*
///     >
///     > 🎧 [Écouter l'épisode](fichier audio)     (un épisode de podcast)
///     >
///     > Résumé.
enum LienWeb {
    static func markdown(_ l: LienWebChoisi, vignette: String?, icone: String? = nil) -> String {
        let t = echapper(l.titre)
        let a = adresse(l.adresse.absoluteString)
        var lignes: [String] = []
        // Une vignette intégrée, repliée dans l'éditeur (« ⟦image N⟧ ») : telle quelle.
        if let v = vignette { lignes += ["[![\(t)](\(v.hasPrefix("⟦") ? v : adresse(v)))](\(a))", ""] }
        // L'icône à 16 points : `![|16](…)`, la largeur que lisent md Viewer (`poserLargeur`) et Obsidian.
        let i = icone.map { "![|16](\(adresse($0))) " } ?? ""
        lignes += ["**[\(t)](\(a))**  ", i + "*\(echapper(l.site))*"]
        // Le lecteur reconnaît un lien vers un fichier audio et en fait un lecteur (`poserCartesLiens`).
        if let audio = l.audio {
            let libelle = l.extrait ? tr("Écouter un extrait") : tr("Écouter l’épisode")
            lignes += ["", "🎧 [\(echapper(libelle))](\(adresse(audio.absoluteString)))"]
        }
        // Le résumé, paragraphe par paragraphe (une publication en a parfois plusieurs).
        for r in (l.resume ?? "").components(separatedBy: "\n\n") {
            let r = r.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
            if !r.isEmpty { lignes += ["", r] }
        }
        return lignes.map { $0.isEmpty ? ">" : "> " + $0 }.joined(separator: "\n")
    }

    /// Un titre sans crochet ni astérisque : le lien Markdown ne se coupe pas. La barre `|` non plus :
    /// « Titre | 300 » serait lu comme une largeur d'image (`poserLargeur`).
    static func echapper(_ s: String) -> String {
        var r = ""
        for c in s.trimmingCharacters(in: .whitespacesAndNewlines) {
            if "[]*_|\\".contains(c) { r.append("\\") }
            r.append(c == "\n" ? " " : c)
        }
        return r
    }

    /// Ce que md Viewer sait d'une adresse : une vidéo, un épisode, une musique ou une publication
    /// par son service (YouTube cache sa page derrière son bandeau des cookies ; un fichier audio
    /// n'a pas de page), sinon la page lue comme un navigateur. La feuille et l'outil MCP
    /// (`mdviewer_insert_link`, `mdviewer_read_link`) passent par ici : la même carte.
    static func lire(_ u: URL) async throws -> (page: PageWeb, media: MediaLien?) {
        if estLienCoffre(u) { return (try await lireCoffre(u), nil) }
        if MediaLien.reconnu(u), let m = await MediaLien.lire(u) {
            return (PageWeb(url: u.absoluteString, titre: m.titre, media: m.mention,
                            image: m.image?.absoluteString, logo: m.icone?.absoluteString, description: m.description), m)
        }
        let p = try await LecteurPageWeb.lire(u.absoluteString)
        return (p, MediaLien.depuisPage(p, adresse: u))
    }

    /// Le titre proposé : celui de la page, sinon le nom du site.
    static func titre(_ p: PageWeb, adresse u: URL) -> String {
        let t = p.titre?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return t.isEmpty ? site(p, adresse: u) : t
    }

    /// Le résumé proposé : une publication se cite en entier (500 caractères au plus sur
    /// Mastodon), un article se résume.
    static func resume(_ p: PageWeb, media m: MediaLien?) -> String {
        m?.genre == .publication ? (m?.description ?? "") : resume(p)
    }

    /// L'icône que la page déclare (la plus grande), sinon `/favicon.ico` à la racine du site.
    static func icone(_ p: PageWeb?, adresse u: URL) -> URL? {
        if estLienCoffre(u) { return nil }
        if let l = p?.logo, !l.isEmpty, let i = URL(string: l) { return i }
        guard let h = u.host else { return nil }
        return URL(string: "\(u.scheme ?? "https")://\(h)/favicon.ico")
    }

    /// Le genre d'un média, tel que la feuille l'écrit en tête (« Musique · Spotify »).
    static func genre(_ m: MediaLien) -> String {
        switch m.genre {
        case .video: tr("Vidéo"); case .podcast: tr("Podcast"); case .publication: tr("Publication"); case .musique: tr("Musique")
        }
    }

    /// Une adresse sans espace ni parenthèse, qui couperaient le lien.
    static func adresse(_ s: String) -> String {
        s.replacingOccurrences(of: " ", with: "%20")
            .replacingOccurrences(of: "(", with: "%28")
            .replacingOccurrences(of: ")", with: "%29")
    }

    /// Le nom du site : celui que la page donne, sinon son domaine sans « www. ».
    static func site(_ page: PageWeb?, adresse: URL) -> String {
        if let m = page?.media?.trimmingCharacters(in: .whitespacesAndNewlines), !m.isEmpty { return m }
        let h = adresse.host ?? adresse.absoluteString
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }

    /// Le résumé du site : la description qu'il donne de la page, sinon, pour un article (daté ou
    /// signé), le début de son texte, coupé en fin de phrase vers 300 caractères. Une page d'accueil
    /// sans description n'en a pas : son premier paragraphe est celui d'un article parmi d'autres.
    static func resume(_ page: PageWeb) -> String {
        if let d = page.description?.trimmingCharacters(in: .whitespacesAndNewlines), d.count > 10 {
            // Une description d'épisode fait parfois une page entière : coupée comme un article.
            return couper(d.split(whereSeparator: \.isNewline).joined(separator: " "))
        }
        guard page.date != nil || page.auteur != nil,
              let p = (page.blocs ?? []).first(where: { $0.t == "p" && $0.x.count > 80 })?.x else { return "" }
        return couper(p)
    }

    /// Un texte coupé en fin de phrase vers 320 caractères.
    static func couper(_ p: String) -> String {
        guard p.count > 320 else { return p }
        let debut = String(p.prefix(320))
        if let fin = debut.range(of: ". ", options: .backwards), fin.lowerBound > debut.index(debut.startIndex, offsetBy: 120) {
            return String(debut[..<fin.lowerBound]) + "."
        }
        return debut.trimmingCharacters(in: .whitespaces) + "…"
    }

    /// La vignette, réduite à 800 points de côté et en JPEG : une carte n'en demande pas plus, et
    /// le coffre ne se charge pas d'une image de 3 000 points par lien.
    static func reduire(_ octets: Data, cote: CGFloat = 800, png: Bool = false) -> Data? {
        guard let image = UIImage(data: octets) else { return nil }
        let grand = max(image.size.width, image.size.height)
        guard grand > 0 else { return nil }
        let echelle = min(1, cote / grand)
        let taille = CGSize(width: (image.size.width * echelle).rounded(), height: (image.size.height * echelle).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = !png
        let reduite = UIGraphicsImageRenderer(size: taille, format: format).image { ctx in
            if !png {
                UIColor.white.setFill()
                ctx.fill(CGRect(origin: .zero, size: taille))
            }
            image.draw(in: CGRect(origin: .zero, size: taille))
        }
        // L'icône en PNG : sa transparence reste.
        return png ? reduite.pngData() : reduite.jpegData(compressionQuality: 0.82)
    }
}

// MARK: - Un document du coffre (1.7)

// Patrick, 14/12/2026 : « Comment faire pour obtenir le lien mdviewer ? On utilise la même option que
// pour insérer les podcast et autres réseaux sociaux ». La feuille « Lien internet » accepte aussi un
// lien `mdviewer://coffre/<chemin>` (collé, ou choisi par « Document du coffre… ») : la carte prend le
// titre du document, sa vignette (celle de sa carte d'accueil) et ses premières lignes. Le lecteur
// l'ouvre dans md Viewer, et le document cité la voit dans « Cité par ».
extension LienWeb {
    /// Un lien `mdviewer://coffre/<chemin>`.
    static func estLienCoffre(_ u: URL) -> Bool {
        u.scheme?.lowercased() == "mdviewer" && u.host?.lowercased() == "coffre" && u.path.count > 1
    }

    /// Le chemin d'un lien du coffre, depuis sa racine (« 2026/12/Courses.md »).
    static func cheminCoffre(_ u: URL) -> String {
        String(u.path.drop(while: { $0 == "/" }))
    }

    /// Ce que md Viewer sait d'un document du coffre pour en faire une carte : son titre, son dossier,
    /// ses premières lignes et sa vignette (celles de sa carte d'accueil). Nil s'il est introuvable.
    struct CarteCoffre {
        var titre: String
        var dossier: String
        /// Les premières lignes en un paragraphe, pour la carte écrite dans le fichier.
        var extrait: String
        /// 1.7 : les premières lignes comme la vignette d'accueil les montre — une ligne par élément,
        /// le Markdown en ligne gardé, un bloc de code entre ses clôtures (Patrick, 14/12/2026 :
        /// « On doit mettre en page le markdown dans les vignettes »).
        var lignes: String
        var image: UIImage?
        /// Les lignes sans la première quand elle redit le titre.
        var corps: String { PapierDocument.sansTitre(lignes, titre: titre) }
        /// « md Viewer · notes » : la ligne du site, sous le titre.
        var site: String { "md Viewer" + (dossier.isEmpty ? "" : " · " + dossier) }
    }

    @MainActor
    static func carteCoffre(_ u: URL) async -> CarteCoffre? {
        guard estLienCoffre(u) else { return nil }
        let chemin = cheminCoffre(u).precomposedStringWithCanonicalMapping
        let dossier = (chemin as NSString).deletingLastPathComponent
        let nom = LiensCoffre.sansExtension((chemin as NSString).lastPathComponent)
        // 1.7 : une pensée — sa première ligne en titre, son post-it en vignette (Patrick,
        // 15/12/2026 : « relier manuellement une pensée à un document »).
        if FichiersPensees.estPensee(chemin, noms: PenseesStore.partage.noms) {
            guard let p = await PenseesStore.partage.pensee(chemin: chemin) else { return nil }
            return carte(de: p)
        }
        let apercu: ApercuDocument
        if ModeCoffre.courant == .client {
            // Appareil relié : l'aperçu reçu du Mac, sous l'identifiant du document.
            // L'identifiant du Mac, accents compris dans sa forme à lui (« é » décomposé d'un fichier).
            let id = ClientMac.partage.idPourChemin(chemin) ?? ("coffre:" + (dossier.isEmpty ? "/" : "") + chemin)
            apercu = await ApercusDocuments.partage.apercu(id: id, nom: nom)
        } else {
            let vault = VaultStore.partage
            guard vault.resolveFolder() != nil else { return nil }
            var r = LiensCoffre.resoudre(chemin: chemin, vault: vault)
            if r == nil { vault.refresh(); r = LiensCoffre.resoudre(chemin: chemin, vault: vault) }
            guard let r, let url = vault.reportURL(r) else { return nil }
            apercu = await ApercusDocuments.partage.apercu(url, portee: vault.resolveFolder())
        }
        let titre = apercu.titre.trimmingCharacters(in: .whitespacesAndNewlines)
        return CarteCoffre(titre: titre.isEmpty ? nom : titre, dossier: dossier,
                           extrait: extraitPourCarte(apercu.extrait), lignes: lignesCarte(apercu.extrait), image: apercu.image)
    }

    /// La carte d'une pensée : sa première ligne, le reste, et le post-it en image.
    @MainActor
    static func carte(de p: Pensee) -> CarteCoffre {
        let titre = FichiersPensees.titre(p.texte)
        let corps = FichiersPensees.corps(p.texte)
        return CarteCoffre(titre: titre.isEmpty ? tr("Pensée") : titre, dossier: tr("Pensées"),
                           extrait: extraitPourCarte(corps), lignes: lignesCarte(corps), image: imagePostIt(p))
    }

    /// Le post-it d'une pensée, droit, sur un fond clair : la vignette de sa carte.
    @MainActor
    static func imagePostIt(_ p: Pensee) -> UIImage? {
        let vue = PostIt(pensee: p, incline: false)
            .frame(width: 280)
            .padding(18)
            .background(Color(white: 0.96))
            .environment(\.colorScheme, .light)
        let r = ImageRenderer(content: vue)
        r.scale = 3
        return r.uiImage
    }

    /// Ce qu'une carte dit d'un document du coffre, pour « Insérer › Lien internet… » : la vignette en
    /// JPEG temporaire, que l'éditeur range à côté du document.
    @MainActor
    static func lireCoffre(_ u: URL) async throws -> PageWeb {
        guard let c = await carteCoffre(u) else {
            throw NSError(domain: "md Viewer", code: 404, userInfo: [NSLocalizedDescriptionKey: tr("Document introuvable dans le coffre.")])
        }
        var image: String?
        if let i = c.image, let jpeg = i.jpegData(compressionQuality: 0.85) {
            let f = FileManager.default.temporaryDirectory.appendingPathComponent("lien-coffre-\(UUID().uuidString).jpg")
            if (try? jpeg.write(to: f)) != nil { image = f.absoluteString }
        }
        return PageWeb(url: u.absoluteString, titre: c.titre, media: c.site, image: image, logo: nil, description: c.extrait)
    }

    /// La carte pour le lecteur (`poserApercusLiens`, render.js) : la vignette en data URL, réduite.
    static func donneesPage(_ c: CarteCoffre, cote: CGFloat = 640) -> [String: String] {
        var d = ["titre": c.titre, "site": c.site, "extrait": c.corps]
        if let i = c.image, let j = i.jpegData(compressionQuality: 0.9), let r = reduire(j, cote: cote) {
            d["image"] = "data:image/jpeg;base64," + r.base64EncodedString()
        }
        return d
    }

    /// Les premières lignes d'une carte d'accueil, en un paragraphe : sans les clôtures d'un bloc de
    /// code, les marques de titre, de liste et de citation, ni les images ; un lien garde son texte.
    static func extraitPourCarte(_ e: String) -> String {
        var t = e
        for (motif, par) in [(#"\[!\[[^\]\n]*\]\([^)\n]*\)\]\([^)\n]*\)"#, ""),          // une image liée (une carte de lien)
                             (#"!\[[^\]\n]*\](\([^)\n]*\)|\[[^\]\n]*\])"#, ""),            // une image
                             (#"\[([^\]\n]+)\](\([^)\n]*\)|\[[^\]\n]*\])"#, "$1"),         // un lien : son texte
                             (#"(?<!\S)>(?!\S)"#, "")] {                                    // une citation
            t = t.replacingOccurrences(of: motif, with: par, options: .regularExpression)
        }
        t = lignesPourCarte(t).joined(separator: " ")
        return t.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    /// Les lignes de la vignette d'accueil pour une carte : hors des blocs de code, sans images ni
    /// marques de citation, un lien gardant son texte ; le Markdown en ligne reste, pour être rendu.
    static func lignesCarte(_ e: String, max: Int = 14) -> String {
        var sortie: [String] = []
        var dansCode = false, dansPrompt = false
        for brute in e.components(separatedBy: "\n") {
            let nue = brute.trimmingCharacters(in: .whitespaces)
            if nue.hasPrefix("```") || nue.hasPrefix("~~~") {
                // Un prompt est du texte : ses lignes se mettent en page, sans clôtures.
                if dansPrompt { dansPrompt = false; continue }
                if !dansCode, ["prompt", "prompts", "llm", "system-prompt"].contains(ColorationExtrait.langage(cloture: nue) ?? "") {
                    dansPrompt = true; continue
                }
                dansCode.toggle(); sortie.append(nue); continue
            }
            if dansCode { sortie.append(brute); continue }
            var l = brute
            for (motif, par) in [(#"\[!\[[^\]\n]*\]\([^)\n]*\)\]\([^)\n]*\)"#, ""),
                                 (#"!\[[^\]\n]*\](\([^)\n]*\)|\[[^\]\n]*\])"#, ""),
                                 (#"\[([^\]\n]+)\](\([^)\n]*\)|\[[^\]\n]*\])"#, "$1"),
                                 (#"^\s*(>\s?)+"#, "")] {
                l = l.replacingOccurrences(of: motif, with: par, options: .regularExpression)
            }
            // Le retrait d'origine (une liste imbriquée), pas l'espace laissée par une image retirée.
            let retrait = String(brute.prefix { $0 == " " || $0 == "\t" })
            guard let propre = ligneRendue(l.trimmingCharacters(in: .whitespaces)) else { continue }
            sortie.append(retrait + propre)
            if sortie.count >= max { break }
        }
        // Un bloc coupé en route se referme.
        if dansCode { sortie.append("```") }
        return sortie.joined(separator: "\n")
    }

    /// Une ligne hors code telle que la vignette la montre : seul le Markdown en ligne reste (gras,
    /// italique, code, barré), que la carte et l'aperçu savent rendre ; les marques de bloc sont
    /// dessinées ou retirées (Patrick, 14/12/2026 : « il y a encore du code markdown non mis en
    /// page »). Nil : une ligne qui ne se montre pas (tableau, trait, commentaire).
    static func ligneRendue(_ ligne: String) -> String? {
        var l = ligne
        if l.isEmpty || l.hasPrefix("|") || l.hasPrefix("<!--") || l.hasSuffix("-->")
            || l.range(of: #"^([-*_=]\s*){3,}$|^\[[^\]]+\]:\s"#, options: .regularExpression) != nil { return nil }
        if let m = l.range(of: #"^#{1,6}\s+"#, options: .regularExpression) {
            let t = String(l[m.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: "# "))
            l = t.isEmpty ? "" : "**" + t + "**"
        } else if let m = l.range(of: #"^[-*+]\s+\[[ xX]\]\s+"#, options: .regularExpression) {
            l = (l[m].contains("[ ]") ? "☐ " : "☑ ") + l[m.upperBound...]
        } else if let m = l.range(of: #"^\[[ xX]\]\s+"#, options: .regularExpression) {
            l = (l[m].contains("[ ]") ? "☐ " : "☑ ") + l[m.upperBound...]
        } else if let m = l.range(of: #"^[-*+]\s+"#, options: .regularExpression) {
            l = "• " + l[m.upperBound...]
        }
        for (motif, par) in [(#"<[^>\n]+>"#, ""),                                   // une balise HTML
                             (#"\[\[([^\]|\n]+)\|([^\]\n]+)\]\]"#, "$2"),            // [[cible|texte]]
                             (#"\[\[([^\]\n]+)\]\]"#, "$1"),                          // [[Titre]]
                             (#"\[\^[^\]\n]+\]"#, ""),                                // un appel de note
                             (#"==([^=\n]+)=="#, "$1")] {                              // un surlignage
            l = l.replacingOccurrences(of: motif, with: par, options: .regularExpression)
        }
        l = l.trimmingCharacters(in: .whitespaces)
        return l.isEmpty ? nil : l
    }

    private static func lignesPourCarte(_ e: String) -> [String] {
        let lignes = e.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("```") && !$0.hasPrefix("~~~") }
            .map { l -> String in
                var l = l
                while let c = l.first, "#>-*+".contains(c), l.dropFirst().first == " " || c == "#" { l = String(l.dropFirst()).trimmingCharacters(in: .whitespaces) }
                return l
            }
            .compactMap { ligneRendue($0) }
        return lignes
    }
}

/// L'aperçu d'un lien du coffre à l'appui long, dans le lecteur (`MarkdownWebView`) : la carte du
/// document, comme celle que le lecteur pose pour un lien seul sur sa ligne.
struct CarteLienCoffreView: View {
    let carte: LienWeb.CarteCoffre

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let i = carte.image {
                Image(uiImage: i).resizable().scaledToFill()
                    .frame(width: 340, height: 190).clipped()
            } else {
                // Sans image, la vignette d'accueil : le document sur papier, son Markdown rendu.
                PapierDocument(titre: carte.titre, extrait: carte.lignes, police: 11, lisible: true)
                    .frame(width: 340, height: 190)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(carte.titre).font(.headline).lineLimit(2)
                Text(carte.site).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                if carte.image != nil, !carte.corps.isEmpty {
                    Text(ApercuDocument.texteExtrait(carte.corps, police: 14))
                        .foregroundStyle(.secondary).lineLimit(5)
                }
            }
            .padding(14)
        }
        .frame(width: 340, alignment: .leading)
        .background(Color(.systemBackground))
    }

    /// Sa hauteur, pour l'aperçu du menu.
    static func hauteur(_ c: LienWeb.CarteCoffre) -> CGFloat {
        190 + (c.image == nil || c.corps.isEmpty ? 80 : 170)
    }
}

/// « Document du coffre… » : les documents du coffre, les plus récents d'abord, une recherche dans
/// leurs noms et dossiers ; le choix rend son lien md Viewer.
struct ChoisirDocumentCoffreView: View {
    var choisir: (String) -> Void
    @Environment(\.dismiss) private var fermer
    @State private var cherche = ""

    private struct Element: Identifiable {
        let id: String
        let titre: String
        let dossier: String
        let date: Date
        let lien: String
    }

    /// Les pensées ont leur propre choix (« Pensée… ») : elles ne sont pas des documents.
    private var tous: [Element] {
        let noms = PenseesStore.partage.noms
        if ModeCoffre.courant == .client {
            // Appareil relié : les documents du Mac, tels que la recherche du coffre les connaît.
            return RechercheCoffre.partage.documents.values.filter { $0.source == .coffre && !FichiersPensees.estPensee($0.id, noms: noms) }.map { f in
                let chemin = String(f.id.dropFirst("coffre:".count).drop(while: { $0 == "/" }))
                return Element(id: f.id, titre: f.titre, dossier: (chemin as NSString).deletingLastPathComponent,
                               date: f.modifie, lien: RessourcesMCPCoffre.uriDocument(chemin.precomposedStringWithCanonicalMapping))
            }.sorted { $0.date > $1.date }
        }
        return VaultStore.partage.reports.filter { !FichiersPensees.estPensee($0.id, noms: noms) }.map { r in
            // Le chemin en forme composée : « é » et non « e » + accent, que le disque rend parfois.
            Element(id: r.id, titre: LiensCoffre.sansExtension(r.name), dossier: r.subfolder, date: r.modified,
                    lien: RessourcesMCPCoffre.uriDocument(LiensCoffre.chemin(r).precomposedStringWithCanonicalMapping))
        }.sorted { $0.date > $1.date }
    }

    private var trouves: [Element] {
        let c = LiensCoffre.plier(cherche)
        let t = tous
        guard !c.isEmpty else { return Array(t.prefix(200)) }
        return Array(t.filter { LiensCoffre.plier($0.titre).contains(c) || LiensCoffre.plier($0.dossier).contains(c) }.prefix(200))
    }

    var body: some View {
        NavigationStack {
            List(trouves) { e in
                Button {
                    choisir(e.lien)
                    fermer()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.titre).lineLimit(2)
                        Text((e.dossier.isEmpty ? "" : e.dossier + " · ") + e.date.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .tint(.primary)
            }
            .overlay {
                if trouves.isEmpty { ContentUnavailableView.search(text: cherche) }
            }
            .searchable(text: $cherche, placement: .navigationBarDrawer(displayMode: .always))
            .navigationTitle(tr("Document du coffre"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Annuler")) { fermer() } }
            }
        }
    }
}

/// La feuille « Lien internet » : l'adresse (tapée ou collée), puis, la page lue, son titre, sa
/// vignette et son résumé, chacun en option.
struct InsererLienWebView: View {
    /// 1.7 : « Insérer › Pensée… » — la feuille s'ouvre sur le choix d'une pensée.
    var pensee = false
    var inserer: (LienWebChoisi) -> Void
    @Environment(\.dismiss) private var fermer

    // Harnais (1.7) : OKIA_LIEN_WEB=<adresse> — le simulateur ne tape pas.
    @State private var adresse = ProcessInfo.processInfo.environment["OKIA_LIEN_WEB"] ?? "https://"
    @State private var page: PageWeb?
    @State private var lue: URL?
    @State private var enLecture = false
    @State private var erreur: String?
    @State private var titre = ""
    @State private var resume = ""
    @State private var avecVignette = true
    @State private var avecResume = true
    @State private var avecIcone = true
    /// Une vidéo ou un épisode de podcast (1.7) : ce que son service en dit.
    @State private var media: MediaLien?
    @State private var avecAudio = true
    @State private var iaPermise = false
    @State private var resumeEnCours = false
    /// « Document du coffre… » (1.7).
    @State private var choixCoffre = false
    /// « Pensée… » (1.7).
    @State private var choixPensee = false

    private var url: URL? {
        let t = adresse.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let u = URL(string: t) else { return nil }
        if LienWeb.estLienCoffre(u) { return u }
        guard let s = u.scheme?.lowercased(), ["http", "https"].contains(s),
              let h = u.host, h.contains(".") else { return nil }
        return u
    }

    private var duCoffre: Bool { url.map(LienWeb.estLienCoffre) ?? false }
    /// Une pensée du coffre : sa carte a son post-it en vignette.
    private var estPensee: Bool {
        guard let u = url, LienWeb.estLienCoffre(u) else { return false }
        return FichiersPensees.estPensee(LienWeb.cheminCoffre(u), noms: PenseesStore.partage.noms)
    }

    private var image: URL? { page?.image.flatMap { URL(string: $0) } }
    /// L'icône que la page déclare (la plus grande), sinon `/favicon.ico` à la racine du site.
    private var icone: URL? { lue.flatMap { LienWeb.icone(page, adresse: $0) } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("https://", text: $adresse)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.go)
                        PasteButton(payloadType: String.self) { textes in
                            guard let t = textes.first?.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
                            DispatchQueue.main.async { adresse = t }
                        }
                        .labelStyle(.iconOnly)
                        .buttonBorderShape(.capsule)
                    }
                    Button { choixCoffre = true } label: {
                        Label(tr("Document du coffre…"), systemImage: "doc.text.magnifyingglass")
                    }
                    Button { choixPensee = true } label: {
                        Label(tr("Pensée…"), systemImage: "note.text")
                    }
                    if enLecture {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(tr("Lecture de la page…")).foregroundStyle(.secondary)
                        }
                    }
                    if let erreur {
                        Text(erreur).font(.footnote).foregroundStyle(.secondary)
                    }
                } footer: {
                    Text(estPensee
                         ? tr("md Viewer prend la première ligne de la pensée, son post-it en vignette et la suite ; la carte l’ouvre dans md Viewer.")
                         : duCoffre
                         ? tr("md Viewer prend le titre du document, sa vignette et ses premières lignes ; le lien l’ouvre dans md Viewer.")
                         : tr("md Viewer lit la page pour en prendre le titre, l’image et la description."))
                }

                if page != nil, let media {
                    Section {
                        Label(Self.genre(media) + " · " + media.service, systemImage: Self.symbole(media))
                        if media.audio != nil {
                            Toggle(media.extrait ? tr("Extrait audio dans la carte") : tr("Lecteur audio dans la carte"),
                                   isOn: $avecAudio)
                        }
                    } footer: {
                        if media.audio != nil {
                            Text(media.extrait
                                 ? tr("Trente secondes du titre, servies par Apple, s’écoutent dans le document.")
                                 : tr("L’épisode s’écoute dans le document ; le fichier reste chez son éditeur."))
                        }
                    }
                }
                if page != nil {
                    Section(tr("Titre")) {
                        TextField(tr("Titre"), text: $titre, axis: .vertical)
                        // Le site, avec son icône si elle est choisie : ce que la carte montre sous le titre.
                        HStack(spacing: 8) {
                            if avecIcone, let icone {
                                AsyncImage(url: icone) { $0.resizable().scaledToFit() } placeholder: { Color.clear }
                                    .frame(width: 18, height: 18)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                            }
                            Text(LienWeb.site(page, adresse: lue ?? url ?? URL(string: "https://")!))
                                .foregroundStyle(.secondary)
                        }
                    }
                    if !duCoffre {
                        Section {
                            Toggle(tr("Favicon du site"), isOn: $avecIcone).disabled(icone == nil)
                        }
                    }
                    Section {
                        Toggle(tr("Vignette"), isOn: $avecVignette).disabled(image == nil)
                        if avecVignette, let image {
                            AsyncImage(url: image) { i in
                                i.resizable().aspectRatio(contentMode: .fit)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            } placeholder: {
                                ProgressView()
                            }
                            .frame(maxWidth: .infinity, maxHeight: 160)
                        }
                    } footer: {
                        if image == nil { Text(duCoffre ? tr("Ce document n’a pas d’image.") : tr("Cette page ne propose pas d’image.")) }
                    }
                    Section {
                        Toggle(duCoffre ? tr("Premières lignes") : tr("Résumé du site"), isOn: $avecResume)
                        if avecResume {
                            TextField(tr("Résumé"), text: $resume, axis: .vertical)
                                .lineLimit(3...10)
                            if iaPermise, !duCoffre {
                                Button { Task { await resumerIA() } } label: {
                                    HStack {
                                        Label(tr("Résumer avec Apple Intelligence"), systemImage: "wand.and.stars")
                                        if resumeEnCours { Spacer(); ProgressView() }
                                    }
                                }
                                .disabled(resumeEnCours)
                            }
                        }
                    } footer: {
                        if !duCoffre {
                            Text(tr("Le résumé est la description que le site donne de sa page ; vous pouvez le modifier."))
                        }
                    }
                }
            }
            .navigationTitle(estPensee || (pensee && url == nil) ? tr("Pensée") : duCoffre ? tr("Document du coffre") : tr("Lien internet"))
            .onAppear { if pensee && url == nil { choixPensee = true } }
            .sheet(isPresented: $choixCoffre) {
                ChoisirDocumentCoffreView { adresse = $0 }
            }
            .sheet(isPresented: $choixPensee) {
                ChoisirPenseeView { adresse = FichiersPensees.lien($0) }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Annuler")) { fermer() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Insérer")) { choisir() }.disabled(url == nil)
                }
            }
            // La page se lit d'elle-même, une fois l'adresse posée (tapée ou collée).
            .task(id: adresse) {
                guard let u = url, u != lue else { return }
                try? await Task.sleep(nanoseconds: 700_000_000)
                guard !Task.isCancelled else { return }
                await lire(u)
            }
            .task {
                guard MoteurRedaction.disponible else { return }
                iaPermise = await AchatAnalytic.partage.accesSur()
            }
        }
        .presentationDetents([.large])
    }

    private func lire(_ u: URL) async {
        enLecture = true
        erreur = nil
        defer { enLecture = false }
        do {
            let (p, m) = try await LienWeb.lire(u)
            guard url == u else { return }
            montrer(p, de: u, media: m)
        } catch {
            guard url == u else { return }
            lue = u
            page = nil
            media = nil
            erreur = error.localizedDescription + " " + tr("Le lien sera inséré seul.")
        }
    }

    private static func genre(_ m: MediaLien) -> String { LienWeb.genre(m) }

    private static func symbole(_ m: MediaLien) -> String {
        switch m.genre {
        case .video: "play.rectangle"; case .podcast: "headphones"; case .publication: "text.bubble"; case .musique: "music.note"
        }
    }

    private func montrer(_ p: PageWeb, de u: URL, media m: MediaLien?) {
        lue = u
        page = p
        media = m
        avecAudio = m?.audio != nil
        titre = LienWeb.titre(p, adresse: u)
        resume = LienWeb.resume(p, media: m)
        avecVignette = p.image != nil
        avecResume = !resume.isEmpty
    }

    /// Le résumé par Apple Intelligence (option Analytic), à partir du texte de la page.
    private func resumerIA() async {
        guard let p = page else { return }
        resumeEnCours = true
        defer { resumeEnCours = false }
        let texte = (p.blocs ?? []).filter { $0.t != "img" }.map(\.x).joined(separator: "\n\n")
        let langue = Localization.shared.code
        if let r = await FichePageWeb.resumer(texte, langue: langue, langueArticle: String((p.langue ?? langue).prefix(2))) {
            resume = r
        } else {
            erreur = tr("Apple Intelligence n’a pas pu résumer cette page.")
        }
    }

    private func choisir() {
        guard let u = url else { return }
        let lu = page != nil && lue == u
        let t = titre.trimmingCharacters(in: .whitespacesAndNewlines)
        let r = resume.trimmingCharacters(in: .whitespacesAndNewlines)
        inserer(LienWebChoisi(adresse: u,
                              titre: lu && !t.isEmpty ? t : LienWeb.site(nil, adresse: u),
                              site: LienWeb.site(lu ? page : nil, adresse: u),
                              vignette: lu && avecVignette ? image : nil,
                              resume: lu && avecResume && !r.isEmpty ? r : nil,
                              icone: lu && avecIcone ? icone : nil,
                              audio: lu && avecAudio ? media?.audio : nil,
                              extrait: media?.extrait ?? false))
        fermer()
    }
}
