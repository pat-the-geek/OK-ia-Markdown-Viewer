import BackgroundTasks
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
/// ajouté dans le coffre », pas du dernier rapport fornews) : le document le plus récent selon sa
/// date à lui — celle de son en-tête, sinon de son nom, sinon de sa modification —, le premier de
/// l'accueil. Une annotation qui réécrit un ancien document ne le fait pas passer devant.
@MainActor
enum WidgetDocuments {
    private static var tache: Task<Void, Never>?
    private static let cleConnus = "okia.widget.documentsConnus"
    private static let cleDernier = "okia.widget.dernierAjoute"

    /// Demande une mise à jour : regroupées, les demandes rapprochées n'en font qu'une.
    static func publier() {
        #if DEBUG
        if ModeDemo.widgetsIntouchables { return }
        #endif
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
        let store = RecentFilesStore.partage
        for item in store.items.filter({ !(store.cheminNote($0).map { FichiersPensees.estFichierPensee($0.path) } ?? false) }).prefix(5) {
            if let d = await recent(item, images: &images) { recents.append(d) }
        }
        ranger(garder: images)
        let i = InstantaneDocuments(maj: Date(), dernierAjoute: dernier, recents: recents)
        if i.ecrire() {
            WidgetCenter.shared.reloadTimelines(ofKind: "DernierAjoute")
            WidgetCenter.shared.reloadTimelines(ofKind: "DocumentsRecents")
        }
        // 1.7 : le widget « Document », aux mêmes moments.
        await DocumentsEpingles.mettreAJour()
    }

    // MARK: Le dernier document ajouté

    private static func dernierAjoute(images: inout Set<String>) async -> InstantaneDocuments.Document? {
        let client = ModeCoffre.courant == .client
        let vault = VaultStore.partage
        let recherche = RechercheCoffre.partage
        // Les documents du coffre : chemin depuis la racine, date du document et de modification.
        let liste: [(chemin: String, date: Date, modifie: Date, rapport: VaultReport?)]
        if client {
            liste = recherche.documents.compactMap { id, fiche in
                guard id.hasPrefix("coffre:") else { return nil }
                let c = String(id.dropFirst("coffre:".count))
                return (c.hasPrefix("/") ? String(c.dropFirst()) : c, fiche.date, fiche.modifie, nil)
            }
        } else {
            guard vault.hasFolder else { oublierCoffre(); return nil }
            liste = vault.reports.map { r in
                (r.subfolder.isEmpty ? r.name : r.subfolder + "/" + r.name, recherche.dateDuRapport(r), r.modified, r)
            }
        }
        // Une liste vide ou en cours de lecture (un partage réseau qui tarde) ne dit rien : on garde
        // ce qu'on savait.
        if liste.isEmpty || (!client && (vault.enLecture || vault.injoignable)) {
            return InstantaneDocuments.lire()?.dernierAjoute
        }
        // Le plus récent selon sa date à lui, comme l'accueil le range (Patrick, 9/12/2026 : le widget
        // ne donnait pas le dernier). Avant le build 273, l'app retenait les noms déjà vus et prenait
        // le plus récemment modifié des noms nouveaux : un renommage (« Sans titre » → son titre), une
        // liste du Mac reçue en plusieurs fois ou des annotations réécrites désignaient un document
        // ancien.
        // Une pensée n'est pas un document : elle a son mur, pas les widgets des documents (Patrick,
        // 15/12/2026 : « je les vois dans le widget du Mac alors qu'il ne faudrait pas »).
        var candidats = liste.filter { !FichiersPensees.estFichierPensee($0.chemin) }
        if candidats.isEmpty { return InstantaneDocuments.lire()?.dernierAjoute }
        if !client, let racine = await vault.racinePourVignettes() {
            candidats = await Self.datesDesEntetes(candidats, racine: racine, connus: Set(recherche.documents.keys))
        }
        guard let doc = candidats.max(by: { ($0.date, $0.modifie) < ($1.date, $1.modifie) }) else { return nil }
        let dernier = doc.chemin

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
        return document(apercu, nom: nom, date: doc.date, lien: lien, page: page, images: &images)
    }

