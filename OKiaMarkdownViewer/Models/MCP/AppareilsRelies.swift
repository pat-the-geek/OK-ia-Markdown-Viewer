import Foundation
import UIKit
import Network
import Security

// 1.6 — Un Mac fournisseur, des appareils clients (PLAN-FOURNISSEUR-CLIENT.md ; TACHES-1.6.md,
// « Un Mac fournisseur, des appareils clients »). Patrick, 30/11/2026 : trois modes, le Mac joint
// par Tailscale, « MCP pour ne pas ouvrir un autre port sur le Mac ».

/// Le rôle de l'appareil pour le coffre.
enum ModeCoffre: String, CaseIterable, Identifiable {
    /// Comme avant : l'appareil lit les fichiers et calcule tout lui-même.
    case autonome
    /// Un Mac : l'autonome, plus son serveur MCP ouvert aux appareils reliés.
    case fournisseur
    /// Sa propre base, remplie par le Mac relié ; jamais de lecture du disque.
    case client

    static let cle = "okia.coffre.mode"
    var id: String { rawValue }

    static var courant: ModeCoffre {
        let m = ModeCoffre(rawValue: UserDefaults.standard.string(forKey: cle) ?? "") ?? .autonome
        return disponibles.contains(m) ? m : .autonome
    }

    /// Fournisseur : là où le serveur MCP existe (le Mac ; le simulateur avec OKIA_MCP). Client :
    /// partout, depuis le build 209 (étapes 4 à 6 du plan faites, essai réel de Patrick).
    static var disponibles: [ModeCoffre] {
        var m: [ModeCoffre] = [.autonome]
        if ServeurMCPCoffre.possible { m.append(.fournisseur) }
        m.append(.client)
        return m
    }

    var libelle: String {
        switch self {
        case .autonome: return tr("Autonome")
        case .fournisseur: return tr("Fournisseur")
        case .client: return tr("Client")
        }
    }
}

/// Un appareil relié au Mac fournisseur : son nom, son jeton (« mdva_… »), quand il est venu.
struct AppareilRelie: Codable, Identifiable, Equatable {
    let id: String
    var nom: String
    let jeton: String
    let cree: Date
    var vu: Date?
    /// 1.6 (build 238) : la version de md Viewer sur l'appareil, « 1.6 (238) », qu'il dit à chaque
    /// synchronisation. Nil : un appareil d'un build plus ancien.
    var version: String?
}

/// Les appareils reliés à ce Mac, dans son trousseau (jamais synchronisé). Chacun a son jeton,
/// distinct de celui des assistants et révocable seul.
@MainActor
final class AppareilsRelies: ObservableObject {
    static let partage = AppareilsRelies()
    @Published private(set) var appareils: [AppareilRelie] = []
    /// 1.6 (build 238) : la dernière requête de chaque appareil, en mémoire seulement (Patrick,
    /// 4/12/2026 : « dans le serveur voir les clients connectés avec les versions »). Un appareil
    /// ouvert se synchronise toutes les vingt secondes.
    @Published private(set) var activite: [String: Date] = [:]
    /// Connecté : une requête dans la minute et demie.
    static let delaiConnecte: TimeInterval = 90

    private init() { appareils = Self.lire() }

    /// Un nouvel appareil, avec son jeton.
    func ajouter(nom: String) -> AppareilRelie {
        let a = AppareilRelie(id: UUID().uuidString, nom: nom.trimmingCharacters(in: .whitespaces),
                              jeton: ServeurMCPCoffre.nouveauJeton(prefixe: "mdva_"), cree: Date(), vu: nil)
        appareils.append(a)
        Self.ecrire(appareils)
        return a
    }

    #if DEBUG
    /// OKIA_APPAREIL_JETON=mdva_… : un appareil d'essai connu, pour interroger les outils des
    /// appareils depuis le terminal.
    func ajouterEssai(jeton: String) {
        guard jeton.hasPrefix("mdva_"), !appareils.contains(where: { $0.jeton == jeton }) else { return }
        appareils.append(AppareilRelie(id: UUID().uuidString, nom: "Essai", jeton: jeton, cree: Date(), vu: nil))
        Self.ecrire(appareils)
    }
    #endif

