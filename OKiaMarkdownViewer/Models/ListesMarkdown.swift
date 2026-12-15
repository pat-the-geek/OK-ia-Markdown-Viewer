import Foundation

/// La frappe dans les listes et les citations, comme dans les éditeurs Markdown de référence
/// (`insertNewlineContinueMarkup` et `deleteMarkupBackward` du module Markdown de CodeMirror) :
/// Retour reprend la marque, Retour sur un élément vide remonte d'un niveau ou ferme le groupe,
/// Effacer juste après la marque la retire, Tab et Maj-Tab changent le niveau, et les listes
/// numérotées se renumérotent.
///
/// Tout travaille sur le texte et rend le texte entier modifié avec la place du curseur ; la vue
/// n'applique que la partie qui change, en un seul geste annulable.
enum ListesMarkdown {
    struct Edition: Equatable {
        var texte: String
        var curseur: Int
    }

    /// Une ligne d'élément : retrait, puce ou numéro, case éventuelle.
    struct Element {
        var retrait: String
        var puce: String        // « - », « * », « + », « 12. », « 3) » ou « > »
        var numero: Int?
        var separateur: String  // « . » ou « ) » pour un numéro
        var caseACocher: Bool
        var longueurMarque: Int // retrait + puce + espace + case, en unités UTF-16
        var estCitation: Bool { puce == ">" }

        /// La marque de l'élément suivant : même puce, numéro suivant, case décochée.
        var marqueSuivante: String {
            let p = numero.map { "\($0 + 1)\(separateur)" } ?? puce
            return p + " " + (caseACocher ? "[ ] " : "")
        }
        /// La largeur du retrait d'un sous-élément : le contenu commence après la puce.
        var largeurContenu: Int { (retrait as NSString).length + (puce as NSString).length + 1 }
    }

