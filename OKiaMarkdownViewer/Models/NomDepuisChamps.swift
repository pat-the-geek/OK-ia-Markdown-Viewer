import Foundation

// 1.7 — Le nom d'un document formé par ses champs (Patrick, 16/12/2026). L'essai du modèle
// « Contact » : Prénom et Nom remplis, le fichier restait « Nouveau contact » (l'app ne renomme pas
// sur iPhone), et `[[Claire Morel]]` ne menait nulle part. « Pourquoi nom et prénom ? Dans un autre
// type de formulaire ça pourrait être date et lieu » ; « Il faut un terme en anglais » ; « Et
// filename from ».
//
// L'en-tête YAML d'un modèle dit quels champs (`Libellé:: valeur`, `ChampsFormulaire`) forment le
// nom du fichier :
//
//     filename_from: "{{Prénom}} {{Nom de famille}}"
//
// La ligne est recopiée dans chaque document créé : la règle le suit. Le nom se forme quand tous
// les champs cités sont remplis ; le titre (`titre:` de l'en-tête, premier titre `#`) le prend
// aussi, pour que la carte de l'accueil, la page et le fichier disent la même chose. Un nom choisi
// à la main n'est jamais touché : le fichier ne suit que s'il porte encore le nom du modèle (son
// titre de départ, « Nouveau contact »), un nom par défaut (« Sans titre »), ou le nom qu'il avait
// lui-même formé (une faute corrigée dans le prénom).
enum NomDepuisChamps {
    static let cle = "filename_from"

    /// Le motif `filename_from` de l'en-tête YAML, ou nil.
    static func motif(_ texte: String) -> String? {
        valeurEntete(texte, cles: [cle])
    }

