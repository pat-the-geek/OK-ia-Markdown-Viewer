import Foundation
import CryptoKit
import UIKit

// 1.6 — Le suivi de l'analyse du coffre (spécification « md Viewer MCP, suivi et déclenchement de
// l'analyse du coffre », 29/11/2026) : un manifeste document par document (empreinte, heure,
// version de l'analyseur), ce qui reste à faire, l'état de l'analyse, les analyses lancées par
// l'app, par les modes automatiques ou par un assistant (MCP), et leur arrêt.

/// Les dates des analyses du coffre, leur durée, la dernière erreur : à côté de l'index.
struct SuiviCoffre: Codable {
    var derniereComplete: Date?
    var dernierePartielle: Date?
    var duree: Double?
    var secondesParDocument: Double?
    var erreur: String?
    var erreurLe: Date?
    /// La dernière analyse de tout le coffre lancée par un assistant : une par heure au plus.
    var dernierToutAssistant: Date?

    static var fichier: URL {
        let dossier = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                     appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        #if DEBUG
        if let demo = ModeDemo.dossier { return demo.appendingPathComponent("Analytic/coffre-suivi.json") }
        #endif
        return dossier.appendingPathComponent("Analytic/coffre-suivi.json")
    }

    static func lire() -> SuiviCoffre {
        (try? Data(contentsOf: fichier)).flatMap { try? JSONDecoder().decode(SuiviCoffre.self, from: $0) } ?? SuiviCoffre()
    }

    func ecrire() {
        try? FileManager.default.createDirectory(at: Self.fichier.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(self) { try? d.write(to: Self.fichier, options: .atomic) }
    }
}

/// Pourquoi un document est à analyser, ou à retirer de l'index.
enum RaisonAnalyse: String, Sendable {
    case nouveau
    case modifie = "modifié"
    case version
    case retire = "retiré"
}

struct DocumentEnAttente: Sendable {
    let id: String
    let raison: RaisonAnalyse
}

/// Ce qui reste à faire : les documents à analyser, ceux à retirer, ce qui est déjà fait.
struct BilanAnalyse: Sendable {
    var enAttente: [DocumentEnAttente] = []
    var retires: [DocumentEnAttente] = []
    var analyses = 0
    var nonTelecharges = 0
    /// Les documents que l'analyse couvre (le coffre et les documents analysés), et ceux hors du
    /// coffre (importés, fiches de pages web).
    var perimetre = 0
    var horsCoffre = 0
    var racineManquante = false
}

/// Une analyse lancée : par l'app, par un mode automatique ou par un assistant.
struct TravailAnalyse: Identifiable, Equatable {
    enum Etat: String { case enCours = "en_cours", terminee = "terminée", annulee = "annulée", erreur = "en_erreur" }
    enum Origine: String { case app, automatique, assistant }
    let id: String
    let portee: String
    let origine: Origine
    let debut: Date
    var fin: Date?
    var fait = 0
    var total = 0
    var etat: Etat = .enCours
    var ajoutees = 0
    var modifiees = 0
    var retirees = 0
    var erreur: String?
}

enum PorteeAnalyse {
    case enAttente, tout
    /// Des documents précis (un chemin, un dossier), relus même s'ils sont à jour.
    case documents(Set<String>, nom: String)

    var nom: String {
        switch self {
        case .enAttente: return "pending"
        case .tout: return "all"
        case .documents(_, let nom): return nom
        }
    }
}

/// Le réglage « Mise à jour de l'analyse » : manuelle, à l'ouverture, en continu.
enum ModeAnalyse: String, CaseIterable, Identifiable {
    case manuelle, ouverture, continu
    static let cle = "okia.analyseCoffre.mode"
    var id: String { rawValue }
    static var courant: ModeAnalyse { ModeAnalyse(rawValue: UserDefaults.standard.string(forKey: cle) ?? "") ?? .manuelle }
    /// Le nom que l'on lit dans le bloc `analysis` du serveur MCP.
    var nomMCP: String {
        switch self {
        case .manuelle: return "manuelle"
        case .ouverture: return "à_l_ouverture"
        case .continu: return "en_continu"
        }
    }
    var libelle: String {
        switch self {
        case .manuelle: return tr("Manuelle")
        case .ouverture: return tr("À l’ouverture")
        case .continu: return tr("En continu")
        }
    }
}

extension AnalyseCoffre {

