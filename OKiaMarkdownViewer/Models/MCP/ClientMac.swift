import Foundation
import Network
import Security
import UIKit

/// 1.6 — L'appareil client d'un Mac fournisseur (PLAN-FOURNISSEUR-CLIENT.md, étape 4 ; Patrick,
/// 30/11/2026 : « le client dispose aussi de sa base de données mais n'accède jamais directement à
/// une lecture de disque. Il passe par le serveur MCP »).
///
/// Le lien (l'adresse du Mac, son port, son nom ; le jeton dans le trousseau) vient du code QR que
/// montre le Mac (`mdviewer://relier`), ou se tape dans les réglages. La synchronisation remplit la
/// base locale (`BaseCoffre` : fiches et textes, aperçus) et l'index de l'analyse des entités
/// (`AnalyseCoffre`) avec ce que le Mac a déjà calculé : au lancement, au retour au premier plan,
/// puis toutes les trente secondes tant que l'app est active. Rien ne se lit sur le disque.
@MainActor
final class ClientMac: ObservableObject {
    static let partage = ClientMac()

    struct Lien: Codable, Equatable {
        var hote: String
        var port: Int
        var nomMac: String
    }

    enum Etat: Equatable {
        case inactif
        case synchro(fait: Int, total: Int)
        case aJour
        /// Le Mac ne répond pas, depuis cette heure.
        case injoignable(depuis: Date, message: String)
        /// Le Mac répond, mais son coffre ne se lit pas (il démarre, son disque est absent) : les
        /// documents déjà reçus restent.
        case coffreIndisponible
    }

    @Published private(set) var lien: Lien?
    @Published private(set) var etat: Etat = .inactif
    @Published private(set) var derniereSynchro: Date?
    /// La date et l'heure de la dernière mise à jour du coffre sur le Mac, telle que reçue.
    @Published private(set) var majSurLeMac: Date?
    /// 1.6 (build 238) : la version de md Viewer sur le Mac, « 1.6 (238) ». Nil : pas encore
    /// répondu, ou un Mac d'un build plus ancien.
    @Published private(set) var versionMac: String? = UserDefaults.standard.string(forKey: ClientMac.cleVersionMac)
    /// 1.7 : le Mac garde son coffre en lecture seule — ce qui est écrit ici attend.
    @Published private(set) var macLectureSeule = false
    /// Une synchronisation attend la réponse du Mac : l'accueil le dit, plutôt qu'un silence.
    @Published private(set) var demande = false
    /// Le téléchargement en cours des documents, pour les lire sans le Mac (`precharger`).
    @Published private(set) var telechargement: (fait: Int, total: Int)?
    /// Les documents lisibles sans le Mac (leur copie ici est à jour), sur combien.
    @Published private(set) var horsConnexion: (disponibles: Int, total: Int)?
    /// 1.7 — Les documents « gardés hors connexion » (Patrick, 15/12/2026, après le mode Avion sur le
    /// Duo) : téléchargés avant les autres, même au-delà du plafond, et jamais retirés du cache.
    @Published private(set) var gardes: Set<String> = Set(UserDefaults.standard.stringArray(forKey: ClientMac.cleGardes) ?? [])
    nonisolated static let cleGardes = "okia.client.gardesHorsConnexion"
    /// 1.7 — Les documents sans aucune copie ici : sans réseau, ils ne s'ouvrent pas. Leur carte le
    /// marque, pour le savoir avant de couper le réseau (`recompterCopies`).
    @Published private(set) var sansCopie: Set<String> = []
    /// Un lien lu dans un code QR, en attente de l'accord de l'utilisateur.
    @Published var propose: (lien: Lien, jeton: String)?

    /// 1.7 (l'Atelier d'un Mac client) : ce que le Mac qui garde le coffre permet à ses assistants,
    /// reçu à chaque synchronisation. L'Atelier d'ici s'y tient (`OutilsMCPCoffre.modificationAutorisee`).
    nonisolated static let cleAssistantsEcrivent = "okia.client.mac.assistantsEcrivent"
    nonisolated static let cleMacLectureSeule = "okia.client.mac.lectureSeule"
    private static let cleLien = "okia.client.lien"
    private static let cleEtat = "okia.client.etat"
    private static let cleMajLe = "okia.client.majLe"
    private static let cleVersionMac = "okia.client.versionMac"
    private var boucle: Task<Void, Never>?
    private var enCours = false

    private init() {
        if let d = UserDefaults.standard.data(forKey: Self.cleLien) {
            lien = try? JSONDecoder().decode(Lien.self, from: d)
        }
        let maj = UserDefaults.standard.double(forKey: Self.cleMajLe)
        if maj > 0 { majSurLeMac = Date(timeIntervalSince1970: maj) }
        #if DEBUG
        // Tests MCP (1.7, l'Atelier d'un client) : OKIA_CLIENT_LIEN=hôte:port et OKIA_CLIENT_JETON=mdva_…
        // relient ce simulateur au md Viewer d'un autre simulateur, en client.
        let env = ProcessInfo.processInfo.environment
        if let l = env["OKIA_CLIENT_LIEN"], let j = env["OKIA_CLIENT_JETON"], j.hasPrefix("mdva_"),
           let i = l.lastIndex(of: ":"), let port = Int(l[l.index(after: i)...]) {
            let essai = Lien(hote: String(l[..<i]), port: port, nomMac: "Mac d'essai")
            Self.ecrireJeton(j)
            if lien != essai {
                lien = essai
                if let d = try? JSONEncoder().encode(essai) { UserDefaults.standard.set(d, forKey: Self.cleLien) }
                UserDefaults.standard.removeObject(forKey: Self.cleEtat)
                UserDefaults.standard.removeObject(forKey: Self.cleMajLe)
            }
            UserDefaults.standard.set(ModeCoffre.client.rawValue, forKey: ModeCoffre.cle)
        }
        #endif
    }

    /// Client d'un Mac : l'option Analytic seulement (Patrick, 30/11/2026 : « le mode client
    /// serveur n'est possible qu'avec l'option payante »).
    var actif: Bool {
        AchatAnalytic.partage.acces && ModeCoffre.courant == .client && lien != nil && Self.jeton() != nil
    }

    // MARK: - Se relier

    /// `mdviewer://relier?h=<adresse>&p=<port>&j=<jeton>&n=<appareil>&m=<Mac>` : proposé, pas appliqué.
    func proposer(_ comps: URLComponents) {
        func v(_ n: String) -> String? { comps.queryItems?.first { $0.name == n }?.value }
        guard ModeCoffre.disponibles.contains(.client), AchatAnalytic.partage.acces,
              let h = v("h"), !h.isEmpty, let j = v("j"), j.hasPrefix("mdva_") else { return }
        propose = (Lien(hote: h, port: Int(v("p") ?? "") ?? Int(ServeurMCPCoffre.port), nomMac: v("m") ?? "Mac"), j)
    }

    func relier(_ l: Lien, jeton: String) {
        Self.ecrireJeton(jeton)
        lien = l
        noterVersionMac(nil)
        // Un autre Mac, peut-être un autre coffre : son espace viendra à la première réponse.
        LecturesCoffre.partage.adopterEspacesDuMac([:])
        if let d = try? JSONEncoder().encode(l) { UserDefaults.standard.set(d, forKey: Self.cleLien) }
        UserDefaults.standard.removeObject(forKey: Self.cleEtat)
        UserDefaults.standard.removeObject(forKey: Self.cleMajLe)
        majSurLeMac = nil
        UserDefaults.standard.set(ModeCoffre.client.rawValue, forKey: ModeCoffre.cle)
        ServeurMCPCoffre.partage.appliquerReglage()
        demarrer()
    }

    /// La version que le Mac vient de dire (nil : un Mac d'un build plus ancien, ou un autre Mac).
    private func noterVersionMac(_ v: String?) {
        guard v != versionMac else { return }
        versionMac = v
        UserDefaults.standard.set(v, forKey: Self.cleVersionMac)
    }

    /// Se délier : le lien et le jeton oubliés, l'appareil redevient autonome. Sa base reste ; la
    /// lecture du coffre la remettra à jour s'il en a un.
    func delier() {
        boucle?.cancel()
        boucle = nil
        Self.ecrireJeton(nil)
        lien = nil
        etat = .inactif
        UserDefaults.standard.removeObject(forKey: Self.cleLien)
        UserDefaults.standard.removeObject(forKey: Self.cleEtat)
        UserDefaults.standard.removeObject(forKey: Self.cleMajLe)
        majSurLeMac = nil
        UserDefaults.standard.set(ModeCoffre.autonome.rawValue, forKey: ModeCoffre.cle)
    }

    // MARK: - La boucle

    /// Au lancement : la synchronisation tout de suite, puis toutes les trente secondes tant que
    /// l'app est au premier plan, et au retour au premier plan.
    /// La relève : le client demande régulièrement au Mac s'il a du nouveau (Patrick, 30/11/2026 :
    /// « Le client doit régulièrement voir si le serveur a du contenu nouveau »). Toutes les vingt
    /// secondes l'app ouverte, et tout de suite quand elle revient au premier plan ou que le réseau
    /// revient. La question est légère : l'empreinte de l'état, « rien de neuf » le plus souvent.
    ///
    /// ⛔ La boucle ne s'arrête plus quand le client n'est pas (encore) actif : au lancement, l'option
    ///    pas encore vérifiée la faisait sortir pour de bon, et plus rien ne relevait le Mac jusqu'au
    ///    lancement suivant. Elle attend, et reprend dès qu'il l'est.
    func demarrer() {
        guard ModeCoffre.courant == .client else { return }
        if boucle == nil {
            boucle = Task { [weak self] in
                var derniereListe = Date.distantPast
                while !Task.isCancelled {
                    guard let self else { return }
                    if self.actif, UIApplication.shared.applicationState != .background {
                        // 1.7 : la liste du coffre toutes les 20 s ; entre-temps, un document ouvert
                        // (lecteur ou éditeur) est suivi par une question légère, au rythme de ce
                        // document — chaque seconde tant qu'un autre appareil y écrit, puis de moins
                        // en moins souvent (`RythmeSuivi`). Un Mac d'avant, sans cette question : la
                        // liste entière à ce rythme.
                        let pas: TimeInterval = self.documentLu != nil && self.macSansSuivi ? self.rythme.intervalle : 20
                        if Date().timeIntervalSince(derniereListe) >= pas {
                            await self.synchroniser()
                            derniereListe = Date()
                        } else if self.documentLu != nil {
                            await self.suivreDocumentLu()
                        }
                    }
                    let debut = Date()
                    while !Task.isCancelled {
                        let attendre = self.actif ? (self.documentLu != nil ? self.rythme.intervalle : 20) : 5
                        if Date().timeIntervalSince(debut) >= attendre { break }
                        try? await Task.sleep(for: .milliseconds(250))
                    }
                }
            }
        }
        guard !Self.observateursPoses else { return }
        Self.observateursPoses = true
        for nom in [UIApplication.willEnterForegroundNotification, UIApplication.didBecomeActiveNotification] {
            NotificationCenter.default.addObserver(forName: nom, object: nil, queue: .main) { _ in
                Task { @MainActor in await ClientMac.partage.synchroniser() }
            }
        }
        // Le réseau revient (Wi-Fi retrouvé, Tailscale reconnecté) : on relève sans attendre.
        let suivi = NWPathMonitor()
        suivi.pathUpdateHandler = { chemin in
            let reseau = chemin.status == .satisfied
            Task { @MainActor in
                guard ClientMac.partage.actif else { return }
                // Le réseau perdu (mode Avion, Wi-Fi coupé) : le Mac est injoignable dès maintenant.
                // Sans cela, l'app le croyait encore à jour jusqu'à l'échec de la relève suivante,
                // et chaque document touché attendait le Mac en vain (Patrick, 15/12/2026, sur le
                // Duo : « md viewer se bloque si le réseau est coupé »).
                guard reseau else { ClientMac.partage.noterInjoignable(tr("Pas de réseau.")); return }
                if case .injoignable = ClientMac.partage.etat { await ClientMac.partage.synchroniser() }
            }
        }
        suivi.start(queue: DispatchQueue(label: "ch.ok-ia.client.reseau"))
        Self.suiviReseau = suivi
    }
    private static var observateursPoses = false
    private static var suiviReseau: NWPathMonitor?

