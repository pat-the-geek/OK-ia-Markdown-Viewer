import Foundation

/// 1.7 (1 quater et 1 sexies) — Un diagramme tiré d'un fichier de données du coffre
/// (`mdviewer_insert_chart`). **L'assistant choisit, md Viewer calcule** : l'assistant donne la
/// spécification (colonnes, regroupement, calcul, sorte de diagramme), jamais les chiffres ; le code
/// lit toutes les lignes (CSV, TSV, Excel, JSON), regroupe, calcule, puis écrit le Mermaid, validé
/// avant d'entrer. Une ligne sous le diagramme dit d'où il vient, pour qu'on puisse vérifier.
extension OutilsMCPCoffre {

    static let outilsGraphiques: [MCP.Outil] = [
        MCP.Outil("mdviewer_insert_chart", "Insérer un diagramme tiré de données",
                  "Insère dans un document du coffre un diagramme (barres, courbe ou camembert) calculé par md Viewer à partir d'un fichier de données du coffre (CSV, TSV, Excel .xlsx, JSON), si md Viewer l'autorise (can_edit_documents). L'assistant ne fournit PAS les chiffres : il donne la spécification — `x` (la colonne des catégories ou des dates), `y` (la colonne des nombres ; inutile avec aggregate count), `aggregate` (sum par défaut, average, count, min, max), `group_by` (value par défaut ; day, month, quarter ou year pour une colonne de dates), `chart` (bar par défaut, line, pie), `sort` (x, value_desc, value_asc), `limit`, un filtre facultatif (`filter_column` = `filter_value`). md Viewer lit toutes les lignes, calcule, écrit le Mermaid, et ajoute sous le diagramme la source et le calcul. Rend les valeurs calculées, pour que l'assistant les commente sans les inventer. Où : comme mdviewer_insert_markdown.",
                  proprietes: ["path": .texte("Le document où insérer le diagramme."),
                               "data_path": .texte("Le fichier de données, depuis la racine du coffre (.csv, .tsv, .xlsx, .json)."),
                               "sheet": .texte("Excel : la feuille (nom ou numéro ; par défaut la première)."),
                               "x": .texte("La colonne des catégories ou des dates (nom de l'en-tête)."),
                               "y": .texte("La colonne des nombres (sauf avec aggregate count)."),
                               "aggregate": .texte("sum (par défaut), average, count, min ou max."),
                               "group_by": .texte("value (par défaut), day, month, quarter ou year."),
                               "chart": .texte("bar (par défaut), line ou pie."),
                               "sort": .texte("x (par défaut pour les dates), value_desc, value_asc ; sinon l'ordre du fichier."),
                               "limit": .entier("Au plus tant de catégories (20 au plus ; 12 pour un camembert)."),
                               "filter_column": .texte("Facultatif : ne garder que les lignes où cette colonne…"),
                               "filter_value": .texte("…vaut cette valeur (sans casse ni accents)."),
                               "title": .texte("Le titre du diagramme."),
                               "unit": .texte("L'unité de l'axe des nombres (« CHF », « km »)."),
                               "after_section": .texte("Insérer à la fin de cette section (titre ou numéro)."),
                               "after_text": .texte("Ou après le paragraphe qui contient ce passage exact et unique."),
                               "position": .texte("Ou start ou end (par défaut)."),
                               "reason": .texte("Pourquoi, en une phrase.")],
                  requis: ["path", "data_path", "x"], ecrit: true, idempotent: false),
    ]

    // MARK: - Lire les données

