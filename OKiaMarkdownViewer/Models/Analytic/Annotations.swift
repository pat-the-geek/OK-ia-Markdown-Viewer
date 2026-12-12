import Foundation
import CryptoKit
import WebKit

// Option Analytic (1.4) — les annotations d'un document. Le fichier .md n'est jamais modifié :
// elles vivent à côté, liées au document, et la page les repose à chaque rendu (Web/annotations.js).

/// Ce qui retrouve une annotation dans le texte, quelle que soit la mise en page : la citation
/// exacte et ce qui l'entoure. Pour une note manuscrite, la citation est le début de son bloc, et
/// `fx`, `fy`, `fl` sa place et sa largeur, en largeurs de bloc.
///
/// Une note posée sur un diagramme, une image ou une carte, qui n'ont pas de texte, s'ancre à
/// `media` (« diagramme », « image », « carte ») et à son `rang` parmi ceux de son genre, plus
/// `src` pour une image ; `fx`, `fy`, `fl` se mesurent alors en largeurs du dessin, et `prefix`
/// est le texte qui le précède.
struct AncreAnnotation: Codable, Equatable {
    var exact: String
    var prefix: String
    var suffix: String
    var balise: String?
    var fx: Double?
    var fy: Double?
    var fl: Double?
    var media: String?
    var rang: Int?
    var src: String?
    /// Sur une carte : le coin de la note en latitude et longitude, le zoom et la largeur (en
    /// pixels) du tracé. La note suit la carte qu'on déplace ou qu'on zoome.
    var lat: Double?
    var lng: Double?
    var zoom: Double?
    var px: Double?
}

struct Annotation: Codable, Identifiable, Equatable {
    enum Genre: String, Codable { case surligne, souligne, encre }
    enum Couleur: String, Codable, CaseIterable { case jaune, vert, rose, bleu }

    var id = UUID().uuidString
    var type: Genre
    var couleur: Couleur
    var ancre: AncreAnnotation
    /// La note manuscrite, en PNG (base64), telle que la page l'affiche.
    var image: String?
    /// Le tracé PencilKit d'origine, pour pouvoir un jour le reprendre.
    var trace: Data?
    var date = Date()
    /// 1.7 — Une note pour l'assistant, posée sur ce passage (« raccourcis ici », « vérifie ce
    /// chiffre ») : l'assistant la lit par MCP (`mdviewer_list_notes`), fait la retouche, puis la
    /// marque traitée (`mdviewer_resolve_note`) avec sa réponse. Inscrite dans le fichier avec les
    /// autres annotations : elle suit le document d'un appareil à l'autre.
    var note: String?
    /// Traitée : quand, par quel assistant, et ce qu'il en dit.
    var traitee: Date?
    var traiteePar: String?
    var reponse: String?
    /// Une note traitée : le passage d'avant et celui d'après, quand l'assistant l'a réécrit (tirés
    /// des révisions du fichier, ou donnés par l'assistant). Montrés en rouge et en vert.
    var avant: String?
    var apres: String?

