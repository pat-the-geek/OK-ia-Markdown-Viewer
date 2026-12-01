import Foundation
import NaturalLanguage
import UserNotifications

/// 1.6 — Les noms suivis et leurs alertes (TACHES-1.6.md, « Dix fonctions de plus », point 9 ;
/// TACHES-1.7.md, point 6, « surveiller un nom » ; option Analytic).
///
/// « Suivre » sur la fiche d'une entité de l'analyse du coffre. Quand l'analyse lit un document
/// nouveau qui la cite, une notification locale avec sa phrase ; toucher la notification ouvre le
/// document. Le point de la semaine a sa rubrique « Vos noms suivis » ; un assistant les lit par
/// `mdviewer_list_followed`.
///
/// Seuls les documents *nouveaux pour ce nom* alertent : ceux qui le citaient déjà au moment de
/// suivre, et un document réécrit qui le citait déjà, ne disent rien. Tout reste sur l'appareil
/// (les réglages de l'app).
///
/// **Un appareil relié à un Mac** (1.6, build 223 ; Patrick, 2/12/2026 : « antropic est déjà
/// suivi », alors que le serveur MCP du Mac ne voyait aucun nom suivi) : les noms suivis vivent
/// sur le Mac, comme les annotations. « Suivre » s'applique tout de suite ici et part au Mac à la
/// relève (`mdviewer_app_followed`) ; le Mac relève les documents nouveaux à chaque analyse, et
/// l'appareil reprend sa liste et avertit des arrivées. Les noms suivis ici avant partent au Mac
/// à la première relève.
@MainActor
final class NomsSuivis: ObservableObject {
    static let partage = NomsSuivis()

    /// Un document arrivé pour un nom suivi.
    struct Arrivee: Codable, Hashable, Identifiable {
        let document: String
        let titre: String
        let le: Date
        let phrase: String?
        var id: String { document }
    }

    struct Suivi: Codable, Hashable, Identifiable {
        /// L'identifiant de l'entité (`EntiteDocument.id`), et son nom pour la retrouver si l'id change.
        let id: String
        var nom: String
        var type: String
        let depuis: Date
        /// Les documents déjà connus pour ce nom : seuls les autres alertent.
        var vus: Set<String>
        /// Les derniers arrivés, les plus récents d'abord (trente au plus).
        var arrivees: [Arrivee] = []
    }

    @Published private(set) var suivis: [Suivi] = []
    private static let cle = "okia.suivis"
    /// Au-delà, une seule notification résume les autres.
    private static let notificationsParNom = 3

    /// Les phrases relevées pendant l'analyse en cours : document → nom suivi → phrase.
    private var phrases: [String: [String: String]] = [:]

    init() {
        if let d = UserDefaults.standard.data(forKey: Self.cle),
           let s = try? JSONDecoder().decode([Suivi].self, from: d) { suivis = s }
    }

    private func enregistrer() {
        if let d = try? JSONEncoder().encode(suivis) { UserDefaults.standard.set(d, forKey: Self.cle) }
    }

    func suit(_ e: AnalyseCoffre.EntiteCoffre) -> Bool { suivis.contains { $0.id == e.id } }