    /// La version de l'analyseur : « 3 » depuis les lieux des cartes réduits à leur nom
    /// (11/11/2026, l'index `coffre-v3`). Un document analysé par une version plus ancienne est
    /// à relire.
    nonisolated static let versionAnalyseur = 3

    /// L'interrupteur « Autoriser un assistant à lancer l'analyse », coupé par défaut.
    static let cleAutorisationAssistant = "okia.analyseCoffre.assistant"
    static var assistantAutorise: Bool { UserDefaults.standard.bool(forKey: cleAutorisationAssistant) }

    // MARK: - L'empreinte

    /// SHA-256 du texte analysé : le Markdown sans le bloc des annotations ni les définitions
    /// d'images (`[img3]: data:…`). Un fichier touché sans changer (une synchronisation iCloud qui
    /// change la date) garde son empreinte.
    nonisolated static func empreinte(_ brut: String) -> String {
        empreinteDuMarkdown(markdownAnalyse(brut))
    }

    /// Le texte que l'analyse lit et dont elle prend l'empreinte : le Markdown sans le bloc des
    /// annotations ni les définitions d'images. 1.6 : la base locale le garde (`BaseCoffre`).
    nonisolated static func markdownAnalyse(_ brut: String) -> String {
        sansDefinitionsImages(AnnotationsIntegrees.sans(brut))
    }

