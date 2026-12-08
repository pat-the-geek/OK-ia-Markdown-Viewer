import Foundation
import MapKit

/// Une carte des lieux sélectionnés dans l'éditeur (Patrick, 8/12/2026 : « On doit encore ajouter
/// une carte de géographie en sélectionnant une liste de ville »). On sélectionne une liste de
/// villes — une par ligne, ou une ligne coupée de virgules —, « Carte des lieux », et la carte se
/// pose sous la liste, un marqueur par lieu.
///
/// Le bloc est le `leaflet` d'Obsidian que md Viewer dessine déjà (`CarteLeaflet`, même zoom et
/// mêmes marqueurs) : le document reste lisible ailleurs. Les noms sont cherchés par MapKit
/// (`MKGeocodingRequest`) : il faut le réseau, et seuls les noms partent, pas le document.
enum CarteDesLieux {
    struct Lieu: Equatable {
        let nom: String
        let lat: Double
        let lon: Double
    }

    /// Au-delà, la recherche serait longue et la carte illisible.
    static let maximum = 40

    // MARK: Les noms

    /// Les noms d'une sélection : une ligne par lieu, sans marque de liste, de titre ni de mise en
    /// forme ; une ligne seule se coupe à ses virgules (« Genève, Lausanne, Berne »). Sans doublon.
    static func noms(_ texte: String) -> [String] {
        var lignes = texte.components(separatedBy: .newlines).map(nettoyer).filter { !$0.isEmpty }
        if lignes.count == 1 {
            lignes = lignes[0].split(whereSeparator: { $0 == "," || $0 == ";" })
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
        var vus = Set<String>()
        return Array(lignes.filter { vus.insert($0.lowercased()).inserted }.prefix(maximum))
    }

    /// Une ligne réduite au nom du lieu : « - [ ] **Genève** : 200 000 habitants » → « Genève ».
    static func nettoyer(_ ligne: String) -> String {
        var t = ligne
        // Les marques, même empilées (« > - Genève »).
        for _ in 0..<4 {
            guard let e = ListesMarkdown.element(t) else { break }
            t = (t as NSString).substring(from: min(e.longueurMarque, (t as NSString).length))
        }
        t = t.replacingOccurrences(of: #"^\s*#{1,6}\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"!\[[^\]]*\]\([^)]*\)"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\[\[[^\]|]+\|([^\]]+)\]\]"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"\[\[([^\]]+)\]\]"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"\[([^\]]+)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"[*_`~]+"#, with: "", options: .regularExpression)
        // Ce qui suit le nom : « Genève : … », « Genève — … », « Genève - … ».
        if let r = t.range(of: #"\s*(:|\s[—–-]\s)"#, options: .regularExpression) { t = String(t[..<r.lowerBound]) }
        return t.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ".")))
    }

    // MARK: La recherche

    /// Les lieux trouvés, dans l'ordre de la liste, et les noms que MapKit ne connaît pas.
    @MainActor
    static func localiser(_ noms: [String]) async -> (lieux: [Lieu], absents: [String]) {
        var trouves: [Int: Lieu] = [:]
        // Quelques demandes à la fois : MapKit limite le débit d'une app.
        var debut = 0
        while debut < noms.count {
            let lot = Array(noms.enumerated())[debut..<min(debut + 4, noms.count)]
            await withTaskGroup(of: (Int, Lieu?).self) { groupe in
                for (i, nom) in lot {
                    groupe.addTask { @MainActor in (i, await chercher(nom)) }
                }
                for await (i, l) in groupe { if let l { trouves[i] = l } }
            }
            debut += 4
        }
        let lieux = noms.indices.compactMap { trouves[$0] }
        let absents = noms.indices.filter { trouves[$0] == nil }.map { noms[$0] }
        return (lieux, absents)
    }

    @MainActor
    private static func chercher(_ nom: String) async -> Lieu? {
        guard let demande = MKGeocodingRequest(addressString: nom) else { return nil }
        demande.preferredLocale = Locale(identifier: Locale.preferredLanguages.first ?? "fr")
        guard let item = try? await demande.mapItems.first else { return nil }
        let c = item.location.coordinate
        guard CLLocationCoordinate2DIsValid(c) else { return nil }
        return Lieu(nom: nom, lat: c.latitude, lon: c.longitude)
    }

    // MARK: Le bloc

