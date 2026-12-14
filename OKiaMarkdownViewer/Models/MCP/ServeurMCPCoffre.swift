import Foundation
import Network
import Security
import Combine

/// 1.6 — Le serveur MCP du coffre (Mac, option Analytic ; TACHES-1.6.md, point B).
///
/// Claude, Codex, Copilot ou un autre assistant lisent le coffre par ses outils : chercher,
/// lister, lire un document par sections, les entités. **Rien que de la lecture** : aucun outil
/// n'écrit, n'efface, ne déplace ni ne sort du coffre, et aucun ne fait de requête réseau.
///
/// - **Coupé par défaut**, ouvert par l'utilisateur dans les réglages.
/// - **Ce Mac seulement** : l'écoute se lie à `127.0.0.1`. Aucune autre machine ne le joint.
///   Sauf en mode fournisseur (1.6, `ModeCoffre`, PLAN-FOURNISSEUR-CLIENT.md) : le même port
///   écoute aussi sur les adresses Tailscale de ce Mac, pour les appareils reliés, chacun avec son
///   jeton (`AppareilsRelies`) ; toute connexion qui ne vient ni de ce Mac ni de Tailscale est
///   fermée avant d'être lue, et un jeton d'assistant n'est admis que de ce Mac.
/// - **Aussi par Tailscale, pour les assistants** (réglage `cleTailscale`, coupé par défaut ;
///   TACHES-1.6.md, lot 1, « la portée Tailscale ») : un assistant sur une autre machine du réseau
///   Tailscale de l'utilisateur (un MacBook, un PC, un serveur) lit le coffre avec le même jeton.
///   Les mêmes écoutes que pour les appareils reliés ; toujours rien hors de ce Mac et de Tailscale.
/// - **Un jeton** obligatoire (`Authorization: Bearer mdv_…`), gardé dans le trousseau,
///   renouvelable. `initialize` passe sans lui (un client doit pouvoir découvrir le serveur) ;
///   `tools/list` sans jeton rend une liste vide ; un jeton faux est refusé.
/// - **Pas de page web** : une requête qui porte un en-tête `Origin` (un navigateur) est refusée,
///   contre la résolution DNS détournée.
/// - Le journal « Ce que les assistants ont lu » garde l'outil, le document et l'heure, jamais ce
///   qui a été cherché.
///
/// Repris de fornews.ai Agence (`ServeurMCPAgence`) : même transport, mêmes garde-fous.
@MainActor
final class ServeurMCPCoffre: ObservableObject {
    static let partage = ServeurMCPCoffre()
    static let port: UInt16 = {
        #if DEBUG
        // OKIA_MCP_PORT : un autre port au simulateur, quand le md Viewer du Mac tient déjà 5287.
        if let p = ProcessInfo.processInfo.environment["OKIA_MCP_PORT"].flatMap(UInt16.init) { return p }
        #endif
        return 5287
    }()
    static let cleReglage = "okia.mcp.actif"
    /// Les assistants aussi par Tailscale, pas seulement de ce Mac.
    static let cleTailscale = "okia.mcp.tailscale"

    struct Lecture: Identifiable {
        let id = UUID()
        let date: Date
        let outil: String
        let document: String?
        /// L'appareil relié qui a lu ; nil : un assistant.
        var appareil: String? = nil
    }

    /// Qui présente le jeton : un assistant (sur ce Mac), ou un appareil relié.
    enum Porteur {
        case assistant
        case appareil(AppareilRelie)
        var nomAppareil: String? { if case .appareil(let a) = self { return a.nom } else { return nil } }
    }

    @Published private(set) var actif = false
    @Published private(set) var erreur: String?
    @Published private(set) var journal: [Lecture] = []
    @Published private(set) var jeton: String = ""