    /// Sans casse ni accents, pour comparer des noms de colonnes ou des valeurs.
    nonisolated static func replier(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// Les lignes d'un fichier de données, la première étant l'en-tête ; et la feuille lue.
    nonisolated static func lignesDeDonnees(_ octets: Data, extension ext: String, feuille: String?) -> Result<(lignes: [[String]], feuille: String?), Refus> {
        switch ext.lowercased() {
        case "csv", "txt":
            return .success((ImportTableur.lireCSV(MarkdownLoader.decode(octets)), nil))
        case "tsv":
            return .success((ImportTableur.lireCSV(MarkdownLoader.decode(octets), separateur: "\t"), nil))
        case "xlsx":
            guard let feuilles = try? ImportTableur.lireClasseur(octets), !feuilles.isEmpty else {
                return .failure(Refus(message: "Le classeur Excel ne se lit pas."))
            }
            var choisie = feuilles[0]
            if let f = feuille, !f.isEmpty {
                if let n = Int(f), (1...feuilles.count).contains(n) { choisie = feuilles[n - 1] }
                else if let t = feuilles.first(where: { replier($0.nom) == replier(f) }) { choisie = t }
                else {
                    return .failure(Refus(message: "Feuille « \(f) » introuvable. Feuilles : \(feuilles.map(\.nom).joined(separator: ", "))."))
                }
            }
            return .success((choisie.lignes, choisie.nom))
        case "json":
            guard let objet = try? JSONSerialization.jsonObject(with: octets) else {
                return .failure(Refus(message: "Le JSON ne se lit pas."))
            }
            func texte(_ v: Any?) -> String {
                switch v {
                case let s as String: return s
                case let n as NSNumber: return CFGetTypeID(n) == CFBooleanGetTypeID() ? (n.boolValue ? "true" : "false") : n.stringValue
                case nil, is NSNull: return ""
                default: return String(describing: v!)
                }
            }
            // Un tableau d'objets, ou un objet qui en contient un (« data », « items »…).
            var tableau = objet as? [[String: Any]]
            if tableau == nil, let o = objet as? [String: Any] {
                tableau = o.values.compactMap { $0 as? [[String: Any]] }.max { $0.count < $1.count }
                // Ou des séries : { "mois": [...], "ventes": [...] }.
                if tableau == nil {
                    let series = o.compactMapValues { $0 as? [Any] }
                    if let n = series.values.map(\.count).max(), n > 0 {
                        let cles = series.keys.sorted()
                        var lignes = [cles]
                        for i in 0..<n { lignes.append(cles.map { i < series[$0]!.count ? texte(series[$0]![i]) : "" }) }
                        return .success((lignes, nil))
                    }
                }
            }
            guard let tableau, !tableau.isEmpty else {
                return .failure(Refus(message: "Le JSON n'est ni un tableau d'objets ni des séries."))
            }
            var cles: [String] = []
            for o in tableau.prefix(200) { for k in o.keys.sorted() where !cles.contains(k) { cles.append(k) } }
            return .success(([cles] + tableau.map { o in cles.map { texte(o[$0]) } }, nil))
        default:
            return .failure(Refus(message: "Fichier de données attendu : .csv, .tsv, .xlsx ou .json."))
        }
    }

    /// Un nombre écrit à la suisse, à la française ou à l'anglaise : « 1'234.50 », « 1 234,50 »,
    /// « 1,234.5 », « CHF 12.– », « 12 % ». nil si ce n'en est pas un.
    nonisolated static func nombreLu(_ s: String) -> Double? {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        var negatif = false
        if t.hasPrefix("(") && t.hasSuffix(")") { negatif = true; t = String(t.dropFirst().dropLast()) }
        t = t.replacingOccurrences(of: ".–", with: "").replacingOccurrences(of: ".-", with: "")
        t = String(t.filter { $0.isNumber || ".,-+eE".contains($0) })
        guard t.contains(where: \.isNumber) else { return nil }
        if t.hasPrefix("-") { negatif.toggle(); t.removeFirst() }
        let virgule = t.lastIndex(of: ","), point = t.lastIndex(of: ".")
        if let v = virgule, let p = point {
            // Le dernier des deux est le séparateur décimal.
            if v > p { t = t.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") }
            else { t = t.replacingOccurrences(of: ",", with: "") }
        } else if virgule != nil {
            // « 1,234,567 » ou « 1,234 » (milliers) contre « 12,5 » (décimale).
            if t.range(of: #"^\d{1,3}(,\d{3})+$"#, options: .regularExpression) != nil, t.components(separatedBy: ",").count > 2 {
                t = t.replacingOccurrences(of: ",", with: "")
            } else {
                t = t.replacingOccurrences(of: ",", with: ".")
            }
        } else if point != nil, t.components(separatedBy: ".").count > 2 {
            t = t.replacingOccurrences(of: ".", with: "")
        }
        guard let v = Double(t), v.isFinite else { return nil }
        return negatif ? -v : v
    }

    /// Une date lue : « 2025-03-14 », « 14.03.2025 », « 14/03/2025 », « 2025-03 », « 2025 ».
    nonisolated static func dateLue(_ s: String) -> DateComponents? {
        let t = s.trimmingCharacters(in: .whitespaces)
        func n(_ x: Substring) -> Int? { Int(x) }
        if let m = t.range(of: #"^\d{4}-\d{1,2}(-\d{1,2})?"#, options: .regularExpression) {
            let p = t[m].split(separator: "-")
            return DateComponents(year: n(p[0]), month: n(p[1]), day: p.count > 2 ? n(p[2]) : 1)
        }
        if let m = t.range(of: #"^\d{1,2}[./]\d{1,2}[./]\d{2,4}"#, options: .regularExpression) {
            let p = t[m].split(whereSeparator: { $0 == "." || $0 == "/" })
            guard var an = n(p[2]) else { return nil }
            if an < 100 { an += 2000 }
            return DateComponents(year: an, month: n(p[1]), day: n(p[0]))
        }
        if t.range(of: #"^\d{4}$"#, options: .regularExpression) != nil { return DateComponents(year: Int(t), month: 1, day: 1) }
        return nil
    }

    struct SpecGraphique: Sendable {
        var x: String
        var y: String?
        var calcul = "sum"
        var regroupement = "value"
        var sorte = "bar"
        var tri: String?
        var limite: Int?
        var filtreColonne: String?
        var filtreValeur: String?
        var titre: String?
        var unite: String?
    }

    struct Calcul: Sendable {
        var valeurs: [(String, Double)]
        var lignesLues: Int
        var lignesIgnorees: Int
        var categoriesCoupees: Int
    }

    /// Les valeurs du diagramme, calculées sur toutes les lignes ; ou le refus.
    nonisolated static func calculer(_ lignes: [[String]], _ spec: SpecGraphique) -> Result<Calcul, Refus> {
        guard let entete = lignes.first, lignes.count > 1 else {
            return .failure(Refus(message: "Le fichier n'a pas de ligne de données sous l'en-tête."))
        }
        func colonne(_ nom: String) -> Int? {
            entete.firstIndex { replier($0.trimmingCharacters(in: .whitespaces)) == replier(nom) }
                ?? Int(nom).flatMap { $0 >= 1 && $0 <= entete.count ? $0 - 1 : nil }
        }
        let colonnes = "Colonnes : " + entete.map { "« \($0) »" }.joined(separator: ", ") + "."
        guard let ix = colonne(spec.x) else { return .failure(Refus(message: "Colonne « \(spec.x) » introuvable. \(colonnes)")) }
        var iy: Int?
        if spec.calcul != "count" {
            guard let y = spec.y, let i = colonne(y) else {
                return .failure(Refus(message: spec.y == nil ? "Donner `y` (la colonne des nombres), ou aggregate count. \(colonnes)"
                                      : "Colonne « \(spec.y!) » introuvable. \(colonnes)"))
            }
            iy = i
        }
        var filtre: (Int, String)?
        if let fc = spec.filtreColonne, !fc.isEmpty {
            guard let i = colonne(fc) else { return .failure(Refus(message: "Colonne « \(fc) » introuvable. \(colonnes)")) }
            filtre = (i, replier(spec.filtreValeur ?? ""))
        }
        let parDate = ["day", "month", "quarter", "year"].contains(spec.regroupement)
        var ordre: [String] = []
        var groupes: [String: (somme: Double, n: Int, min: Double, max: Double)] = [:]
        var lues = 0, ignorees = 0
        for l in lignes.dropFirst() {
            if l.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) { continue }
            if let (i, v) = filtre, replier((i < l.count ? l[i] : "").trimmingCharacters(in: .whitespaces)) != v { continue }
            let brut = (ix < l.count ? l[ix] : "").trimmingCharacters(in: .whitespaces)
            var cle = brut
            if parDate {
                guard let d = dateLue(brut), let an = d.year else { ignorees += 1; continue }
                let mois = d.month ?? 1
                switch spec.regroupement {
                case "day": cle = String(format: "%04d-%02d-%02d", an, mois, d.day ?? 1)
                case "month": cle = String(format: "%04d-%02d", an, mois)
                case "quarter": cle = "\(an) T\((mois - 1) / 3 + 1)"
                default: cle = String(an)
                }
            }
            guard !cle.isEmpty else { ignorees += 1; continue }
            var valeur = 1.0
            if let iy {
                guard let v = nombreLu(iy < l.count ? l[iy] : "") else { ignorees += 1; continue }
                valeur = v
            }
            lues += 1
            if var g = groupes[cle] {
                g.somme += valeur; g.n += 1; g.min = min(g.min, valeur); g.max = max(g.max, valeur)
                groupes[cle] = g
            } else {
                groupes[cle] = (valeur, 1, valeur, valeur)
                ordre.append(cle)
            }
        }
        guard lues > 0 else {
            return .failure(Refus(message: "Aucune ligne utilisable (\(ignorees) ignorées : dates ou nombres illisibles, ou filtre sans résultat)."))
        }
        var valeurs: [(String, Double)] = ordre.map { k in
            let g = groupes[k]!
            switch spec.calcul {
            case "average": return (k, g.somme / Double(g.n))
            case "count": return (k, Double(g.n))
            case "min": return (k, g.min)
            case "max": return (k, g.max)
            default: return (k, g.somme)
            }
        }
        switch spec.tri ?? (parDate ? "x" : nil) {
        case "x": valeurs.sort { $0.0.localizedStandardCompare($1.0) == .orderedAscending }
        case "value_desc": valeurs.sort { $0.1 > $1.1 }
        case "value_asc": valeurs.sort { $0.1 < $1.1 }
        default: break
        }
        let plafond = min(spec.limite ?? 20, spec.sorte == "pie" ? 12 : 20)
        let coupees = max(0, valeurs.count - plafond)
        if coupees > 0 {
            // Les plus grandes catégories, dans l'ordre choisi.
            if !parDate, spec.tri == nil {
                let gardees = Set(valeurs.sorted { $0.1 > $1.1 }.prefix(plafond).map(\.0))
                valeurs = valeurs.filter { gardees.contains($0.0) }
            } else {
                valeurs = Array(valeurs.prefix(plafond))
            }
        }
        return .success(Calcul(valeurs: valeurs, lignesLues: lues, lignesIgnorees: ignorees, categoriesCoupees: coupees))
    }

    /// Le Mermaid d'un diagramme calculé.
    nonisolated static func mermaidGraphique(_ c: Calcul, _ spec: SpecGraphique) -> String? {
        if spec.sorte == "pie" { return InsertionIA.camembert(titre: spec.titre ?? "", valeurs: c.valeurs) }
        let v = c.valeurs.map { (InsertionIA.mermaidSur($0.0), $0.1) }.filter { !$0.0.isEmpty }
        guard !v.isEmpty else { return nil }
        var s = "xychart-beta"
        let t = InsertionIA.mermaidSur(spec.titre ?? "")
        if !t.isEmpty { s += "\n  title \"\(t)\"" }
        s += "\n  x-axis [" + v.map { "\"\($0.0)\"" }.joined(separator: ", ") + "]"
        let u = InsertionIA.mermaidSur(spec.unite ?? "")
        let bas = min(0, v.map(\.1).min() ?? 0), haut = max(1, (v.map(\.1).max() ?? 1))
        let marge = (haut - bas) * 0.1
        s += "\n  y-axis " + (u.isEmpty ? "" : "\"\(u)\" ")
            + "\(InsertionIA.nombre(bas < 0 ? (bas - marge).rounded(.down) : 0)) --> \(InsertionIA.nombre((haut + marge).rounded(.up)))"
        let serie = v.map { InsertionIA.nombre(($0.1 * 100).rounded() / 100) }.joined(separator: ", ")
        s += spec.sorte == "line" ? "\n  line [\(serie)]" : "\n  bar [\(serie)]"
        return s
    }

    // MARK: - L'outil

    static func insererGraphique(_ vault: VaultStore, _ a: [String: MCP.Valeur]) async -> (Data, String?) {
        guard modificationAutorisee else { return (MCP.erreurOutil(lectureSeule ? refusLectureSeule : refusModification), nil) }
        let brutDonnees = a["data_path"]?.texteOuNil ?? ""
        guard let cheminDonnees = resoudre(vault, brutDonnees).map(chemin) ?? resoudreFichier(vault, brutDonnees),
              let racine = await vault.racineHorsFil() else {
            return (MCP.erreurOutil("Fichier de données « \(brutDonnees) » introuvable dans le coffre."), nil)
        }
        var spec = SpecGraphique(x: a["x"]?.texteOuNil ?? "")
        guard !spec.x.isEmpty else { return (MCP.erreurOutil("Paramètre « x » manquant."), nil) }
        spec.y = a["y"]?.texteOuNil.flatMap { $0.isEmpty ? nil : $0 }
        spec.calcul = (a["aggregate"]?.texteOuNil ?? "sum").lowercased()
        spec.regroupement = (a["group_by"]?.texteOuNil ?? "value").lowercased()
        spec.sorte = (a["chart"]?.texteOuNil ?? "bar").lowercased()
        spec.tri = a["sort"]?.texteOuNil?.lowercased()
        spec.limite = a["limit"]?.entierOuNil.map { max(1, $0) }
        spec.filtreColonne = a["filter_column"]?.texteOuNil
        spec.filtreValeur = a["filter_value"]?.texteOuNil
        spec.titre = a["title"]?.texteOuNil
        spec.unite = a["unit"]?.texteOuNil
        guard ["sum", "average", "count", "min", "max"].contains(spec.calcul) else { return (MCP.erreurOutil("`aggregate` vaut sum, average, count, min ou max."), nil) }
        guard ["value", "day", "month", "quarter", "year"].contains(spec.regroupement) else { return (MCP.erreurOutil("`group_by` vaut value, day, month, quarter ou year."), nil) }
        guard ["bar", "line", "pie"].contains(spec.sorte) else { return (MCP.erreurOutil("`chart` vaut bar, line ou pie."), nil) }
        if let t = spec.tri, !["x", "value_desc", "value_asc"].contains(t) { return (MCP.erreurOutil("`sort` vaut x, value_desc ou value_asc."), nil) }
        let feuille = a["sheet"]?.texteOuNil ?? a["sheet"]?.entierOuNil.map(String.init)
        let specFigee = spec
        let calcul = await Task.detached(priority: .userInitiated) { () -> Result<(Calcul, String?), Refus> in
            let acces = racine.startAccessingSecurityScopedResource()
            defer { if acces { racine.stopAccessingSecurityScopedResource() } }
            let u = racine.appendingPathComponent(cheminDonnees)
            guard let octets = try? Data(contentsOf: u) else { return .failure(Refus(message: "Le fichier de données ne se lit pas.")) }
            guard octets.count <= 100_000_000 else { return .failure(Refus(message: "Le fichier de données dépasse 100 Mo.")) }
            switch lignesDeDonnees(octets, extension: u.pathExtension, feuille: feuille) {
            case .failure(let e): return .failure(e)
            case .success(let (lignes, f)): return calculer(lignes, specFigee).map { ($0, f) }
            }
        }.value
        let resultat: Calcul, feuilleLue: String?
        switch calcul {
        case .failure(let e): return (MCP.erreurOutil(e.message), nil)
        case .success(let (c, f)): resultat = c; feuilleLue = f
        }
        guard var code = mermaidGraphique(resultat, spec) else {
            return (MCP.erreurOutil("Rien à dessiner : aucune catégorie lisible."), nil)
        }
        switch await ValidationMermaid.verifier(code) {
        case .refus(let e): return (MCP.erreurOutil("Le diagramme calculé ne se dessine pas : rien n'a été écrit.\n\(e)"), nil)
        case .bon(let repare): code = repare
        }
        // D'où il vient, pour qu'on puisse vérifier.
        let quoi: String = {
            let y = spec.y ?? ""
            switch spec.calcul {
            case "count": return "nombre de lignes"
            case "average": return "moyenne de \(y)"
            case "min": return "minimum de \(y)"
            case "max": return "maximum de \(y)"
            default: return "somme de \(y)"
            }
        }()
        let par: String = {
            switch spec.regroupement {
            case "day": return "par jour de \(spec.x)"
            case "month": return "par mois de \(spec.x)"
            case "quarter": return "par trimestre de \(spec.x)"
            case "year": return "par année de \(spec.x)"
            default: return "par \(spec.x)"
            }
        }()
        var source = "Données : \((cheminDonnees as NSString).lastPathComponent)"
        if let feuilleLue { source += ", feuille \(feuilleLue)" }
        source += " — \(quoi) \(par)"
        if let fc = spec.filtreColonne, !fc.isEmpty { source += ", où \(fc) = \(spec.filtreValeur ?? "")" }
        source += " (\(resultat.lignesLues) lignes"
        if resultat.lignesIgnorees > 0 { source += ", \(resultat.lignesIgnorees) ignorées" }
        if resultat.categoriesCoupees > 0 { source += ", \(resultat.categoriesCoupees) catégories non montrées" }
        source += ")."
        let bloc = "```mermaid\n" + code + "\n```\n\n*" + source.replacingOccurrences(of: "*", with: "\\*") + "*"

        // Le document où l'insérer.
        let brut = a["path"]?.texteOuNil ?? ""
        guard let r = resoudre(vault, brut), r.downloaded else { return (introuvable(vault, brut), nil) }
        let c = chemin(r)
        let section = a["after_section"]?.texteOuNil ?? a["after_section"]?.entierOuNil.map(String.init)
        let passage = a["after_text"]?.texteOuNil
        let position = (a["position"]?.texteOuNil ?? "end").lowercased()
        guard ["start", "end"].contains(position) else { return (MCP.erreurOutil("`position` vaut start ou end."), nil) }
        let ou = Emplacement(apresSection: section.flatMap { $0.isEmpty ? nil : $0 },
                             apresTexte: passage.flatMap { $0.isEmpty ? nil : $0 },
                             auDebut: position == "start")
        let revision = RevisionsDocument.Nouvelle(qui: .assistant, nom: AuteurEcriture.nom, geste: .ajout,
                                                  raison: a["reason"]?.texteOuNil, passages: true)
        let r2 = await ecrireDocument(racine: racine, chemin: c, etag: nil, revision: revision) { actuel in
            placer(bloc, dans: actuel, ou: ou).map { $0.texte }
        }
        switch r2 {
        case .failure(let e): return (MCP.erreurOutil(e.message), nil)
        case .success(var res):
            relireLeCoffre(vault)
            res["uri"] = uri(c)
            res["inserted"] = "chart"
            res["values"] = resultat.valeurs.map { ["label": $0.0, "value": ($0.1 * 100).rounded() / 100] }
            res["rows_used"] = resultat.lignesLues
            if resultat.lignesIgnorees > 0 { res["rows_ignored"] = resultat.lignesIgnorees }
            res["source_line"] = source
            res["note"] = "Inséré. Les valeurs sont celles que md Viewer a calculées : les citer telles quelles."
            return (MCP.contenu(res), c)
        }
    }

    /// Le chemin d'un fichier du coffre qui n'est pas un document (un CSV, un classeur) : il n'est
    /// pas dans la liste des documents, on le cherche sur le disque, dans le coffre seulement.
    static func resoudreFichier(_ vault: VaultStore, _ brut: String) -> String? {
        guard let p = dossierPropre(brut.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))), !p.isEmpty,
              let racine = vault.resolveFolder() else { return nil }
        let acces = racine.startAccessingSecurityScopedResource()
        defer { if acces { racine.stopAccessingSecurityScopedResource() } }
        return FileManager.default.fileExists(atPath: racine.appendingPathComponent(p).path) ? p : nil
    }
}
