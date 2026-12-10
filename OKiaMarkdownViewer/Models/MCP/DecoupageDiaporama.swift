import Foundation
import JavaScriptCore

/// 1.6 — Le découpage d'un diaporama pour les assistants (`mdviewer_get_slides`) : celui même de
/// `presentation.js` (`OKIA_PRESENT.decoupage`), chargé dans JavaScriptCore sans page ni WebKit.
/// Jamais un second découpage en Swift : il finirait par ne plus désigner la même diapositive
/// (TACHES-1.6.md, B bis).
enum DecoupageDiaporama {
    struct Diapositive: Sendable {
        /// Le Markdown de la diapositive, notes et marque de masquage comprises.
        let texte: String
        /// Les notes de l'orateur, sans les marques internes de l'app.
        let notes: String
        let masquee: Bool
        /// La durée estimée d'après les notes (30 s sans notes), celle du diaporama.
        let secondes: Int
    }

    /// Un seul contexte, gardé, utilisé sur sa propre file : JavaScriptCore n'est pas sûr entre
    /// plusieurs fils.
    private static let file = DispatchQueue(label: "ch.ok-ia.decoupage-diaporama", qos: .userInitiated)
    nonisolated(unsafe) private static var contexte: JSContext?

    /// Les diapositives de `markdown`, nil si le script ne se charge pas.
    nonisolated static func decouper(_ markdown: String) -> [Diapositive]? {
        file.sync {
            if contexte == nil { contexte = charger() }
            guard let c = contexte,
                  let f = c.objectForKeyedSubscript("OKIA_PRESENT")?.objectForKeyedSubscript("decoupage"),
                  !f.isUndefined, let r = f.call(withArguments: [markdown]), c.exception == nil,
                  let liste = r.toArray() as? [[String: Any]] else {
                contexte?.exception = nil
                return nil
            }
            return liste.map { d in
                Diapositive(texte: d["texte"] as? String ?? "", notes: d["notes"] as? String ?? "",
                            masquee: (d["masquee"] as? Bool) ?? ((d["masquee"] as? NSNumber)?.boolValue ?? false),
                            secondes: (d["secondes"] as? NSNumber)?.intValue ?? 30)
            }
        }
    }

    /// 1.7 (1 sexies) — Une fonction de `OKIA_PRESENT` appelée avec `arguments` (chaînes, nombres,
    /// tableaux, dictionnaires), son résultat en objets Foundation ; nil si elle échoue ou rend null.
    /// Les diapositives écrites par un assistant passent par le plan même du diaporama.
    nonisolated static func appeler(_ nom: String, _ arguments: [Any]) -> Any? {
        file.sync {
            if contexte == nil { contexte = charger() }
            guard let c = contexte,
                  let f = c.objectForKeyedSubscript("OKIA_PRESENT")?.objectForKeyedSubscript(nom),
                  !f.isUndefined, let r = f.call(withArguments: arguments) else { return nil }
            if c.exception != nil { c.exception = nil; return nil }
            if r.isNull || r.isUndefined { return nil }
            return r.toObject()
        }
    }

    nonisolated private static func charger() -> JSContext? {
        guard let url = Bundle.main.url(forResource: "presentation", withExtension: "js", subdirectory: "Web")
                ?? Bundle.main.url(forResource: "presentation", withExtension: "js"),
              let source = try? String(contentsOf: url, encoding: .utf8),
              let c = JSContext() else { return nil }
        // Le script s'attend à une page : `window` suffit, il ne touche au document que dans ses
        // fonctions d'affichage.
        c.evaluateScript("var window = this;")
        c.evaluateScript(source, withSourceURL: url)
        return c.exception == nil ? c : nil
    }
}