    nonisolated static func empreinteDuMarkdown(_ texte: String) -> String {
        SHA256.hash(data: Data(texte.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    nonisolated static func sansDefinitionsImages(_ t: String) -> String {
        guard t.contains("data:") else { return t }
        return t.split(separator: "\n", omittingEmptySubsequences: false).filter { ligne in
            let l = ligne.drop(while: { $0 == " " })
            guard ligne.count - l.count <= 3, l.hasPrefix("["), let fin = l.firstIndex(of: "]"),
                  l[l.index(after: fin)...].hasPrefix(":") else { return true }
            let reste = l[l.index(fin, offsetBy: 2)...].drop(while: { $0 == " " || $0 == "\t" })
            return !(reste.hasPrefix("data:") || reste.hasPrefix("<data:"))
        }.joined(separator: "\n")
    }

    /// L'identifiant d'un document dans la base locale : celui de la recherche (`RechercheCoffre`).
    nonisolated static func cleBase(_ s: Source) -> String {
        s.duCoffre ? "coffre:" + s.id : s.id
    }

    /// Le chemin d'un document de l'index, tel que le serveur MCP le montre.
    nonisolated static func chemin(_ id: String) -> String {
        id.hasPrefix("analyse:") ? id : (id.hasPrefix("/") ? String(id.dropFirst()) : id)
    }

    // MARK: - Les documents

    /// Les documents à analyser (téléchargés), ceux qui existent sans être lisibles ici (encore dans
    /// iCloud : ni à analyser, ni à retirer), et si la racine du coffre manque.
    ///
    /// 1.6 : un document libéré dans iCloud sous son vrai nom s'analyse depuis la base locale si
    /// elle l'a lu à cette date (jamais en le rapatriant) ; sinon il attend, comme l'étiquette
    /// « .nom.icloud ».
    func sourcesDuCoffre(_ vault: VaultStore) async -> (sources: [Source], absents: Set<String>, racineManquante: Bool) {
        let rapports = vault.reports
        let racine = vault.resolveFolder()
        let nuage = rapports.filter { $0.downloaded && $0.enNuage == true }
        let dansLaBase: Set<String> = nuage.isEmpty ? [] : await Task.detached(priority: .utility) { () -> Set<String> in
            let connus = BaseCoffre.partage.empreintes()
            return Set(nuage.filter { r in
                connus["coffre:" + r.id].map { abs($0.modifie.timeIntervalSince(r.modified)) < 1 } ?? false
            }.map(\.id))
        }.value
        let lisibles = rapports.filter { $0.downloaded && ($0.enNuage != true || dansLaBase.contains($0.id)) }
        let duCoffre: [Source] = racine.map { racine in
            lisibles.map { r in
                Source(id: r.id, nom: (r.name as NSString).deletingPathExtension,
                       date: Self.dateDuNom(r.name) ?? r.modified, modifie: r.modified,
                       url: r.url(dans: racine), duCoffre: true)
            }
        } ?? []
        let lus = Set(lisibles.map(\.id))
        let absents = Set(rapports.filter { !lus.contains($0.id) }.map(\.id))
        let analyses = await Self.documentsAnalyses()
        return (duCoffre + analyses, absents, vault.hasFolder && racine == nil)
    }

    /// Ce qui reste à faire, gardé trois secondes : une réponse MCP le demande plusieurs fois.
    func bilan(_ vault: VaultStore, frais: Bool = false) async -> BilanAnalyse {
        if !frais, let g = bilanGarde, Date().timeIntervalSince(g.le) < 3 { return g.bilan }
        // La liste du coffre d'abord, au rythme du veilleur du Mac (5 s, 60 s sur un partage
        // réseau) : un document arrivé à l'instant doit compter.
        let age = Date().timeIntervalSince(vault.derniereLecture)
        if age > (vault.reseau ? 60 : 5) { await vault.rafraichirEnArrierePlan() }
        let (sources, absents, manquante) = await sourcesDuCoffre(vault)
        var b = BilanAnalyse()
        b.racineManquante = manquante
        b.nonTelecharges = absents.count
        let presents = Set(sources.map(\.id)).union(absents)
        b.retires = index.keys.filter { !presents.contains($0) }.sorted().map { DocumentEnAttente(id: $0, raison: .retire) }
        b.enAttente = await attente(sources, vault: vault)
        // Un document modifié depuis son analyse est en attente, pas analysé : sans quoi analysés
        // + en attente dépassaient le coffre (recette MCP du 1/12/2026 : 56 + 3 pour 58).
        let attendus = Set(b.enAttente.map(\.id))
        b.analyses = index.keys.filter { presents.contains($0) && !attendus.contains($0) }.count
        b.perimetre = sources.count
        b.horsCoffre = sources.filter { !$0.duCoffre }.count
        bilanGarde = (b, Date())
        return b
    }

    /// Les documents à analyser : absents de l'index, d'une version d'analyseur plus ancienne, ou
    /// dont l'empreinte a changé. Une date de modification inchangée suffit à dire « à jour » ; une
    /// date changée fait lire le fichier, et une empreinte identique met seulement la date à jour.
    func attente(_ sources: [Source], vault: VaultStore) async -> [DocumentEnAttente] {
        let connus = index.mapValues { (modifie: $0.modifie, empreinte: $0.empreinte, version: $0.version ?? Self.versionAnalyseur) }
        let racine = vault.resolveFolder()
        let (attente, touches) = await Task.detached(priority: .utility) { () -> ([DocumentEnAttente], [String: Date]) in
            let acces = racine?.startAccessingSecurityScopedResource() ?? false
            defer { if acces { racine?.stopAccessingSecurityScopedResource() } }
            var attente: [DocumentEnAttente] = []
            var touches: [String: Date] = [:]
            // 1.6 : les empreintes que la base locale a prises à la lecture — un document touché
            // sans changer ne fait plus relire son fichier.
            var deLaBase: [String: (modifie: Date, empreinte: String)]?
            for s in sources {
                guard let c = connus[s.id] else { attente.append(.init(id: s.id, raison: .nouveau)); continue }
                if c.version < Self.versionAnalyseur { attente.append(.init(id: s.id, raison: .version)); continue }
                if abs(c.modifie.timeIntervalSince(s.modifie)) < 1 { continue }
                guard let e = c.empreinte else { attente.append(.init(id: s.id, raison: .modifie)); continue }
                if deLaBase == nil { deLaBase = BaseCoffre.partage.empreintes() }
                let actuelle: String?
                if let b = deLaBase?[Self.cleBase(s)], abs(b.modifie.timeIntervalSince(s.modifie)) < 1 {
                    actuelle = b.empreinte
                } else {
                    actuelle = (try? String(contentsOf: s.url, encoding: .utf8)).map(Self.empreinte)
                }
                if actuelle == e {
                    touches[s.id] = s.modifie
                } else {
                    attente.append(.init(id: s.id, raison: .modifie))
                }
            }
            return (attente, touches)
        }.value
        if !touches.isEmpty {
            for (id, d) in touches { index[id]?.modifie = d }
            enregistrer()
        }
        return attente
    }

    // MARK: - L'état

    /// `jamais`, `en_cours`, `à_jour`, `en_retard` ou `en_erreur`.
    func etatPublic(_ b: BilanAnalyse) -> String {
        if travail?.etat == .enCours { return "en_cours" }
        if index.isEmpty && suivi.derniereComplete == nil && suivi.dernierePartielle == nil { return "jamais" }
        if suivi.erreur != nil { return "en_erreur" }
        return b.enAttente.isEmpty && b.retires.isEmpty ? "à_jour" : "en_retard"
    }

    /// La date des résultats : la dernière analyse réussie, sinon (index d'avant la 1.6) celle de
    /// l'index lui-même.
    var resultatsDu: Date? {
        [suivi.derniereComplete, suivi.dernierePartielle].compactMap { $0 }.max()
            ?? index.values.compactMap(\.analyseLe).max()
            ?? (try? FileManager.default.attributesOfItem(atPath: fichierIndex.path)[.modificationDate]) as? Date
    }

    // MARK: - Lancer, arrêter

    /// Lance une analyse, ou rend celle qui tourne déjà (une seule à la fois : un second appel
    /// n'en lance pas d'autre).
    @discardableResult
    func lancer(_ portee: PorteeAnalyse, origine: TravailAnalyse.Origine, vault: VaultStore) -> TravailAnalyse? {
        if let t = travail, t.etat == .enCours { return t }
        // 1.6 : un appareil client reçoit l'analyse du Mac (`ClientMac`) ; il ne lit pas le disque.
        if ModeCoffre.courant == .client { return nil }
        let nouveau = TravailAnalyse(id: String(format: "%04x", Int.random(in: 0..<0x10000)), portee: portee.nom,
                                     origine: origine, debut: Date())
        travail = nouveau
        bilanGarde = nil
        tache = Task { [weak self] in
            guard let self else { return }
            let debut = Date()
            let (sources, absents, manquante) = await self.sourcesDuCoffre(vault)
            self.nonTelecharges = absents.count
            if manquante {
                self.echouer("Le coffre ne répond pas : dossier introuvable ou partage injoignable.")
                return
            }
            let presents = Set(sources.map(\.id)).union(absents)
            let avant = self.photo()
            for id in self.index.keys where !presents.contains(id) { self.index[id] = nil }
            let aLire: [Source]
            switch portee {
            case .tout: aLire = sources
            case .documents(let ids, _): aLire = sources.filter { ids.contains($0.id) }
            case .enAttente:
                let ids = Set(await self.attente(sources, vault: vault).map(\.id))
                aLire = sources.filter { ids.contains($0.id) }
            }
            self.travail?.total = aLire.count
            if !aLire.isEmpty { self.etat = .lecture(fait: 0, total: aLire.count) }
            // 1.6 : la recherche lit les fichiers et range leur Markdown dans la base locale
            // (`BaseCoffre`) ; l'analyse l'y prend. Un seul passage sur les fichiers pour les deux —
            // sur iPhone, chacun rapatriait d'iCloud. Ce que la base n'a pas à temps se lit ici.
            if !aLire.isEmpty { await RechercheCoffre.partage.aJour(secondes: 120) }
            let racine = vault.resolveFolder()
            // 1.6 : les noms suivis, dont on relève la phrase dans chaque document lu.
            let cibles = NomsSuivis.partage.cibles
            let scoped = racine?.startAccessingSecurityScopedResource() ?? false
            defer { if scoped { racine?.stopAccessingSecurityScopedResource() } }
            for (n, s) in aLire.enumerated() {
                if Task.isCancelled { break }
                let lu = await Task.detached(priority: .utility) { () -> (String, String, [String: String])? in
                    if let b = BaseCoffre.partage.pourAnalyse(Self.cleBase(s), modifie: s.modifie) {
                        return (b.markdown, b.empreinte, NomsSuivis.phrases(b.markdown, cibles: cibles))
                    }
                    guard let brut = try? String(contentsOf: s.url, encoding: .utf8) else { return nil }
                    let texte = Self.markdownAnalyse(brut)
                    return (texte, Self.empreinteDuMarkdown(texte), NomsSuivis.phrases(texte, cibles: cibles))
                }.value
                if let (texte, empreinte, phrases) = lu {
                    NomsSuivis.partage.retenir(document: s.id, phrases)
                    var d = await Self.indexer(texte, source: s)
                    d.empreinte = empreinte
                    d.analyseLe = Date()
                    d.version = Self.versionAnalyseur
                    self.index[s.id] = d
                } else {
                    self.index[s.id] = DocumentIndexe(id: s.id, nom: s.nom, date: s.date, modifie: s.modifie, langue: "fr",
                                                      entites: [], empreinte: nil, analyseLe: Date(),
                                                      version: Self.versionAnalyseur, illisible: true)
                }
                self.travail?.fait = n + 1
                self.etat = .lecture(fait: n + 1, total: aLire.count)
                // Le résultat s'affiche au fil de l'eau, et l'index se garde : un arrêt ne perd rien.
                if (n + 1) % 10 == 0 { self.rassembler(); self.enregistrer() }
            }
            let annulee = Task.isCancelled
            self.enregistrer()
            self.rassembler()
            // 1.6 : un nom suivi cité par un document nouveau, une notification.
            NomsSuivis.partage.verifier(self, vault: vault)
            // 1.6 : le widget du point de la semaine.
            WidgetCoffre.publier()
            let apres = self.photo()
            self.travail?.ajoutees = apres.keys.filter { avant[$0] == nil }.count
            self.travail?.retirees = avant.keys.filter { apres[$0] == nil }.count
            self.travail?.modifiees = apres.filter { e in avant[e.key].map { $0 != e.value } ?? false }.count
            let maintenant = Date()
            if !annulee {
                // Complète : tout le coffre relu, ou chacun de ses documents lu par cette analyse (la
                // première d'un coffre jamais analysé).
                if case .tout = portee { self.suivi.derniereComplete = maintenant }
                else if !aLire.isEmpty, aLire.count == sources.count { self.suivi.derniereComplete = maintenant }
                self.suivi.dernierePartielle = maintenant
                self.suivi.duree = maintenant.timeIntervalSince(debut)
                if !aLire.isEmpty { self.suivi.secondesParDocument = maintenant.timeIntervalSince(debut) / Double(aLire.count) }
                self.suivi.erreur = nil
                self.suivi.erreurLe = nil
            }
            self.suivi.ecrire()
            self.travail?.etat = annulee ? .annulee : .terminee
            self.travail?.fin = maintenant
            self.etat = .fini
            self.bilanGarde = nil
            if !annulee {
                CoffreExplique.mettreAJour(vault)
                // Les photos, descriptions et positions qui manquent, si Wikidata est accepté.
                self.completerFiches()
            }
        }
        return travail
    }

    /// L'arrêt demandé dans l'app : le travail passe à `annulée` ; ce qui a été lu reste dans l'index.
    func arreter() {
        guard travail?.etat == .enCours else { return }
        tache?.cancel()
    }

    private func echouer(_ message: String) {
        suivi.erreur = message
        suivi.erreurLe = Date()
        suivi.ecrire()
        travail?.etat = .erreur
        travail?.erreur = message
        travail?.fin = Date()
        etat = .fini
        bilanGarde = nil
    }

    /// Le nombre de documents de chaque entité : de quoi compter les entités ajoutées, modifiées et
    /// retirées par une analyse.
    private func photo() -> [String: Int] {
        Dictionary(entites.map { ($0.id, $0.presences.count) }, uniquingKeysWith: { a, _ in a })
    }

    // MARK: - Les modes automatiques

    /// Le coffre a changé (sa liste vient d'être lue, au lancement ou après un changement) : « à
    /// l'ouverture » analyse les documents en attente une fois par lancement ; « en continu »,
    /// trois minutes après le dernier changement, et sur iPhone et iPad seulement sur secteur.
    func surChangementDuCoffre(_ vault: VaultStore) {
        bilanGarde = nil
        if ModeCoffre.courant == .client { return }
        // Le widget suit la liste du coffre, quel que soit le réglage de l'analyse (1.6), et même
        // sans l'option (8/12/2026 : le widget est pour tous).
        if vault.hasFolder { WidgetCoffre.publier() }
        guard AchatAnalytic.partage.acces, vault.hasFolder, !vault.reports.isEmpty else { return }
        switch ModeAnalyse.courant {
        case .manuelle:
            return
        case .ouverture:
            guard !ouvertureFaite else { return }
            ouvertureFaite = true
            lancer(.enAttente, origine: .automatique, vault: vault)
        case .continu:
            continuEnAttente?.cancel()
            continuEnAttente = Task { [weak self] in
                try? await Task.sleep(for: .seconds(180))
                guard let self, !Task.isCancelled, Self.surSecteur else { return }
                self.lancer(.enAttente, origine: .automatique, vault: vault)
            }
        }
    }

    /// Sur Mac, toujours ; sur iPhone et iPad, en charge ou chargé.
    static var surSecteur: Bool {
        #if targetEnvironment(macCatalyst)
        return true
        #else
        UIDevice.current.isBatteryMonitoringEnabled = true
        return UIDevice.current.batteryState == .charging || UIDevice.current.batteryState == .full
        #endif
    }

    /// Pourquoi un assistant ne peut pas lancer l'analyse maintenant, à cause de la batterie (iPhone
    /// et iPad : sous 30 % hors secteur, ou en mode économie d'énergie) ; nil sinon.
    static var refusBatterie: String? {
        #if targetEnvironment(macCatalyst)
        return nil
        #else
        if ProcessInfo.processInfo.isLowPowerModeEnabled {
            return "L'appareil est en mode économie d'énergie : l'analyse, calculée sur l'appareil, attend qu'il en sorte."
        }
        UIDevice.current.isBatteryMonitoringEnabled = true
        let niveau = UIDevice.current.batteryLevel
        if niveau >= 0, niveau < 0.3, UIDevice.current.batteryState == .unplugged {
            return "La batterie est à \(Int((niveau * 100).rounded())) % : l'analyse, calculée sur l'appareil, attend le secteur ou plus de 30 %."
        }
        return nil
        #endif
    }

    /// Un assistant peut-il lancer l'analyse : l'interrupteur, l'option, un coffre, la batterie.
    func peutEtreLanceeParAssistant(_ vault: VaultStore) -> Bool {
        Self.assistantAutorise && AchatAnalytic.partage.acces && vault.hasFolder && Self.refusBatterie == nil
    }
}