    /// 1.7 — Le document que montre le lecteur (son identifiant), s'il vient du Mac (Patrick,
    /// 14/12/2026 : « Je suis en train de modifier un document sur iPad et je le consulte sur
    /// iPhone. Je ne vois pas les modifications arriver sur iPhone »). La synchronisation passe
    /// alors toutes les 4 s, et sa copie se renouvelle dès que le Mac l'a changé ; le lecteur la
    /// relit (`okiaDocumentEcrit`), sans qu'on rouvre le document.
    var documentLu: String? {
        didSet { if documentLu != oldValue { rythme.reprendre() } }
    }
    /// Le rythme de la relève quand un document est ouvert (`RythmeSuivi`).
    private(set) var rythme = RythmeSuivi(repos: 4)

    /// Le Mac ne connaît pas `mdviewer_app_watch` (une version d'avant).
    private var macSansSuivi = false
    /// La date du fichier du document lu, sur le Mac, à la dernière copie prise.
    private var dateSuivie: (id: String, modifie: Double)?

    /// 1.7 — La question légère : la date du fichier sur le Mac. Changée : la copie se renouvelle,
    /// et la relève s'intensifie si le texte a changé ; sinon elle ralentit.
    private func suivreDocumentLu() async {
        guard let id = documentLu else { return }
        let m: Double
        do {
            let r = try await appeler("mdviewer_app_watch", ["id": id], delai: 10)
            guard let d = r["modified"] as? Double else { rythme.rienDeNeuf(); return }
            m = d
        } catch Erreur.reponse(let message) {
            if message.contains("mdviewer_app_watch") { macSansSuivi = true }
            rythme.rienDeNeuf(); return
        } catch { rythme.rienDeNeuf(); return }
        guard documentLu == id else { return }
        guard let d = dateSuivie, d.id == id else { dateSuivie = (id, m); rythme.rienDeNeuf(); return }
        guard d.modifie != m else { rythme.rienDeNeuf(); return }
        switch await renouvelerDocumentLu(id) {
        case .some(true): dateSuivie = (id, m); rythme.changement()
        case .some(false): dateSuivie = (id, m); rythme.rienDeNeuf()
        case .none: rythme.rienDeNeuf()   // pas reprise (un envoi d'ici attend) : on redemandera
        }
    }

    /// La copie du document lu, renouvelée depuis le Mac. Pas si un texte écrit ici attend de
    /// partir, ni des annotations, ni sous un éditeur où l'on tape : ceux-là fusionnent avec le
    /// Mac. Un éditeur ouvert sans rien en attente suit la copie (`SessionEdition.suivreLeFichier`).
    /// Vrai : le texte a changé (un autre appareil a écrit), pas seulement notre propre envoi revenu ;
    /// nil : la copie n'a pas été reprise.
    @discardableResult
    private func renouvelerDocumentLu(_ id: String) async -> Bool? {
        guard documentLu == id, !Self.texteEnAttente(id), Self.annotationsEnAttente()[id] == nil,
              let local = Self.cheminCache(id) else { return nil }
        if let s = SessionEdition.ouverte(pour: local), s.etat != .aJour { return nil }
        // La copie avant la question : si l'éditeur d'ici l'écrit pendant que le Mac répond, la
        // réponse est déjà dépassée et ne la remplace pas (`ranger(siCopie:)`).
        let avant = await Task.detached(priority: .userInitiated) { try? Data(contentsOf: local) }.value
        guard let r = try? await appeler("mdviewer_app_file", ["id": id], delai: 15) else { return nil }
        guard documentLu == id else { return nil }
        if let s = SessionEdition.ouverte(pour: local), s.etat != .aJour { return nil }
        guard (try? await Task.detached(priority: .userInitiated) { try Self.ranger(r, dans: local, siCopie: .some(avant)) }.value) == true
        else { return nil }
        if let m = r["modified"] as? Double { dateSuivie = (id, m) }
        guard avant != (try? Data(contentsOf: local)) else { return false }
        NotificationCenter.default.post(name: .okiaDocumentEcrit, object: nil, userInfo: ["chemin": local.cheminComparable])
        return true
    }

    // MARK: - Les appels

    enum Erreur: LocalizedError {
        case pasDeLien, reponse(String)
        var errorDescription: String? {
            switch self {
            case .pasDeLien: return tr("Aucun Mac relié.")
            case .reponse(let m): return m
            }
        }
    }

    /// 1.6 (build 223) : les noms suivis vivent sur le Mac. Les demandes de cet appareil partent,
    /// la liste du Mac revient (`NomsSuivis.adopter`). Un Mac d'avant (l'outil n'existe pas) : les
    /// demandes attendent.
    func relayerSuivis() async {
        guard actif, ModeCoffre.courant == .client else { return }
        let (demandes, n) = NomsSuivis.partage.demandesPourLeMac()
        let json = (try? JSONEncoder().encode(demandes)).map { String(decoding: $0, as: UTF8.self) } ?? "[]"
        do {
            let r = try await appeler("mdviewer_app_followed", ["changes": json])
            guard let brut = r["followed"], let d = try? JSONSerialization.data(withJSONObject: brut),
                  let liste = try? JSONDecoder().decode([NomsSuivis.Suivi].self, from: d) else { return }
            NomsSuivis.partage.adopter(liste, envoyees: n)
            #if DEBUG
            print("[client] noms suivis du Mac :", liste.map(\.nom), "· envoyés :", demandes.count)
            #endif
        } catch {
            #if DEBUG
            print("[client] noms suivis : pas de réponse du Mac :", error)
            #endif
        }
    }