    /// 1.6 (build 238) — un client venu avec le jeton des assistants : le nom et la version qu'il
    /// donne en se branchant (`clientInfo` de `initialize` : « claude-code 2.1 », « codex-mcp-client
    /// 0.5 »), et sa dernière requête. En mémoire seulement (Patrick, 4/12/2026 : « dans le serveur
    /// voir les clients connectés avec les versions », « selon les tokens »).
    struct ClientAssistant: Identifiable, Equatable {
        var id: String { nom }
        let nom: String
        var version: String?
        var vu: Date
        /// L'en-tête User-Agent de son `initialize` : ses requêtes suivantes s'y reconnaissent.
        var agent: String?
    }
    @Published private(set) var clientsAssistants: [ClientAssistant] = []
    /// 1.7 (Atelier) — la session MCP de chaque assistant (`Mcp-Session-Id`, donnée à son
    /// `initialize`) : son nom et sa version. Deux clients au même User-Agent (deux Claude Code, deux
    /// ponts `mcp-remote`) ne se confondent plus dans les révisions. Un client qui ne la renvoie pas
    /// retombe sur le User-Agent.
    private var sessionsAssistants: [String: (nom: String, version: String?, debut: Date)] = [:]
    /// Un assistant est connecté s'il a fait une requête dans les cinq minutes : il ne parle que
    /// quand on lui pose une question.
    static let delaiAssistantConnecte: TimeInterval = 300

    private var listener: NWListener?
    private var suiviAchat: AnyCancellable?
    /// Mode fournisseur : une écoute par adresse Tailscale de ce Mac, sur le même port.
    private var ecoutesTailscale: [String: NWListener] = [:]
    /// Les adresses Tailscale où le serveur écoute (vide : Tailscale n'est pas connecté).
    @Published private(set) var adressesTailscale: [String] = []
    private var suiviReseau: NWPathMonitor?
    private var fournisseur: Bool { ModeCoffre.courant == .fournisseur }
    /// Les assistants admis par Tailscale : le serveur leur est ouvert, et la portée Tailscale choisie.
    private var assistantsParTailscale: Bool {
        UserDefaults.standard.bool(forKey: Self.cleReglage) && UserDefaults.standard.bool(forKey: Self.cleTailscale)
    }
    /// Écouter sur les adresses Tailscale : pour les appareils reliés, ou pour les assistants.
    /// L'Atelier d'un Mac client n'écoute que ce Mac : ses assistants sont les siens.
    private var ecouteTailscale: Bool { (fournisseur || assistantsParTailscale) && ModeCoffre.courant != .client }

    var url: String { "http://127.0.0.1:\(Self.port)/mcp" }

    /// L'adresse du serveur pour une autre machine du réseau Tailscale (IPv4 d'abord), nil sans
    /// écoute Tailscale.
    var urlTailscale: String? {
        guard let a = adressesTailscale.first(where: { $0.contains(".") }) ?? adressesTailscale.first else { return nil }
        return "http://\(a.contains(":") ? "[" + a + "]" : a):\(Self.port)/mcp"
    }

    /// Le serveur sort avec la 1.6 : vrai depuis le passage en 1.6 (29/11/2026), il paraît dans les
    /// builds Release du Mac (TestFlight, App Store), toujours coupé par défaut. Faux, ils n'en
    /// montrent rien et ne l'ouvrent jamais (la 1.5.1 est sortie ainsi) : le remettre à faux pour
    /// un correctif 1.5.x tiré de cette branche. En DEBUG, il reste là : sur Mac, et au simulateur
    /// avec OKIA_MCP.
    nonisolated static let publie = true

    nonisolated static var possible: Bool {
        #if DEBUG
        #if targetEnvironment(macCatalyst)
        return true
        #else
        return ProcessInfo.processInfo.environment["OKIA_MCP"] != nil
        #endif
        #else
        #if targetEnvironment(macCatalyst)
        return publie
        #else
        return false
        #endif
        #endif
    }

    private init() {
        jeton = Trousseau.lire() ?? ""
    }