    func retirer(_ id: String) {
        appareils.removeAll { $0.id == id }
        activite[id] = nil
        Self.ecrire(appareils)
    }

    /// L'appareil de ce jeton (comparaison à temps constant), noté comme venu.
    func appareil(jeton presente: String) -> AppareilRelie? {
        guard presente.hasPrefix("mdva_"),
              let i = appareils.firstIndex(where: { ServeurMCPCoffre.egaux(presente, $0.jeton) }) else { return nil }
        // L'activité, au plus toutes les cinq secondes : la liste ne se redessine pas à chaque requête.
        if activite[appareils[i].id].map({ Date().timeIntervalSince($0) > 5 }) ?? true {
            activite[appareils[i].id] = Date()
        }
        // « Vu » au plus une fois par minute : le trousseau ne s'écrit pas à chaque requête.
        if appareils[i].vu.map({ Date().timeIntervalSince($0) > 60 }) ?? true {
            appareils[i].vu = Date()
            Self.ecrire(appareils)
        }
        return appareils[i]
    }

    /// L'appareil a-t-il fait une requête il y a moins d'une minute et demie ?
    func estConnecte(_ id: String, maintenant: Date = Date()) -> Bool {
        activite[id].map { maintenant.timeIntervalSince($0) < Self.delaiConnecte } ?? false
    }

    func nombreConnectes(maintenant: Date = Date()) -> Int {
        appareils.filter { estConnecte($0.id, maintenant: maintenant) }.count
    }

    /// La version que l'appareil vient de dire ; le trousseau ne s'écrit que si elle change.
    func noterVersion(_ version: String, de id: String) {
        guard let i = appareils.firstIndex(where: { $0.id == id }), appareils[i].version != version else { return }
        appareils[i].version = version
        Self.ecrire(appareils)
    }

    // MARK: Le trousseau

    private static let service = "ch.ok-ia.markdownviewer.mcp"
    private static let compte = "appareils"

    private static func lire() -> [AppareilRelie] {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: compte, kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var r: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return [] }
        return (try? JSONDecoder().decode([AppareilRelie].self, from: d)) ?? []
    }

    private static func ecrire(_ a: [AppareilRelie]) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: compte]
        SecItemDelete(q as CFDictionary)
        guard let d = try? JSONEncoder().encode(a) else { return }
        var n = q
        n[kSecValueData as String] = d
        n[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(n as CFDictionary, nil)
    }

    // MARK: L'appairage

    /// Le nom de ce Mac, tel que l'appareil client l'affiche (« Coffre de iMac de Patrick »).
    /// `UIDevice.current.name` ne rend sur Mac qu'un nom générique, « iPad » (Patrick, 30/11/2026 :
    /// « pourquoi le coffre s'appelle coffre de iPad ? alors que je suis sur le iMac ») : le nom
    /// réseau local du Mac (« iMac-de-Patrick.local ») ne le redonne pas toujours : le routeur peut
    /// en imposer un, une adresse matérielle (Patrick, 1/12/2026 : « Coffre de 36:67:a1:7c:b6:cb »).
    /// Le nom de l'ordinateur vient donc du module AppKit (`NomDuMacMd`) ; le nom réseau ne sert
    /// qu'en secours, et seulement s'il ressemble à un nom.
    nonisolated static var nomDeCeMac: String {
        #if targetEnvironment(macCatalyst)
        if let classe = NSClassFromString("NomDuMacMd"),
           let nom = (classe as AnyObject).perform(NSSelectorFromString("nom"))?.takeUnretainedValue() as? String,
           !nom.trimmingCharacters(in: .whitespaces).isEmpty {
            return nom
        }
        var tampon = [CChar](repeating: 0, count: 256)
        if gethostname(&tampon, tampon.count) == 0 {
            var nom = String(cString: tampon)
            if nom.hasSuffix(".local") { nom = String(nom.dropLast(".local".count)) }
            nom = nom.replacingOccurrences(of: "-", with: " ").trimmingCharacters(in: .whitespaces)
            // Une adresse matérielle (« 36:67:a1:7c:b6:cb », « 36 67 a1 … ») n'est pas un nom.
            let materielle = nom.range(of: #"^([0-9a-fA-F]{2}[:\s]){5}[0-9a-fA-F]{2}$"#, options: .regularExpression) != nil
            if !nom.isEmpty, !materielle, nom.lowercased() != "localhost" { return nom }
        }
        return "Mac"
        #else
        return UIDevice.current.name
        #endif
    }

    /// Le lien du code QR : l'adresse du Mac, le port, le jeton, les noms. L'appareil photo de
    /// l'iPhone l'ouvre dans md Viewer (`mdviewer://`).
    static func lienAppairage(_ a: AppareilRelie, hote: String, nomMac: String) -> URL? {
        var c = URLComponents()
        c.scheme = "mdviewer"
        c.host = "relier"
        c.queryItems = [URLQueryItem(name: "h", value: hote), URLQueryItem(name: "p", value: String(ServeurMCPCoffre.port)),
                        URLQueryItem(name: "j", value: a.jeton), URLQueryItem(name: "n", value: a.nom),
                        URLQueryItem(name: "m", value: nomMac)]
        return c.url
    }
}

