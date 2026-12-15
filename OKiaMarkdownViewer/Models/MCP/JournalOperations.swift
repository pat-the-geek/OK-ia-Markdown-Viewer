import Foundation

/// 1.7 — Le journal des opérations du Mac serveur (Patrick, 9/12/2026 : « tenir un log des
/// opérations sur le Mac », « dans le Mac serveur il y a une option pour afficher le log »).
///
/// Chaque écriture dans le coffre venue d'ailleurs — un appareil relié ou un assistant par MCP —
/// y laisse une ligne : quand, qui (le nom de l'appareil, ou celui que l'assistant donne en se
/// branchant), quoi, quel document, et le refus s'il y en a eu un (coffre en lecture seule,
/// interrupteur coupé, texte introuvable…). Jamais le texte écrit.
///
/// Dans « Application Support », à part du coffre : rien n'entre dans le dossier de l'utilisateur
/// ni dans sa synchronisation. Une ligne JSON par opération ; gardé 90 jours, 5 000 lignes au plus.
@MainActor
final class JournalOperations: ObservableObject {
    static let partage = JournalOperations()

    struct Entree: Codable, Identifiable, Hashable, Sendable {
        var id = UUID()
        let date: Date
        /// Qui : le nom de l'appareil relié, ou celui de l'assistant (« Claude Code 2.1 »).
        let qui: String
        /// Un appareil relié (sinon un assistant).
        let appareil: Bool
        /// L'outil MCP appelé (`mdviewer_update_document`…) : `JournalOperations.libelle` le dit.
        let outil: String
        let document: String?
        /// Le message du refus ; nil : fait.
        let refus: String?
    }

    @Published private(set) var entrees: [Entree] = []

    nonisolated static let duree: TimeInterval = 90 * 24 * 3600
    nonisolated static let maximum = 5_000

    nonisolated private static var fichier: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return support.appendingPathComponent("JournalOperations.jsonl")
    }

    private init() {
        entrees = Self.charger()
    }

    /// Les lignes du fichier, la plus récente d'abord ; les trop anciennes s'en vont (le fichier
    /// est alors réécrit).
    nonisolated private static func charger() -> [Entree] {
        guard let data = try? Data(contentsOf: fichier), let texte = String(data: data, encoding: .utf8) else { return [] }
        let decodeur = JSONDecoder()
        decodeur.dateDecodingStrategy = .secondsSince1970
        let lignes = texte.split(separator: "\n")
        let limite = Date().addingTimeInterval(-duree)
        var toutes = lignes.compactMap { try? decodeur.decode(Entree.self, from: Data($0.utf8)) }
        let avant = toutes.count
        toutes.removeAll { $0.date < limite }
        if toutes.count > maximum { toutes.removeFirst(toutes.count - maximum) }
        if toutes.count != avant || toutes.count != lignes.count { reecrire(toutes) }
        return toutes.reversed()
    }

    nonisolated private static func ligne(_ e: Entree) -> Data? {
        let encodeur = JSONEncoder()
        encodeur.dateEncodingStrategy = .secondsSince1970
        encodeur.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard var d = try? encodeur.encode(e) else { return nil }
        d.append(0x0A)
        return d
    }

    /// `entrees` dans l'ordre du fichier : la plus ancienne d'abord.
    nonisolated private static func reecrire(_ entrees: [Entree]) {
        var tout = Data()
        for e in entrees { if let l = ligne(e) { tout.append(l) } }
        try? FileManager.default.createDirectory(at: fichier.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? tout.write(to: fichier, options: .atomic)
    }

    func noter(qui: String, appareil: Bool, outil: String, document: String?, refus: String?) {
        let e = Entree(date: Date(), qui: qui, appareil: appareil, outil: outil,
                       document: document, refus: refus.map { String($0.prefix(300)) })
        entrees.insert(e, at: 0)
        if entrees.count > Self.maximum { entrees.removeLast(entrees.count - Self.maximum) }
        Task.detached(priority: .utility) {
            guard let l = Self.ligne(e) else { return }
            let f = Self.fichier
            if let h = try? FileHandle(forWritingTo: f) {
                defer { try? h.close() }
                _ = try? h.seekToEnd()
                try? h.write(contentsOf: l)
            } else {
                try? FileManager.default.createDirectory(at: f.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? l.write(to: f, options: .atomic)
            }
        }
    }

    func vider() {
        entrees = []
        Task.detached(priority: .utility) { try? FileManager.default.removeItem(at: Self.fichier) }
    }

    /// Ce que fait chaque outil d'écriture, pour l'utilisateur.
    static func libelle(_ outil: String) -> String {
        switch outil {
        case "mdviewer_create_document", "mdviewer_app_new_document": tr("Document créé")
        case "mdviewer_create_thought", "mdviewer_app_new_thought": tr("Pensée notée")
        case "mdviewer_app_write_thought": tr("Pensée réécrite")
        case "mdviewer_update_document", "mdviewer_app_write_document": tr("Document modifié")
        case "mdviewer_delete_document": tr("Mis à la Corbeille")
        case "mdviewer_insert_markdown": tr("Texte inséré")
        case "mdviewer_insert_mermaid": tr("Diagramme inséré")
        case "mdviewer_app_rename_by_title": tr("Document renommé")
        case "mdviewer_app_trash_document": tr("Document mis à la Corbeille")
        case "mdviewer_app_set_annotations": tr("Annotations")
        case "mdviewer_app_save_template": tr("Modèle enregistré")
        case "mdviewer_app_set_entities_tag": tr("Entités notées dans le document")
        default: outil
        }
    }

    /// Le journal en Markdown, pour le partager ou le garder.
    func markdown() -> String {
        var t = "# " + tr("Journal des opérations") + "\n\n"
        t += "| " + tr("Date") + " | " + tr("Qui") + " | " + tr("Opération") + " | " + tr("Document") + " | " + tr("Résultat") + " |\n"
        t += "|---|---|---|---|---|\n"
        let echapper = { (s: String) in s.replacingOccurrences(of: "|", with: "\\|").replacingOccurrences(of: "\n", with: " ") }
        for e in entrees {
            let date = e.date.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false).dateTimeSeparator(.space))
            t += "| \(date) | \(echapper(e.qui)) | \(echapper(Self.libelle(e.outil))) | \(echapper(e.document ?? "")) | "
            t += (e.refus.map { tr("Refusé") + " : " + echapper($0) } ?? tr("Fait")) + " |\n"
        }
        return t
    }
}

/// L'auteur de l'écriture en cours (un appareil relié, un assistant) : posé par le serveur MCP
/// autour de l'outil, il suit la version gardée dans l'historique. ⚠️ `Task.detached` ne
/// l'hérite pas : le lire avant.
enum AuteurEcriture {
    @TaskLocal static var nom: String?
}