    /// La date de l'en-tête (`date:`) des documents que l'index n'a pas lus — sans l'option
    /// Analytic, il n'y a pas d'index : sans elle, un ancien document réécrit (une annotation) passait
    /// devant le dernier arrivé. Seuls les plus récents sont lus : un en-tête ne fait que reculer une
    /// date, jamais l'avancer au-delà du jour de la modification.
    nonisolated private static func datesDesEntetes(
        _ liste: [(chemin: String, date: Date, modifie: Date, rapport: VaultReport?)],
        racine: URL, connus: Set<String>
    ) async -> [(chemin: String, date: Date, modifie: Date, rapport: VaultReport?)] {
        await Task.detached {
            var l = liste.sorted { ($0.date, $0.modifie) > ($1.date, $1.modifie) }
            let acces = racine.startAccessingSecurityScopedResource()
            defer { if acces { racine.stopAccessingSecurityScopedResource() } }
            for i in l.indices.prefix(40) {
                guard let r = l[i].rapport, !connus.contains("coffre:" + r.id), r.downloaded,
                      let h = FileHandle(forReadingAtPath: r.url(dans: racine).path) else { continue }
                let debut = (try? h.read(upToCount: 4096)) ?? nil
                try? h.close()
                guard let debut, let entete = RechercheCoffre.dateEntete(String(decoding: debut, as: UTF8.self))
                else { continue }
                l[i].date = RechercheCoffre.dateDuDocument(entete: entete, nom: r.name, modifie: r.modified)
            }
            return l
        }.value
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
        // 1.7 : un extrait avec du code ou un prompt garde ses lignes et ses clôtures (« ```swift ») :
        // le widget les colore (`ColorationExtrait`). Sinon, du texte simple d'un seul tenant.
        var extrait = a.extrait.contains("```") ? a.extrait
            : a.extrait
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

// MARK: - Le widget « Document » (1.7)

extension DocumentsEpingles {
    /// La liste des documents pour le choix, puis la page de chaque document choisi dans un widget,
    /// rendue à sa taille ; une page déjà rendue pour cette version du document ne se refait pas.
    @MainActor private static var occupe = false
    @MainActor private static var encore = false

    /// Une mise à jour à la fois ; demandée pendant une autre, elle la suit.
    @MainActor
    static func mettreAJour() async {
        if occupe { encore = true; return }
        occupe = true
        defer { occupe = false }
        repeat {
            encore = false
            await mettreAJourUneFois()
        } while encore
    }

    @MainActor
    private static func mettreAJourUneFois() async {
        let client = ModeCoffre.courant == .client
        let vault = VaultStore.partage
        let recherche = RechercheCoffre.partage
        // 1. La liste, les plus récents d'abord. Une liste vide ou en cours de lecture ne remplace
        //    pas la précédente.
        var entrees: [Liste.Entree] = []
        if client {
            for (id, fiche) in recherche.documents where id.hasPrefix("coffre:") {
                var c = String(id.dropFirst("coffre:".count))
                if c.hasPrefix("/") { c.removeFirst() }
                entrees.append(.init(chemin: c, titre: ((c as NSString).lastPathComponent as NSString).deletingPathExtension,
                                     dossier: (c as NSString).deletingLastPathComponent, date: fiche.date))
            }
        } else if vault.hasFolder, !vault.enLecture, !vault.injoignable {
            for r in vault.reports {
                let c = r.subfolder.isEmpty ? r.name : r.subfolder + "/" + r.name
                entrees.append(.init(chemin: c, titre: (r.name as NSString).deletingPathExtension,
                                     dossier: r.subfolder, date: recherche.dateDuRapport(r)))
            }
        }
        if !entrees.isEmpty {
            entrees.sort { $0.date > $1.date }
            ecrire(Liste(maj: Date(), documents: Array(entrees.prefix(5000))), fichierListe)
        }

        // 2. Les documents choisis dans les widgets posés, et la taille de chacun.
        guard let infos = try? await WidgetCenter.shared.currentConfigurations() else { return }
        var voulus: [(chemin: String, titre: String, taille: Taille)] = []
        for info in infos where info.kind == kind {
            guard let d = info.widgetConfigurationIntent(of: ChoisirDocumentWidget.self)?.document else { continue }
            voulus.append((d.id, d.titre, info.family == .systemExtraLarge ? .tresGrand : .grand))
        }
        var pages = lirePages()
        let avant = pages
        let gardees = Set(voulus.map { cle($0.chemin, $0.taille) })
        for (cle, p) in pages where !gardees.contains(cle) {
            pages[cle] = nil
            if let u = dossierPages?.appendingPathComponent(p.image) { try? FileManager.default.removeItem(at: u) }
        }
        for v in voulus {
            guard let (url, portee, modifie) = await fichier(v.chemin, client: client) else { continue }
            let k = cle(v.chemin, v.taille)
            if let p = pages[k], p.modifie == modifie, let u = dossierPages?.appendingPathComponent(p.image),
               FileManager.default.fileExists(atPath: u.path) { continue }
            let acces = portee.startAccessingSecurityScopedResource()
            let octets = try? Data(contentsOf: url, options: .mappedIfSafe)
            if acces { portee.stopAccessingSecurityScopedResource() }
            guard let octets else { continue }
            let part = octets.prefix(512 * 1024)
            let texte = String(data: part, encoding: .utf8) ?? String(decoding: part, as: UTF8.self)
            guard let image = await RenduPage.image(texte: texte, nom: url.lastPathComponent,
                                                    largeur: v.taille.pixels, page: v.taille.page),
                  let jpeg = image.jpegData(compressionQuality: 0.82),
                  let dossier = dossierPages else { continue }
            try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
            // Un nom par version : le widget ne garde pas en mémoire une image d'avant.
            // Au millième (1.7) : deux versions dans la même seconde ont deux noms.
            let nom = k + "-" + String(Int(modifie.timeIntervalSince1970 * 1000)) + ".jpg"
            guard (try? jpeg.write(to: dossier.appendingPathComponent(nom), options: .atomic)) != nil else { continue }
            if let ancienne = pages[k]?.image, ancienne != nom { try? FileManager.default.removeItem(at: dossier.appendingPathComponent(ancienne)) }
            pages[k] = Page(image: nom, titre: v.titre, modifie: modifie)
        }
        if pages != avant {
            ecrire(pages, fichierPages)
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
        poses = voulus.count
    }

    // MARK: Le rafraîchissement (Patrick, 13/12/2026 : « rafraîchir le contenu assez souvent »)

    /// Le nombre de widgets « Document » posés, à la dernière mise à jour : sans eux, rien ne se
    /// relit ni ne se réveille.
    @MainActor private static var poses: Int {
        get { UserDefaults.standard.integer(forKey: "okia.widget.documentsPoses") }
        set { UserDefaults.standard.set(newValue, forKey: "okia.widget.documentsPoses") }
    }

    /// Relit le coffre — il ne suit pas ses fichiers, il se relit sur un évènement —, puis refait les
    /// pages des documents changés. Un document modifié ailleurs (iCloud, un autre appareil, un
    /// assistant) arrive ainsi dans le widget.
    @MainActor
    static func rafraichir() async {
        if ModeCoffre.courant == .client {
            await ClientMac.partage.synchroniser()
        } else {
            await VaultStore.partage.rafraichirEnArrierePlan()
        }
        await mettreAJour()
    }

    @MainActor private static var suivi: Task<Void, Never>?

    /// Pendant que l'app tourne (le Mac surtout, souvent ouvert toute la journée) : toutes les dix
    /// minutes, s'il y a un widget « Document ». Et au retour au premier plan.
    @MainActor
    static func demarrerSuivi() {
        guard suivi == nil else { return }
        suivi = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(600))
                if poses > 0 { await rafraichir() }
            }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification,
                                               object: nil, queue: .main) { _ in
            // Un widget choisi pendant que l'app dormait reçoit sa page dès qu'elle revient.
            Task { @MainActor in if poses > 0 { await rafraichir() } else { await mettreAJour() } }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification,
                                               object: nil, queue: .main) { _ in
            Task { @MainActor in programmerReveil() }
        }
    }