/// Les adresses Tailscale : `100.64.0.0/10` et `fd7a:115c:a1e0::/48`. Le serveur n'écoute que sur
/// celles de ce Mac, et n'admet une connexion que de la boucle locale ou de l'une d'elles.
enum AdressesTailscale {
    static func estTailscale(ipv4 o: [UInt8]) -> Bool {
        o.count == 4 && o[0] == 100 && (64...127).contains(o[1])
    }

    static func estTailscale(ipv6 o: [UInt8]) -> Bool {
        o.count == 16 && o[0] == 0xfd && o[1] == 0x7a && o[2] == 0x11 && o[3] == 0x5c && o[4] == 0xa1 && o[5] == 0xe0
    }

    /// Une connexion admise : de ce Mac, ou d'un appareil du réseau Tailscale.
    static func admise(_ hote: NWEndpoint.Host) -> Bool {
        switch hote {
        case .ipv4(let a): return a.isLoopback || estTailscale(ipv4: [UInt8](a.rawValue))
        case .ipv6(let a):
            if a.isLoopback { return true }
            let o = [UInt8](a.rawValue)
            // Une adresse IPv4 dans IPv6 (::ffff:100.x.y.z).
            if o.count == 16, o[0..<10].allSatisfy({ $0 == 0 }), o[10] == 0xff, o[11] == 0xff {
                let v4 = Array(o[12...])
                return v4 == [127, 0, 0, 1] || estTailscale(ipv4: v4)
            }
            return estTailscale(ipv6: o)
        default: return false
        }
    }

    /// Les adresses Tailscale de ce Mac (vide : Tailscale n'est pas connecté).
    static func locales() -> [NWEndpoint.Host] {
        var r: [NWEndpoint.Host] = []
        var liste: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&liste) == 0, let premier = liste else { return [] }
        defer { freeifaddrs(liste) }
        var p: UnsafeMutablePointer<ifaddrs>? = premier
        while let i = p {
            defer { p = i.pointee.ifa_next }
            guard let sa = i.pointee.ifa_addr else { continue }
            switch Int32(sa.pointee.sa_family) {
            case AF_INET:
                var a = sa.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
                let o = withUnsafeBytes(of: &a) { [UInt8]($0) }
                if estTailscale(ipv4: o), let v = IPv4Address(Data(o)) { r.append(.ipv4(v)) }
            case AF_INET6:
                var a = sa.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { $0.pointee.sin6_addr }
                let o = withUnsafeBytes(of: &a) { [UInt8]($0) }
                if estTailscale(ipv6: o), let v = IPv6Address(Data(o)) { r.append(.ipv6(v)) }
            default: break
            }
        }
        return r
    }

    /// L'adresse à donner aux appareils : l'IPv4 Tailscale, la plus simple à taper.
    static func adressePrincipale() -> String? {
        let l = locales()
        let v4 = l.first { if case .ipv4 = $0 { return true } else { return false } } ?? l.first
        return v4.map(texte)
    }

    static func texte(_ h: NWEndpoint.Host) -> String {
        switch h {
        case .ipv4(let a): return a.rawValue.map(String.init).joined(separator: ".")
        case .ipv6(let a): return "\(a)"
        case .name(let n, _): return n
        @unknown default: return "\(h)"
        }
    }
}