    private static let motif = try! NSRegularExpression(
        pattern: #"^([ \t]*)(?:([-*+])|(\d{1,9})([.)])|(>)) (\[[ xX]\] )?"#)

    static func element(_ ligne: String) -> Element? {
        let ns = ligne as NSString
        guard let m = motif.firstMatch(in: ligne, range: NSRange(location: 0, length: ns.length)) else { return nil }
        func g(_ i: Int) -> String? { m.range(at: i).location == NSNotFound ? nil : ns.substring(with: m.range(at: i)) }
        let retrait = g(1) ?? ""
        if g(5) != nil {
            // « > [ ] » n'est pas une case.
            return Element(retrait: retrait, puce: ">", numero: nil, separateur: "", caseACocher: false,
                           longueurMarque: (retrait as NSString).length + 2)
        }
        let numero = g(3).flatMap { Int($0) }
        let puce = g(2) ?? ((g(3) ?? "") + (g(4) ?? ""))
        return Element(retrait: retrait, puce: puce, numero: numero, separateur: g(4) ?? "",
                       caseACocher: g(6) != nil, longueurMarque: m.range.length)
    }

    // MARK: - Lignes

    private struct Ligne { var debut: Int; var texte: String }

    private static func lignes(_ ns: NSString) -> [Ligne] {
        var r: [Ligne] = []
        var i = 0
        while i <= ns.length {
            let plage = ns.lineRange(for: NSRange(location: min(i, ns.length), length: 0))
            var t = ns.substring(with: plage)
            if t.hasSuffix("\n") { t.removeLast() }
            r.append(Ligne(debut: plage.location, texte: t))
            if NSMaxRange(plage) >= ns.length {
                // Un texte qui finit par un retour a encore une ligne vide après.
                if ns.length > 0, ns.substring(from: ns.length - 1) == "\n", plage.location != ns.length {
                    r.append(Ligne(debut: ns.length, texte: ""))
                }
                break
            }
            i = NSMaxRange(plage)
        }
        return r
    }

    private static func indexLigne(_ ls: [Ligne], _ pos: Int) -> Int {
        var k = 0
        for (i, l) in ls.enumerated() where l.debut <= pos { k = i }
        return k
    }

    /// Dans un bloc de code ``` ouvert avant cette ligne.
    private static func dansCode(_ ls: [Ligne], avant k: Int) -> Bool {
        var dedans = false
        for l in ls[..<k] where l.texte.trimmingCharacters(in: .whitespaces).hasPrefix("```") { dedans.toggle() }
        return dedans
    }

    private static func vide(_ s: String) -> Bool { s.allSatisfy { $0 == " " || $0 == "\t" } }

    /// L'élément parent : la ligne d'élément précédente moins en retrait.
    private static func parent(_ ls: [Ligne], de k: Int, retrait: Int) -> Element? {
        var i = k - 1
        while i >= 0 {
            let t = ls[i].texte
            if let e = element(t), !e.estCitation, (e.retrait as NSString).length < retrait { return e }
            if !vide(t), (t.prefix { $0 == " " || $0 == "\t" } as Substring).count < retrait, element(t) == nil { return nil }
            i -= 1
        }
        return nil
    }

    /// L'élément frère précédent : même retrait, au-dessus, sans sortir de la liste.
    private static func frerePrecedent(_ ls: [Ligne], de k: Int, retrait: Int) -> Element? {
        var i = k - 1
        while i >= 0 {
            let t = ls[i].texte
            if let e = element(t), !e.estCitation {
                let r = (e.retrait as NSString).length
                if r == retrait { return e }
                if r < retrait { return nil }
            } else if !vide(t), (t.prefix { $0 == " " || $0 == "\t" } as Substring).count < retrait {
                return nil
            }
            i -= 1
        }
        return nil
    }

    // MARK: - Retour

    /// Retour au curseur `pos` (sans sélection). Nil : Retour ordinaire.
    static func retour(_ texte: String, a pos: Int) -> Edition? {
        let ns = texte as NSString
        let ls = lignes(ns)
        let k = indexLigne(ls, pos)
        let l = ls[k]
        guard !dansCode(ls, avant: k), let e = element(l.texte) else { return nil }
        let colonne = pos - l.debut
        // Le curseur dans le retrait ou la marque : Retour ordinaire.
        guard colonne >= e.longueurMarque else { return nil }
        let lt = l.texte as NSString
        let contenu = lt.substring(from: e.longueurMarque)
        let finDeLigne = l.debut + lt.length

        if vide(contenu) {
            let retrait = (e.retrait as NSString).length
            if !e.estCitation, retrait > 0, let p = parent(ls, de: k, retrait: retrait) {
                // Élément vide imbriqué : il remonte d'un niveau, avec la marque du parent.
                let nouvelle = p.retrait + p.marqueSuivante
                let t = ns.replacingCharacters(in: NSRange(location: l.debut, length: lt.length), with: nouvelle)
                return renumeroter(Edition(texte: t, curseur: l.debut + (nouvelle as NSString).length))
            }
            // Élément vide au premier niveau : la marque s'en va et une ligne vide ferme le groupe
            // (sans elle, le texte suivant serait rattaché au dernier élément).
            let t = ns.replacingCharacters(in: NSRange(location: l.debut, length: lt.length), with: "\n")
            return renumeroter(Edition(texte: t, curseur: l.debut + 1))
        }

        // Le texte après le curseur passe dans le nouvel élément ; les blancs avant le curseur s'en vont.
        var debutCoupe = pos
        while debutCoupe > l.debut + e.longueurMarque,
              [" ", "\t"].contains(ns.substring(with: NSRange(location: debutCoupe - 1, length: 1))) { debutCoupe -= 1 }
        _ = finDeLigne
        let insere = "\n" + e.retrait + (e.estCitation ? "> " : e.marqueSuivante)
        let t = ns.replacingCharacters(in: NSRange(location: debutCoupe, length: pos - debutCoupe), with: insere)
        return renumeroter(Edition(texte: t, curseur: debutCoupe + (insere as NSString).length))
    }

    // MARK: - Après la frappe

    /// Pour une zone de texte qui ne laisse pas intercepter la touche (le `TextEditor` d'une pensée) :
    /// d'après le texte d'avant et celui d'après, un Retour tapé ou un caractère effacé reçoit la
    /// même règle que dans l'éditeur (`retour`, `effacer`), appliquée au texte d'avant. Nil : une
    /// frappe ordinaire, un collage, ou rien à faire.
    /// `curseur` : sa place après la frappe (UTF-16), si la zone la connaît — elle seule départage un
    /// Retour tapé contre un autre saut de ligne ; sans elle, le premier de la suite.
    static func apresFrappe(_ ancien: String, _ nouveau: String, curseur: Int? = nil) -> Edition? {
        let a = Array(ancien.utf16), n = Array(nouveau.utf16)
        guard abs(a.count - n.count) == 1 else { return nil }
        var d = 0
        while d < min(a.count, n.count), a[d] == n[d] { d += 1 }
        if n.count == a.count + 1, n[d] == 10, n[(d + 1)...].elementsEqual(a[d...]) {
            // Le Retour peut être n'importe lequel des sauts de ligne qui se suivent jusqu'à `d`.
            var premier = d
            while premier > 0, n[premier - 1] == 10 { premier -= 1 }
            let place = curseur.map { $0 - 1 }.flatMap { (premier...d).contains($0) ? $0 : nil } ?? premier
            return retour(ancien, a: place)
        }
        if a.count == n.count + 1, a[(d + 1)...].elementsEqual(n[d...]) {
            // Un caractère répété (« -- » → « - ») : n'importe lequel de la suite a pu partir ; le
            // curseur le dit, sinon le dernier.
            var dernier = d
            while dernier + 1 < a.count, a[dernier + 1] == a[d] { dernier += 1 }
            let place = curseur.flatMap { (d...dernier).contains($0) ? $0 : nil } ?? dernier
            return effacer(ancien, a: place + 1)
        }
        return nil
    }

    // MARK: - Effacer

    /// Effacer (retour arrière) au curseur `pos`, juste après la marque : la marque part d'un coup,
    /// la case avec. Nil : effacement ordinaire.
    static func effacer(_ texte: String, a pos: Int) -> Edition? {
        let ns = texte as NSString
        // Le plus souvent, on efface au milieu d'un mot : la ligne seule suffit à le dire, sans
        // relire tout le document.
        guard pos <= ns.length else { return nil }
        let plage = ns.lineRange(for: NSRange(location: pos, length: 0))
        guard let e0 = element(ns.substring(with: plage)), pos - plage.location == e0.longueurMarque else { return nil }
        let ls = lignes(ns)
        let k = indexLigne(ls, pos)
        let l = ls[k]
        guard !dansCode(ls, avant: k), let e = element(l.texte), pos - l.debut == e.longueurMarque else { return nil }
        let debutMarque = l.debut + (e.retrait as NSString).length
        let t = ns.replacingCharacters(in: NSRange(location: debutMarque, length: pos - debutMarque), with: "")
        return renumeroter(Edition(texte: t, curseur: debutMarque))
    }

    // MARK: - Tab et Maj-Tab

    /// Change le niveau de l'élément sous le curseur (`sens` +1 : un cran plus loin, -1 : un cran
    /// en arrière). Nil : la ligne n'est pas un élément de liste.
    static func niveau(_ texte: String, a pos: Int, sens: Int) -> Edition? {
        let ns = texte as NSString
        let ls = lignes(ns)
        let k = indexLigne(ls, pos)
        let l = ls[k]
        guard !dansCode(ls, avant: k), let e = element(l.texte), !e.estCitation else { return nil }
        let retrait = (e.retrait as NSString).length
        let lt = l.texte as NSString
        var nouveauRetrait: String
        if sens > 0 {
            // Sous le frère précédent : le contenu du frère donne le retrait. Le premier élément
            // d'une liste ne peut pas descendre.
            guard let f = frerePrecedent(ls, de: k, retrait: retrait) else { return nil }
            nouveauRetrait = String(repeating: " ", count: f.largeurContenu)
        } else {
            guard retrait > 0 else { return nil }
            nouveauRetrait = parent(ls, de: k, retrait: retrait)?.retrait ?? ""
        }
        var reste = lt.substring(from: retrait)
        // Un numéro qui change de niveau repart de 1 ; la renumérotation le recale sur ses frères.
        if e.numero != nil, let r = reste.range(of: #"^\d+"#, options: .regularExpression) {
            reste.replaceSubrange(r, with: "1")
        }
        let nouvelle = nouveauRetrait + reste
        let decalage = (nouvelle as NSString).length - lt.length
        let t = ns.replacingCharacters(in: NSRange(location: l.debut, length: lt.length), with: nouvelle)
        let curseur = max(l.debut + (nouveauRetrait as NSString).length, pos + decalage)
        return renumeroter(Edition(texte: t, curseur: curseur))
    }

    // MARK: - Renumérotation

    /// Renumérote les listes numérotées autour du curseur : chaque suite d'éléments au même niveau
    /// part du numéro de son premier élément et compte de un en un.
    static func renumeroter(_ ed: Edition) -> Edition {
        let ns = ed.texte as NSString
        var ls = lignes(ns)
        guard !ls.isEmpty else { return ed }
        let k = indexLigne(ls, ed.curseur)
        func dansBloc(_ i: Int) -> Bool {
            let t = ls[i].texte
            if !vide(t) { return true }
            // Une ligne vide entre deux éléments (liste aérée) reste dans le bloc.
            return i + 1 < ls.count && element(ls[i + 1].texte) != nil && i > 0 && !vide(ls[i - 1].texte)
        }
        var a = k, b = k
        while a > 0, dansBloc(a - 1) { a -= 1 }
        while b + 1 < ls.count, dansBloc(b + 1) { b += 1 }
        if dansCode(ls, avant: a) { return ed }

        // La pile des suites ouvertes : retrait, et prochain numéro attendu (nil : liste à puces).
        var pile: [(retrait: Int, attendu: Int?)] = []
        var change = false
        for i in a...b {
            let t = ls[i].texte
            if t.trimmingCharacters(in: .whitespaces).hasPrefix("```") { return ed }
            // Une ligne de texte sans marque prolonge l'élément au-dessus (continuation paresseuse
            // du Markdown) : la liste ne s'arrête pas.
            guard let e = element(t), !e.estCitation else { continue }
            let r = (e.retrait as NSString).length
            pile.removeAll { $0.retrait > r }
            if let n = e.numero {
                if let haut = pile.last, haut.retrait == r, let attendu = haut.attendu {
                    if n != attendu {
                        let lt = t as NSString
                        let plage = NSRange(location: r, length: String(n).utf16.count)
                        ls[i].texte = lt.replacingCharacters(in: plage, with: String(attendu))
                        change = true
                    }
                    pile[pile.count - 1].attendu = attendu + 1
                } else {
                    if pile.last?.retrait == r { pile.removeLast() }
                    pile.append((r, n + 1))
                }
            } else {
                if pile.last?.retrait == r { pile.removeLast() }
                pile.append((r, nil))
            }
        }
        guard change else { return ed }
        // Le curseur garde sa distance à la fin de sa ligne.
        let lc = ls[k]
        let ancienne = lignes(ns)[k]
        let depuisFin = (ancienne.debut + (ancienne.texte as NSString).length) - ed.curseur
        var texte = ""
        var curseur = ed.curseur
        var position = 0
        for (i, l) in ls.enumerated() {
            if i > 0 { texte += "\n"; position += 1 }
            if i == k { curseur = position + (lc.texte as NSString).length - depuisFin }
            texte += l.texte
            position += (l.texte as NSString).length
        }
        return Edition(texte: texte, curseur: max(0, curseur))
    }

    // MARK: - Les boutons de liste

    enum Sorte { case puce, numero, tache }

    /// Les boutons « liste », « liste numérotée » et « cases » de la barre. Une ligne n'a qu'une
    /// sorte de liste (Patrick, 8/12/2026 : « Il faut éviter de cumuler les styles : liste à numéro
    /// et checkbox. C'est un ou l'autre ») : le bouton remplace la marque d'une autre sorte au lieu
    /// de s'y ajouter, et retire la sienne si toutes les lignes l'ont déjà. Le retrait est gardé ;
    /// les numéros repartent de 1 à chaque niveau.
    static func basculer(_ lignes: [String], en sorte: Sorte) -> [String] {
        func sorteDe(_ e: Element?) -> Sorte? {
            guard let e, !e.estCitation else { return nil }
            return e.caseACocher ? .tache : e.numero != nil ? .numero : .puce
        }
        func vide(_ l: String) -> Bool { l.allSatisfy { $0 == " " || $0 == "\t" } }
        let elements = lignes.map(element)
        let toutes = lignes.contains { !vide($0) }
            && zip(lignes, elements).allSatisfy { vide($0) || sorteDe($1) == sorte }
        var numeros: [Int: Int] = [:]
        return zip(lignes, elements).map { l, e in
            if vide(l) && lignes.count > 1 { return l }
            let retrait: String, contenu: String
            if let e, sorteDe(e) != nil {
                retrait = e.retrait
                contenu = (l as NSString).substring(from: min(e.longueurMarque, (l as NSString).length))
            } else {
                retrait = String(l.prefix { $0 == " " || $0 == "\t" })
                contenu = String(l.dropFirst(retrait.count))
            }
            if toutes { return retrait + contenu }
            let niveau = (retrait as NSString).length
            numeros = numeros.filter { $0.key <= niveau }
            switch sorte {
            case .puce: return retrait + "- " + contenu
            case .tache: return retrait + "- [ ] " + contenu
            case .numero:
                let n = (numeros[niveau] ?? 0) + 1
                numeros[niveau] = n
                return retrait + "\(n). " + contenu
            }
        }
    }

    // MARK: - Coller

    /// Une adresse web collée sur une sélection devient un lien `[sélection](adresse)`, comme dans
    /// les commentaires de GitHub. Nil : collage ordinaire.
    static func lienColle(selection: String, colle: String) -> String? {
        let s = selection.trimmingCharacters(in: .whitespacesAndNewlines)
        let c = colle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, !s.contains("\n"), !c.contains(where: \.isWhitespace),
              let u = URL(string: c), ["http", "https"].contains(u.scheme?.lowercased() ?? ""), u.host != nil,
              // Coller une adresse sur une adresse la remplace, simplement.
              URL(string: s)?.scheme == nil
        else { return nil }
        return "[\(selection)](\(c))"
    }
}