    /// Le nom que forment les champs du texte d'après `motif`, ou nil si un champ cité manque ou
    /// n'est pas rempli. Une case à cocher ne forme pas de nom.
    static func nom(motif: String, texte: String) -> String? {
        let champs = ChampsFormulaire.champs(texte)
        guard let re = try? NSRegularExpression(pattern: #"\{\{\s*(.+?)\s*\}\}"#) else { return nil }
        let ns = motif as NSString
        let trouves = re.matches(in: motif, range: NSRange(location: 0, length: ns.length))
        guard !trouves.isEmpty else { return nil }
        var sortie = motif
        for m in trouves.reversed() {
            let voulu = normaliser(ns.substring(with: m.range(at: 1)))
            guard let c = champs.first(where: { normaliser($0.libelle) == voulu }), c.sorte != .caseACocher else { return nil }
            let v = c.valeur.trimmingCharacters(in: .whitespaces)
            guard !v.isEmpty, let r = Range(m.range, in: sortie) else { return nil }
            sortie.replaceSubrange(r, with: v)
        }
        let propre = nomDeFichier(sortie.split(whereSeparator: \.isWhitespace).joined(separator: " "))
        return propre.isEmpty ? nil : propre
    }

    /// Le nom que doit prendre le fichier nommé `base` (sans extension), ou nil : pas de
    /// `filename_from`, un champ vide, un nom choisi à la main, ou déjà le bon nom.
    /// `estDefaut` : « Sans titre » et ses semblables.
    static func nomPourFichier(base: String, texte: String, estDefaut: (String) -> Bool) -> String? {
        guard let m = motif(texte), let n = nom(motif: m, texte: texte) else { return nil }
        let b = sansNumero(base)
        guard !pareil(b, n) else { return nil }
        let suit = estDefaut(base)
            || valeurEntete(texte, cles: ["titre", "title"]).map { pareil(b, $0) } == true
            || premierTitre(texte).map { pareil(b, $0) } == true
        return suit ? n : nil
    }

    /// Le texte dont le titre (`titre:` de l'en-tête, premier titre `#`) dit `nom`, là où il disait
    /// encore l'ancien nom du fichier (`base`) ou un nom par défaut. Nil si rien ne change.
    static func titresRepris(_ texte: String, nom: String, base: String, estDefaut: (String) -> Bool) -> String? {
        let b = sansNumero(base)
        func aReprendre(_ v: String) -> Bool { pareil(v, b) || estDefaut(v) }
        var lignes = texte.components(separatedBy: "\n")
        var change = false
        var i = 0
        if lignes.first?.trimmingCharacters(in: .whitespaces) == "---" {
            i = 1
            while i < lignes.count, lignes[i].trimmingCharacters(in: .whitespaces) != "---" {
                let l = lignes[i]
                if let deux = l.firstIndex(of: ":") {
                    let k = l[..<deux].trimmingCharacters(in: .whitespaces).lowercased()
                    let v = nettoyerValeur(String(l[l.index(after: deux)...]))
                    if k == "titre" || k == "title", aReprendre(v) {
                        lignes[i] = String(l[..<deux]) + ": " + yaml(nom)
                        change = true
                    }
                }
                i += 1
            }
            i += 1
        }
        var dansCode = false
        while i < lignes.count {
            let t = lignes[i].trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("```") || t.hasPrefix("~~~") { dansCode.toggle() }
            else if !dansCode, t.hasPrefix("# ") {
                if aReprendre(t.dropFirst(2).trimmingCharacters(in: .whitespaces)) {
                    lignes[i] = "# " + nom
                    change = true
                }
                break
            }
            i += 1
        }
        return change ? lignes.joined(separator: "\n") : nil
    }

    /// Un titre devenu nom de fichier : sans « / », « : » ni caractère de contrôle, sans point au
    /// début (un fichier caché), 80 caractères au plus.
    static func nomDeFichier(_ titre: String) -> String {
        var t = titre.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: " -")
            .replacingOccurrences(of: "\\", with: "-")
        t = String(t.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) })
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        while t.hasPrefix(".") { t.removeFirst() }
        if t.count > 80 { t = String(t.prefix(80)).trimmingCharacters(in: .whitespaces) }
        return t
    }

    // MARK: -

    /// « Claire Morel 2 » → « Claire Morel » : le numéro qu'ajoute un nom déjà pris.
    static func sansNumero(_ base: String) -> String {
        let b = base.trimmingCharacters(in: .whitespaces)
        if let espace = b.lastIndex(of: " "), Int(b[b.index(after: espace)...]) != nil {
            return String(b[..<espace])
        }
        return b
    }

    private static func pareil(_ a: String, _ b: String) -> Bool {
        a.trimmingCharacters(in: .whitespaces).compare(b.trimmingCharacters(in: .whitespaces),
                                                       options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }

    /// Un libellé comparable : sans gras ni italique (`**Prénom**`), casse et accents ignorés.
    private static func normaliser(_ libelle: String) -> String {
        libelle.trimmingCharacters(in: CharacterSet(charactersIn: "*_ \t"))
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    private static func nettoyerValeur(_ v: String) -> String {
        v.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
    }

    /// Entre guillemets s'il le faut pour le YAML.
    private static func yaml(_ v: String) -> String {
        let aCiter = v.contains(": ") || v.contains(" #") || v.first.map { "\"'[{&*!|>%@`-?".contains($0) } == true
        return aCiter ? "\"" + v.replacingOccurrences(of: "\"", with: "\\\"") + "\"" : v
    }

    /// Une valeur de l'en-tête YAML (la première des `cles`), sans guillemets.
    private static func valeurEntete(_ texte: String, cles: [String]) -> String? {
        let lignes = texte.components(separatedBy: "\n")
        guard lignes.first?.trimmingCharacters(in: .whitespaces) == "---" else { return nil }
        for l in lignes.dropFirst() {
            if l.trimmingCharacters(in: .whitespaces) == "---" { break }
            guard let deux = l.firstIndex(of: ":") else { continue }
            let k = l[..<deux].trimmingCharacters(in: .whitespaces).lowercased()
            guard cles.contains(k) else { continue }
            let v = nettoyerValeur(String(l[l.index(after: deux)...]))
            return v.isEmpty ? nil : v
        }
        return nil
    }

    /// Le premier titre `#` hors de l'en-tête et des blocs de code.
    private static func premierTitre(_ texte: String) -> String? {
        var lignes = texte.components(separatedBy: "\n")[...]
        if lignes.first?.trimmingCharacters(in: .whitespaces) == "---",
           let fin = lignes.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) {
            lignes = lignes[(fin + 1)...]
        }
        var dansCode = false
        for l in lignes {
            let t = l.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("```") || t.hasPrefix("~~~") { dansCode.toggle(); continue }
            if !dansCode, t.hasPrefix("# ") { return t.dropFirst(2).trimmingCharacters(in: .whitespaces) }
        }
        return nil
    }
}
