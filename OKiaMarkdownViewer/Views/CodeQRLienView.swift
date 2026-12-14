import SwiftUI
import CoreImage.CIFilterBuiltins

/// 1.7 — Le lien d'une carte touché pour son code QR (`codeQRLien` de render.js).
struct CodeQRLien: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    let titre: String
    /// L'option du lecteur : un petit code QR dans chaque carte de lien de la page.
    static let cleOption = "okia.codesQRLiens"
}

/// Le code QR d'une carte de lien, en grand, à viser avec un autre appareil (Patrick, 14/12/2026 :
/// « une option pour afficher le QR code du lien », « au toucher de la carte »). Sur fond blanc dans
/// les deux apparences : un lecteur de codes lit mal un code clair sur fond sombre.
struct CodeQRLienView: View {
    let lien: CodeQRLien
    @Environment(\.dismiss) private var fermer
    @State private var copie = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if !lien.titre.isEmpty {
                        Text(verbatim: lien.titre)
                            .font(.headline)
                            .multilineTextAlignment(.center)
                    }
                    if let image = Self.image(lien.url.absoluteString) {
                        Image(uiImage: image)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 320)
                            .padding(16)
                            .background(.white, in: RoundedRectangle(cornerRadius: 16))
                            .accessibilityLabel(tr("Code QR du lien"))
                    }
                    Text(verbatim: lien.url.absoluteString)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .textSelection(.enabled)
                        .lineLimit(4)
                    HStack(spacing: 12) {
                        Button {
                            UIPasteboard.general.url = lien.url
                            copie = true
                        } label: {
                            Label(copie ? tr("Copié") : tr("Copier le lien"), systemImage: copie ? "checkmark" : "doc.on.doc")
                        }
                        ShareLink(item: lien.url) {
                            Label(tr("Partager"), systemImage: "square.and.arrow.up")
                        }
                    }
                    .buttonStyle(.bordered)
                }
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle(tr("Code QR du lien"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Fermer")) { fermer() }
                }
            }
        }
        .presentationDetents([.large])
        #if targetEnvironment(macCatalyst)
        .frame(minWidth: 420, minHeight: 520)
        #endif
    }

    /// Le code QR d'un texte, net à toute taille (agrandi sans lissage).
    static func image(_ texte: String, echelle: CGFloat = 10) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(texte.utf8)
        f.correctionLevel = "M"
        guard let ci = f.outputImage?.transformed(by: CGAffineTransform(scaleX: echelle, y: echelle)),
              let cg = CIContext().createCGImage(ci, from: ci.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