    /// Un outil du Mac : sa réponse JSON.
    func appeler(_ outil: String, _ arguments: [String: Any] = [:], delai: TimeInterval = 30) async throws -> [String: Any] {
        guard let lien, let jeton = Self.jeton() else { throw Erreur.pasDeLien }
        let corps = try JSONSerialization.data(withJSONObject: [
            "jsonrpc": "2.0", "id": 1, "method": "tools/call",
            "params": ["name": outil, "arguments": arguments],
        ])
        let data = try await HTTPBrut.post(hote: lien.hote, port: lien.port, chemin: "/mcp", jeton: jeton,
                                           corps: corps, delai: delai)
        guard let o = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw Erreur.reponse("Réponse illisible du Mac.")
        }
        if let e = o["error"] as? [String: Any] { throw Erreur.reponse(e["message"] as? String ?? "Erreur du Mac.") }
        guard let res = o["result"] as? [String: Any],
              let texte = ((res["content"] as? [[String: Any]])?.first)?["text"] as? String else {
            throw Erreur.reponse("Réponse illisible du Mac.")
        }
        if res["isError"] as? Bool == true { throw Erreur.reponse(texte) }
        guard let d = texte.data(using: .utf8), let objet = try JSONSerialization.jsonObject(with: d) as? [String: Any] else {
            throw Erreur.reponse("Réponse illisible du Mac.")
        }
        return objet
    }

    // MARK: - La synchronisation

    /// Ce que le Mac a de nouveau, rangé dans la base : les fiches et textes des documents changés,
    /// leurs aperçus, leur analyse ; ceux qui ont disparu, retirés.
    ///
    /// `forcee` — le bouton ↻ du coffre du Mac (Patrick, 12/12/2026) : le Mac relit d'abord son
    /// coffre (`refresh`), puis l'appareil reprend ce qui a changé. Demandée pendant une
    /// synchronisation ordinaire, elle la suit au lieu d'être perdue.
    func synchroniser(forcee: Bool = false) async {
        if forcee, enCours { forceeEnAttente = true; return }
        await synchroniserUneFois(forcee: forcee)
        if forceeEnAttente {
            forceeEnAttente = false
            await synchroniserUneFois(forcee: true)
        }
    }
    private var forceeEnAttente = false

    private func synchroniserUneFois(forcee: Bool) async {
        #if DEBUG
        print("[client] synchroniser, actif :", actif, "jeton :", Self.jeton() != nil, "option :", AchatAnalytic.partage.acces)
        #endif
        // La liste vient de la base : au premier passage, elle s'affiche avant même que le Mac
        // réponde — et le Mac injoignable (ou l'option pas encore vérifiée), l'appareil travaille
        // avec elle.
        if ModeCoffre.courant == .client, RechercheCoffre.partage.documents.isEmpty {
            await RechercheCoffre.partage.rechargerDepuisLaBase()
        }
        guard actif, !enCours else { return }
        enCours = true
        demande = true
        defer { enCours = false; demande = false }
        do {
            // La dernière mise à jour connue : le Mac ne rend que ce qui a changé depuis (Patrick,
            // 30/11/2026 : « renseigner le client de la dernière date et heure de mise à jour dans
            // le serveur pour aller prendre les dernières modifications »).
            let etatConnu = UserDefaults.standard.string(forKey: Self.cleEtat) ?? ""
            let depuis = UserDefaults.standard.double(forKey: Self.cleMajLe)
            var question: [String: Any] = ["state": etatConnu, "since": depuis, "app_version": ServeurMCPCoffre.versionApp]
            if forcee { question["refresh"] = true }
            var r = try await appeler("mdviewer_app_changes", question, delai: forcee ? 60 : 15)
            // 1.7 : le Mac a daté ses documents par leur en-tête — toutes les fiches, une fois.
            let datesDuMac = r["dates"] as? Int ?? 0
            let datesRecues = datesDuMac > UserDefaults.standard.integer(forKey: Self.cleDates)
            if datesRecues {
                r = try await appeler("mdviewer_app_changes", ["state": "", "since": 0,
                                                               "app_version": ServeurMCPCoffre.versionApp], delai: 60)
            }
            guard let nouvelEtat = r["state"] as? String else { throw Erreur.reponse("Réponse illisible du Mac.") }
            noterVersionMac(r["app_version"] as? String)
            appliquerRenommages(r["renamed"] as? [String: String])
            let lectureSeule = r["read_only"] as? Bool ?? false
            if lectureSeule != macLectureSeule { macLectureSeule = lectureSeule }
            UserDefaults.standard.set(lectureSeule, forKey: Self.cleMacLectureSeule)
            // Un Mac d'avant le 290 ne le dit pas : ses assistants n'écrivent pas d'ici.
            UserDefaults.standard.set(r["assistants_edit"] as? Bool ?? false, forKey: Self.cleAssistantsEcrivent)
            // Les dossiers exclus et le masquage du Mac : l'Atelier de ce Mac les applique (`ProtectionAssistants`).
            UserDefaults.standard.set(r["protection"] as? [String: Any] ?? [:], forKey: ProtectionAssistants.cleDuMac)
            if nouvelEtat == "unavailable" {
                etat = .coffreIndisponible
                await envoyerAnnotationsEnAttente()
                await envoyerCorrectionsEnAttente()
                await relayerSuivis()
                return
            }
            let majLe = r["updated_at"] as? Double ?? 0
            // Le nom du Mac, tel qu'il se donne : un appairage fait avec un build qui disait « iPad »
            // se corrige seul.
            if let nom = r["mac"] as? String, !nom.isEmpty, var l = lien, l.nomMac != nom {
                l.nomMac = nom
                lien = l
                if let d = try? JSONEncoder().encode(l) { UserDefaults.standard.set(d, forKey: Self.cleLien) }
            }
            // 1.6 : lu ici, lu sur le Mac — les marques sous l'espace de son coffre (`LecturesCoffre`).
            if let e = r["reading_spaces"] as? [String: String] { LecturesCoffre.partage.adopterEspacesDuMac(e) }
            if r["unchanged"] as? Bool == true {
                etat = .aJour
                derniereSynchro = Date()
                if majLe > 0 { majSurLeMac = Date(timeIntervalSince1970: majLe) }
                await envoyerAnnotationsEnAttente()
                await envoyerCorrectionsEnAttente()
                await relayerSuivis()
                precharger()
                return
            }
            var distants = (r["documents"] as? [[String: Any]]) ?? []
            // Les disparus, et les fichiers arrivés avec une date ancienne : l'empreinte de la liste
            // le dit ; la liste entière n'est demandée qu'alors.
            let locaux = Set(await Task.detached { BaseCoffre.partage.fiches().map(\.id) }.value)
            let recus = Set(distants.compactMap { $0["id"] as? String })
            var partis: [String] = []
            if let empreinte = r["ids_hash"] as? String, empreinte != OutilsAppareils.empreinte(ids: Array(locaux.union(recus))) {
                let r2 = try await appeler("mdviewer_app_changes", ["all_ids": true])
                let surLeMac = Set((r2["ids"] as? [String]) ?? [])
                // ⛔ Une liste vide n'efface rien : c'est un Mac dont le coffre ne se lit pas (un
                //    Mac d'avant le build 212 ne le disait pas), pas un coffre vidé.
                if surLeMac.isEmpty && !locaux.isEmpty {
                    etat = .coffreIndisponible
                    return
                }
                partis = Array(locaux.subtracting(surLeMac))
                let manquants = surLeMac.subtracting(locaux).subtracting(recus)
                if !manquants.isEmpty {
                    let r3 = try await appeler("mdviewer_app_changes", ["ids": manquants.sorted().joined(separator: "\n")], delai: 60)
                    distants += (r3["documents"] as? [[String: Any]]) ?? []
                }
            }
            let modifies = try await ranger(distants, partis: partis)
            if datesRecues { UserDefaults.standard.set(datesDuMac, forKey: Self.cleDates) }
            UserDefaults.standard.set(nouvelEtat, forKey: Self.cleEtat)
            UserDefaults.standard.set(majLe, forKey: Self.cleMajLe)
            if majLe > 0 { majSurLeMac = Date(timeIntervalSince1970: majLe) }
            etat = .aJour
            derniereSynchro = Date()
            await RechercheCoffre.partage.rechargerDepuisLaBase()
            await envoyerAnnotationsEnAttente()
            await envoyerCorrectionsEnAttente()
            await relayerSuivis()
            if let id = documentLu {
                if modifies.contains(id), await renouvelerDocumentLu(id) == true { rythme.changement() } else { rythme.rienDeNeuf() }
            }
            precharger()
            // 1.7 : une pensée arrivée, changée ou retirée sur le Mac : le mur se relit.
            let noms = PenseesStore.partage.noms
            if (Array(modifies) + partis).contains(where: { FichiersPensees.estPensee($0, noms: noms) }) {
                Task { await PenseesStore.partage.charger() }
            }
            #if DEBUG
            print("[client] synchronisé :", distants.count, "documents reçus,", partis.count, "retirés")
            #endif
        } catch {
            noterInjoignable(error.localizedDescription)
            #if DEBUG
            print("[client] échec :", error)
            #endif
        }
    }

    /// Le Mac ne répond pas : les documents s'ouvrent ensuite sur leur dernière copie, sans l'attendre.
    func noterInjoignable(_ message: String) {
        guard lien != nil else { return }
        let depuis: Date
        if case .injoignable(let d, _) = etat { depuis = d } else { depuis = Date() }
        let avant = etat
        etat = .injoignable(depuis: depuis, message: message)
        if case .injoignable = avant {} else { recompterCopies() }
    }

    private struct Distant {
        let id: String, source: String, titre: String
        let date: Date, modifie: Date, analyse: Double
    }

    /// Rend les identifiants des documents dont le texte a changé.
    private func ranger(_ brut: [[String: Any]], partis: [String]) async throws -> [String] {
        let distants: [Distant] = brut.compactMap { o in
            guard let id = o["id"] as? String, let m = o["modified"] as? Double else { return nil }
            return Distant(id: id, source: o["source"] as? String ?? "coffre", titre: o["title"] as? String ?? id,
                           date: Date(timeIntervalSince1970: o["date"] as? Double ?? m),
                           modifie: Date(timeIntervalSince1970: m), analyse: o["analyzed"] as? Double ?? 0)
        }
        let parId = Dictionary(distants.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let locales = await Task.detached { BaseCoffre.partage.fiches() }.value
        let modifiesLocaux = Dictionary(locales.map { ($0.id, $0.modifie) }, uniquingKeysWith: { a, _ in a })
        // 1.7 : une date changée sans que le texte change (la datation par l'en-tête, sur le Mac).
        let datesLocales = Dictionary(locales.map { ($0.id, $0.date) }, uniquingKeysWith: { a, _ in a })
        let redates = Dictionary(distants.compactMap { d -> (String, Date)? in
            guard let m = modifiesLocaux[d.id], m.memeModification(que: d.modifie),
                  let ancienne = datesLocales[d.id], abs(ancienne.timeIntervalSince(d.date)) >= 1 else { return nil }
            return (d.id, d.date)
        }, uniquingKeysWith: { a, _ in a })
        if !redates.isEmpty { await Task.detached { BaseCoffre.partage.redater(redates) }.value }

        // Disparus du Mac : retirés d'ici.
        if !partis.isEmpty {
            await Task.detached { BaseCoffre.partage.retirer(partis) }.value
            for id in partis { AnalyseCoffre.partage.index[OutilsAppareils.idAnalyse(id)] = nil }
        }

        // Les textes des documents nouveaux ou modifiés.
        let aLire = distants.filter { d in modifiesLocaux[d.id].map { !$0.memeModification(que: d.modifie) } ?? true }.map(\.id)
        let index = AnalyseCoffre.partage.index
        let aAnalyser = distants.filter { d in
            d.analyse > 0 && abs((index[OutilsAppareils.idAnalyse(d.id)]?.analyseLe?.timeIntervalSince1970 ?? 0) - d.analyse) >= 1
        }.map(\.id)
        let total = aLire.count + aAnalyser.count
        var fait = 0
        if total > 0 { etat = .synchro(fait: 0, total: total) }

        for lot in stride(from: 0, to: aLire.count, by: 100).map({ Array(aLire[$0..<min($0 + 100, aLire.count)]) }) {
            let r = try await appeler("mdviewer_app_texts", ["ids": lot.joined(separator: "\n")], delai: 60)
            let lignes: [BaseCoffre.Ligne] = ((r["texts"] as? [[String: Any]]) ?? []).compactMap { t in
                guard let id = t["id"] as? String, let d = parId[id] else { return nil }
                return BaseCoffre.Ligne(id: id, source: d.source, titre: d.titre, date: d.date, modifie: d.modifie,
                                        texte: t["text"] as? String ?? "")
            }
            await Task.detached { BaseCoffre.partage.enregistrer(lignes) }.value
            fait += lot.count
            etat = .synchro(fait: fait, total: total)
        }

        // Les aperçus qui manquent ou ont changé (après les fiches : la base compare leurs dates).
        let chemins = Dictionary(distants.map { ($0.id, Self.chemin($0.id)) }, uniquingKeysWith: { a, _ in a })
        let sansApercu = await Task.detached { BaseCoffre.partage.sansApercu(chemins) }.value
        for lot in stride(from: 0, to: sansApercu.count, by: 50).map({ Array(sansApercu[$0..<min($0 + 50, sansApercu.count)]) }) {
            let r = try await appeler("mdviewer_app_previews", ["ids": lot.joined(separator: "\n")], delai: 60)
            let apercus = (r["previews"] as? [[String: Any]]) ?? []
            await Task.detached {
                for a in apercus {
                    guard let id = a["id"] as? String else { continue }
                    let focus = a["focus"] as? [Double]
                    BaseCoffre.partage.enregistrerApercu(id: id, chemin: Self.chemin(id), BaseCoffre.Apercu(
                        modif: a["modified"] as? Double ?? 0, titre: a["title"] as? String ?? "",
                        extrait: a["excerpt"] as? String ?? "", origine: a["origin"] as? String,
                        cle: a["key"] as? String, cleAncienne: a["old_key"] as? String,
                        image: (a["image"] as? String).flatMap { Data(base64Encoded: $0) },
                        cadre: focus.flatMap { $0.count == 2 ? CGPoint(x: $0[0], y: $0[1]) : nil },
                        // Un Mac d'avant la 1.7 n'envoie pas la forme : son extrait est gardé (1),
                        // sans le redemander à chaque synchronisation.
                        forme: a["form"] as? Int ?? 1))
                }
            }.value
            ApercusDocuments.partage.renouveler(ids: apercus.compactMap { $0["id"] as? String })
        }

        // L'analyse des entités, faite par le Mac.
        let dec = JSONDecoder()
        for lot in stride(from: 0, to: aAnalyser.count, by: 200).map({ Array(aAnalyser[$0..<min($0 + 200, aAnalyser.count)]) }) {
            let r = try await appeler("mdviewer_app_analysis", ["ids": lot.joined(separator: "\n")], delai: 60)
            for a in (r["analyses"] as? [[String: Any]]) ?? [] {
                guard let id = a["id"] as? String, let objet = a["analysis"],
                      let data = try? JSONSerialization.data(withJSONObject: objet),
                      let d = try? dec.decode(AnalyseCoffre.DocumentIndexe.self, from: data) else { continue }
                AnalyseCoffre.partage.index[OutilsAppareils.idAnalyse(id)] = d
            }
            fait += lot.count
            etat = .synchro(fait: fait, total: total)
        }
        if !partis.isEmpty || !aAnalyser.isEmpty {
            AnalyseCoffre.partage.enregistrer()
            AnalyseCoffre.partage.rassembler()
        }
        return aLire
    }

    // MARK: - Ouvrir un document du Mac (étape 5)

    /// Les documents reçus du Mac, rangés comme dans son coffre (« coffre/… », « analyse/… ») : leurs
    /// images voisines s'y retrouvent par leur chemin relatif. Dans les caches de l'app (le système
    /// peut les vider), plafonnés à 500 Mo : les moins récemment ouverts partent d'abord.
    nonisolated static var dossierCache: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        return caches.appendingPathComponent("CoffreDuMac", isDirectory: true)
    }

    /// Un fichier est-il la copie d'un document du coffre du Mac (« …/CoffreDuMac/coffre/… ») ? Par la
    /// fin du chemin : iOS change le dossier de l'app à chaque mise à jour, et le chemin noté dans le
    /// signet d'un récent garde l'ancien (Patrick, 15/12/2026 : un document du coffre marqué « Hors du
    /// coffre » après le passage au build 328).
    nonisolated static func estCopieDuCoffre(_ url: URL) -> Bool {
        let morceaux = url.pathComponents
        guard let i = morceaux.lastIndex(of: dossierCache.lastPathComponent), i + 2 < morceaux.count else { return false }
        return morceaux[i + 1] == "coffre"
    }

    /// Le fichier en cache d'un document du Mac. Nil : un identifiant qui sortirait du cache.
    nonisolated static func cheminCache(_ id: String) -> URL? {
        let relatif: String
        if id.hasPrefix("coffre:") { relatif = "coffre/" + id.dropFirst("coffre:".count) }
        else if id.hasPrefix("analyse:") { relatif = "analyse/" + id.dropFirst("analyse:".count) }
        else { return nil }
        let morceaux = relatif.split(separator: "/").map(String.init)
        guard !morceaux.contains(".."), !morceaux.isEmpty else { return nil }
        return morceaux.reduce(dossierCache) { $0.appendingPathComponent($1) }
    }

    /// Le document du Mac qui porte ce nom de fichier, s'il est le seul : un récent ouvert avant de
    /// devenir client (le même coffre, lu alors sur le disque) retrouve ainsi sa vignette et
    /// s'ouvre par le Mac (Patrick, 30/11/2026 : « j'ai perdu les vignettes pour les documents de
    /// l'ancien mode »).
    func idPourNomDeFichier(_ nom: String) -> String? {
        let documents = RechercheCoffre.partage.documents
        // Refaite quand le nombre change, et quand le nom manque : un renommage garde le nombre
        // (« Marc Dubois » restait sans « Cité par », essai client / serveur du 16/12/2026).
        if parNomCompte != documents.count || parNom[nom] == nil {
            var index: [String: [String]] = [:]
            for id in documents.keys {
                let n = (id as NSString).lastPathComponent
                index[n, default: []].append(id)
            }
            parNom = index
            parNomCompte = documents.count
        }
        guard let ids = parNom[nom], ids.count == 1 else { return nil }
        return ids[0]
    }
    private var parNom: [String: [String]] = [:]
    private var parNomCompte = -1

    /// 1.7 (l'Atelier) : le document du Mac d'après son chemin dans le coffre (sans casse ni accents),
    /// parmi ceux que la base connaît.
    func idPourChemin(_ chemin: String) -> String? {
        func plier(_ t: String) -> String {
            t.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        }
        let voulu = plier(chemin)
        guard !voulu.isEmpty else { return nil }
        let ids = RechercheCoffre.partage.documents.keys.filter { $0.hasPrefix("coffre:") }
        func cheminDe(_ id: String) -> String { plier(String(id.dropFirst("coffre:".count))) }
        return ids.first { cheminDe($0) == voulu }
            ?? ids.filter { cheminDe($0).hasSuffix("/" + voulu) || cheminDe($0).hasSuffix(voulu) }.min { $0.count < $1.count }
    }

    /// L'identifiant d'un document du Mac, d'après son fichier en cache ; nil hors du cache.
    nonisolated static func idDuCache(_ url: URL) -> String? {
        // Par le dossier « CoffreDuMac » des caches, quel que soit le chemin du conteneur de l'app :
        // il change à une mise à jour, et un récent gardait l'ancien.
        let chemin = url.cheminSansDisque
        guard let r = chemin.range(of: "/Caches/CoffreDuMac/") else { return nil }
        let relatif = String(chemin[r.upperBound...])
        if relatif.hasPrefix("coffre/") {
            let reste = String(relatif.dropFirst("coffre/".count))
            return "coffre:" + (reste.contains("/") ? reste : "/" + reste)
        }
        if relatif.hasPrefix("analyse/") { return "analyse:/" + relatif.dropFirst("analyse/".count) }
        return nil
    }

    /// Ouvre un document du Mac : la copie en cache si elle est de la version que la base connaît,
    /// sinon le fichier (et ses images) demandé au Mac ; le Mac injoignable, la dernière copie.
    func ouvrir(_ id: String, chercher: String?, store: DocumentStore) {
        guard let local = Self.cheminCache(id) else { store.errorMessage = tr("Document introuvable dans le coffre."); return }
        let modifie = RechercheCoffre.partage.documents[id]?.modifie
        let nom = local.lastPathComponent
        store.ouvrirHorsFil(nom: nom, echec: tr("Le Mac ne répond pas, et ce document n’a jamais été ouvert ici."),
                            chercher: chercher) { [weak self] in
            guard let self else { return nil }
            let copie = await Task.detached { Self.dateDuCache(local) }.value
            // 1.7 : écrite ici dans l'éditeur et pas encore reçue par le Mac — elle est la plus récente.
            if copie != nil, Self.texteEnAttente(id) {
                Task.detached { Self.noterOuverture(id) }
                return (local, nil)
            }
            if let modifie, let m = copie, m.memeModification(que: modifie) {
                Task.detached { Self.noterOuverture(id) }
                return (local, nil)
            }
            // Une copie d'une autre version, et le Mac injoignable : elle tout de suite — on
            // n'attend pas un Mac qui ne répond pas (Patrick, 30/11/2026 : l'app « s'est bloquée »
            // en coupant le Wi-Fi). Avec une copie, le Mac a trois secondes (dix jusqu'au 15/12/2026 :
            // le réseau coupé sur le Duo, chaque document touché ne s'ouvrait qu'après dix secondes) ;
            // sans copie, trente — huit s'il ne répond déjà plus.
            let injoignable: Bool
            if case .injoignable = self.etat { injoignable = true } else { injoignable = false }
            if copie != nil, injoignable {
                Task.detached { Self.noterOuverture(id) }
                return (local, nil)
            }
            do {
                let avant = await Task.detached(priority: .userInitiated) { try? Data(contentsOf: local) }.value
                let r = try await self.appeler("mdviewer_app_file", ["id": id],
                                               delai: copie != nil ? 3 : injoignable ? 8 : 30)
                try await Task.detached(priority: .userInitiated) { try Self.ranger(r, dans: local, siCopie: .some(avant)) }.value
                Self.noterOuverture(id)
                Task.detached(priority: .utility) { Self.elaguer() }
                return (local, nil)
            } catch {
                // Le Mac injoignable : la dernière copie reçue, s'il y en a une. Pas une réponse
                // du Mac (il répond, mais refuse) : les documents suivants ne l'attendront plus.
                switch error {
                case Erreur.reponse, HTTPBrut.Erreur.reponse: break
                default: self.noterInjoignable(error.localizedDescription)
                }
                if copie != nil { Task.detached { Self.noterOuverture(id) }; return (local, nil) }
                return nil
            }
        }
    }

    nonisolated private static func dateDuCache(_ url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    /// Écrit le fichier reçu et ses images à côté de lui ; sa date est celle du Mac.
    /// `siCopie` (1.7) : la copie d'ici telle qu'elle était avant de demander le Mac (`.some(nil)` :
    /// il n'y en avait pas). Si elle a changé pendant l'appel — l'éditeur d'ici vient d'enregistrer
    /// une frappe — ou si un texte d'ici attend de partir, la copie d'ici est la plus récente : elle
    /// reste, et rien n'est rangé (rend false). Patrick, 14/12/2026 : en écrivant un paragraphe, à
    /// la pause, l'ancienne version revenait — la réponse du Mac, demandée juste avant la frappe,
    /// arrivait après l'enregistrement et l'écrasait.
    @discardableResult
    nonisolated private static func ranger(_ r: [String: Any], dans local: URL, ouvert: Date = Date(),
                                           siCopie avant: Data?? = nil) throws -> Bool {
        guard let markdown = r["markdown"] as? String else { throw Erreur.reponse("Réponse illisible du Mac.") }
        let fm = FileManager.default
        let dossier = local.deletingLastPathComponent()
        try fm.createDirectory(at: dossier, withIntermediateDirectories: true)
        if let avant {
            var range = false
            var echec: Error?
            var erreur: NSError?
            NSFileCoordinator().coordinate(writingItemAt: local, options: .forReplacing, error: &erreur) { cible in
                guard (try? Data(contentsOf: cible)) == avant, !(idDuCache(local).map(texteEnAttente) ?? false) else { return }
                do { try markdown.write(to: cible, atomically: true, encoding: .utf8); range = true } catch { echec = error }
            }
            if let echec { throw echec }
            if let erreur { throw erreur }
            guard range else { return false }
        } else {
            try markdown.write(to: local, atomically: true, encoding: .utf8)
        }
        var fichiers = [local.lastPathComponent]
        for i in (r["images"] as? [[String: Any]]) ?? [] {
            guard let chemin = i["path"] as? String, let b = i["data"] as? String, let d = Data(base64Encoded: b),
                  !chemin.split(separator: "/").contains(".."), !chemin.hasPrefix("/") else { continue }
            let cible = dossier.appendingPathComponent(chemin)
            guard cible.standardizedFileURL.path.hasPrefix(dossierCache.standardizedFileURL.path + "/") else { continue }
            try? fm.createDirectory(at: cible.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? d.write(to: cible, options: .atomic)
            fichiers.append(chemin)
        }
        if let m = r["modified"] as? Double {
            try? fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: m)], ofItemAtPath: local.path)
        }
        if let id = idDuCache(local) { retenirFichiers(id, dossier: dossier, fichiers: fichiers, ouvert: ouvert) }
        return true
    }

    // MARK: Le cache, plafonné

    private static let verrouCache = NSLock()
    /// identifiant → dernière ouverture et fichiers (relatifs au cache).
    private struct Entree: Codable { var ouvert: Date; var fichiers: [String] }
    nonisolated private static var fichierIndex: URL { dossierCache.appendingPathComponent(".index.json") }

    nonisolated private static func lireIndex() -> [String: Entree] {
        (try? Data(contentsOf: fichierIndex)).flatMap { try? JSONDecoder().decode([String: Entree].self, from: $0) } ?? [:]
    }

    nonisolated private static func ecrireIndex(_ i: [String: Entree]) {
        try? FileManager.default.createDirectory(at: dossierCache, withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(i) { try? d.write(to: fichierIndex, options: .atomic) }
    }

    nonisolated private static func retenirFichiers(_ id: String, dossier: URL, fichiers: [String], ouvert: Date) {
        verrouCache.lock(); defer { verrouCache.unlock() }
        let base = dossierCache.standardizedFileURL.path + "/"
        let rel = fichiers.map { String(dossier.appendingPathComponent($0).standardizedFileURL.path.dropFirst(base.count)) }
        var i = lireIndex()
        i[id] = Entree(ouvert: ouvert, fichiers: rel)
        ecrireIndex(i)
    }

    nonisolated private static func noterOuverture(_ id: String) {
        verrouCache.lock(); defer { verrouCache.unlock() }
        var i = lireIndex()
        guard var e = i[id] else { return }
        e.ouvert = Date()
        i[id] = e
        ecrireIndex(i)
    }

    /// La place que prennent les documents reçus.
    nonisolated static func tailleCache() -> Int64 {
        verrouCache.lock(); defer { verrouCache.unlock() }
        let fm = FileManager.default
        return lireIndex().values.reduce(Int64(0)) { t, e in
            t + e.fichiers.reduce(Int64(0)) { $0 + (((try? fm.attributesOfItem(atPath: dossierCache.appendingPathComponent($1).path)[.size]) as? NSNumber)?.int64Value ?? 0) }
        }
    }

    // MARK: Travailler sans le Mac

    private var prechargement: Task<Void, Never>?

    /// Le Mac joignable, les documents qui manquent ici (ou d'une autre version) se téléchargent en
    /// arrière-plan, du plus récent au plus ancien, jusqu'à 400 Mo : le Mac éteint, l'appareil
    /// travaille seul — il lit, cherche, interroge et annote — et se resynchronise à son retour
    /// (Patrick, 30/11/2026 : « si le Mac n'est pas disponible, le client doit pouvoir travailler
    /// seul et plus tard se synchroniser avec le Mac »). Téléchargés sans être ouverts, ils partent
    /// les premiers quand le cache est plein.
    func precharger() {
        guard prechargement == nil, actif else { return }
        prechargement = Task(priority: .utility) { [weak self] in
            defer { Task { @MainActor in self?.prechargement = nil } }
            guard let self else { return }
            // 1.7 : d'abord ceux gardés hors connexion, puis les lectures en cours (une position à
            // reprendre, d'ici ou d'un autre appareil), puis les derniers fichiers du coffre.
            let gardes = self.gardes
            let enCours = PositionsLecture.partage.clesEnCours()
            let lus = Set(RechercheCoffre.partage.documents.keys.filter { id in
                LecturesCoffre.partage.cle(id).map(enCours.contains) ?? false
            })
            func rang(_ id: String) -> Int { gardes.contains(id) ? 0 : lus.contains(id) ? 1 : 2 }
            let fiches = RechercheCoffre.partage.documents.values.sorted {
                let a = rang($0.id), b = rang($1.id)
                return a != b ? a < b : $0.modifie > $1.modifie
            }
            // Ceux qui manquent ici, ou d'une autre version : comptés d'abord, pour la progression.
            let aTelecharger = await Task.detached(priority: .utility) { () -> [RechercheCoffre.Fiche] in
                fiches.filter { f in
                    guard let local = Self.cheminCache(f.id), !Self.texteEnAttente(f.id) else { return false }
                    return Self.dateDuCache(local).map { !$0.memeModification(que: f.modifie) } ?? true
                }
            }.value
            self.horsConnexion = (fiches.count - aTelecharger.count, fiches.count)
            defer { self.telechargement = nil }
            var recus = 0
            for f in aTelecharger {
                guard !Task.isCancelled, self.actif, let local = Self.cheminCache(f.id) else { break }
                self.telechargement = (recus, aTelecharger.count)
                if !gardes.contains(f.id), await Task.detached(operation: { Self.tailleCache() }).value > 400 << 20 { break }
                let avant = await Task.detached(priority: .utility) { try? Data(contentsOf: local) }.value
                guard let r = try? await self.appeler("mdviewer_app_file", ["id": f.id], delai: 90) else { break }
                // Une lecture en cours compte comme ouverte : le cache plein la garde.
                let ouvert: Date = lus.contains(f.id) ? Date() : .distantPast
                try? await Task.detached(priority: .utility) { try Self.ranger(r, dans: local, ouvert: ouvert, siCopie: .some(avant)) }.value
                recus += 1
                self.horsConnexion = (fiches.count - aTelecharger.count + recus, fiches.count)
                if self.sansCopie.contains(f.id) { self.sansCopie.remove(f.id) }
            }
            self.recompterCopies()
            #if DEBUG
            if recus > 0 { print("[client] préchargés :", recus, "documents") }
            #endif
        }
    }

    /// 1.7 — La copie d'un document, rapatriée du Mac si elle n'est pas à sa version, et attendue :
    /// le widget « Document » refait sa page juste après. Dans le réveil en arrière-plan, le
    /// préchargement lancé par la synchronisation n'avait pas le temps de finir : le widget se
    /// refaisait depuis l'ancienne copie et ne suivait qu'au lancement de l'app (Patrick, Duo,
    /// 17/12/2026 : « Le widget ne se met pas à jour avec la vignette automatiquement. Si on démarre
    /// l'app c'est ok »).
    func copieAJour(_ id: String) async {
        guard actif, !Self.texteEnAttente(id), let local = Self.cheminCache(id),
              let f = RechercheCoffre.partage.documents[id] else { return }
        let date = await Task.detached(priority: .utility) { Self.dateDuCache(local) }.value
        if let date, date.memeModification(que: f.modifie) { return }
        let avant = await Task.detached(priority: .utility) { try? Data(contentsOf: local) }.value
        guard let r = try? await appeler("mdviewer_app_file", ["id": id], delai: 20) else { return }
        _ = try? await Task.detached(priority: .utility) { try Self.ranger(r, dans: local, siCopie: .some(avant)) }.value
        if sansCopie.contains(id) { sansCopie.remove(id) }
    }

    /// « Garder hors connexion » : le document se télécharge tout de suite (le Mac joignable) et ne
    /// quitte plus le cache ; « Ne plus garder » le rend au sort des autres.
    func garder(_ id: String, _ oui: Bool) {
        if oui { gardes.insert(id) } else { gardes.remove(id) }
        UserDefaults.standard.set(gardes.sorted(), forKey: Self.cleGardes)
        if oui, sansCopie.contains(id) || horsConnexion.map({ $0.disponibles < $0.total }) == true { precharger() }
    }

    /// Les documents du coffre sans copie ici, comptés hors du fil principal.
    func recompterCopies() {
        let ids = Array(RechercheCoffre.partage.documents.keys)
        Task {
            let manquants = await Task.detached(priority: .utility) { () -> Set<String> in
                Set(ids.filter { id in Self.cheminCache(id).map { !FileManager.default.fileExists(atPath: $0.path) } ?? false })
            }.value
            if manquants != sansCopie { sansCopie = manquants }
        }
    }

    /// Au-delà de 500 Mo, les documents les moins récemment ouverts partent, avec leurs images —
    /// sauf ceux gardés hors connexion.
    nonisolated static func elaguer(plafond: Int64 = 500 << 20) {
        verrouCache.lock(); defer { verrouCache.unlock() }
        let fm = FileManager.default
        let gardes = Set(UserDefaults.standard.stringArray(forKey: cleGardes) ?? [])
        var i = lireIndex()
        func taille(_ rel: String) -> Int64 {
            ((try? fm.attributesOfItem(atPath: dossierCache.appendingPathComponent(rel).path)[.size]) as? NSNumber)?.int64Value ?? 0
        }
        var total = i.values.reduce(Int64(0)) { $0 + $1.fichiers.reduce(0) { $0 + taille($1) } }
        guard total > plafond else { return }
        for (id, e) in i.sorted(by: { $0.value.ouvert < $1.value.ouvert }) where total > plafond && !gardes.contains(id) {
            for rel in e.fichiers {
                total -= taille(rel)
                try? fm.removeItem(at: dossierCache.appendingPathComponent(rel))
            }
            i[id] = nil
        }
        ecrireIndex(i)
    }

    // MARK: - Les annotations faites ici, envoyées au Mac

    private static let cleAnnotations = "okia.client.annotationsEnAttente"
    private struct AEnvoyer: Codable { var cle: String; var bloc: String }

    /// Les annotations d'un document du Mac (son fichier en cache) partent au Mac, qui les écrit
    /// dans son fichier (Patrick, 30/11/2026 : « Envoyées au Mac »). Le Mac injoignable, elles
    /// attendent la prochaine synchronisation ; la dernière version d'un document l'emporte.
    func envoyerAnnotations(fichier: URL, cle: String, bloc: String) {
        guard let id = Self.idDuCache(fichier) else { return }
        var attente = Self.annotationsEnAttente()
        attente[id] = AEnvoyer(cle: cle, bloc: bloc)
        Self.garderAnnotations(attente)
        Task { await envoyerAnnotationsEnAttente() }
    }

    private static func annotationsEnAttente() -> [String: AEnvoyer] {
        (UserDefaults.standard.data(forKey: cleAnnotations)).flatMap { try? JSONDecoder().decode([String: AEnvoyer].self, from: $0) } ?? [:]
    }

    private static func garderAnnotations(_ a: [String: AEnvoyer]) {
        if a.isEmpty { UserDefaults.standard.removeObject(forKey: cleAnnotations) }
        else if let d = try? JSONEncoder().encode(a) { UserDefaults.standard.set(d, forKey: cleAnnotations) }
    }

    /// Envoie ce qui attend ; ce que le Mac a écrit, ou refusé (le texte a changé là-bas), quitte la
    /// file ; ce qui n'a pas pu partir (Mac injoignable) y reste.
    func envoyerAnnotationsEnAttente() async {
        guard actif else { return }
        // Les textes d'abord : les annotations d'un document réécrit portent la clé du nouveau texte.
        await envoyerTextesEnAttente()
        await envoyerBalisesEnAttente()
        // 1.7 : les pensées écrites sans réseau ; le mur se relit si quelque chose est parti.
        if !PenseesStore.enAttente().isEmpty {
            await PenseesStore.partage.envoyerEnAttente()
            if PenseesStore.enAttente().isEmpty { await PenseesStore.partage.charger() }
        }
        for (id, a) in Self.annotationsEnAttente() {
            guard let r = try? await appeler("mdviewer_app_set_annotations", ["id": id, "key": a.cle, "block": a.bloc]) else { return }
            var attente = Self.annotationsEnAttente()
            if attente[id]?.bloc == a.bloc { attente[id] = nil }
            Self.garderAnnotations(attente)
            // Écrit là-bas : la copie d'ici porte le même texte ; elle prend la date du Mac.
            if r["written"] as? Bool == true, let m = r["modified"] as? Double, let local = Self.cheminCache(id) {
                try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: m)], ofItemAtPath: local.path)
            }
            #if DEBUG
            print("[client] annotations de", id, ":", r)
            #endif
        }
    }

    // MARK: - Les documents créés et écrits ici (1.7)

    /// « Nouveau document » dans le coffre, depuis un appareil relié (Patrick, 8/12/2026 : « On doit
    /// pouvoir créer un fichier dans le coffre ») : le Mac le crée dans son coffre, au mois en cours ;
    /// sa copie arrive ici et s'ouvre dans l'éditeur. Le Mac injoignable : rien n'est créé.
    /// `texte` : celui d'un modèle (1.7) ; le Mac l'écrit tel quel.
    /// `editer` faux (« Enregistrer dans le coffre ») : la copie s'ouvre dans le lecteur, et `fait`
    /// reçoit son chemin dans le coffre du Mac.
    func creerDocument(titre: String, texte: String? = nil, modele: String? = nil, store: DocumentStore,
                       editer: Bool = true, fait: (@MainActor (String) -> Void)? = nil) {
        Task {
            do {
                var arguments: [String: Any] = ["title": titre]
                var texte = texte
                // Un modèle du coffre du Mac (build 266) : le Mac le lit ; sa copie d'ici, si elle est
                // là, part aussi — un Mac d'avant le build 266 ne connaît que le texte.
                if let modele {
                    arguments["template"] = modele
                    if texte == nil, let local = Self.cheminCache("coffre:" + modele),
                       let octets = try? Data(contentsOf: local) {
                        texte = ModeleDocument.remplir(MarkdownLoader.decode(octets), titre: titre, le: Date())
                    }
                }
                if let texte { arguments["text"] = texte }
                let r = try await appeler("mdviewer_app_new_document", arguments)
                guard let id = r["id"] as? String, let local = Self.cheminCache(id) else {
                    throw Erreur.reponse("Réponse illisible du Mac.")
                }
                try await Task.detached(priority: .userInitiated) { try Self.ranger(r, dans: local) }.value
                if editer { store.editionDemandee = local }
                store.ouvrirHorsFil(url: local)
                fait?(String(id.dropFirst("coffre:".count)))
                await synchroniser()
            } catch {
                store.errorMessage = tr("Le Mac n’a pas pu créer le document : %@", error.localizedDescription)
            }
        }
    }

    /// 1.7, build 266 : « Enregistrer comme modèle » sur un appareil relié — le Mac range le modèle
    /// dans le dossier « Modèles » de son coffre ; il revient ici avec la liste. Rend son nom.
    func enregistrerCommeModele(texte: String, nom: String) async throws -> String {
        let r = try await appeler("mdviewer_app_save_template",
                                  ["name": nom, "text": AnnotationsIntegrees.sans(texte)], delai: 30)
        guard let n = r["name"] as? String else { throw Erreur.reponse(tr("Ce Mac ne sait pas encore enregistrer un modèle : mettez-le à jour.")) }
        Task { await synchroniser() }
        return n
    }

    nonisolated private static let cleTextes = "okia.client.textesEnAttente"
    /// La datation des documents du Mac déjà reprise (`RechercheCoffre.versionDates`).
    nonisolated private static let cleDates = "okia.client.datesDocuments"
    /// `base` : l'empreinte du texte de la dernière version que le Mac a reçue de cet appareil (ou
    /// qu'il lui a donnée).
    /// `annule` (1.7) : la révision que ce texte annule, pour que le Mac l'inscrive comme telle.
    /// `assistant` : le texte vient d'un assistant de l'Atelier d'ici (1.7) — le Mac le signe à son nom.
    private struct TexteAEnvoyer: Codable { var base: String; var texte: String; var annule: String?; var assistant: String?; var raison: String?
        /// L'assistant annule sa dernière modification (`mdviewer_editor_undo`) : le Mac l'inscrit comme une annulation.
        var annulation: Bool?
        /// 1.7, build 313 — Le Mac avait changé le document et la fusion n'a pas pu se faire, sans
        /// éditeur ouvert ici pour demander : le texte part sans fusion (le Mac garde le sien dans
        /// l'historique des versions), comme avant le build 313.
        var forcer: Bool? }
    private var envoiTextes = false
    private var envoiTextesARefaire = false

    /// Un document du Mac écrit dans l'éditeur de cet appareil (sa copie en cache) : le texte part au
    /// Mac, qui l'écrit dans son fichier. Le Mac injoignable, il attend la synchronisation suivante ;
    /// le dernier texte d'un document l'emporte. `avant` : le texte que l'éditeur croyait sur le disque.
    func envoyerTexte(fichier: URL, avant: String, texte: String, annule: String? = nil, assistant: String? = nil, raison: String? = nil,
                      annulationAssistant: Bool = false) {
        guard let id = Self.idDuCache(fichier), id.hasPrefix("coffre:") else { return }
        var attente = Self.textesEnAttente()
        // Le texte de la base, pour fusionner si le Mac a changé entre-temps (build 313).
        if attente[id] == nil { Self.garderBase(avant, id: id) }
        attente[id] = TexteAEnvoyer(base: attente[id]?.base ?? HistoriqueEdition.empreinteSansFin(avant), texte: texte, annule: annule,
                                    assistant: assistant, raison: assistant == nil ? nil : raison,
                                    annulation: assistant != nil && annulationAssistant ? true : nil)
        Self.garderTextes(attente)
        Task { await envoyerTextesEnAttente() }
    }

    /// 1.7, build 313 — Le Mac a écrit ce document depuis la version d'où partait le texte d'ici (sur
    /// le Mac, ou par un autre appareil). Des paragraphes différents : les deux versions fusionnées
    /// (`FusionTextes`) entrent dans la copie d'ici et dans l'éditeur ouvert, puis repartent au Mac.
    /// Les mêmes passages : l'éditeur ouvert ici demande quelle version garder ; sans éditeur ouvert,
    /// le texte d'ici part sans fusion, le Mac gardant le sien dans l'historique des versions.
    private func fusionnerAvecLeMac(_ id: String, actuel: String) async {
        var attente = Self.textesEnAttente()
        guard let enAttente = attente[id], let local = Self.cheminCache(id) else { return }
        let mien = enAttente.texte
        let session = SessionEdition.ouverte(pour: local)
        if let base = Self.lireBase(id), let fusionne = FusionTextes.fusionner(base: base, mien: mien, autre: actuel) {
            // La copie d'ici n'est remplacée que si elle porte encore le texte envoyé : sinon
            // l'éditeur vient d'écrire, et son prochain envoi repassera par ici.
            guard await Task.detached(priority: .userInitiated, operation: { Self.remplacerCopie(local, si: mien, par: fusionne) }).value
            else { return }
            var nouveau = enAttente
            nouveau.base = HistoriqueEdition.empreinteSansFin(actuel)
            nouveau.texte = fusionne
            attente[id] = nouveau
            Self.garderTextes(attente)
            Self.garderBase(actuel, id: id)
            session?.reprendreDuMac(fusionne, envoye: mien)
            envoiTextesARefaire = true
        } else if let session {
            guard await Task.detached(priority: .userInitiated, operation: { Self.remplacerCopie(local, si: mien, par: actuel) }).value
            else { return }
            attente[id] = nil
            Self.garderTextes(attente)
            Self.oublierBase(id)
            session.conflitAvecLeMac(actuel)
        } else {
            attente[id]?.forcer = true
            Self.garderTextes(attente)
            envoiTextesARefaire = true
        }
    }

    /// Remplace le texte de la copie d'ici (son bloc d'annotations gardé), si elle porte encore `attendu`.
    nonisolated private static func remplacerCopie(_ local: URL, si attendu: String, par texte: String) -> Bool {
        var fait = false
        var erreur: NSError?
        NSFileCoordinator().coordinate(writingItemAt: local, options: .forReplacing, error: &erreur) { cible in
            guard let d = try? Data(contentsOf: cible),
                  SessionEdition.memeTexte(AnnotationsIntegrees.sans(MarkdownLoader.decode(d)), attendu) else { return }
            let avecBloc = AnnotationsIntegrees.reporter(texte, depuis: cible, revision: nil)
            fait = (try? avecBloc.write(to: cible, atomically: true, encoding: .utf8)) != nil
        }
        return fait && erreur == nil
    }

    /// Le texte d'où part ce qui attend d'être envoyé (la version du Mac que l'appareil connaissait),
    /// dans un fichier : il peut peser plusieurs mégaoctets avec ses images.
    nonisolated private static func fichierBase(_ id: String) -> URL? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let dossier = caches.appendingPathComponent("TextesBase", isDirectory: true)
        try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        return dossier.appendingPathComponent(HistoriqueEdition.empreinte(id) + ".md")
    }
    nonisolated private static func garderBase(_ texte: String, id: String) {
        guard let f = fichierBase(id) else { return }
        try? texte.write(to: f, atomically: true, encoding: .utf8)
    }
    nonisolated private static func lireBase(_ id: String) -> String? {
        fichierBase(id).flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    }
    nonisolated private static func oublierBase(_ id: String) {
        guard let f = fichierBase(id) else { return }
        try? FileManager.default.removeItem(at: f)
    }

    /// 1.7, build 313 — « Garder les deux » sur un appareil relié : ma version devient un document du
    /// coffre du Mac (au mois en cours), sans s'ouvrir.
    func creerCopie(titre: String, texte: String) async -> Error? {
        do {
            _ = try await appeler("mdviewer_app_new_document", ["title": titre, "text": texte])
            await synchroniser()
            return nil
        } catch { return error }
    }

    /// La copie d'ici prend le journal des révisions du Mac ; son texte et ses annotations restent.
    nonisolated private static func reporterJournal(_ bloc: String, dans local: URL) {
        var erreur: NSError?
        NSFileCoordinator().coordinate(writingItemAt: local, options: .forReplacing, error: &erreur) { cible in
            guard let d = try? Data(contentsOf: cible), let texte = String(data: d, encoding: .utf8),
                  let nouveau = AnnotationsIntegrees.avecJournalRecu(texte, bloc: bloc) else { return }
            try? nouveau.write(to: cible, atomically: true, encoding: .utf8)
        }
    }

    /// Un texte écrit ici attend-il de partir au Mac ? Sa copie en cache est alors la plus récente.
    nonisolated static func texteEnAttente(_ id: String) -> Bool { textesEnAttente()[id] != nil }

    nonisolated private static func textesEnAttente() -> [String: TexteAEnvoyer] {
        (UserDefaults.standard.data(forKey: cleTextes)).flatMap { try? JSONDecoder().decode([String: TexteAEnvoyer].self, from: $0) } ?? [:]
    }

    nonisolated private static func garderTextes(_ t: [String: TexteAEnvoyer]) {
        if t.isEmpty { UserDefaults.standard.removeObject(forKey: cleTextes) }
        else if let d = try? JSONEncoder().encode(t) { UserDefaults.standard.set(d, forKey: cleTextes) }
    }

    /// Envoie ce qui attend, un envoi à la fois. Écrit là-bas : le texte quitte la file (un texte
    /// plus récent y reste, avec la nouvelle base), et la copie d'ici prend la date du Mac. Refusé
    /// (document inconnu du Mac) : il quitte aussi la file. Le Mac injoignable : tout reste.
    func envoyerTextesEnAttente() async {
        guard actif else { return }
        if envoiTextes { envoiTextesARefaire = true; return }
        envoiTextes = true
        defer { envoiTextes = false }
        repeat {
            envoiTextesARefaire = false
            for (id, t) in Self.textesEnAttente() {
                let r: [String: Any]
                do {
                    var p: [String: Any] = ["id": id, "base": t.base, "text": t.texte]
                    if t.forcer != true { p["merge"] = true }
                    if let a = t.annule { p["undo"] = a }
                    if let a = t.assistant {
                        p["assistant"] = a
                        if let r = t.raison { p["reason"] = r }
                        if t.annulation == true { p["assistant_undo"] = true }
                    }
                    r = try await appeler("mdviewer_app_write_document", p, delai: 60)
                } catch Erreur.reponse(let m) where m.contains("inconnu") || m.contains("assistants n'ont pas") {
                    var attente = Self.textesEnAttente(); attente[id] = nil; Self.garderTextes(attente)
                    continue
                } catch { return }
                // 1.7, build 313 — Le Mac a changé ce document depuis la base : il rend son texte.
                if r["changed"] as? Bool == true, let actuel = r["current"] as? String {
                    await fusionnerAvecLeMac(id, actuel: actuel)
                    continue
                }
                var attente = Self.textesEnAttente()
                let ecrit = r["written"] as? Bool == true
                var dateMac: Double?
                if ecrit {
                    if attente[id]?.texte == t.texte { attente[id] = nil; Self.oublierBase(id) }
                    else { attente[id]?.base = HistoriqueEdition.empreinteSansFin(t.texte); Self.garderBase(t.texte, id: id) }
                    if attente[id] == nil { dateMac = r["modified"] as? Double }
                }
                Self.garderTextes(attente)
                // 1.7 : le journal des révisions que le Mac vient d'écrire, dans la copie d'ici (sinon
                // elle, datée comme le Mac, ne montrerait jamais les révisions de l'appareil) ; puis
                // la date du Mac.
                let journal = ecrit ? r["revisions"] as? String : nil
                if journal != nil || dateMac != nil, let local = Self.cheminCache(id) {
                    await Task.detached(priority: .utility) {
                        if let journal { Self.reporterJournal(journal, dans: local) }
                        if let dateMac {
                            try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: dateMac)], ofItemAtPath: local.path)
                        }
                    }.value
                }
                #if DEBUG
                print("[client] texte de", id, ":", r)
                #endif
            }
        } while envoiTextesARefaire
    }

    // MARK: - Un « Sans titre » nommé d'après son titre, sur le Mac (1.7)

    /// 1.7 — Les documents renommés sur le Mac depuis un autre appareil (Patrick, 14/12/2026 : un
    /// « Sans titre » créé sur un appareil restait « Sans titre » sur l'autre, qui ne pouvait plus
    /// le renommer — et ce qu'on y écrivait était refusé par le Mac). La copie en cache, le récent de
    /// l'accueil, le texte en attente et le document lu prennent le nouveau nom ; un lecteur ouvert
    /// le suit (`okiaDocumentRenomme`). Rien pour un document que cet appareil n'a jamais ouvert.
    private func appliquerRenommages(_ renommes: [String: String]?) {
        guard let renommes, !renommes.isEmpty else { return }
        let fm = FileManager.default
        for (ancien, nouvel) in renommes where ancien != nouvel {
            guard let avant = Self.cheminCache(ancien), let apres = Self.cheminCache(nouvel) else { continue }
            let copie = fm.fileExists(atPath: avant.path)
            let enAttente = Self.texteEnAttente(ancien)
            let recent = RecentFilesStore.partage.contientNote(url: avant)
            guard copie || enAttente || recent || documentLu == ancien else { continue }
            if copie {
                try? fm.createDirectory(at: apres.deletingLastPathComponent(), withIntermediateDirectories: true)
                if fm.fileExists(atPath: apres.path) { try? fm.removeItem(at: avant) }
                else { try? fm.moveItem(at: avant, to: apres) }
            }
            Self.renommerDansIndex(ancien, en: nouvel, fichier: apres)
            if enAttente { Self.renommerTexteEnAttente(ancien, en: nouvel) }
            if recent { RecentFilesStore.partage.remplacer(avant, par: apres) }
            if documentLu == ancien { documentLu = nouvel }
            NotificationCenter.default.post(name: .okiaDocumentRenomme, object: nil,
                                            userInfo: ["de": avant.cheminComparable, "vers": apres])
            #if DEBUG
            print("[client] renommé sur le Mac :", ancien, "→", nouvel)
            #endif
        }
    }

    /// Le texte en attente d'un document renommé part sous son nouveau nom.
    nonisolated private static func renommerTexteEnAttente(_ ancien: String, en nouvel: String) {
        var t = textesEnAttente()
        guard let x = t.removeValue(forKey: ancien) else { return }
        if t[nouvel] == nil { t[nouvel] = x }
        garderTextes(t)
    }

    /// À la fermeture de l'éditeur, un document du Mac encore nommé « Sans titre » prend le nom de
    /// son titre — c'est le Mac, qui garde le fichier, qui le renomme (Patrick, 8/12/2026 : « Je
    /// vois toujours sans titre alors qu'il y en a un »). Son texte part d'abord : le Mac renomme
    /// d'après le texte qu'il a. La copie en cache suit le nouveau nom. Rend la nouvelle copie, ou
    /// nil : rien à renommer, le texte pas encore parti, le Mac injoignable ou d'une version
    /// antérieure (l'outil lui manque).
    func renommerSelonTitre(fichier: URL, texte: String) async -> URL? {
        guard actif, let id = Self.idDuCache(fichier), id.hasPrefix("coffre:"),
              EditionDocument.nomSelonTitre(base: fichier.deletingPathExtension().lastPathComponent,
                                            texte: texte, defaut: tr("Sans titre")) != nil else { return nil }
        // Le dernier texte doit être chez le Mac : un envoi peut être en cours, on l'attend un peu.
        for _ in 0..<20 where Self.texteEnAttente(id) {
            await envoyerTextesEnAttente()
            if Self.texteEnAttente(id) { try? await Task.sleep(for: .milliseconds(500)) }
        }
        guard !Self.texteEnAttente(id),
              let r = try? await appeler("mdviewer_app_rename_by_title", ["id": id], delai: 30),
              r["renamed"] as? Bool == true, let nouvel = r["id"] as? String,
              let ancien = Self.cheminCache(id), let local = Self.cheminCache(nouvel) else { return nil }
        let fm = FileManager.default
        try? fm.createDirectory(at: local.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: local.path) { try? fm.removeItem(at: local) }
        guard (try? fm.moveItem(at: ancien, to: local)) != nil else { return nil }
        // 1.7 : nommé par ses champs (`filename_from`), le document a pris ce nom pour titre chez le
        // Mac ; la copie d'ici aussi, sinon la synchronisation suivante l'apporte comme un changement
        // « Depuis votre lecture… » (essai client / serveur du 16/12/2026).
        let base = fichier.deletingPathExtension().lastPathComponent, defaut = tr("Sans titre")
        let estDefaut: (String) -> Bool = { EditionDocument.estNomParDefaut($0, defaut: defaut) }
        if let titre = EditionDocument.nomSelonTitre(base: base, texte: texte, defaut: defaut),
           NomDepuisChamps.nomPourFichier(base: base, texte: texte, estDefaut: estDefaut) != nil,
           let lu = try? Data(contentsOf: local),
           let repris = NomDepuisChamps.titresRepris(MarkdownLoader.decode(lu), nom: titre, base: base, estDefaut: estDefaut) {
            try? Data(repris.utf8).write(to: local, options: .atomic)
        }
        VersionsLues.suivre(de: ancien, vers: local)
        if let m = r["modified"] as? Double {
            try? fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: m)], ofItemAtPath: local.path)
        }
        Self.renommerDansIndex(id, en: nouvel, fichier: local)
        Task { await synchroniser() }
        return local
    }

    /// 1.7 — Supprimer un document du Mac depuis cet appareil : il va à la Corbeille du Mac (Patrick,
    /// 12/12/2026), d'où on le reprend. Retiré d'ici tout de suite ; la synchronisation suit.
    func mettreALaCorbeille(_ id: String) async throws {
        let r = try await appeler("mdviewer_app_trash_document", ["id": id], delai: 30)
        guard r["trashed"] as? Bool == true else { throw Erreur.reponse(tr("Le Mac n'a pas mis le document à la Corbeille.")) }
        await Task.detached { BaseCoffre.partage.retirer([id]) }.value
        AnalyseCoffre.partage.index[OutilsAppareils.idAnalyse(id)] = nil
        if let local = Self.cheminCache(id) { RecentFilesStore.partage.retirer(url: local) }
        await RechercheCoffre.partage.rechargerDepuisLaBase()
        Task { await synchroniser() }
    }

    /// L'entrée du cache suit le document renommé : son identifiant, et son fichier principal.
    nonisolated private static func renommerDansIndex(_ ancien: String, en nouvel: String, fichier: URL) {
        verrouCache.lock(); defer { verrouCache.unlock() }
        var i = lireIndex()
        guard var e = i.removeValue(forKey: ancien) else { return }
        let base = dossierCache.standardizedFileURL.path + "/"
        let rel = String(fichier.standardizedFileURL.path.dropFirst(base.count))
        let nomAncien = (ancien as NSString).lastPathComponent
        e.fichiers = e.fichiers.map { ($0 as NSString).lastPathComponent == nomAncien ? rel : $0 }
        i[nouvel] = e
        ecrireIndex(i)
    }

    // MARK: - Le diagramme des entités, gardé dans le fichier du Mac (1.6)

    private static let cleBalises = "okia.client.balisesEntitesEnAttente"

    /// La balise du diagramme des entités d'un document du Mac part au Mac, qui l'écrit dans son
    /// fichier (`BaliseEntites`) ; le Mac injoignable, elle attend la synchronisation suivante. La
    /// dernière balise d'un document l'emporte.
    func envoyerBalise(fichier: URL, json: String) {
        guard let id = Self.idDuCache(fichier) else { return }
        var attente = Self.balisesEnAttente()
        attente[id] = json
        Self.garderBalises(attente)
        Task { await envoyerBalisesEnAttente() }
    }

    private static func balisesEnAttente() -> [String: String] {
        UserDefaults.standard.dictionary(forKey: cleBalises) as? [String: String] ?? [:]
    }

    private static func garderBalises(_ b: [String: String]) {
        if b.isEmpty { UserDefaults.standard.removeObject(forKey: cleBalises) }
        else { UserDefaults.standard.set(b, forKey: cleBalises) }
    }

    /// Envoie ce qui attend. Un Mac injoignable, ou d'avant l'outil : la balise reste, sans retenir
    /// les annotations qui suivent.
    private func envoyerBalisesEnAttente() async {
        guard actif else { return }
        for (id, json) in Self.balisesEnAttente() {
            guard let r = try? await appeler("mdviewer_app_set_entities_tag", ["id": id, "json": json]) else { break }
            var attente = Self.balisesEnAttente()
            if attente[id] == json { attente[id] = nil }
            Self.garderBalises(attente)
            if r["written"] as? Bool == true, let m = r["modified"] as? Double, let local = Self.cheminCache(id) {
                try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: m)], ofItemAtPath: local.path)
            }
            #if DEBUG
            print("[client] balise des entités de", id, ":", r)
            #endif
        }
    }

    // MARK: - Les corrections d'entités (1.6)

    private static let cleCorrections = "okia.client.correctionsEnAttente"
    private static let cleCorrectionsToutes = "okia.client.correctionsToutesEnvoyees"

    /// Une correction faite ici part au Mac ; le Mac injoignable, elle attend la synchronisation
    /// suivante. La dernière correction d'un nom l'emporte.
    func envoyerCorrection(_ t: CorrectionTransmise) {
        var attente = Self.correctionsEnAttente()
        attente[EntiteDocument.cle(t.nom)] = t
        Self.garderCorrections(attente)
        Task { await envoyerCorrectionsEnAttente() }
    }

    private static func correctionsEnAttente() -> [String: CorrectionTransmise] {
        UserDefaults.standard.data(forKey: cleCorrections)
            .flatMap { try? JSONDecoder().decode([String: CorrectionTransmise].self, from: $0) } ?? [:]
    }

    private static func garderCorrections(_ c: [String: CorrectionTransmise]) {
        if c.isEmpty { UserDefaults.standard.removeObject(forKey: cleCorrections) }
        else if let d = try? JSONEncoder().encode(c) { UserDefaults.standard.set(d, forKey: cleCorrections) }
    }

    /// Envoie ce qui attend. La première fois, aussi toutes les corrections d'avant (faites ici avant
    /// le build 230) — le Mac ne les prend que pour les noms qu'il n'a pas corrigés lui-même.
    func envoyerCorrectionsEnAttente() async {
        guard actif else { return }
        let defauts = UserDefaults.standard
        if !defauts.bool(forKey: Self.cleCorrectionsToutes) {
            let toutes = CorrectionsEntites.partage.toutes
            if !toutes.isEmpty, let d = try? JSONEncoder().encode(toutes), let texte = String(data: d, encoding: .utf8) {
                guard (try? await appeler("mdviewer_app_set_corrections", ["changes": texte, "fill": true])) != nil else { return }
            }
            defauts.set(true, forKey: Self.cleCorrectionsToutes)
        }
        let attente = Self.correctionsEnAttente()
        guard !attente.isEmpty, let d = try? JSONEncoder().encode(Array(attente.values)),
              let texte = String(data: d, encoding: .utf8) else { return }
        guard (try? await appeler("mdviewer_app_set_corrections", ["changes": texte])) != nil else { return }
        // Parties : elles quittent la file, sauf une correction refaite entre-temps.
        var reste = Self.correctionsEnAttente()
        for (cle, t) in attente where reste[cle] == t { reste[cle] = nil }
        Self.garderCorrections(reste)
    }

    /// Le « chemin » d'un document du Mac dans la base du client : il n'a pas de fichier ici.
    nonisolated static func chemin(_ id: String) -> String { "mac:" + id }

    // MARK: - Le jeton

    private static let service = "ch.ok-ia.markdownviewer.mcp"
    private static let compte = "client"

    static func jeton() -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: compte, kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var r: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    private static func ecrireJeton(_ j: String?) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: compte]
        SecItemDelete(q as CFDictionary)
        guard let j else { return }
        var n = q
        n[kSecValueData as String] = Data(j.utf8)
        n[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(n as CFDictionary, nil)
    }
}