    /// Au lancement : le serveur suit le réglage et l'achat de l'option.
    func brancher() {
        #if DEBUG
        // OKIA_MCP : le serveur ouvert au simulateur ; OKIA_MCP_JETON=<jeton> : un jeton connu, pour
        // l'interroger depuis le terminal.
        let env = ProcessInfo.processInfo.environment
        if env["OKIA_MCP"] != nil { UserDefaults.standard.set(true, forKey: Self.cleReglage) }
        if let j = env["OKIA_MCP_JETON"], !j.isEmpty { Trousseau.ecrire(j); jeton = j }
        if let j = env["OKIA_APPAREIL_JETON"], !j.isEmpty { AppareilsRelies.partage.ajouterEssai(jeton: j) }
        #endif
        suiviAchat = AchatAnalytic.partage.$achete.removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { self?.appliquerReglage() }
        }
    }

    /// Au lancement, et quand le réglage ou l'achat changent.
    func appliquerReglage() {
        let assistants = UserDefaults.standard.bool(forKey: Self.cleReglage)
        // 1.7 — En mode client, ce Mac ne lit pas son disque : son serveur n'aurait qu'un coffre vide
        // (ou un ancien coffre local) à montrer. L'assistant se branche sur le Mac fournisseur
        // (Patrick, 8/12/2026 : « Renvoyer vers l'iMac »).
        // 1.7, plus tard le même jour (Patrick, 11/12/2026 : le serveur dans une armoire, on écrit
        // sur le MacBook) : le Mac client ouvre l'Atelier, l'édition seule — jamais le coffre.
        let client = ModeCoffre.courant == .client
        let voulu = Self.possible && AchatAnalytic.partage.acces && (client ? assistants : (assistants || fournisseur))
        if voulu { demarrer() } else { arreter() }
        // Le coffre relu de lui-même tant que le serveur tourne : les appareils et les assistants
        // trouvent les nouveaux documents prêts (Patrick, 30/11/2026).
        if voulu { VeilleCoffreMac.partage.demarrer() } else { VeilleCoffreMac.partage.arreter() }
        actualiserTailscale()
    }

    /// Mode fournisseur : écouter sur chaque adresse Tailscale de ce Mac (et cesser sur celles qui
    /// ont disparu). Rappelé quand le réseau change : Tailscale peut se connecter après md Viewer.
    func actualiserTailscale() {
        let voulues: [String: NWEndpoint.Host] = (listener != nil && ecouteTailscale)
            ? Dictionary(AdressesTailscale.locales().map { (AdressesTailscale.texte($0), $0) }, uniquingKeysWith: { a, _ in a })
            : [:]
        for (adresse, l) in ecoutesTailscale where voulues[adresse] == nil {
            l.cancel()
            ecoutesTailscale[adresse] = nil
        }
        for (adresse, hote) in voulues where ecoutesTailscale[adresse] == nil {
            if let l = ecouter(sur: hote, principale: false) { ecoutesTailscale[adresse] = l }
        }
        adressesTailscale = ecoutesTailscale.keys.sorted()
        if ecouteTailscale, listener != nil, suiviReseau == nil {
            let m = NWPathMonitor()
            m.pathUpdateHandler = { [weak self] _ in
                Task { @MainActor in self?.actualiserTailscale() }
            }
            m.start(queue: .main)
            suiviReseau = m
        } else if !(ecouteTailscale && listener != nil) {
            suiviReseau?.cancel()
            suiviReseau = nil
        }
    }

    func demarrer() {
        guard listener == nil else { return }
        if jeton.isEmpty { renouvelerJeton() }
        // Ce Mac seulement : la boucle locale, invisible depuis tout réseau.
        listener = ecouter(sur: .ipv4(.loopback), principale: true)
    }

    /// Une écoute sur le port du serveur, liée à cette adresse. `principale` : la boucle locale,
    /// dont l'état est celui du serveur.
    private func ecouter(sur hote: NWEndpoint.Host, principale: Bool) -> NWListener? {
        guard let port = NWEndpoint.Port(rawValue: Self.port) else { return nil }
        let p = NWParameters.tcp
        p.allowLocalEndpointReuse = true
        p.requiredLocalEndpoint = NWEndpoint.hostPort(host: hote, port: port)
        do {
            let l = try NWListener(using: p)
            if principale {
                l.stateUpdateHandler = { [weak self] etat in
                    Task { @MainActor in
                        guard let self else { return }
                        switch etat {
                        case .ready: self.actif = true; self.erreur = nil
                        case .failed(let e): self.actif = false; self.erreur = "\(e)"
                        case .waiting(let e): self.actif = false; self.erreur = "\(e)"
                        case .cancelled: self.actif = false
                        default: break
                        }
                    }
                }
            }
            l.newConnectionHandler = { [weak self] conn in
                // Ni de ce Mac ni de Tailscale : fermée avant d'être lue.
                guard case .hostPort(let distant, _) = conn.endpoint, AdressesTailscale.admise(distant) else {
                    conn.cancel()
                    return
                }
                conn.start(queue: .main)
                Task { @MainActor in await self?.gerer(conn) }
            }
            l.start(queue: .main)
            return l
        } catch {
            if principale { self.erreur = "\(error)" }
            return nil
        }
    }

    func arreter() {
        listener?.cancel()
        listener = nil
        for l in ecoutesTailscale.values { l.cancel() }
        ecoutesTailscale = [:]
        adressesTailscale = []
        suiviReseau?.cancel()
        suiviReseau = nil
        actif = false
    }

    /// Un nouveau jeton : l'ancien ne vaut plus rien, chaque assistant doit recevoir le nouveau.
    func renouvelerJeton() {
        let j = Self.nouveauJeton(prefixe: "mdv_")
        Trousseau.ecrire(j)
        jeton = j
        // Un nouveau jeton : les assistants branchés avec l'ancien ne passent plus.
        clientsAssistants = []
    }

    /// 256 bits au hasard, en base64 pour les URL.
    nonisolated static func nouveauJeton(prefixe: String) -> String {
        var octets = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, octets.count, &octets)
        return prefixe + Data(octets).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    func viderJournal() { journal = [] }

    /// Un client du jeton des assistants : noté à son `initialize`, puis à chaque requête (reconnu
    /// par son User-Agent, sinon le dernier branché). Au plus toutes les cinq secondes.
    private func noterAssistant(initialise info: [String: MCP.Valeur]?, agent: String?) {
        let maintenant = Date()
        if let info, let nom = info["name"]?.texteOuNil, !nom.isEmpty {
            let titre = info["title"]?.texteOuNil
            let c = ClientAssistant(nom: String((titre?.isEmpty == false ? titre! : nom).prefix(60)),
                                    version: info["version"]?.texteOuNil.map { String($0.prefix(30)) },
                                    vu: maintenant, agent: agent)
            clientsAssistants.removeAll { $0.nom == c.nom }
            clientsAssistants.insert(c, at: 0)
            if clientsAssistants.count > 12 { clientsAssistants.removeLast(clientsAssistants.count - 12) }
            return
        }
        let i = agent.flatMap { a in clientsAssistants.firstIndex { $0.agent == a } }
            ?? clientsAssistants.indices.max { clientsAssistants[$0].vu < clientsAssistants[$1].vu }
        guard let i, maintenant.timeIntervalSince(clientsAssistants[i].vu) > 5 else { return }
        clientsAssistants[i].vu = maintenant
    }

    func assistantConnecte(_ c: ClientAssistant, maintenant: Date = Date()) -> Bool {
        maintenant.timeIntervalSince(c.vu) < Self.delaiAssistantConnecte
    }

    /// Le nom de qui écrit : l'appareil relié, ou l'assistant reconnu à son User-Agent (sinon le
    /// dernier branché), avec sa version.
    private func auteurEcriture(_ qui: Porteur?, agent: String?, session: String?) -> String {
        if case .appareil(let a)? = qui { return a.nom }
        if let session, let s = sessionsAssistants[session] { return s.version.map { s.nom + " " + $0 } ?? s.nom }
        let c = agent.flatMap { a in clientsAssistants.first { $0.agent == a } } ?? clientsAssistants.first
        guard let c else { return tr("Un assistant") }
        return c.version.map { c.nom + " " + $0 } ?? c.nom
    }

    /// 1.7 : une écriture venue d'ailleurs, dans le journal des opérations (`JournalOperations`).
    private func noterOperation(_ outil: String, auteur: String, appareil: Bool, document: String?, resultat: Data) {
        let objet = (try? JSONSerialization.jsonObject(with: resultat)) as? [String: Any]
        let texte = ((objet?["content"] as? [[String: Any]])?.first?["text"] as? String) ?? ""
        let refus: String? = objet?["isError"] as? Bool == true ? texte : nil
        // Le document : celui que l'outil rend, sinon celui de sa réponse (un document créé).
        var doc = document
        if doc == nil, let d = texte.data(using: .utf8), let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] {
            doc = (j["path"] as? String) ?? (j["id"] as? String) ?? (j["name"] as? String)
        }
        if let d = doc, d.hasPrefix("coffre:") { doc = String(d.dropFirst("coffre:".count)) }
        JournalOperations.partage.noter(qui: auteur, appareil: appareil, outil: outil, document: doc, refus: refus)
    }

    private func noter(_ outil: String, _ document: String?, _ porteur: Porteur? = nil) {
        journal.insert(Lecture(date: Date(), outil: outil, document: document, appareil: porteur?.nomAppareil), at: 0)
        if journal.count > 300 { journal.removeLast(journal.count - 300) }
    }

    /// Comparaison à temps constant : la durée ne trahit pas où un jeton deviné diffère.
    nonisolated static func egaux(_ x: String, _ y: String) -> Bool {
        let a = Array(x.utf8), b = Array(y.utf8)
        guard !b.isEmpty, a.count == b.count else { return false }
        var difference: UInt8 = 0
        for i in 0..<a.count { difference |= a[i] ^ b[i] }
        return difference == 0
    }

    /// Le porteur de ce jeton. Un assistant : de ce Mac, ou par Tailscale si ce réglage est choisi
    /// (la connexion vient alors de Tailscale : les autres sont fermées avant d'être lues), serveur
    /// ouvert aux assistants. Un appareil relié : en mode fournisseur seulement.
    private func porteur(_ presente: String?, local: Bool) -> Porteur? {
        guard let presente else { return nil }
        // L'Atelier d'un Mac client : les assistants de ce Mac seuls, par la boucle locale
        // (Patrick, 11/12/2026 : « on n'accepte que des adresses locales sur la même machine »).
        if OutilsMCPCoffre.atelierSeul && !local { return nil }
        if local || assistantsParTailscale, UserDefaults.standard.bool(forKey: Self.cleReglage), !jeton.isEmpty, Self.egaux(presente, jeton) {
            return .assistant
        }
        if fournisseur, let a = AppareilsRelies.partage.appareil(jeton: presente) { return .appareil(a) }
        return nil
    }

    // MARK: - Routage

    private func gerer(_ conn: NWConnection) async {
        defer { conn.cancel() }
        var local = false
        if case .hostPort(let distant, _) = conn.endpoint {
            switch distant {
            case .ipv4(let a): local = a.isLoopback
            case .ipv6(let a): local = a.isLoopback || a.rawValue.elementsEqual([0,0,0,0,0,0,0,0,0,0,0xff,0xff,127,0,0,1])
            default: break
            }
        }
        guard let brut = await lire(conn), let http = RequeteHTTP(data: brut) else {
            await repondre(conn, 400, MCP.Reponse.echec(.absent, MCP.Code.analyse, "Requête illisible").serialiser())
            return
        }
        if let origine = http.entetes["origin"], !origine.isEmpty {
            await repondre(conn, 403, Data(#"{"error":"origine refusée"}"#.utf8))
            return
        }
        switch (http.methode, http.chemin) {
        case ("POST", "/mcp"):
            await gererMCP(conn, http, local: local)
        case ("GET", "/sante"):
            await repondre(conn, 200, Data(#"{"service":"md Viewer — MCP du coffre","etat":"ok"}"#.utf8))
        case ("GET", "/mcp"), ("DELETE", "/mcp"):
            await repondre(conn, 405, Data(#"{"error":"POST uniquement"}"#.utf8))
        default:
            await repondre(conn, 404, Data(#"{"error":"route inconnue"}"#.utf8))
        }
    }

    private func gererMCP(_ conn: NWConnection, _ http: RequeteHTTP, local: Bool) async {
        let qui = porteur(http.jetonPorteur, local: local)
        #if DEBUG
        // Tests MCP : un appel de la boucle locale qui se présente comme venu d'un autre appareil.
        let local = local && http.entetes["x-okia-essai-distant"] != "1"
        #endif
        guard let requete = MCP.Requete.depuis(http.corps) else {
            await repondre(conn, 400, MCP.Reponse.echec(.absent, MCP.Code.analyse, "JSON-RPC illisible").serialiser())
            return
        }
        if requete.estNotification {
            await repondre(conn, 202, Data())
            return
        }
        // 1.6 (build 238) : les clients du jeton des assistants, avec leur version.
        var enPlus: [String: String] = [:]
        if case .assistant? = qui {
            var info: [String: MCP.Valeur]?
            if requete.methode == "initialize", case .objet(let o)? = requete.parametres["clientInfo"] { info = o }
            noterAssistant(initialise: info, agent: http.entetes["user-agent"])
            if let info, let nom = info["name"]?.texteOuNil, !nom.isEmpty {
                let titre = info["title"]?.texteOuNil
                let id = UUID().uuidString.lowercased()
                if sessionsAssistants.count >= 64,
                   let vieille = sessionsAssistants.min(by: { $0.value.debut < $1.value.debut })?.key {
                    sessionsAssistants[vieille] = nil
                }
                sessionsAssistants[id] = (String((titre?.isEmpty == false ? titre! : nom).prefix(60)),
                                          info["version"]?.texteOuNil.map { String($0.prefix(30)) }, Date())
                enPlus["Mcp-Session-Id"] = id
            }
        }
        let reponse: MCP.Reponse
        switch requete.methode {
        case "initialize":
            reponse = .succes(requete.id, [
                "protocolVersion": MCP.versionProtocole,
                "capabilities": ["tools": ["listChanged": false],
                                 "resources": ["listChanged": false, "subscribe": false],
                                 "prompts": ["listChanged": false]],
                // 1.7 : un Mac client s'annonce comme l'Atelier, l'édition seule (Patrick, 11/12/2026).
                "serverInfo": OutilsMCPCoffre.atelierSeul
                    ? ["name": "md Viewer Atelier", "title": "md Viewer — Atelier (édition seule)", "version": Self.versionApp]
                    : ["name": "md Viewer", "title": "md Viewer — coffre", "version": Self.versionApp],
                "instructions": OutilsMCPCoffre.atelierSeul ? OutilsMCPCoffre.presentationAtelier
                    : local ? OutilsMCPCoffre.presentation : OutilsMCPCoffre.presentationDistante,
            ])
        case "tools/list":
            if http.jetonPorteur == nil {
                reponse = .succes(requete.id, ["tools": []])
            } else if let qui {
                // Les outils des appareils reliés : à eux seuls (`OutilsAppareils`).
                var outils = OutilsMCPCoffre.catalogueActif
                if case .appareil = qui, !OutilsMCPCoffre.atelierSeul { outils += OutilsAppareils.catalogue }
                reponse = .succes(requete.id, ["tools": outils.map(\.declaration)])
            } else {
                reponse = .echec(requete.id, MCP.Code.requeteInvalide, "Jeton refusé")
            }
        case "tools/call":
            guard qui != nil else {
                reponse = .echec(requete.id, MCP.Code.requeteInvalide, "Jeton refusé")
                break
            }
            guard let nom = requete.parametres["name"]?.texteOuNil else {
                reponse = .echec(requete.id, MCP.Code.parametresInvalides, "Paramètre « name » manquant")
                break
            }
            var estAppareil = false
            if case .appareil? = qui { estAppareil = true }
            let pourAppareil = estAppareil && !OutilsMCPCoffre.atelierSeul && OutilsAppareils.contient(nom)
            // L'Atelier seul (Mac client) : tout autre outil est inconnu ici.
            guard pourAppareil || OutilsMCPCoffre.catalogueActif.contains(where: { $0.nom == nom }) else {
                reponse = .echec(requete.id, MCP.Code.methodeInconnue, "Outil inconnu : \(nom)")
                break
            }
            var arguments: [String: MCP.Valeur] = [:]
            if case .objet(let o)? = requete.parametres["arguments"] { arguments = o }
            // 1.6 (build 238) : l'appareil relié dit sa version ; le Mac la montre dans sa liste.
            if pourAppareil, case .appareil(let a)? = qui, let v = arguments["app_version"]?.texteOuNil, !v.isEmpty {
                AppareilsRelies.partage.noterVersion(String(v.prefix(40)), de: a.id)
                // 1.7 : l'appareil a une version plus récente — une notification invite à mettre ce Mac à jour.
                MiseAJourApp.appareilVenu(nom: a.nom, version: String(v.prefix(40)))
            }
            // 1.7 : qui écrit — l'appareil relié, ou l'assistant tel qu'il s'est présenté. Il suit la
            // version gardée dans l'historique, et le journal des opérations.
            let auteur = auteurEcriture(qui, agent: http.entetes["user-agent"], session: http.entetes["mcp-session-id"])
            let (resultat, document) = await AuteurEcriture.$nom.withValue(auteur) {
                pourAppareil
                    ? await OutilsAppareils.executer(nom, arguments)
                    : await OutilsMCPCoffre.executer(nom, arguments)
            }
            noter(nom, document, qui)
            if OutilsAppareils.ecrivent.contains(nom) || OutilsMCPCoffre.ecrivent.contains(nom) {
                noterOperation(nom, auteur: auteur, appareil: estAppareil,
                               document: document ?? arguments["path"]?.texteOuNil ?? arguments["id"]?.texteOuNil,
                               resultat: resultat)
            }
            reponse = .succes(requete.id, brut: resultat)
        // Les ressources et les invites : comme les outils, une liste vide sans jeton, un refus
        // avec un jeton faux.
        case "resources/list", "resources/templates/list", "prompts/list":
            if http.jetonPorteur == nil {
                let cle = requete.methode == "prompts/list" ? "prompts"
                    : requete.methode == "resources/list" ? "resources" : "resourceTemplates"
                reponse = .succes(requete.id, [cle: [] as [Any]])
            } else if qui == nil {
                reponse = .echec(requete.id, MCP.Code.requeteInvalide, "Jeton refusé")
            } else if OutilsMCPCoffre.atelierSeul {
                // L'Atelier seul : ni les documents du coffre en ressources, ni ses invites.
                let cle = requete.methode == "prompts/list" ? "prompts"
                    : requete.methode == "resources/list" ? "resources" : "resourceTemplates"
                reponse = .succes(requete.id, [cle: [] as [Any]])
            } else if requete.methode == "prompts/list" {
                reponse = .succes(requete.id, ["prompts": InvitesMCPCoffre.declarations])
            } else if requete.methode == "resources/list" {
                reponse = .succes(requete.id, await RessourcesMCPCoffre.lister(curseur: requete.parametres["cursor"]?.texteOuNil))
            } else {
                reponse = .succes(requete.id, ["resourceTemplates": RessourcesMCPCoffre.modeles])
            }
        case "resources/read":
            guard qui != nil else {
                reponse = .echec(requete.id, MCP.Code.requeteInvalide, "Jeton refusé")
                break
            }
            guard let uri = requete.parametres["uri"]?.texteOuNil else {
                reponse = .echec(requete.id, MCP.Code.parametresInvalides, "Paramètre « uri » manquant")
                break
            }
            guard !OutilsMCPCoffre.atelierSeul else {
                reponse = .echec(requete.id, MCP.Code.ressourceIntrouvable, "L'Atelier n'a pas de ressources : le coffre est sur un autre Mac.")
                break
            }
            let lu = await RessourcesMCPCoffre.lire(uri)
            if let contenu = lu.contenu {
                // Le journal garde le document lu, comme pour mdviewer_get_document.
                noter("mdviewer_read_resource", lu.document, qui)
                reponse = .succes(requete.id, ["contents": [contenu]])
            } else {
                reponse = .echec(requete.id, MCP.Code.ressourceIntrouvable, lu.erreur ?? "Ressource introuvable")
            }
        case "prompts/get":
            guard qui != nil else {
                reponse = .echec(requete.id, MCP.Code.requeteInvalide, "Jeton refusé")
                break
            }
            guard !OutilsMCPCoffre.atelierSeul else {
                reponse = .echec(requete.id, MCP.Code.parametresInvalides, "L'Atelier n'a pas d'invites : le coffre est sur un autre Mac.")
                break
            }
            var arguments: [String: MCP.Valeur] = [:]
            if case .objet(let o)? = requete.parametres["arguments"] { arguments = o }
            let obtenu = InvitesMCPCoffre.obtenir(requete.parametres["name"]?.texteOuNil ?? "", arguments)
            if let resultat = obtenu.resultat {
                reponse = .succes(requete.id, resultat)
            } else {
                reponse = .echec(requete.id, MCP.Code.parametresInvalides, obtenu.erreur ?? "Invite inconnue")
            }
        case "ping":
            reponse = .succes(requete.id, [:])
        default:
            reponse = .echec(requete.id, MCP.Code.methodeInconnue, "Méthode inconnue : \(requete.methode)")
        }
        await repondre(conn, 200, reponse.serialiser(), entetes: enPlus)
    }

    static var versionApp: String {
        #if DEBUG
        // Essais : un Mac du coffre, ou un appareil, d'une autre version (OKIA_VERSION_APP=« 1.7 (314) »).
        if let v = ProcessInfo.processInfo.environment["OKIA_VERSION_APP"], !v.isEmpty { return v }
        #endif
        // Avec le build : « 1.6 (217) » dit d'un coup d'œil quel serveur répond.
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        return b.map { "\(v) (\($0))" } ?? v
    }

    // MARK: - Plomberie

    /// La taille la plus grande d'une requête lue en entier.
    static let tailleMaxRequete = 64 << 20

    private func lire(_ conn: NWConnection) async -> Data? {
        var accumule = Data()
        var attendu: Int?
        while true {
            let morceau: Data? = await withCheckedContinuation { suite in
                conn.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, fini, _ in
                    suite.resume(returning: fini && (data?.isEmpty ?? true) ? nil : data)
                }
            }
            guard let morceau, !morceau.isEmpty else { return accumule.isEmpty ? nil : accumule }
            accumule.append(morceau)
            // 1.7 — Jusqu'à 64 Mo : un appareil relié envoie le document entier, images intégrées
            // comprises. À 1 Mo, la requête était coupée, l'écriture échouait sans fin et la copie de
            // l'appareil restait figée (Patrick, 14/12/2026 : une capture collée sur l'iPad).
            if accumule.count > Self.tailleMaxRequete { return accumule }
            if attendu == nil, let fin = accumule.range(of: Data("\r\n\r\n".utf8)) {
                let entete = String(decoding: accumule[..<fin.lowerBound], as: UTF8.self).lowercased()
                let longueur = entete.components(separatedBy: "\r\n")
                    .first { $0.hasPrefix("content-length:") }
                    .flatMap { Int($0.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)) } ?? 0
                attendu = fin.upperBound + longueur
            }
            if let attendu, accumule.count >= attendu { return accumule }
        }
    }

    private func repondre(_ conn: NWConnection, _ statut: Int, _ corps: Data, entetes enPlus: [String: String] = [:]) async {
        let libelle = [200: "OK", 202: "Accepted", 400: "Bad Request", 403: "Forbidden",
                       404: "Not Found", 405: "Method Not Allowed"][statut] ?? "OK"
        var entetes = "HTTP/1.1 \(statut) \(libelle)\r\n"
        entetes += "Content-Type: application/json; charset=utf-8\r\n"
        entetes += "Content-Length: \(corps.count)\r\n"
        for (cle, valeur) in enPlus { entetes += "\(cle): \(valeur)\r\n" }
        entetes += "Connection: close\r\n\r\n"
        var paquet = Data(entetes.utf8)
        paquet.append(corps)
        await withCheckedContinuation { (suite: CheckedContinuation<Void, Never>) in
            conn.send(content: paquet, completion: .contentProcessed { _ in suite.resume() })
        }
    }
}

/// Le jeton du serveur, dans le trousseau de l'appareil (jamais synchronisé).
enum Trousseau {
    private static let service = "ch.ok-ia.markdownviewer.mcp"
    private static let compte = "jeton"

    static func lire() -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: compte, kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var r: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func ecrire(_ jeton: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: compte]
        SecItemDelete(q as CFDictionary)
        var a = q
        a[kSecValueData as String] = Data(jeton.utf8)
        a[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(a as CFDictionary, nil)
    }
}
