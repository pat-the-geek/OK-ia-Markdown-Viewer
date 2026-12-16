import Foundation
import SQLite3

/// 1.6 — La base locale du coffre (Patrick, 30/11/2026 : « Est-ce intéressant d'avoir une base
/// locale de référence des documents ? » puis « On fait ces travaux pour la 1.6 qui est dédiée à la
/// lecture des documents »).
///
/// Une copie de travail, jamais la référence : les fichiers Markdown du coffre restent la vérité ;
/// la base se reconstruit depuis eux si elle manque ou s'abîme. Elle garde le texte de chaque
/// document (sans annotations, prêt à chercher) et sa forme pliée (sans casse ni accents), où
/// SQLite cherche : la recherche ne garde en mémoire qu'une fiche par document, et ne charge que les
/// textes des candidats — un grand coffre tient. Chercher dans le texte plié (`instr`) plutôt que
/// dans un index FTS5 : les mots se trouvent n'importe où, comme avant, et dans toutes les langues
/// (FTS5 coupe mal le chinois et le japonais, écrits sans espaces). Chaque document n'est lu
/// qu'une fois par modification, et reste cherchable même quand l'iPhone a libéré le fichier dans
/// iCloud. Une base par appareil, rien n'est synchronisé.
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
        /// Le texte plié (lu de la base ; à l'écriture, la base le calcule).
        var plie: String = ""
        /// Pour l'analyse des entités : le Markdown sans annotations ni définitions d'images, et son
        /// empreinte (`AnalyseCoffre.empreinte`). Écrits, jamais lus par `textes`.
        var markdown: String = ""
        var empreinte: String = ""
    }

    /// Pour chaque document, les aiguilles qu'il porte (titre ou texte) : de quoi noter sans charger
    /// les textes.
    struct Presence: Sendable {
        let id: String
        /// La longueur du texte plié, en octets.
        let longueur: Int
        let porte: [Bool]
    }

    /// La forme de la base : une autre version la refait (elle se remplit depuis les fichiers).
    private static let version = 3

    private var db: OpaquePointer?
    private var cheminFichier: String?
    private let verrou = NSLock()
    private static let transitoire = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    var disponible: Bool { db != nil }

    private init() {
        let fm = FileManager.default
        guard let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
        let dossier = support.appendingPathComponent("Analytic", isDirectory: true)
        try? fm.createDirectory(at: dossier, withIntermediateDirectories: true)
        var url = dossier.appendingPathComponent("base-coffre.sqlite")
        // Trouvée abîmée lors du dernier lancement : on repart d'une base neuve.
        if UserDefaults.standard.bool(forKey: Self.cleARefaire) {
            UserDefaults.standard.removeObject(forKey: Self.cleARefaire)
            for suffixe in ["", "-wal", "-shm"] { try? fm.removeItem(atPath: url.path + suffixe) }
        }
        if !ouvrir(url.path) {
            // Abîmée : on repart d'une base neuve, qui se remplira depuis les fichiers.
            for suffixe in ["", "-wal", "-shm"] { try? fm.removeItem(atPath: url.path + suffixe) }
            guard ouvrir(url.path) else { return }
        }
        cheminFichier = url.path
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
        guard executer("PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL;"), integre() else {
            sqlite3_close(d)
            db = nil
            return false
        }
        if versionLue() != Self.version {
            // La première forme (build de développement du 30/11/2026) avait un index FTS5 ; la
            // deuxième, pas le Markdown pour l'analyse. La table `analyse` n'est jamais refaite ici :
            // elle seule garde le travail de l'analyse des entités.
            executer("""
                DROP TRIGGER IF EXISTS documents_ai; DROP TRIGGER IF EXISTS documents_ad;
                DROP TRIGGER IF EXISTS documents_au; DROP TABLE IF EXISTS recherche;
                DROP TABLE IF EXISTS documents;
                """)
        }
        let schema = """
            CREATE TABLE IF NOT EXISTS documents(
                id TEXT PRIMARY KEY, source TEXT NOT NULL, titre TEXT NOT NULL,
                date REAL NOT NULL, modifie REAL NOT NULL, texte TEXT NOT NULL,
                titre_plie TEXT NOT NULL, plie TEXT NOT NULL,
                markdown TEXT NOT NULL, empreinte TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS analyse(id TEXT PRIMARY KEY, donnees BLOB NOT NULL);
            CREATE TABLE IF NOT EXISTS apercus(
                id TEXT PRIMARY KEY, chemin TEXT NOT NULL, modif REAL NOT NULL,
                titre TEXT NOT NULL, extrait TEXT NOT NULL, origine TEXT,
                cle TEXT, cle_ancienne TEXT, image BLOB, cadre_x REAL, cadre_y REAL, forme INTEGER);
            CREATE INDEX IF NOT EXISTS apercus_chemin ON apercus(chemin);
            CREATE TABLE IF NOT EXISTS frise(id TEXT PRIMARY KEY, modifie REAL NOT NULL, donnees BLOB NOT NULL);
            CREATE TABLE IF NOT EXISTS liens(id TEXT PRIMARY KEY, modifie REAL NOT NULL, cibles TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS versions(cle TEXT PRIMARY KEY, date REAL NOT NULL, texte BLOB NOT NULL);
            PRAGMA user_version = \(Self.version);
            """
        guard executer(schema) else {
            sqlite3_close(d)
            db = nil
            return false
        }
        // 1.7 : la forme de l'extrait d'un aperçu. Une base d'avant la reçoit vide : ses aperçus
        // sont refaits peu à peu (`sansApercu`), sans toucher au reste.
        if !colonne("forme", dans: "apercus") { executer("ALTER TABLE apercus ADD COLUMN forme INTEGER") }
        return true
    }

    @discardableResult
    private func executer(_ sql: String) -> Bool {
        sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK
    }

    private func colonne(_ nom: String, dans table: String) -> Bool {
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA table_info(\(table))", -1, &st, nil) == SQLITE_OK else { return false }
        defer { sqlite3_finalize(st) }
        while sqlite3_step(st) == SQLITE_ROW {
            if let c = sqlite3_column_text(st, 1), String(cString: c) == nom { return true }
        }
        return false
    }

    private func versionLue() -> Int {
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA user_version", -1, &st, nil) == SQLITE_OK else { return 0 }
        defer { sqlite3_finalize(st) }
        return sqlite3_step(st) == SQLITE_ROW ? Int(sqlite3_column_int(st, 0)) : 0
    }

    /// Une vérification légère à l'ouverture (le fichier est bien une base) : `quick_check`
    /// parcourait toute la base, au lancement, sur le fil principal. Une base qui se révèle abîmée
    /// plus tard est notée (`signaler`) et refaite au lancement suivant.
    private func integre() -> Bool {
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT count(*) FROM sqlite_master", -1, &st, nil) == SQLITE_OK else { return false }
        defer { sqlite3_finalize(st) }
        return sqlite3_step(st) == SQLITE_ROW
    }

    private static let cleARefaire = "okia.baseCoffre.aRefaire"

    /// Après un échec : une base abîmée sera refaite au prochain lancement (elle se remplit depuis
    /// les fichiers).
    private func signaler() {
        let rc = sqlite3_errcode(db) & 0xFF
        if rc == SQLITE_CORRUPT || rc == SQLITE_NOTADB {
            UserDefaults.standard.set(true, forKey: Self.cleARefaire)
        }
    }

    // MARK: - Lire

    /// Les fiches de tous les documents, sans leur texte : ce que la recherche garde en mémoire.
    func fiches() -> [Ligne] {
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return [] }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT id, source, titre, date, modifie FROM documents", -1, &st, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(st) }
        var lignes: [Ligne] = []
        while sqlite3_step(st) == SQLITE_ROW {
            func texte(_ i: Int32) -> String { sqlite3_column_text(st, i).map { String(cString: $0) } ?? "" }
            lignes.append(Ligne(id: texte(0), source: texte(1), titre: texte(2),
                                date: Date(timeIntervalSinceReferenceDate: sqlite3_column_double(st, 3)),
                                modifie: Date(timeIntervalSinceReferenceDate: sqlite3_column_double(st, 4)),
                                texte: ""))
        }
        return lignes
    }

    /// Ces documents, textes compris (par lots : SQLite borne le nombre de paramètres).
    func textes(_ ids: [String]) -> [Ligne] {
        guard !ids.isEmpty else { return [] }
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return [] }
        var lignes: [Ligne] = []
        for debut in stride(from: 0, to: ids.count, by: 400) {
            let lot = Array(ids[debut..<min(debut + 400, ids.count)])
            let sql = "SELECT id, source, titre, date, modifie, texte, plie FROM documents WHERE id IN ("
                + Array(repeating: "?", count: lot.count).joined(separator: ",") + ")"
            var st: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { continue }
            for (i, id) in lot.enumerated() { sqlite3_bind_text(st, Int32(i + 1), id, -1, Self.transitoire) }
            while sqlite3_step(st) == SQLITE_ROW {
                func texte(_ i: Int32) -> String { sqlite3_column_text(st, i).map { String(cString: $0) } ?? "" }
                lignes.append(Ligne(id: texte(0), source: texte(1), titre: texte(2),
                                    date: Date(timeIntervalSinceReferenceDate: sqlite3_column_double(st, 3)),
                                    modifie: Date(timeIntervalSinceReferenceDate: sqlite3_column_double(st, 4)),
                                    texte: texte(5), plie: texte(6)))
            }
            sqlite3_finalize(st)
        }
        return lignes
    }

    /// Les documents (d'une source, ou de toutes) dont le titre ou le texte portent toutes ces
    /// aiguilles (pliées, n'importe où dans un mot), les plus riches d'abord : un titre qui les porte
    /// compte cinquante occurrences. Nil : la base n'a pas pu répondre.
    func portantTous(_ aiguilles: [String], source: String?, limite: Int) -> [String]? {
        let a = aiguilles.filter { !$0.isEmpty }
        guard !a.isEmpty else { return [] }
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return nil }
        let n = a.count
        let porte = (1...n).map { "(instr(plie, ?\($0)) > 0 OR instr(titre_plie, ?\($0)) > 0)" }.joined(separator: " AND ")
        let score = (1...n).map {
            "(instr(titre_plie, ?\($0)) > 0) * 50 + (length(plie) - length(replace(plie, ?\($0), ''))) / length(?\($0))"
        }.joined(separator: " + ")
        let sql = """
            SELECT id FROM documents WHERE (?\(n + 1) IS NULL OR source = ?\(n + 1)) AND \(porte)
            ORDER BY \(score) DESC, date DESC LIMIT ?\(n + 2)
            """
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(st) }
        for (i, x) in a.enumerated() { sqlite3_bind_text(st, Int32(i + 1), x, -1, Self.transitoire) }
        if let source { sqlite3_bind_text(st, Int32(n + 1), source, -1, Self.transitoire) } else { sqlite3_bind_null(st, Int32(n + 1)) }
        sqlite3_bind_int(st, Int32(n + 2), Int32(limite))
        var ids: [String] = []
        var r = sqlite3_step(st)
        while r == SQLITE_ROW {
            if let c = sqlite3_column_text(st, 0) { ids.append(String(cString: c)) }
            r = sqlite3_step(st)
        }
        if r != SQLITE_DONE { signaler() }
        return r == SQLITE_DONE ? ids : nil
    }

    /// Pour chaque document (d'une source, ou de toutes) : lesquelles de ces aiguilles (pliées) il
    /// porte, en un seul passage sur les textes. De quoi peser chaque mot par sa rareté dans tout le
    /// coffre et choisir les candidats. Nil : la base n'a pas pu répondre.
    func presences(_ aiguilles: [String], source: String?) -> [Presence]? {
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return nil }
        let n = aiguilles.count
        let colonnes = (0..<n).map { k -> String in
            aiguilles[k].isEmpty ? "0" : "(instr(plie, ?\(k + 1)) > 0 OR instr(titre_plie, ?\(k + 1)) > 0)"
        }
        let sql = "SELECT id, length(CAST(plie AS BLOB))" + colonnes.map { ", " + $0 }.joined()
            + " FROM documents WHERE ?\(n + 1) IS NULL OR source = ?\(n + 1)"
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(st) }
        for (i, x) in aiguilles.enumerated() where !x.isEmpty { sqlite3_bind_text(st, Int32(i + 1), x, -1, Self.transitoire) }
        if let source { sqlite3_bind_text(st, Int32(n + 1), source, -1, Self.transitoire) } else { sqlite3_bind_null(st, Int32(n + 1)) }
        var lignes: [Presence] = []
        var r = sqlite3_step(st)
        while r == SQLITE_ROW {
            let id = sqlite3_column_text(st, 0).map { String(cString: $0) } ?? ""
            lignes.append(Presence(id: id, longueur: Int(sqlite3_column_int64(st, 1)),
                                   porte: (0..<n).map { sqlite3_column_int(st, Int32($0 + 2)) != 0 }))
            r = sqlite3_step(st)
        }
        if r != SQLITE_DONE { signaler() }
        return r == SQLITE_DONE ? lignes : nil
    }

    // MARK: - Écrire

    /// Ajoute ou remplace ces documents, en une transaction (leurs formes pliées calculées ici).
    /// Faux : rien n'est écrit — la recherche les garde alors en mémoire.
    @discardableResult
    func enregistrer(_ lignes: [Ligne]) -> Bool {
        guard !lignes.isEmpty else { return true }
        let plies = lignes.map { (RechercheSens.plier($0.titre), $0.plie.isEmpty ? RechercheSens.plier($0.texte) : $0.plie) }
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return false }
        let sql = """
            INSERT INTO documents(id, source, titre, date, modifie, texte, titre_plie, plie, markdown, empreinte)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET source = excluded.source, titre = excluded.titre,
                date = excluded.date, modifie = excluded.modifie, texte = excluded.texte,
                titre_plie = excluded.titre_plie, plie = excluded.plie,
                markdown = excluded.markdown, empreinte = excluded.empreinte
            """
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return false }
        defer { sqlite3_finalize(st) }
        guard executer("BEGIN") else { return false }
        for (i, l) in lignes.enumerated() {
            sqlite3_bind_text(st, 1, l.id, -1, Self.transitoire)
            sqlite3_bind_text(st, 2, l.source, -1, Self.transitoire)
            sqlite3_bind_text(st, 3, l.titre, -1, Self.transitoire)
            sqlite3_bind_double(st, 4, l.date.timeIntervalSinceReferenceDate)
            sqlite3_bind_double(st, 5, l.modifie.timeIntervalSinceReferenceDate)
            sqlite3_bind_text(st, 6, l.texte, -1, Self.transitoire)
            sqlite3_bind_text(st, 7, plies[i].0, -1, Self.transitoire)
            sqlite3_bind_text(st, 8, plies[i].1, -1, Self.transitoire)
            sqlite3_bind_text(st, 9, l.markdown, -1, Self.transitoire)
            sqlite3_bind_text(st, 10, l.empreinte, -1, Self.transitoire)
            guard sqlite3_step(st) == SQLITE_DONE else { signaler(); executer("ROLLBACK"); return false }
            sqlite3_reset(st)
        }
        return executer("COMMIT")
    }

    /// 1.7 : la date de ces documents (`RechercheCoffre.dateDuDocument`), sans toucher au reste —
    /// le Mac les a datés par leur en-tête, leur texte n'a pas changé.
    func redater(_ dates: [String: Date]) {
        guard !dates.isEmpty else { return }
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, "UPDATE documents SET date = ?1 WHERE id = ?2", -1, &st, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(st) }
        executer("BEGIN")
        for (id, date) in dates {
            sqlite3_bind_double(st, 1, date.timeIntervalSinceReferenceDate)
            sqlite3_bind_text(st, 2, id, -1, Self.transitoire)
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
        guard sqlite3_prepare_v2(db, "DELETE FROM documents WHERE id = ?1", -1, &st, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(st) }
        var ap: OpaquePointer?
        guard sqlite3_prepare_v2(db, "DELETE FROM apercus WHERE id = ?1", -1, &ap, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(ap) }
        var fr: OpaquePointer?
        guard sqlite3_prepare_v2(db, "DELETE FROM frise WHERE id = ?1", -1, &fr, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(fr) }
        executer("BEGIN")
        for id in ids {
            for x in [st, ap, fr] {
                sqlite3_bind_text(x, 1, id, -1, Self.transitoire)
                sqlite3_step(x)
                sqlite3_reset(x)
            }
        }
        executer("COMMIT")
        compacterSiBesoin()
    }

    /// SQLite garde la place des lignes retirées : plus d'un tiers de pages libres (et plus de 8 Mo),
    /// la base est réécrite — elle reste légère quand une partie du coffre s'en va. Verrou tenu.
    private func compacterSiBesoin() {
        func valeur(_ pragma: String) -> Int64 {
            var st: OpaquePointer?
            guard sqlite3_prepare_v2(db, pragma, -1, &st, nil) == SQLITE_OK else { return 0 }
            defer { sqlite3_finalize(st) }
            return sqlite3_step(st) == SQLITE_ROW ? sqlite3_column_int64(st, 0) : 0
        }
        let pages = valeur("PRAGMA page_count"), libres = valeur("PRAGMA freelist_count")
        let taillePage = valeur("PRAGMA page_size")
        guard libres * taillePage > 8 << 20, libres * 3 > pages else { return }
        executer("VACUUM")
        executer("PRAGMA wal_checkpoint(TRUNCATE)")
    }

    // MARK: - Pour l'analyse des entités

    /// Le Markdown d'un document et son empreinte, tels que lus à cette date de modification ; nil
    /// si la base ne l'a pas, ou pas dans cette version.
    func pourAnalyse(_ id: String, modifie: Date) -> (markdown: String, empreinte: String)? {
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return nil }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT modifie, markdown, empreinte FROM documents WHERE id = ?", -1, &st, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(st) }
        sqlite3_bind_text(st, 1, id, -1, Self.transitoire)
        guard sqlite3_step(st) == SQLITE_ROW,
              abs(sqlite3_column_double(st, 0) - modifie.timeIntervalSinceReferenceDate) < Date.toleranceModification,
              let e = sqlite3_column_text(st, 2), e.pointee != 0 else { return nil }
        return (sqlite3_column_text(st, 1).map { String(cString: $0) } ?? "", String(cString: e))
    }

    /// Les empreintes que la base connaît (identifiant → date de modification, empreinte), sans
    /// lire un texte.
    func empreintes() -> [String: (modifie: Date, empreinte: String)] {
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return [:] }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT id, modifie, empreinte FROM documents WHERE empreinte <> ''", -1, &st, nil) == SQLITE_OK else { return [:] }
        defer { sqlite3_finalize(st) }
        var r: [String: (modifie: Date, empreinte: String)] = [:]
        while sqlite3_step(st) == SQLITE_ROW {
            guard let id = sqlite3_column_text(st, 0), let e = sqlite3_column_text(st, 2) else { continue }
            r[String(cString: id)] = (Date(timeIntervalSinceReferenceDate: sqlite3_column_double(st, 1)), String(cString: e))
        }
        return r
    }

    /// Ce que l'analyse a trouvé, document par document (son `DocumentIndexe` en JSON). Nil : la
    /// base n'est pas là.
    func analyses() -> [(id: String, donnees: Data)]? {
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return nil }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT id, donnees FROM analyse", -1, &st, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(st) }
        var r: [(id: String, donnees: Data)] = []
        while sqlite3_step(st) == SQLITE_ROW {
            guard let id = sqlite3_column_text(st, 0) else { continue }
            let n = Int(sqlite3_column_bytes(st, 1))
            let donnees = sqlite3_column_blob(st, 1).map { Data(bytes: $0, count: n) } ?? Data()
            r.append((String(cString: id), donnees))
        }
        return r
    }

    /// Écrit ces analyses, retire celles-là ; `tout` : la table est d'abord vidée. Faux : rien n'est
    /// écrit.
    @discardableResult
    func enregistrerAnalyses(_ ecrire: [(id: String, donnees: Data)], retirer: [String], tout: Bool = false) -> Bool {
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return false }
        var ins: OpaquePointer?, del: OpaquePointer?
        guard sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO analyse(id, donnees) VALUES (?, ?)", -1, &ins, nil) == SQLITE_OK,
              sqlite3_prepare_v2(db, "DELETE FROM analyse WHERE id = ?", -1, &del, nil) == SQLITE_OK else {
            sqlite3_finalize(ins); sqlite3_finalize(del)
            return false
        }
        defer { sqlite3_finalize(ins); sqlite3_finalize(del) }
        guard executer("BEGIN") else { return false }
        if tout, !executer("DELETE FROM analyse") { executer("ROLLBACK"); return false }
        for id in retirer {
            sqlite3_bind_text(del, 1, id, -1, Self.transitoire)
            sqlite3_step(del)
            sqlite3_reset(del)
        }
        for (id, donnees) in ecrire {
            sqlite3_bind_text(ins, 1, id, -1, Self.transitoire)
            _ = donnees.withUnsafeBytes { sqlite3_bind_blob(ins, 2, $0.baseAddress, Int32($0.count), Self.transitoire) }
            guard sqlite3_step(ins) == SQLITE_DONE else { signaler(); executer("ROLLBACK"); return false }
            sqlite3_reset(ins)
        }
        return executer("COMMIT")
    }

    // MARK: - Les aperçus de l'accueil

    /// Ce qu'une carte de l'accueil montre d'un document (`ApercusDocuments`) : son titre, ses
    /// premières lignes, son origine, les clés de ses annotations, et sa vignette — réduite (600
    /// pixels de large au plus, HEIC) : la base reste légère.
    struct Apercu: Sendable {
        /// La date de modification du document lu (secondes depuis 1970).
        let modif: Double
        let titre: String
        let extrait: String
        let origine: String?
        let cle: String?
        let cleAncienne: String?
        let image: Data?
        /// Le point fort de la vignette (`Cadrage`), de 0 à 1.
        var cadre: CGPoint?
        /// La forme de l'extrait (`ApercusDocuments.formeExtrait`) ; nil avant la 1.7.
        var forme: Int? = nil
    }

    /// L'aperçu gardé pour ce fichier (son chemin), quelle que soit sa date.
    func apercu(chemin: String) -> Apercu? { apercu(ou: "chemin", chemin) }

    /// L'aperçu gardé pour ce document (son identifiant) : ce que le Mac fournisseur envoie.
    func apercu(id: String) -> Apercu? { apercu(ou: "id", id) }

    private func apercu(ou colonne: String, _ valeur: String) -> Apercu? {
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return nil }
        var st: OpaquePointer?
        let sql = "SELECT modif, titre, extrait, origine, cle, cle_ancienne, image, cadre_x, cadre_y, forme FROM apercus WHERE \(colonne) = ? LIMIT 1"
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(st) }
        sqlite3_bind_text(st, 1, valeur, -1, Self.transitoire)
        guard sqlite3_step(st) == SQLITE_ROW else { return nil }
        func texte(_ i: Int32) -> String? { sqlite3_column_text(st, i).map { String(cString: $0) } }
        let n = Int(sqlite3_column_bytes(st, 6))
        let image = n > 0 ? sqlite3_column_blob(st, 6).map { Data(bytes: $0, count: n) } : nil
        let cadre = sqlite3_column_type(st, 7) == SQLITE_NULL ? nil
            : CGPoint(x: sqlite3_column_double(st, 7), y: sqlite3_column_double(st, 8))
        return Apercu(modif: sqlite3_column_double(st, 0), titre: texte(1) ?? "", extrait: texte(2) ?? "",
                      origine: texte(3), cle: texte(4), cleAncienne: texte(5), image: image, cadre: cadre,
                      forme: sqlite3_column_type(st, 9) == SQLITE_NULL ? nil : Int(sqlite3_column_int(st, 9)))
    }

    func enregistrerApercu(id: String, chemin: String, _ a: Apercu) {
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return }
        var st: OpaquePointer?
        let sql = """
            INSERT OR REPLACE INTO apercus(id, chemin, modif, titre, extrait, origine, cle, cle_ancienne, image, cadre_x, cadre_y, forme)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(st) }
        sqlite3_bind_text(st, 1, id, -1, Self.transitoire)
        sqlite3_bind_text(st, 2, chemin, -1, Self.transitoire)
        sqlite3_bind_double(st, 3, a.modif)
        sqlite3_bind_text(st, 4, a.titre, -1, Self.transitoire)
        sqlite3_bind_text(st, 5, a.extrait, -1, Self.transitoire)
        for (i, v) in [(6, a.origine), (7, a.cle), (8, a.cleAncienne)] as [(Int32, String?)] {
            if let v { sqlite3_bind_text(st, i, v, -1, Self.transitoire) } else { sqlite3_bind_null(st, i) }
        }
        if let d = a.image {
            _ = d.withUnsafeBytes { sqlite3_bind_blob(st, 9, $0.baseAddress, Int32($0.count), Self.transitoire) }
        } else {
            sqlite3_bind_null(st, 9)
        }
        if let c = a.cadre {
            sqlite3_bind_double(st, 10, Double(c.x))
            sqlite3_bind_double(st, 11, Double(c.y))
        } else {
            sqlite3_bind_null(st, 10)
            sqlite3_bind_null(st, 11)
        }
        if let f = a.forme { sqlite3_bind_int(st, 12, Int32(f)) } else { sqlite3_bind_null(st, 12) }
        if sqlite3_step(st) != SQLITE_DONE { signaler() }
    }

    /// Les documents (identifiant → chemin d'aujourd'hui) dont l'aperçu manque ou date d'une autre
    /// version : à refaire. Un aperçu dont seul le chemin a changé — le conteneur de l'app change de
    /// chemin à une mise à jour, la racine d'un coffre déplacé — suit, sans être refait.
    func sansApercu(_ chemins: [String: String]) -> [String] {
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return [] }
        var st: OpaquePointer?
        // `documents.modifie` compte depuis 2001, `apercus.modif` depuis 1970.
        let sql = """
            SELECT d.id, a.id IS NULL OR a.forme IS NULL OR abs(a.modif - (d.modifie + 978307200)) >= 0.001, a.chemin
            FROM documents d LEFT JOIN apercus a ON a.id = d.id
            """
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return [] }
        var aRefaire: [String] = []
        var deplaces: [(String, String)] = []
        while sqlite3_step(st) == SQLITE_ROW {
            guard let c = sqlite3_column_text(st, 0) else { continue }
            let id = String(cString: c)
            guard let chemin = chemins[id] else { continue }
            if sqlite3_column_int(st, 1) != 0 { aRefaire.append(id); continue }
            if let a = sqlite3_column_text(st, 2), String(cString: a) != chemin { deplaces.append((id, chemin)) }
        }
        sqlite3_finalize(st)
        if !deplaces.isEmpty {
            var up: OpaquePointer?
            if sqlite3_prepare_v2(db, "UPDATE apercus SET chemin = ? WHERE id = ?", -1, &up, nil) == SQLITE_OK {
                executer("BEGIN")
                for (id, chemin) in deplaces {
                    sqlite3_bind_text(up, 1, chemin, -1, Self.transitoire)
                    sqlite3_bind_text(up, 2, id, -1, Self.transitoire)
                    sqlite3_step(up)
                    sqlite3_reset(up)
                }
                executer("COMMIT")
            }
            sqlite3_finalize(up)
        }
        return aRefaire
    }

    // MARK: - La frise, les liens, les versions lues (1.6, étape 6)

    /// Les événements de la frise gardés pour ces documents (identifiant → date de modification lue,
    /// événements en JSON) : calculés une fois par modification, pas à chaque lancement.
    func frise(_ ids: [String]) -> [String: (modifie: Date, donnees: Data)] {
        guard !ids.isEmpty else { return [:] }
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return [:] }
        var r: [String: (modifie: Date, donnees: Data)] = [:]
        for debut in stride(from: 0, to: ids.count, by: 400) {
            let lot = Array(ids[debut..<min(debut + 400, ids.count)])
            let sql = "SELECT id, modifie, donnees FROM frise WHERE id IN ("
                + Array(repeating: "?", count: lot.count).joined(separator: ",") + ")"
            var st: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { continue }
            for (i, id) in lot.enumerated() { sqlite3_bind_text(st, Int32(i + 1), id, -1, Self.transitoire) }
            while sqlite3_step(st) == SQLITE_ROW {
                guard let id = sqlite3_column_text(st, 0) else { continue }
                let n = Int(sqlite3_column_bytes(st, 2))
                let d = sqlite3_column_blob(st, 2).map { Data(bytes: $0, count: n) } ?? Data()
                r[String(cString: id)] = (Date(timeIntervalSinceReferenceDate: sqlite3_column_double(st, 1)), d)
            }
            sqlite3_finalize(st)
        }
        return r
    }

    func enregistrerFrise(_ lignes: [(id: String, modifie: Date, donnees: Data)]) {
        guard !lignes.isEmpty else { return }
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO frise(id, modifie, donnees) VALUES (?, ?, ?)", -1, &st, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(st) }
        guard executer("BEGIN") else { return }
        for l in lignes {
            sqlite3_bind_text(st, 1, l.id, -1, Self.transitoire)
            sqlite3_bind_double(st, 2, l.modifie.timeIntervalSinceReferenceDate)
            _ = l.donnees.withUnsafeBytes { sqlite3_bind_blob(st, 3, $0.baseAddress, Int32($0.count), Self.transitoire) }
            guard sqlite3_step(st) == SQLITE_DONE else { signaler(); executer("ROLLBACK"); return }
            sqlite3_reset(st)
        }
        executer("COMMIT")
    }

    /// Les liens relevés dans chaque document du coffre (`LiensCoffre`) : identifiant du rapport →
    /// date de modification lue, cibles (une par ligne).
    func liens() -> [String: (modifie: Date, cibles: [String])] {
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return [:] }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT id, modifie, cibles FROM liens", -1, &st, nil) == SQLITE_OK else { return [:] }
        defer { sqlite3_finalize(st) }
        var r: [String: (modifie: Date, cibles: [String])] = [:]
        while sqlite3_step(st) == SQLITE_ROW {
            guard let id = sqlite3_column_text(st, 0) else { continue }
            let c = sqlite3_column_text(st, 2).map { String(cString: $0) } ?? ""
            r[String(cString: id)] = (Date(timeIntervalSinceReferenceDate: sqlite3_column_double(st, 1)),
                                      c.isEmpty ? [] : c.components(separatedBy: "\n"))
        }
        return r
    }

    func enregistrerLiens(_ lignes: [(id: String, modifie: Date, cibles: [String])], retirer: [String]) {
        guard !lignes.isEmpty || !retirer.isEmpty else { return }
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return }
        var ins: OpaquePointer?, del: OpaquePointer?
        guard sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO liens(id, modifie, cibles) VALUES (?, ?, ?)", -1, &ins, nil) == SQLITE_OK,
              sqlite3_prepare_v2(db, "DELETE FROM liens WHERE id = ?", -1, &del, nil) == SQLITE_OK else {
            sqlite3_finalize(ins); sqlite3_finalize(del)
            return
        }
        defer { sqlite3_finalize(ins); sqlite3_finalize(del) }
        guard executer("BEGIN") else { return }
        for id in retirer {
            sqlite3_bind_text(del, 1, id, -1, Self.transitoire)
            sqlite3_step(del)
            sqlite3_reset(del)
        }
        for l in lignes {
            sqlite3_bind_text(ins, 1, l.id, -1, Self.transitoire)
            sqlite3_bind_double(ins, 2, l.modifie.timeIntervalSinceReferenceDate)
            sqlite3_bind_text(ins, 3, l.cibles.joined(separator: "\n"), -1, Self.transitoire)
            guard sqlite3_step(ins) == SQLITE_DONE else { signaler(); executer("ROLLBACK"); return }
            sqlite3_reset(ins)
        }
        executer("COMMIT")
    }

    /// La version lue d'un document (`VersionsLues`), compressée, et sa date.
    func versionLue(_ cle: String) -> (date: Date, texte: Data)? {
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return nil }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT date, texte FROM versions WHERE cle = ?", -1, &st, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(st) }
        sqlite3_bind_text(st, 1, cle, -1, Self.transitoire)
        guard sqlite3_step(st) == SQLITE_ROW else { return nil }
        let n = Int(sqlite3_column_bytes(st, 1))
        let d = sqlite3_column_blob(st, 1).map { Data(bytes: $0, count: n) } ?? Data()
        return (Date(timeIntervalSinceReferenceDate: sqlite3_column_double(st, 0)), d)
    }

    @discardableResult
    func enregistrerVersionLue(_ cle: String, date: Date, texte: Data) -> Bool {
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return false }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO versions(cle, date, texte) VALUES (?, ?, ?)", -1, &st, nil) == SQLITE_OK else { return false }
        defer { sqlite3_finalize(st) }
        sqlite3_bind_text(st, 1, cle, -1, Self.transitoire)
        sqlite3_bind_double(st, 2, date.timeIntervalSinceReferenceDate)
        _ = texte.withUnsafeBytes { sqlite3_bind_blob(st, 3, $0.baseAddress, Int32($0.count), Self.transitoire) }
        guard sqlite3_step(st) == SQLITE_DONE else { signaler(); return false }
        return true
    }

    /// 1.7 : la version lue d'un document renommé passe à son nouveau nom.
    func deplacerVersionLue(de ancienne: String, vers nouvelle: String) {
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, "UPDATE OR REPLACE versions SET cle = ? WHERE cle = ?", -1, &st, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(st) }
        sqlite3_bind_text(st, 1, nouvelle, -1, Self.transitoire)
        sqlite3_bind_text(st, 2, ancienne, -1, Self.transitoire)
        if sqlite3_step(st) != SQLITE_DONE { signaler() }
    }

    // MARK: - Régénérer

    /// Vide les textes, les aperçus, la frise et les liens (la lecture du coffre les refait depuis
    /// les fichiers) et rend la place au système. L'analyse des entités est gardée : la refaire prend des heures sur un
    /// grand coffre, et elle a son propre bouton.
    func vider() {
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return }
        executer("DELETE FROM documents; DELETE FROM apercus; DELETE FROM frise; DELETE FROM liens;")
        executer("VACUUM")
        executer("PRAGMA wal_checkpoint(TRUNCATE)")
    }

    /// La place qu'elle prend sur l'appareil, en octets (avec son journal), et ce qu'elle contient.
    func taille() -> (octets: Int64, documents: Int, vignettes: Int) {
        var octets: Int64 = 0
        if let chemin = cheminFichier {
            for suffixe in ["", "-wal"] {
                octets += ((try? FileManager.default.attributesOfItem(atPath: chemin + suffixe)[.size]) as? NSNumber)?.int64Value ?? 0
            }
        }
        verrou.lock(); defer { verrou.unlock() }
        guard db != nil else { return (octets, 0, 0) }
        func compter(_ sql: String) -> Int {
            var st: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return 0 }
            defer { sqlite3_finalize(st) }
            return sqlite3_step(st) == SQLITE_ROW ? Int(sqlite3_column_int64(st, 0)) : 0
        }
        return (octets, compter("SELECT count(*) FROM documents"), compter("SELECT count(*) FROM apercus WHERE image IS NOT NULL"))
    }
}
