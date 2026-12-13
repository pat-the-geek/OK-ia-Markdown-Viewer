import Foundation
import Testing

/// 1.7 — L'illustration dessinée par le code : chaque scène, dans chaque palette, est un SVG que le
/// lecteur affiche (XML bien formé, rien d'externe), toujours le même pour une même graine.
@Suite("Dessin d'illustration")
struct DessinIllustrationTests {
    @Test("chaque scène, dans chaque palette, est du XML bien formé, sans rien d'externe")
    func scenes() {
        for scene in DessinIllustration.Scene.allCases {
            for palette in DessinIllustration.Palette.allCases {
                for graine in [UInt64(1), 42, 987_654_321] {
                    let svg = DessinIllustration.svg(scene, palette, graine: graine)
                    #expect(XMLParser(data: Data(svg.utf8)).parse(), "\(scene) \(palette) \(graine)")
                    #expect(svg.hasPrefix(#"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 600""#))
                    let bas = svg.lowercased()
                    for interdit in ["<script", "href", "<image", "<text", "nan", "inf\""] {
                        #expect(!bas.contains(interdit), "\(scene) \(palette) : \(interdit)")
                    }
                    #expect(svg.utf8.count < 60_000)
                }
            }
        }
    }

    @Test("même graine, même dessin ; autre graine, autre dessin")
    func graine() {
        let a = DessinIllustration.svg(.montagnes, .ocean, graine: 7)
        #expect(a == DessinIllustration.svg(.montagnes, .ocean, graine: 7))
        #expect(a != DessinIllustration.svg(.montagnes, .ocean, graine: 8))
    }

    @Test("sans modèle, la scène vient des mots du texte")
    func parMots() {
        #expect(DessinIllustration.choixParMots("Le Cervin, un sommet des Alpes : la montagne").0 == .montagnes)
        #expect(DessinIllustration.choixParMots("The company's revenue growth and sales").0 == .croissance)
        #expect(DessinIllustration.choixParMots("Ein Spaziergang im Wald, die Natur").0 == .paysage)
        #expect(DessinIllustration.choixParMots("Une réflexion sur la méthode").0 == .idees)
    }

    @Test("« Une autre proposition » : chaque scène change avec la graine")
    func autreProposition() {
        for scene in DessinIllustration.Scene.allCases {
            let dessins = Set((1...4).map { DessinIllustration.svg(scene, .aube, graine: UInt64($0) &* 2_654_435_761) })
            #expect(dessins.count == 4, "\(scene) : \(dessins.count) dessins différents sur 4")
        }
    }

    @Test("sans modèle ni réseau, la légende vient du titre du texte")
    func legende() {
        #expect(DessinIllustration.legendeParDefaut("Le Cervin\n\n# Le Cervin, histoire d'une montagne\n\nTexte.") == "Le Cervin, histoire d'une montagne")
        #expect(DessinIllustration.legendeParDefaut("\n\nUne ligne courte.") == "Une ligne courte.")
        let longue = DessinIllustration.legendeParDefaut(String(repeating: "montagne ", count: 20))
        #expect(longue.hasSuffix("…") && longue.count <= 61 && !longue.contains("montagne m…"))
        #expect(DessinIllustration.legendeParDefaut("") == "")
    }
}
