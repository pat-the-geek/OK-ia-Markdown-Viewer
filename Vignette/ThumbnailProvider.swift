import UIKit
import QuickLookThumbnailing
import WebKit

// 1.7 — La vignette Quick Look (Patrick, 9/12/2026 : « placer le rendu des images dans les vignettes
// Quick Look ») : dans le Finder et dans Fichiers, l'icône d'un document Markdown montre le haut de sa
// première page, rendue par le moteur du lecteur — titres, images, tableaux, diagrammes — au lieu
// d'une icône générique. Même page que l'aperçu (`Web/renderer.html`, copiée dans l'extension),
// toujours au thème clair : une vignette est une page de papier.
//
// Limites, celles de l'aperçu : seul le fichier est lisible, pas son dossier — une image rangée à côté
// ne s'affiche pas ; intégrée (`data:`) ou du web, si.
final class ThumbnailProvider: QLThumbnailProvider {

    /// Les rendus en cours, gardés en vie jusqu'à leur fin.
    private var enCours: [ObjectIdentifier: RenduPage] = [:]

    override func provideThumbnail(for request: QLFileThumbnailRequest,
                                   _ handler: @escaping (QLThumbnailReply?, Error?) -> Void) {
        let url = request.fileURL
        let acces = url.startAccessingSecurityScopedResource()
        let octets = try? Data(contentsOf: url, options: .mappedIfSafe)
        if acces { url.stopAccessingSecurityScopedResource() }
        guard let octets else { handler(nil, CocoaError(.fileReadNoPermission)); return }
        // Le haut du document suffit : la vignette n'en montre qu'une page.
        let part = octets.prefix(256 * 1024)
        let texte = String(data: part, encoding: .utf8) ?? String(decoding: part, as: UTF8.self)
        let taille = request.maximumSize
        DispatchQueue.main.async {
            let rendu = RenduPage(texte: texte, nom: url.lastPathComponent)
            let cle = ObjectIdentifier(rendu)
            self.enCours[cle] = rendu
            rendu.prendre { pdf in
                self.enCours[cle] = nil
                guard let pdf, let feuille = CGDataProvider(data: pdf as CFData).flatMap(CGPDFDocument.init),
                      let premiere = feuille.page(at: 1) else {
                    handler(nil, CocoaError(.fileReadCorruptFile)); return
                }
                // Une page en portrait, à la plus grande taille que Quick Look accepte.
                let boite = premiere.getBoxRect(.mediaBox)
                let rapport = boite.width / max(boite.height, 1)
                let cadre = taille.width / max(taille.height, 1) > rapport
                    ? CGSize(width: taille.height * rapport, height: taille.height)
                    : CGSize(width: taille.width, height: taille.width / rapport)
                handler(QLThumbnailReply(contextSize: cadre) { () -> Bool in
                    guard let ctx = UIGraphicsGetCurrentContext() else { return false }
                    ctx.setFillColor(UIColor.white.cgColor)
                    ctx.fill(CGRect(origin: .zero, size: cadre))
                    // Le PDF a l'origine en bas, le contexte UIKit en haut.
                    ctx.translateBy(x: 0, y: cadre.height)
                    ctx.scaleBy(x: cadre.width / boite.width, y: -cadre.height / boite.height)
                    ctx.translateBy(x: -boite.minX, y: -boite.minY)
                    ctx.drawPDFPage(premiere)
                    return true
                }, nil)
            }
        }
    }
}
