import Foundation
import SQLite3

/// 1.6 — La base locale du coffre (Patrick, 30/11/2026 : « Est-ce intéressant d'avoir une base
/// locale de référence des documents ? » puis « On fait ces travaux pour la 1.6 qui est dédiée à la
/// lecture des documents »).
///
/// Une copie de travail, jamais la référence : les fichiers Markdown du coffre restent la vérité ;
/// la base se reconstruit depuis eux si elle manque ou s'abîme. Elle garde le texte de chaque
/// document (sans annotations, prêt à chercher) et son index plein texte (SQLite FTS5, sans casse
/// ni accents). Chaque document n'est lu qu'une fois par modification, et reste cherchable même
/// quand l'iPhone a libéré le fichier dans iCloud. Une base par appareil, rien n'est synchronisé.
///
/// Dans `Application Support` (gardée), exclue des sauvegardes. Une seule connexion, protégée par
/// un verrou : on l'appelle hors du fil principal.
final class BaseCoffre: @unchecked Sendable {
    static let partage = BaseCoffre()

    struct Ligne: Sendable {
        let id: String
        let source: String
        let titre: String
        let date: Date
        let modifie: Date
        let texte: String
    }

    private var db: OpaquePointer?
    private let verrou = NSLock()
    private static let transitoire = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    var disponible: Bool { db != nil }

    private init() {
        let fm = FileManager.default
        guard let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
        let dossier = support.appendingPathComponent("Analytic", isDirectory: true)
        try? fm.createDirectory(at: dossier, withIntermediateDirectories: true)
        var url = dossier.appendingPathComponent("base-coffre.sqlite")
        if !ouvrir(url.path) {
            // Abîmée : on repart d'une base neuve, qui se remplira depuis les fichiers.
            for suffixe in ["", "-wal", "-shm"] { try? fm.removeItem(atPath: url.path + suffixe) }
            guard ouvrir(url.path) else { return }
        }
        var rv = URLResourceValues()
        rv.isExcludedFromBackup = true
        try? url.setResourceValues(rv)
    }

    private func ouvrir(_ chemin: String) -> Bool {
        var d: OpaquePointer?
        guard sqlite3_open_v2(chemin, &d, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
            sqlite3_close(d)
            return false
        }
        db = d
        let schema = """
            PRAGMA journal_mode=WAL;
            PRAGMA synchronous=NORMAL;
            CREATE TABLE IF NOT EXISTS documents(
                id TEXT PRIMARY KEY, source TEXT NOT NULL, titre TEXT NOT NULL,
                date REAL NOT NULL, modifie REAL NOT NULL, texte TEXT NOT NULL);
            CREATE VIRTUAL TABLE IF NOT EXISTS recherche USING fts5(
                titre, texte, content='documents', content_rowid='rowid',
                tokenize='unicode61 remove_diacritics 2');
            CREATE TRIGGER IF NOT EXISTS documents_ai AFTER INSERT ON documents BEGIN
                INSERT INTO recherche(rowid, titre, texte) VALUES (new.rowid, new.titre, new.texte);
            END;
            CREATE TRIGGER IF NOT EXISTS documents_ad AFTER DELETE ON documents BEGIN
                INSERT INTO recherche(recherche, rowid, titre, texte) VALUES ('delete', old.rowid, old.titre, old.texte);
            END;
            CREATE TRIGGER IF NOT EXISTS documents_au AFTER UPDATE ON documents BEGIN
                INSERT INTO recherche(recherche, rowid, titre, texte) VALUES ('delete', old.rowid, old.titre, old.texte);
                INSERT INTO recherche(rowid, titre, texte) VALUES (new.rowid, new.titre, new.texte);
            END;
            """
        guard executer(schema), integre() else {
            sqlite3_close(d)
            db = nil
            return false
        }
        return true
    }

    @discardableResult
    private func executer(_ sql: String) -> Bool {
        sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK
    }

    /// Une vérification rapide à l'ouverture : une base abîmée est refaite.
    private func integre() -> Bool {
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA quick_check", -1, &st, nil) == SQLITE_OK else { return false }
        defer { sqlite3_finalize(st) }
        guard sqlite3_step(st) == SQLITE_ROW, let c = sqlite3_column_text(st, 0) else { return false }
        return String(cString: c) == "ok"
    }

