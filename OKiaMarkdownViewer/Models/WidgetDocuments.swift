import Foundation
import CryptoKit
import UIKit
import WidgetKit

/// 1.7 (2 bis) — Ce que l'app donne aux widgets « Dernier document ajouté » et « Documents
/// récents » (`InstantaneDocuments`) : à chaque changement de la liste du coffre et des récents, et
/// quand l'app passe en arrière-plan (là où l'on regarde l'écran d'accueil). Pour tous, comme le
/// widget du point de la semaine.
///
/// « Ajouté » se lit sur la liste du coffre (Patrick, 9/12/2026 : « le widget du dernier document
/// ajouté dans le coffre », pas du dernier rapport fornews) : l'app garde les documents qu'elle a
/// déjà vus ; un nom qu'elle n'a jamais vu est un document arrivé. Un document modifié n'en est donc
/// pas un. La première fois, faute de mémoire, le dernier document modifié en tient lieu.
@MainActor
enum WidgetDocuments {
    private static var tache: Task<Void, Never>?
    private static let cleConnus = "okia.widget.documentsConnus"
    private static let cleDernier = "okia.widget.dernierAjoute"

    /// Demande une mise à jour : regroupées, les demandes rapprochées n'en font qu'une.
    static func publier() {
        tache?.cancel()
        tache = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            await ecrire()
        }
    }

    private static func ecrire() async {
        var images: Set<String> = []
        let dernier = await dernierAjoute(images: &images)
        var recents: [InstantaneDocuments.Document] = []
        for item in RecentFilesStore.partage.items.prefix(5) {
            if let d = await recent(item, images: &images) { recents.append(d) }
        }
        ranger(garder: images)
        let i = InstantaneDocuments(maj: Date(), dernierAjoute: dernier, recents: recents)
        if i.ecrire() {
            WidgetCenter.shared.reloadTimelines(ofKind: "DernierAjoute")
            WidgetCenter.shared.reloadTimelines(ofKind: "DocumentsRecents")
        }
    }

    // MARK: Le dernier document ajouté

    private static func dernierAjoute(images: inout Set<String>) async -> InstantaneDocuments.Document? {
        let client = ModeCoffre.courant == .client
        let vault = VaultStore.partage
        // Les documents du coffre : chemin depuis la racine, et date de modification.
        let liste: [(chemin: String, modifie: Date, rapport: VaultReport?)]
        if client {
            liste = RechercheCoffre.partage.documents.compactMap { id, fiche in
                guard id.hasPrefix("coffre:") else { return nil }
                let c = String(id.dropFirst("coffre:".count))
                return (c.hasPrefix("/") ? String(c.dropFirst()) : c, fiche.modifie, nil)
            }
        } else {
            guard vault.hasFolder else { oublierCoffre(); return nil }
            liste = vault.reports.map { r in
                (r.subfolder.isEmpty ? r.name : r.subfolder + "/" + r.name, r.modified, r)
            }
        }
        // Une liste vide ou en cours de lecture (un partage réseau qui tarde) ne dit rien : on garde
        // ce qu'on savait.
        if liste.isEmpty || (!client && (vault.enLecture || vault.injoignable)) {
            return InstantaneDocuments.lire()?.dernierAjoute
        }
        let presents = Set(liste.map(\.chemin))
        let defauts = UserDefaults.standard
        var dernier = defauts.string(forKey: cleDernier)
        if let connus = defauts.stringArray(forKey: cleConnus).map(Set.init) {
            let arrives = liste.filter { !connus.contains($0.chemin) }
            if let plusRecent = arrives.max(by: { $0.modifie < $1.modifie }) { dernier = plusRecent.chemin }
        }
        // La première fois, ou le dernier ajouté supprimé depuis : le dernier modifié en tient lieu.
        if dernier == nil || !presents.contains(dernier!) {
            dernier = liste.max(by: { $0.modifie < $1.modifie })?.chemin
        }
        defauts.set(Array(presents), forKey: cleConnus)
        defauts.set(dernier, forKey: cleDernier)
        guard let dernier, let doc = liste.first(where: { $0.chemin == dernier }) else { return nil }

        let lien = "mdviewer://coffre/" + (dernier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? dernier)
        let nom = ((dernier as NSString).lastPathComponent as NSString).deletingPathExtension
        let apercu: ApercuDocument
        var page: String?
        if client {
            apercu = await ApercusDocuments.partage.apercu(id: "coffre:/" + dernier, nom: nom)
        } else if let r = doc.rapport, let racine = await vault.racinePourVignettes() {
            let url = r.url(dans: racine)
            apercu = await ApercusDocuments.partage.apercu(url, portee: racine)
            page = await pageRendue(url, portee: racine, lien: lien, modifie: doc.modifie)
        } else {
            apercu = ApercuDocument(image: nil, titre: nom, extrait: "", origine: nil)
        }
        if let page { images.insert(page) }
        return document(apercu, nom: nom, date: doc.modifie, lien: lien, page: page, images: &images)
    }

    /// La première page du document, rendue comme dans le Finder (Patrick, 9/12/2026 : « placer le
    /// thumbnail du document dans le widget du dernier document ») : le moteur de la vignette Quick
    /// Look (`RenduPage`). Rendue une fois par version du document ; un appareil client du Mac n'a
    /// pas le fichier et garde l'aperçu de l'accueil.
    private static func pageRendue(_ url: URL, portee: URL, lien: String, modifie: Date) async -> String? {
        let cle = SHA256.hash(data: Data("page|\(lien)|\(modifie.timeIntervalSince1970)".utf8))
            .prefix(10).map { String(format: "%02x", $0) }.joined()
        let nom = "page-" + cle + ".jpg"
        if let dossier = InstantaneDocuments.dossierImages,
           FileManager.default.fileExists(atPath: dossier.appendingPathComponent(nom).path) { return nom }
        let acces = portee.startAccessingSecurityScopedResource()
        let octets = try? Data(contentsOf: url, options: .mappedIfSafe)
        if acces { portee.stopAccessingSecurityScopedResource() }
        guard let octets else { return nil }
        // Le haut du document suffit : la page n'en montre que le début.
        let part = octets.prefix(256 * 1024)
        let texte = String(data: part, encoding: .utf8) ?? String(decoding: part, as: UTF8.self)
        guard let image = await RenduPage.image(texte: texte, nom: url.lastPathComponent, largeur: 360)
        else { return nil }
        return poser(image, nom: nom) ? nom : nil
    }

    private static func oublierCoffre() {
        UserDefaults.standard.removeObject(forKey: cleConnus)
        UserDefaults.standard.removeObject(forKey: cleDernier)
    }

    // MARK: Les récents

    private static func recent(_ item: RecentFile, images: inout Set<String>) async -> InstantaneDocuments.Document? {
        let nom = (item.name as NSString).deletingPathExtension
        if let adresse = item.remoteURLString {
            let code = adresse.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? adresse
            return InstantaneDocuments.Document(titre: nom, extrait: "", date: item.openedAt,
                                                lien: "mdviewer://open?url=" + code, image: nil)
        }
        let lien = "mdviewer://recent?id=" + item.id.uuidString
        guard let url = await RecentFilesStore.partage.cheminPourVignette(item) else {
            return InstantaneDocuments.Document(titre: nom, extrait: "", date: item.openedAt, lien: lien, image: nil)
        }
        let apercu = await ApercusDocuments.partage.apercu(url, portee: url)
        return document(apercu, nom: nom, date: item.openedAt, lien: lien, images: &images)
    }

    // MARK: Les vignettes

    private static func document(_ a: ApercuDocument, nom: String, date: Date, lien: String,
                                 page: String? = nil,
                                 images: inout Set<String>) -> InstantaneDocuments.Document {
        let titre = a.titre.trimmingCharacters(in: .whitespacesAndNewlines)
        var extrait = a.extrait
            .replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespaces)
        // L'extrait de l'accueil commence souvent par le titre : le widget le montre déjà.
        if !titre.isEmpty, extrait.hasPrefix(titre) {
            extrait = String(extrait.dropFirst(titre.count)).trimmingCharacters(in: .whitespaces)
        }
        var fichier = page
        if fichier == nil, let image = a.image {
            let cle = SHA256.hash(data: Data((lien + "|" + titre + "|" + extrait).utf8))
                .prefix(10).map { String(format: "%02x", $0) }.joined()
            let nomImage = cle + ".jpg"
            if poser(image, nom: nomImage) { fichier = nomImage; images.insert(nomImage) }
        }
        return InstantaneDocuments.Document(titre: titre.isEmpty ? nom : titre, extrait: extrait,
                                            date: date, lien: lien, image: fichier)
    }

    /// Une petite vignette (360 pixels de large au plus) : un widget a peu de mémoire.
    private static func poser(_ image: UIImage, nom: String) -> Bool {
        guard let dossier = InstantaneDocuments.dossierImages else { return false }
        let u = dossier.appendingPathComponent(nom)
        if FileManager.default.fileExists(atPath: u.path) { return true }
        try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        let largeur = min(360, image.size.width * image.scale)
        let taille = CGSize(width: largeur, height: largeur * image.size.height / max(image.size.width, 1))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let petite = UIGraphicsImageRenderer(size: taille, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: taille))
        }
        guard let d = petite.jpegData(compressionQuality: 0.75) else { return false }
        return (try? d.write(to: u, options: .atomic)) != nil
    }

    /// Les vignettes qu'aucun document montré n'utilise plus s'en vont.
    private static func ranger(garder: Set<String>) {
        guard let dossier = InstantaneDocuments.dossierImages,
              let noms = try? FileManager.default.contentsOfDirectory(atPath: dossier.path) else { return }
        for n in noms where !garder.contains(n) {
            try? FileManager.default.removeItem(at: dossier.appendingPathComponent(n))
        }
    }
}