/// Un POST HTTP/1.1 par Network.framework, comme le serveur l'écoute (`ServeurMCPCoffre`).
/// `URLSession` refusait `http://100.x…` : App Transport Security exige HTTPS hors du réseau local,
/// même dans le tunnel chiffré de Tailscale ; Network.framework n'y est pas soumis, et l'app n'a
/// pas à demander d'exception à ATS. Le serveur répond avec `Content-Length` et ferme.
enum HTTPBrut {
    enum Erreur: LocalizedError {
        case delai, ferme, reponse(Int)
        var errorDescription: String? {
            switch self {
            case .delai: return tr("Le Mac ne répond pas.")
            case .ferme: return tr("Le Mac a fermé la connexion.")
            case .reponse(let c): return tr("Le Mac a répondu %d.", c)
            }
        }
    }

    static func post(hote: String, port: Int, chemin: String, jeton: String, corps: Data, delai: TimeInterval) async throws -> Data {
        guard let p = NWEndpoint.Port(rawValue: UInt16(clamping: port)) else { throw Erreur.ferme }
        let conn = NWConnection(host: NWEndpoint.Host(hote), port: p, using: .tcp)
        let hoteEntete = hote.contains(":") ? "[\(hote)]" : hote
        var requete = "POST \(chemin) HTTP/1.1\r\nHost: \(hoteEntete):\(port)\r\n"
        requete += "Content-Type: application/json\r\nAuthorization: Bearer \(jeton)\r\n"
        requete += "Content-Length: \(corps.count)\r\nConnection: close\r\n\r\n"
        var paquet = Data(requete.utf8)
        paquet.append(corps)
        let file = DispatchQueue(label: "ch.ok-ia.client-mac")
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (suite: CheckedContinuation<Data, Error>) in
                let fin = UneFin(suite, conn)
                file.asyncAfter(deadline: .now() + delai) { fin.terminer(.failure(Erreur.delai)) }
                conn.stateUpdateHandler = { etat in
                    switch etat {
                    case .ready:
                        conn.send(content: paquet, completion: .contentProcessed { e in
                            if let e { fin.terminer(.failure(e)); return }
                            lire(conn, Data(), fin)
                        })
                    case .failed(let e): fin.terminer(.failure(e))
                    case .waiting(let e):
                        // Pas de chemin vers le Mac (Wi-Fi coupé, Tailscale qui change de réseau, Mac
                        // éteint) : on échoue tout de suite, plutôt que d'attendre que le réseau revienne.
                        fin.terminer(.failure(e))
                    default: break
                    }
                }
                conn.start(queue: file)
            }
        } onCancel: { conn.cancel() }
    }

    private static func lire(_ conn: NWConnection, _ deja: Data, _ fin: UneFin) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { data, _, complet, erreur in
            var tout = deja
            if let data { tout.append(data) }
            if let r = analyser(tout) { fin.terminer(r); return }
            if let erreur { fin.terminer(.failure(erreur)); return }
            if complet { fin.terminer(analyser(tout, fini: true) ?? .failure(Erreur.ferme)); return }
            lire(conn, tout, fin)
        }
    }

    /// Le corps, une fois arrivé en entier (`Content-Length`, ou la connexion fermée).
    private static func analyser(_ d: Data, fini: Bool = false) -> Result<Data, Error>? {
        guard let sep = d.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let entete = String(decoding: d[..<sep.lowerBound], as: UTF8.self)
        let lignes = entete.components(separatedBy: "\r\n")
        let statut = lignes.first?.split(separator: " ").dropFirst().first.flatMap { Int($0) } ?? 0
        let longueur = lignes.first { $0.lowercased().hasPrefix("content-length:") }
            .flatMap { Int($0.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)) }
        let corps = d[sep.upperBound...]
        if let longueur {
            guard corps.count >= longueur else { return nil }
            return statut == 200 ? .success(Data(corps.prefix(longueur))) : .failure(Erreur.reponse(statut))
        }
        guard fini else { return nil }
        return statut == 200 ? .success(Data(corps)) : .failure(Erreur.reponse(statut))
    }

    /// Une seule réponse : la première (le corps, une erreur ou le délai) ; la connexion fermée.
    private final class UneFin: @unchecked Sendable {
        private var suite: CheckedContinuation<Data, Error>?
        private let conn: NWConnection
        private let verrou = NSLock()
        init(_ s: CheckedContinuation<Data, Error>, _ c: NWConnection) { suite = s; conn = c }
        func terminer(_ r: Result<Data, Error>) {
            verrou.lock(); let s = suite; suite = nil; verrou.unlock()
            guard let s else { return }
            conn.cancel()
            s.resume(with: r)
        }
    }
}

