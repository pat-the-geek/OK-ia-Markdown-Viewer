import SwiftUI
import UniformTypeIdentifiers

/// 1.7 — Les images d'un document ouvert hors du coffre, rangées à côté de lui (Patrick, 12/12/2026 :
/// « recherche pourquoi mdviewer n'affiche pas les images qui sont dans le répertoire »). Ouvrir un
/// fichier ne donne à l'app que ce fichier : ses images voisines restaient illisibles et la page les
/// retirait sans un mot. Le bandeau le dit et propose d'autoriser le dossier, une fois pour toutes
/// (`DossiersAutorises`) ; le lecteur refait alors le rendu, images comprises.
///
/// Rien à proposer pour un document du coffre (son accès couvre ses images), un document reçu du
/// Mac, un dossier déjà autorisé, des images toutes lisibles, ou citées dans du code.
struct BandeauImagesDossier: View {
    let document: MarkdownDocument

    /// Le dossier du document, quand des images y sont illisibles.
    @State private var dossier: URL?
    @State private var choisir = false
    /// Le dossier choisi ne contient pas le document.
    @State private var mauvais = false
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    var body: some View {
        Group {
            if let dossier {
                HStack(spacing: 10) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.caption)
                        .foregroundStyle(orange)
                    Text(mauvais
                         ? tr("Ce n’est pas le dossier du document. Choisissez « %@ ».", dossier.lastPathComponent)
                         : tr("Les images de ce document sont dans son dossier « %@ ». Autorisez md Viewer à le lire pour les afficher.", dossier.lastPathComponent))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                    Spacer(minLength: 8)
                    Button(tr("Autoriser le dossier")) { choisir = true }
                        .font(.caption.weight(.medium))
                        .buttonStyle(.plain)
                        .foregroundStyle(orange)
                    Button {
                        self.dossier = nil
                    } label: {
                        Image(systemName: "xmark").font(.caption)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(tr("Fermer"))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(.bar)
                .overlay(alignment: .bottom) { Divider().opacity(0.5) }
                .sheet(isPresented: $choisir) {
                    ChoisirDossier(propose: dossier) { choisi in
                        choisir = false
                        if let choisi { autoriser(choisi) }
                    }
                    .ignoresSafeArea()
                }
            } else {
                // Une vue vide ne lance pas sa tâche : un support invisible, sans hauteur.
                Color.clear.frame(height: 0)
            }
        }
        .task(id: document.id) {
            dossier = nil
            mauvais = false
            // Un document reçu du Mac (appareil client) est une copie dans les caches de l'app : son
            // dossier n'est pas à choisir — le sélecteur ne l'atteint pas.
            let cache = ClientMac.dossierCache.resolvingSymlinksInPath().standardizedFileURL.path + "/"
            guard let source = document.sourceURL, source.isFileURL,
                  !source.resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix(cache),
                  !DossiersAutorises.couvre(source),
                  await VaultStore.partage.porteeHorsFil(de: source) == nil else { return }
            let texte = document.text
            let n = await Task.detached(priority: .utility) {
                ImagesLocales.illisibles(texte, source: source)
            }.value
            guard !Task.isCancelled, n > 0 else { return }
            dossier = source.deletingLastPathComponent()
        }
    }

    private func autoriser(_ choisi: URL) {
        guard let source = document.sourceURL else { return }
        let c = choisi.standardizedFileURL.path
        // Le dossier du document ou l'un de ses parents : tous deux couvrent ses images.
        guard source.standardizedFileURL.path.hasPrefix(c.hasSuffix("/") ? c : c + "/") else {
            mauvais = true
            return
        }
        guard DossiersAutorises.autoriser(choisi) else { return }
        dossier = nil
        NotificationCenter.default.post(name: .okiaDossierAutorise, object: nil)
    }
}

/// Le sélecteur de dossier du système, ouvert sur le dossier du document.
private struct ChoisirDossier: UIViewControllerRepresentable {
    let propose: URL
    let fini: (URL?) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let p = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        p.directoryURL = propose
        p.allowsMultipleSelection = false
        p.delegate = context.coordinator
        return p
    }

    func updateUIViewController(_ p: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinateur { Coordinateur(fini: fini) }

    final class Coordinateur: NSObject, UIDocumentPickerDelegate {
        let fini: (URL?) -> Void
        init(fini: @escaping (URL?) -> Void) { self.fini = fini }
        func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { fini(urls.first) }
        func documentPickerWasCancelled(_ c: UIDocumentPickerViewController) { fini(nil) }
    }
}
