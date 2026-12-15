import Foundation

/// 1.7 — La fusion de deux versions d'un document écrites à partir de la même (Patrick, 14/12/2026 :
/// le même document modifié depuis le Mac, l'iPhone et l'iPad). Ligne à ligne — un paragraphe de
/// Markdown tient sur une ligne : les changements de chaque côté sont repris s'ils touchent des
/// passages différents ; s'ils touchent le même passage, ou se suivent sans ligne intacte entre eux,
/// pas de fusion (nil) : l'utilisateur choisit.
enum FusionTextes {
    /// Un changement d'un côté : les lignes `debut..<fin` de la base remplacées par `lignes`.
    struct Morceau: Equatable {
        var debut: Int
        var fin: Int
        var lignes: [Substring]
    }

    /// Le texte qui garde les changements des deux côtés, ou nil s'ils se touchent.
    static func fusionner(base: String, mien: String, autre: String) -> String? {
        if mien == autre { return mien }
        // Les blancs de la fin ne comptent pas : le Mac, qui retire le journal des révisions avec
        // les blancs qui le précèdent, rendait le texte sans son dernier retour à la ligne, et une
        // frappe dans le dernier paragraphe tombait sur « Ce document a changé ailleurs » (Patrick,
        // 14/12/2026, seul à écrire, sur un Mac relié).
        if sansFin(autre) == sansFin(base) { return mien }
        if sansFin(mien) == sansFin(base) { return autre }
        // Les lignes sans les blancs de la fin, rendus ensuite tels qu'ils sont ici : une fin
        // différente sur le Mac, plus une vraie écriture ailleurs, ne colle plus au dernier paragraphe
        // tapé ici (15/12/2026, Tests/Editeur/ConcurrenceFusionTests : la fausse alerte revenait).
        let fin = String(mien[sansFin(mien).endIndex...])
        let b = lignes(String(sansFin(base))), m = lignes(String(sansFin(mien))), a = lignes(String(sansFin(autre)))
        let dm = morceaux(b, m), da = morceaux(b, a)
        var tous: [Morceau] = []
        var i = 0, j = 0
        while i < dm.count || j < da.count {
            if j >= da.count { tous.append(dm[i]); i += 1; continue }
            if i >= dm.count { tous.append(da[j]); j += 1; continue }
            let x = dm[i], y = da[j]
            if x == y { tous.append(x); i += 1; j += 1; continue }
            // Les mêmes lignes de la base, ou deux changements collés : on ne choisit pas à la place
            // de l'utilisateur.
            if x.debut <= y.fin && y.debut <= x.fin { return nil }
            if x.debut < y.debut { tous.append(x); i += 1 } else { tous.append(y); j += 1 }
        }
        var sortie: [Substring] = []
        var k = 0
        for c in tous {
            sortie.append(contentsOf: b[k..<c.debut])
            sortie.append(contentsOf: c.lignes)
            k = c.fin
        }
        sortie.append(contentsOf: b[k...])
        return sortie.joined(separator: "\n") + fin
    }

    /// Le texte sans ses blancs de la fin.
    static func sansFin(_ t: String) -> Substring {
        var fin = t.endIndex
        while fin > t.startIndex, let c = t[t.index(before: fin)].unicodeScalars.first,
              c.properties.isWhitespace { fin = t.index(before: fin) }
        return t[..<fin]
    }

    /// La place (en unités UTF-16) qui, dans `nouveau`, correspond à `place` dans `ancien` : décalée
    /// par les lignes changées avant elle ; dans une ligne changée, au début de son remplacement.
    /// Pour le curseur de l'éditeur, quand le texte fusionné avec un autre appareil y entre.
    static func deplacer(_ place: Int, de ancien: String, vers nouveau: String) -> Int {
        let a = lignes(ancien), n = lignes(nouveau)
        // Ligne et colonne de la place dans l'ancien texte.
        var ligne = 0, debutLigne = 0
        while ligne < a.count - 1, debutLigne + a[ligne].utf16.count < place {
            debutLigne += a[ligne].utf16.count + 1
            ligne += 1
        }
        let colonne = place - debutLigne
        var decalage = 0
        for m in morceaux(a, n) {
            let ancienne = a[m.debut..<m.fin].reduce(0) { $0 + $1.utf16.count + 1 }
            let nouvelle = m.lignes.reduce(0) { $0 + $1.utf16.count + 1 }
            if m.fin <= ligne {
                decalage += nouvelle - ancienne
            } else if m.debut <= ligne {
                // La ligne du curseur a changé : au début de ce qui la remplace.
                let debut = a[0..<m.debut].reduce(0) { $0 + $1.utf16.count + 1 }
                return min(max(0, debut + decalage), nouveau.utf16.count)
            } else { break }
        }
        return min(max(0, debutLigne + decalage + colonne), nouveau.utf16.count)
    }

    /// Les lignes, séparateurs retirés ; un texte qui finit par un retour garde sa dernière ligne vide.
    static func lignes(_ t: String) -> [Substring] {
        t.split(separator: "\n", omittingEmptySubsequences: false)
    }

    /// Les changements de `nouveau` par rapport à `base`, dans l'ordre, les voisins réunis.
    static func morceaux(_ base: [Substring], _ nouveau: [Substring]) -> [Morceau] {
        let d = nouveau.difference(from: base)
        var retirees = Set<Int>(), ajoutees = Set<Int>()
        for c in d {
            switch c {
            case .remove(let o, _, _): retirees.insert(o)
            case .insert(let o, _, _): ajoutees.insert(o)
            }
        }
        var r: [Morceau] = []
        var i = 0, j = 0
        while i < base.count || j < nouveau.count {
            let si = i, sj = j
            while i < base.count, retirees.contains(i) { i += 1 }
            while j < nouveau.count, ajoutees.contains(j) { j += 1 }
            if i > si || j > sj {
                let m = Morceau(debut: si, fin: i, lignes: Array(nouveau[sj..<j]))
                if var dernier = r.last, dernier.fin == m.debut {
                    dernier.fin = m.fin; dernier.lignes += m.lignes; r[r.count - 1] = dernier
                } else { r.append(m) }
            } else {
                i += 1; j += 1
            }
        }
        return r
    }
}