    /// Suit ce nom : les documents qui le citent déjà sont « vus ». Rend faux si le système refuse
    /// les notifications (le nom est suivi quand même : le point de la semaine le montre).
    @discardableResult
    func suivre(_ e: AnalyseCoffre.EntiteCoffre) async -> Bool {
        if !suit(e) {
            suivis.append(Suivi(id: e.id, nom: e.entite.nom, type: e.entite.type.rawValue, depuis: Date(),
                                vus: Set(e.presences.map(\.document))))
            suivis.sort { $0.nom.localizedStandardCompare($1.nom) == .orderedAscending }
            enregistrer()
        }
        return (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func arreter(_ id: String) {
        suivis.removeAll { $0.id == id }
        enregistrer()
    }

    // MARK: - Le Mac et ses appareils (1.6)

    /// Une demande d'un appareil relié : suivre ce nom, ou ne plus le suivre.
    struct Demande: Codable, Sendable {
        let id: String
        let nom: String
        let type: String
        let suivre: Bool
    }

    private static let cleAttente = "okia.suivis.attente"
    private static let cleRepris = "okia.suivis.reprisDuMac"

    private var attente: [Demande] {
        get { UserDefaults.standard.data(forKey: Self.cleAttente).flatMap { try? JSONDecoder().decode([Demande].self, from: $0) } ?? [] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: Self.cleAttente) }
    }

    /// Appareil relié : suivre ou ne plus suivre, tout de suite ici, au Mac à la relève. Rend faux
    /// si le système refuse les notifications.
    func basculerSurLeMac(_ e: AnalyseCoffre.EntiteCoffre) async -> Bool {
        let suivre = !suit(e)
        if suivre {
            suivis.append(Suivi(id: e.id, nom: e.entite.nom, type: e.entite.type.rawValue, depuis: Date(),
                                vus: Set(e.presences.map(\.document))))
            suivis.sort { $0.nom.localizedStandardCompare($1.nom) == .orderedAscending }
        } else {
            suivis.removeAll { $0.id == e.id }
        }
        enregistrer()
        attente.append(Demande(id: e.id, nom: e.entite.nom, type: e.entite.type.rawValue, suivre: suivre))
        Task { await ClientMac.partage.relayerSuivis() }
        guard suivre else { return true }
        return (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Ce qui part au Mac, et combien de demandes en attente cela couvre. À la première relève, les
    /// noms suivis ici avant (quand ils vivaient sur l'appareil) partent aussi.
    func demandesPourLeMac() -> (demandes: [Demande], enAttente: Int) {
        let enAttente = attente
        guard !UserDefaults.standard.bool(forKey: Self.cleRepris) else { return (enAttente, enAttente.count) }
        let anciens = suivis.map { Demande(id: $0.id, nom: $0.nom, type: $0.type, suivre: true) }
        return (anciens + enAttente, enAttente.count)
    }

    /// La liste du Mac, reprise ici ; ses arrivées nouvelles pour un nom déjà suivi ici avertissent.
    func adopter(_ duMac: [Suivi], envoyees: Int) {
        let premiere = !UserDefaults.standard.bool(forKey: Self.cleRepris)
        if !premiere {
            for s in duMac {
                guard let ici = suivis.first(where: { $0.id == s.id }) else { continue }
                let connues = Set(ici.arrivees.map(\.document))
                let nouvelles = s.arrivees.filter { !connues.contains($0.document) }
                if !nouvelles.isEmpty { alerter(s.nom, nouvelles, vault: VaultStore.partage) }
            }
        }
        var reste = attente
        reste.removeFirst(min(envoyees, reste.count))
        attente = reste
        UserDefaults.standard.set(true, forKey: Self.cleRepris)
        // Les demandes pas encore parties restent appliquées ici.
        var liste = duMac
        for d in reste {
            if d.suivre, !liste.contains(where: { $0.id == d.id }),
               let ici = suivis.first(where: { $0.id == d.id }) { liste.append(ici) }
            if !d.suivre { liste.removeAll { $0.id == d.id } }
        }
        suivis = liste.sorted { $0.nom.localizedStandardCompare($1.nom) == .orderedAscending }
        enregistrer()
    }

    /// Sur le Mac : les demandes d'un appareil relié, sans demander ici l'autorisation des
    /// notifications. Un nom que l'analyse du Mac ne connaît pas n'est pas suivi (ses documents
    /// déjà là alerteraient tous) : il est rendu dans `ignores`.
    func appliquer(_ demandes: [Demande], analyse: AnalyseCoffre) -> [String] {
        var ignores: [String] = []
        for d in demandes {
            if d.suivre {
                guard !suivis.contains(where: { $0.id == d.id }) else { continue }
                guard let e = analyse.entites.first(where: { $0.id == d.id }) ?? analyse.entite(nommee: d.nom) else {
                    ignores.append(d.nom); continue
                }
                guard !suit(e) else { continue }
                suivis.append(Suivi(id: e.id, nom: e.entite.nom, type: e.entite.type.rawValue, depuis: Date(),
                                    vus: Set(e.presences.map(\.document))))
            } else {
                suivis.removeAll { $0.id == d.id || $0.nom == d.nom }
            }
        }
        suivis.sort { $0.nom.localizedStandardCompare($1.nom) == .orderedAscending }
        enregistrer()
        return ignores
    }

    // MARK: - Pendant l'analyse

    /// Ce qu'il faut pour relever les phrases hors du fil principal.
    struct Cible: Sendable { let id: String; let nom: String }
    var cibles: [Cible] { suivis.map { Cible(id: $0.id, nom: $0.nom) } }

    /// La première phrase du texte qui nomme chaque cible (sans casse ni accents).
    nonisolated static func phrases(_ texte: String, cibles: [Cible]) -> [String: String] {
        guard !cibles.isEmpty else { return [:] }
        var trouvees: [String: String] = [:]
        var decoupe: NLTokenizer?
        for c in cibles where c.nom.count >= 2 {
            guard let r = texte.range(of: c.nom, options: [.caseInsensitive, .diacriticInsensitive]) else { continue }
            if decoupe == nil {
                decoupe = NLTokenizer(unit: .sentence)
                decoupe?.string = texte
            }
            guard let p = decoupe?.tokenRange(at: r.lowerBound) else { continue }
            trouvees[c.id] = propre(String(texte[p]), autour: c.nom)
        }
        return trouvees
    }

    /// Une phrase lisible dans une notification : sans la syntaxe Markdown, 200 caractères au plus
    /// autour du nom.
    nonisolated static func propre(_ brut: String, autour nom: String) -> String {
        var s = brut.replacingOccurrences(of: #"\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\*+|`+|(?<!\w)_+|_+(?!\w)"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"[#>|]+"#, with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: #"^\s*[-+]\s+"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.count > 200 else { return s }
        let centre = s.range(of: nom, options: [.caseInsensitive, .diacriticInsensitive])
            .map { s.distance(from: s.startIndex, to: $0.lowerBound) } ?? 0
        let depart = max(0, min(centre - 80, s.count - 200))
        let a = s.index(s.startIndex, offsetBy: depart)
        let b = s.index(a, offsetBy: 200, limitedBy: s.endIndex) ?? s.endIndex
        return (depart > 0 ? "…" : "") + s[a..<b] + (b < s.endIndex ? "…" : "")
    }

    /// Les phrases d'un document que l'analyse vient de lire.
    func retenir(document: String, _ trouvees: [String: String]) {
        guard !trouvees.isEmpty else { return }
        phrases[document] = trouvees
    }

    // MARK: - Après l'analyse

    /// Compare chaque nom suivi aux documents qui le citent maintenant : les nouveaux alertent.
    func verifier(_ analyse: AnalyseCoffre, vault: VaultStore) {
        defer { phrases = [:] }
        guard !suivis.isEmpty, !analyse.entites.isEmpty else { return }
        var change = false
        for k in suivis.indices {
            let s = suivis[k]
            guard let e = analyse.entites.first(where: { $0.id == s.id }) ?? analyse.entite(nommee: s.nom) else { continue }
            let nouvelles = e.presences.filter { !s.vus.contains($0.document) }
                .sorted { $0.date > $1.date }
            guard !nouvelles.isEmpty else { continue }
            change = true
            let arrivees = nouvelles.map {
                Arrivee(document: $0.document, titre: $0.nom, le: Date(), phrase: phrases[$0.document]?[s.id])
            }
            suivis[k].vus.formUnion(nouvelles.map(\.document))
            suivis[k].arrivees = Array((arrivees + s.arrivees).prefix(30))
            suivis[k].nom = e.entite.nom
            alerter(s.nom, arrivees, vault: vault)
        }
        if change { enregistrer() }
    }

    private func alerter(_ nom: String, _ arrivees: [Arrivee], vault: VaultStore) {
        let centre = UNUserNotificationCenter.current()
        for a in arrivees.prefix(Self.notificationsParNom) {
            let contenu = UNMutableNotificationContent()
            contenu.title = nom
            contenu.subtitle = a.titre
            contenu.body = a.phrase ?? tr("Un nouveau document cite %@.", nom)
            contenu.sound = .default
            contenu.threadIdentifier = "okia.suivi." + nom
            if let r = vault.reports.first(where: { $0.id == a.document }) {
                contenu.userInfo = ["lien": LiensCoffre.lien(r)]
            }
            centre.add(UNNotificationRequest(identifier: Self.prefixeNotification + UUID().uuidString,
                                             content: contenu, trigger: nil))
        }
        if arrivees.count > Self.notificationsParNom {
            let contenu = UNMutableNotificationContent()
            contenu.title = nom
            contenu.body = tr("Et %d autres nouveaux documents le citent.", arrivees.count - Self.notificationsParNom)
            contenu.threadIdentifier = "okia.suivi." + nom
            centre.add(UNNotificationRequest(identifier: Self.prefixeNotification + UUID().uuidString,
                                             content: contenu, trigger: nil))
        }
    }

    nonisolated static let prefixeNotification = "okia.suivi."
}