    static func bloc(_ lieux: [Lieu]) -> String {
        let lat = lieux.map(\.lat), lon = lieux.map(\.lon)
        let etendue = max((lat.max() ?? 0) - (lat.min() ?? 0), (lon.max() ?? 0) - (lon.min() ?? 0))
        func f(_ d: Double) -> String { String(format: "%.5f", d) }
        // Le plugin d'Obsidian veut un identifiant propre à chaque carte du document.
        let id = "carte-" + String(UUID().uuidString.prefix(4)).lowercased()
        var l = ["```leaflet",
                 "id: \(id)",
                 "height: 400px",
                 "lat: \(f(((lat.min() ?? 0) + (lat.max() ?? 0)) / 2))",
                 "long: \(f(((lon.min() ?? 0) + (lon.max() ?? 0)) / 2))",
                 "defaultZoom: \(CarteLeaflet.zoomPourEtendue(etendue, unPoint: lieux.count == 1))",
                 "minZoom: 1", "maxZoom: 18"]
        for p in lieux {
            // « marker: type,lat,long,[[lien]] » se lit comme du CSV : pas de virgule dans le nom.
            let nom = p.nom.replacingOccurrences(of: ",", with: " ")
                .split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
            l.append("marker: default,\(f(p.lat)),\(f(p.lon)),[[\(CarteLeaflet.nettoyerLien(nom))]]")
        }
        l.append("```")
        return l.joined(separator: "\n")
    }

    // MARK: Une carte collée sans son bloc

    /// Les clés d'un bloc `leaflet` (celles que `render.js` lit, et `id`).
    nonisolated private static let clesLeaflet: Set<String> = ["id", "lat", "long", "defaultzoom", "zoom", "minzoom",
                                                    "maxzoom", "height", "tileserver", "tiles", "marker", "markers"]

    /// Un texte où des lignes `id:` / `marker:` sont arrivées sans leurs accents graves, entourées
    /// d'un bloc ` ```leaflet ` ; `nil` s'il n'y en a pas. Patrick, 8/12/2026 : Siri rend bien le
    /// fichier du prompt carte, mais chaque bloc de code a son bouton Copier, qui ne copie que
    /// l'intérieur — les lignes collées dans md Viewer restaient du texte. Une suite de lignes
    /// n'est prise que si chacune est une clé du bloc et qu'au moins une est un `marker:` à deux
    /// nombres ; rien n'est touché dans un bloc de code ni dans l'en-tête.
    nonisolated static func entourerCartesNues(_ texte: String) -> String? {
        let lignes = texte.components(separatedBy: "\n")
        func cle(_ l: String) -> String? {
            let t = l.trimmingCharacters(in: .whitespaces)
            guard let deux = t.firstIndex(of: ":") else { return nil }
            let k = t[..<deux].lowercased()
            return clesLeaflet.contains(k) && !t[t.index(after: deux)...].trimmingCharacters(in: .whitespaces).isEmpty ? k : nil
        }
        func repere(_ l: String) -> Bool {
            guard let k = cle(l), k == "marker" || k == "markers" else { return false }
            let n = l.range(of: #"-?\d+(\.\d+)?\s*,\s*-?\d+(\.\d+)?"#, options: .regularExpression)
            return n != nil
        }
        var sortie: [String] = []
        var change = false
        var i = 0
        var dansCode = false
        // L'en-tête YAML, s'il ouvre le texte, est recopié tel quel.
        if lignes.first?.trimmingCharacters(in: .whitespaces) == "---",
           let fin = lignes.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) {
            sortie.append(contentsOf: lignes[0...fin]); i = fin + 1
        }
        while i < lignes.count {
            let l = lignes[i]
            let t = l.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("```") || t.hasPrefix("~~~") { dansCode.toggle(); sortie.append(l); i += 1; continue }
            if !dansCode, cle(l) != nil {
                var j = i
                while j < lignes.count, cle(lignes[j]) != nil { j += 1 }
                let suite = Array(lignes[i..<j])
                if suite.contains(where: repere) {
                    if let der = sortie.last, !der.trimmingCharacters(in: .whitespaces).isEmpty { sortie.append("") }
                    sortie.append("```leaflet")
                    sortie.append(contentsOf: suite.map { $0.trimmingCharacters(in: .whitespaces) })
                    sortie.append("```")
                    if j < lignes.count, !lignes[j].trimmingCharacters(in: .whitespaces).isEmpty { sortie.append("") }
                    change = true
                } else {
                    sortie.append(contentsOf: suite)
                }
                i = j
                continue
            }
            sortie.append(l); i += 1
        }
        return change ? sortie.joined(separator: "\n") : nil
    }
}