    // MARK: - Lire

    /// Tous les documents gardés.
    func tous() -> [Ligne] {
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return [] }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT id, source, titre, date, modifie, texte FROM documents", -1, &st, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(st) }
        var lignes: [Ligne] = []
        while sqlite3_step(st) == SQLITE_ROW {
            func texte(_ i: Int32) -> String { sqlite3_column_text(st, i).map { String(cString: $0) } ?? "" }
            lignes.append(Ligne(id: texte(0), source: texte(1), titre: texte(2),
                                date: Date(timeIntervalSinceReferenceDate: sqlite3_column_double(st, 3)),
                                modifie: Date(timeIntervalSinceReferenceDate: sqlite3_column_double(st, 4)),
                                texte: texte(5)))
        }
        return lignes
    }

    /// Les documents dont le titre ou le texte portent tous ces termes (au début d'un mot, sans casse
    /// ni accents), les plus pertinents d'abord (BM25, le titre compte dix fois). Nil : la base n'a
    /// pas pu répondre — on cherche alors sans elle.
    func correspondances(_ termes: [String], limite: Int = 2000) -> [String]? {
        guard let requete = Self.requeteFTS(termes) else { return nil }
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return nil }
        var st: OpaquePointer?
        let sql = """
            SELECT d.id FROM recherche JOIN documents d ON d.rowid = recherche.rowid
            WHERE recherche MATCH ? ORDER BY bm25(recherche, 10.0, 1.0) LIMIT ?
            """
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(st) }
        sqlite3_bind_text(st, 1, requete, -1, Self.transitoire)
        sqlite3_bind_int(st, 2, Int32(limite))
        var ids: [String] = []
        var r = sqlite3_step(st)
        while r == SQLITE_ROW {
            if let c = sqlite3_column_text(st, 0) { ids.append(String(cString: c)) }
            r = sqlite3_step(st)
        }
        return r == SQLITE_DONE ? ids : nil
    }

    /// La requête FTS5 de ces termes : chaque mot cherché au début d'un mot (« infla » trouve
    /// « inflation »), une expression telle quelle ; tous les termes requis.
    static func requeteFTS(_ termes: [String]) -> String? {
        let parties: [String] = termes.compactMap { t in
            let mots = t.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
            guard !mots.isEmpty else { return nil }
            return "\"" + mots.joined(separator: " ") + "\"*"
        }
        return parties.isEmpty ? nil : parties.joined(separator: " AND ")
    }

    // MARK: - Écrire

    /// Ajoute ou remplace ces documents, en une transaction.
    func enregistrer(_ lignes: [Ligne]) {
        guard !lignes.isEmpty else { return }
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return }
        let sql = """
            INSERT INTO documents(id, source, titre, date, modifie, texte) VALUES (?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET source = excluded.source, titre = excluded.titre,
                date = excluded.date, modifie = excluded.modifie, texte = excluded.texte
            """
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(st) }
        executer("BEGIN")
        for l in lignes {
            sqlite3_bind_text(st, 1, l.id, -1, Self.transitoire)
            sqlite3_bind_text(st, 2, l.source, -1, Self.transitoire)
            sqlite3_bind_text(st, 3, l.titre, -1, Self.transitoire)
            sqlite3_bind_double(st, 4, l.date.timeIntervalSinceReferenceDate)
            sqlite3_bind_double(st, 5, l.modifie.timeIntervalSinceReferenceDate)
            sqlite3_bind_text(st, 6, l.texte, -1, Self.transitoire)
            sqlite3_step(st)
            sqlite3_reset(st)
        }
        executer("COMMIT")
    }

    /// Retire les documents qui ont disparu du coffre.
    func retirer(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, "DELETE FROM documents WHERE id = ?", -1, &st, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(st) }
        executer("BEGIN")
        for id in ids {
            sqlite3_bind_text(st, 1, id, -1, Self.transitoire)
            sqlite3_step(st)
            sqlite3_reset(st)
        }
        executer("COMMIT")
    }
}