    /// iPhone et iPad, app fermée : un réveil en arrière-plan, que le système place selon l'usage
    /// (au plus tôt dans un quart d'heure).
    static let tacheFond = "ch.ok-ia.markdownviewer.widget-document"

    /// À appeler au lancement, avant la fin de `init` de l'app.
    static func enregistrerReveil() {
        #if !targetEnvironment(macCatalyst)
        BGTaskScheduler.shared.register(forTaskWithIdentifier: tacheFond, using: nil) { tache in
            let travail = Task { @MainActor in
                await rafraichir()
                programmerReveil()
                tache.setTaskCompleted(success: true)
            }
            tache.expirationHandler = { travail.cancel() }
        }
        #endif
    }

    @MainActor
    static func programmerReveil() {
        #if !targetEnvironment(macCatalyst)
        guard poses > 0 else { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: tacheFond); return }
        let r = BGAppRefreshTaskRequest(identifier: tacheFond)
        r.earliestBeginDate = Date().addingTimeInterval(15 * 60)
        try? BGTaskScheduler.shared.submit(r)
        #endif
    }

    /// Le fichier d'un document, la portée qui l'ouvre et sa date de modification. Un appareil client
    /// du Mac a seulement les documents déjà ouverts (son cache).
    @MainActor
    private static func fichier(_ chemin: String, client: Bool) async -> (URL, URL, Date)? {
        if client {
            // La version du Mac d'abord, attendue (1.7) : une copie ancienne, ou pas encore là.
            await ClientMac.partage.copieAJour("coffre:/" + chemin)
            guard let u = ClientMac.cheminCache("coffre:/" + chemin), FileManager.default.fileExists(atPath: u.path) else { return nil }
            let m = (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return (u, u, m)
        }
        let vault = VaultStore.partage
        guard let r = vault.reports.first(where: { ($0.subfolder.isEmpty ? $0.name : $0.subfolder + "/" + $0.name) == chemin }),
              r.downloaded, let racine = await vault.racinePourVignettes() else { return nil }
        return (r.url(dans: racine), racine, r.modified)
    }
}