    /// Une note pour l'assistant, traitée ou non.
    var estNote: Bool { !(note ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

/// Le document auquel des annotations appartiennent — **un seul** (Patrick, 27/10/2026 : « les
/// annotations doivent être liées à un seul document ; il faudra identifier clairement : date,
/// taille, nom de fichier, contenu »).
///
/// La clé est l'empreinte SHA-256 du nom de fichier ET du contenu : un autre document — un autre
/// texte, même sous le même nom, ou le même texte sous un autre nom — n'hérite jamais des
/// annotations d'un premier. Le chemin n'y entre pas : il diffère d'un appareil à l'autre, et la
/// clé doit être la même partout pour le partage par CloudKit. La date non plus : une copie ou une
/// synchronisation la change sans changer le document. Taille, date et chemin sont gardés pour
/// reconnaître le document à l'œil.
///
/// ⚠️ Conséquence voulue : un document modifié est un autre document. Ses annotations restent
/// liées à la version annotée.
struct IdentiteDocument: Codable, Equatable {
    /// Le nom du fichier.
    var nom: String
    /// La taille du contenu, en octets (UTF-8).
    var taille: Int
    /// La date de modification du fichier, quand on la connaît.
    var modifie: Date?
    /// L'empreinte SHA-256 du contenu, en hexadécimal.
    var empreinte: String
    /// Où il était, sur l'appareil qui l'a annoté — indicatif.
    var chemin: String?

    init(_ document: MarkdownDocument) {
        let octets = Data(Self.sansMarques(document.text).utf8)
        nom = document.filename
        taille = octets.count
        empreinte = Self.hex(SHA256.hash(data: octets))
        chemin = document.sourceURL?.standardizedFileURL.path
        modifie = document.sourceURL.flatMap {
            (try? FileManager.default.attributesOfItem(atPath: $0.path))?[.modificationDate] as? Date
        }
    }

    /// La clé des annotations : le nom et le contenu, ensemble. C'est le nom du fichier
    /// d'annotations, et celui de son enregistrement dans iCloud.
    var cle: String { Self.cle(nom: nom, empreinte: empreinte) }

    /// La même clé, d'après le fichier lui-même (le nom, puis le texte tel que le lecteur le
    /// décode) : celle que cherche la marque « annoté » de l'accueil.
    nonisolated static func cle(fichier url: URL, octets: Data) -> String {
        cle(nom: url.lastPathComponent,
            empreinte: hex(SHA256.hash(data: Data(sansMarques(MarkdownLoader.decode(octets)).utf8))))
    }

    /// Le texte qui fait l'identité : sans les marques des diapositives masquées d'une présentation
    /// (`DiapositivesMasquees`). Masquer une diapositive réécrit le fichier ; ses annotations s'y
    /// perdaient (Patrick, 30/10/2026 : « fais les 2 »).
    ///
    /// Ni les commentaires HTML (1.5) : c'est là que vivent les notes de l'orateur, que l'app écrit
    /// désormais dans le fichier. Un commentaire part avec les blancs qui le précèdent — la règle
    /// même de `presentation.js` (`NOTE`), qui écrit une note en « \n\n<!--\n…\n--> » : écrire,
    /// changer ou effacer une note ne change pas l'empreinte. Un texte sans commentaire garde
    /// l'empreinte d'avant la 1.5.
    nonisolated static func sansMarques(_ texte: String) -> String {
        let t = sansMasquees(texte)
        guard t.contains("<!--") else { return t }
        return t.replacingOccurrences(of: #"\s*<!--[\s\S]*?-->"#, with: "", options: .regularExpression)
    }

    nonisolated static func sansMasquees(_ texte: String) -> String {
        texte.replacingOccurrences(of: DiapositivesMasquees.marque + "\n", with: "")
    }

    /// L'identité qu'avait le document jusqu'à la 1.4, quand ses commentaires comptaient — nil si
    /// c'est la même. Ses annotations y sont peut-être encore rangées.
    nonisolated static func ancienne(_ document: MarkdownDocument) -> IdentiteDocument? {
        let avant = sansMasquees(document.text)
        guard avant.contains("<!--") else { return nil }
        var i = IdentiteDocument(document)
        let octets = Data(avant.utf8)
        i.taille = octets.count
        i.empreinte = hex(SHA256.hash(data: octets))
        return i
    }

    /// La clé d'avant la 1.5, d'après le fichier — nil si c'est la même (la marque « annoté »).
    nonisolated static func cleAncienne(fichier url: URL, octets: Data) -> String? {
        let avant = sansMasquees(MarkdownLoader.decode(octets))
        guard avant.contains("<!--") else { return nil }
        return cle(nom: url.lastPathComponent, empreinte: hex(SHA256.hash(data: Data(avant.utf8))))
    }

    private nonisolated static func cle(nom: String, empreinte: String) -> String {
        String(hex(SHA256.hash(data: Data((nom + "\u{0}" + empreinte).utf8))).prefix(32))
    }

    private nonisolated static func hex(_ d: SHA256.Digest) -> String { d.map { String(format: "%02x", $0) }.joined() }
}

/// Les documents annotés, pour la marque de l'accueil (Patrick, 30/10/2026 : « on devrait pouvoir
/// savoir si des annotations ont été effectuées sur le fichier ») : les clés des fichiers
/// d'annotations présents. Relu quand des annotations s'écrivent, s'effacent ou arrivent d'iCloud.
@MainActor
final class DocumentsAnnotes: ObservableObject {
    static let partage = DocumentsAnnotes()
    @Published private(set) var cles: Set<String> = []

    private init() {
        rafraichir()
        NotificationCenter.default.addObserver(forName: SynchroICloud.recu, object: nil, queue: .main) { [weak self] note in
            guard note.userInfo?["genre"] as? String == SynchroICloud.Genre.annotations.rawValue else { return }
            MainActor.assumeIsolated { self?.rafraichir() }
        }
    }

    func rafraichir() {
        let presentes = Set(SynchroICloud.Genre.annotations.fichiers())
        if presentes != cles { cles = presentes }
        // Des annotations ont changé : l'index du coffre expliqué aux assistants les suit (1.6).
        CoffreExplique.plusTard()
    }
}

/// Les annotations, une liste par document, dans Application Support (`Annotations/<clé>.json`),
/// avec l'identité de leur document. Partagées entre les appareils par CloudKit (`SynchroICloud`),
/// fichier par fichier.
@MainActor
enum AnnotationsStore {
    private struct Fichier: Codable {
        /// Le document annoté. Absent des fichiers d'avant le 27/10/2026 (B96 et avant).
        var document: IdentiteDocument?
        /// L'ancienne clé : le chemin, ou le nom.
        var cle: String?
        var annotations: [Annotation]
        /// La dernière écriture (1.5.1), comparée à celle du bloc inscrit dans le fichier.
        var ecrit: Date?
    }

    private static func url(_ cle: String) -> URL { SynchroICloud.Genre.annotations.url(cle) }

    /// Les annotations du document : celles d'ici, ou celles inscrites dans son fichier
    /// (`AnnotationsIntegrees`) quand elles sont plus récentes — un fichier annoté sur un autre
    /// appareil, copié, partagé. Elles deviennent alors celles d'ici. Les tracés PencilKit d'ici,
    /// que le fichier ne porte pas, sont gardés.
    static func lire(_ identite: IdentiteDocument, document: MarkdownDocument) -> [Annotation] {
        let (locales, ecrit) = lireLocales(identite, document: document)
        guard let bloc = document.integrees, bloc.ecrit > (ecrit ?? .distantPast) else { return locales }
        let traces = Dictionary(locales.compactMap { a in a.trace.map { (a.id, $0) } }, uniquingKeysWith: { a, _ in a })
        let duFichier = bloc.annotations.map { a in var a = a; a.trace = a.trace ?? traces[a.id]; return a }
        if duFichier != locales { ecrire(duFichier, pour: identite, ecrit: bloc.ecrit) }
        return duFichier
    }

    private static func lireLocales(_ identite: IdentiteDocument, document: MarkdownDocument) -> ([Annotation], Date?) {
        if let data = try? Data(contentsOf: url(identite.cle)),
           let f = try? JSONDecoder().decode(Fichier.self, from: data),
           f.document == nil || f.document?.empreinte == identite.empreinte {
            return (f.annotations, f.ecrit)
        }
        // Jusqu'à la 1.4, les commentaires du document comptaient dans son empreinte : ses
        // annotations passent sous la nouvelle clé, une fois, au document ouvert.
        if let ancienne = IdentiteDocument.ancienne(document),
           let data = try? Data(contentsOf: url(ancienne.cle)),
           let f = try? JSONDecoder().decode(Fichier.self, from: data),
           f.document == nil || f.document?.empreinte == ancienne.empreinte {
            ecrire(f.annotations, pour: identite)
            ecrire([], pour: ancienne)
            return (f.annotations, nil)
        }
        return (reprendreAncien(identite, document: document), nil)
    }

    /// Les annotations des builds de test jusqu'à B96 étaient rangées sous l'empreinte du chemin (à
    /// défaut du nom). Elles passent sous la nouvelle clé, une fois, au document ouvert.
    private static func reprendreAncien(_ identite: IdentiteDocument, document: MarkdownDocument) -> [Annotation] {
        let ancienne = document.sourceURL?.standardizedFileURL.path ?? document.filename
        let nom = String(SHA256.hash(data: Data(ancienne.utf8)).map { String(format: "%02x", $0) }.joined().prefix(32))
        guard let data = try? Data(contentsOf: url(nom)),
              let f = try? JSONDecoder().decode(Fichier.self, from: data), f.document == nil else { return [] }
        ecrire(f.annotations, pour: identite)
        try? FileManager.default.removeItem(at: url(nom))
        return f.annotations
    }

    /// Un fichier d'annotations, pour la liste de toutes les annotations (`ListeAnnotationsView`).
    struct Entree: Sendable {
        let cle: String
        let document: IdentiteDocument
        let annotations: [Annotation]
    }

    /// Toutes les annotations, document par document — à lire hors du fil principal. Les fichiers
    /// d'avant le 27/10/2026, sans identité de document, sont laissés de côté : on ne saurait pas
    /// quel document ouvrir.
    nonisolated static func toutes() -> [Entree] {
        let genre = SynchroICloud.Genre.annotations
        return genre.fichiers().compactMap { cle in
            guard let data = try? Data(contentsOf: genre.url(cle)),
                  let f = try? JSONDecoder().decode(Fichier.self, from: data),
                  let document = f.document, !f.annotations.isEmpty else { return nil }
            return Entree(cle: cle, document: document, annotations: f.annotations)
        }
    }

    /// Efface les annotations rangées sous cette clé — celles d'un document introuvable (liste de
    /// toutes les annotations, 1.5.1). Sur tous les appareils : la synchro efface aussi leur copie.
    static func effacer(cle: String) {
        try? FileManager.default.removeItem(at: url(cle))
        SynchroICloud.partage.signaler()
        DocumentsAnnotes.partage.rafraichir()
    }

    /// Relie à `document` les annotations rangées sous `cle` (un document modifié, renommé ou
    /// remplacé) : elles s'ajoutent aux siennes, puis la clé d'origine est effacée. Celles dont le
    /// texte ne s'y retrouve pas restent, signalées par le lecteur comme non retrouvées. Rend le
    /// nombre d'annotations reliées (0 : rien à relier, ou c'est déjà le même document).
    @discardableResult
    static func relier(cle: String, a document: MarkdownDocument) -> Int {
        guard let data = try? Data(contentsOf: url(cle)),
              let f = try? JSONDecoder().decode(Fichier.self, from: data), !f.annotations.isEmpty else { return 0 }
        let identite = IdentiteDocument(document)
        guard identite.cle != cle else { return 0 }
        let siennes = lire(identite, document: document)
        let deja = Set(siennes.map(\.id))
        let reliees = f.annotations.filter { !deja.contains($0.id) }
        let maintenant = Date()
        ecrire(siennes + reliees, pour: identite, ecrit: maintenant)
        AnnotationsIntegrees.inscrire(siennes + reliees, document: document, ecrit: maintenant)
        effacer(cle: cle)
        return reliees.count
    }

    static func ecrire(_ annotations: [Annotation], pour identite: IdentiteDocument, ecrit: Date = Date()) {
        let u = url(identite.cle)
        defer { SynchroICloud.partage.signaler(); DocumentsAnnotes.partage.rafraichir() }
        if annotations.isEmpty { try? FileManager.default.removeItem(at: u); return }
        try? FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(Fichier(document: identite, annotations: annotations, ecrit: ecrit)) {
            try? data.write(to: u, options: .atomic)
        }
    }
}

/// Les annotations du document ouvert, et l'état du mode « Annoter ». Tenu par le lecteur.
@MainActor
final class AnnotationsDocument: ObservableObject {
    enum Outil: String, CaseIterable, Identifiable {
        case surligner, souligner, ecrire, assistant, gomme
        var id: String { rawValue }
        var symbole: String {
            switch self {
            case .surligner: return "highlighter"
            case .souligner: return "underline"
            case .ecrire:    return "pencil.tip"
            case .assistant: return "text.bubble"
            case .gomme:     return "eraser"
            }
        }
        var libelle: String {
            switch self {
            case .surligner: return tr("Surligner")
            case .souligner: return tr("Souligner")
            case .ecrire:    return tr("Écrire")
            case .assistant: return tr("Note pour l’assistant")
            case .gomme:     return tr("Gomme")
            }
        }
    }

    @Published private(set) var annotations: [Annotation] = []
    @Published var actif = false
    @Published var outil: Outil = .surligner
    @Published var couleur: Annotation.Couleur = .jaune
    /// Annotations que la page n'a pas retrouvées (le document a changé, ou il est traduit).
    @Published private(set) var orphelines: Set<String> = []
    /// 1.7 — Le passage choisi avec l'outil « Note pour l'assistant », en attente de sa note.
    @Published var noteEnAttente: Annotation?
    /// 1.7 — La note pour l'assistant touchée dans la page : le lecteur la montre.
    @Published var noteMontree: Annotation?

    private var document: MarkdownDocument?
    /// Le document annoté, tel qu'on le reconnaît (`IdentiteDocument`).
    private(set) var identite: IdentiteDocument?
    private var abonnement: NSObjectProtocol?
    weak var web: ReaderWebController?
    /// La page de droite du livre, quand il est ouvert.
    weak var livre: LivreController?
    /// Le diaporama : ses diapositives reprennent le texte du document, les annotations s'y posent.
    weak var diaporama: WKWebView?
    /// Les autres vues du document : l'écran du public et l'aperçu du présentateur (1.4).
    private let autresPages = NSHashTable<WKWebView>.weakObjects()

    func suivre(_ vue: WKWebView) {
        autresPages.add(vue)
        vue.evaluateJavaScript("window.OKIA_ANNOT && window.OKIA_ANNOT.appliquer(\(json))")
    }

    func charger(_ document: MarkdownDocument) {
        self.document = document
        let identite = IdentiteDocument(document)
        self.identite = identite
        annotations = AnnotationsStore.lire(identite, document: document)
        orphelines = []
        poser()
        // Les annotations de ce document, changées sur un autre appareil : on les relit.
        if abonnement == nil {
            abonnement = NotificationCenter.default.addObserver(forName: SynchroICloud.recu, object: nil, queue: .main) { [weak self] note in
                let nom = note.userInfo?["nom"] as? String
                MainActor.assumeIsolated {
                    guard let self, let d = self.document, let id = self.identite, nom == id.cle else { return }
                    self.annotations = AnnotationsStore.lire(id, document: d)
                    self.poser()
                }
            }
        }
    }

    func ajouter(_ a: Annotation) {
        annotations.append(a)
        enregistrer()
    }

    func supprimer(_ id: String) {
        annotations.removeAll { $0.id == id }
        enregistrer()
    }

    /// 1.7 — Le passage en attente reçoit sa note pour l'assistant ; une note vide n'est pas posée.
    func poserNote(_ texte: String) {
        defer { noteEnAttente = nil }
        let t = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var a = noteEnAttente, !t.isEmpty else { return }
        a.note = t
        ajouter(a)
    }

    /// 1.7 — Change le texte d'une note pour l'assistant : elle redevient à traiter.
    func modifierNote(_ id: String, texte: String) {
        let t = texte.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let i = annotations.firstIndex(where: { $0.id == id }), !t.isEmpty else { return }
        annotations[i].note = t
        annotations[i].traitee = nil
        annotations[i].traiteePar = nil
        annotations[i].reponse = nil
        annotations[i].avant = nil
        annotations[i].apres = nil
        enregistrer()
    }

    /// 1.7 — Une note pour l'assistant touchée dans la page.
    func montrerNote(_ id: String) {
        noteMontree = annotations.first { $0.id == id && $0.estNote }
    }

    /// Les notes pour l'assistant du document, celles à traiter d'abord.
    var notes: [Annotation] {
        annotations.filter(\.estNote).sorted { ($0.traitee == nil ? 0 : 1, $0.date) < ($1.traitee == nil ? 0 : 1, $1.date) }
    }

    func toutEffacer() {
        annotations = []
        enregistrer()
    }

    /// 1.7 : une note pour l'assistant traitée dont le passage a été réécrit — ce qu'on lui demandait —
    /// n'est pas « non retrouvée ».
    func signalerOrphelines(_ ids: [String]) {
        let traitees = Set(annotations.filter { $0.traitee != nil }.map(\.id))
        orphelines = Set(ids).subtracting(traitees)
    }

    private func enregistrer() {
        let maintenant = Date()
        if let identite { AnnotationsStore.ecrire(annotations, pour: identite, ecrit: maintenant) }
        // Et dans le fichier lui-même, s'il s'écrit (1.5.1).
        if let document { AnnotationsIntegrees.inscrire(annotations, document: document, ecrit: maintenant) }
        poser()
    }

    /// Le JSON que la page attend (`OKIA_ANNOT.appliquer`), sans le tracé PencilKit.
    var json: String {
        // 1.7 : `note` — une note pour l'assistant, `ouverte` ou `faite`, qui a son propre aspect.
        struct Vue: Encodable { let id, type, couleur: String; let ancre: AncreAnnotation; let image: String?; let note: String? }
        let vues = annotations.map { Vue(id: $0.id, type: $0.type.rawValue, couleur: $0.couleur.rawValue,
                                         ancre: $0.ancre, image: $0.image,
                                         note: $0.estNote ? ($0.traitee == nil ? "ouverte" : "faite") : nil) }
        return (try? String(data: JSONEncoder().encode(vues), encoding: .utf8)) ?? "[]"
    }

    func poser() {
        let j = json
        web?.poserAnnotations(j)
        livre?.poserAnnotations(j)
        diaporama?.evaluateJavaScript("window.OKIA_ANNOT && window.OKIA_ANNOT.appliquer(\(j))")
        for vue in autresPages.allObjects { vue.evaluateJavaScript("window.OKIA_ANNOT && window.OKIA_ANNOT.appliquer(\(j))") }
    }
}
