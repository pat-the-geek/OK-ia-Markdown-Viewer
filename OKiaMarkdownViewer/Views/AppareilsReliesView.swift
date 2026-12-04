import SwiftUI
import CoreImage.CIFilterBuiltins

/// 1.6 — Le Mac fournisseur : ses adresses Tailscale, les appareils reliés, et « Relier un
/// appareil » par un code QR (PLAN-FOURNISSEUR-CLIENT.md, étape 2).
struct AppareilsReliesView: View {
    @ObservedObject private var serveur = ServeurMCPCoffre.partage
    @ObservedObject private var relies = AppareilsRelies.partage
    @State private var relier = false
    /// L'heure de la liste : « connecté » se relit toutes les dix secondes.
    @State private var maintenant = Date()

    var body: some View {
        Form {
            Section {
                LabeledContent(tr("État")) {
                    Text(serveur.actif ? tr("En service") : (serveur.erreur ?? tr("Démarrage…")))
                        .foregroundStyle(serveur.actif ? .green : .secondary)
                }
                if serveur.adressesTailscale.isEmpty {
                    Text(tr("Tailscale n’est pas connecté sur ce Mac."))
                        .foregroundStyle(.orange)
                } else {
                    ForEach(serveur.adressesTailscale, id: \.self) { a in
                        LabeledContent(tr("Adresse"), value: a)
                            .textSelection(.enabled)
                    }
                }
            } footer: {
                Text(tr("Vos appareils joignent ce Mac par Tailscale, sur le port du serveur MCP, chacun avec son propre code. md Viewer doit rester ouvert, et le Mac éveillé."))
            }

            // 1.6 (build 238) : les appareils connectés en ce moment, d'abord, avec leur version ;
            // la liste se relit toutes les dix secondes (`maintenant`).
            Section {
                if relies.appareils.isEmpty {
                    Text(tr("Aucun appareil relié.")).foregroundStyle(.secondary)
                }
                ForEach(relies.appareils.sorted { relies.estConnecte($0.id, maintenant: maintenant) && !relies.estConnecte($1.id, maintenant: maintenant) }) { a in
                    let connecte = relies.estConnecte(a.id, maintenant: maintenant)
                    HStack {
                        Circle()
                            .fill(connecte ? Color.green : Color.secondary.opacity(0.35))
                            .frame(width: 9, height: 9)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.nom)
                            Group {
                                if connecte {
                                    Text(tr("Connecté")).foregroundStyle(.green)
                                } else {
                                    Text(a.vu.map { tr("Venu %@", $0.formatted(.relative(presentation: .named).locale(Localization.shared.locale))) }
                                         ?? tr("Jamais venu"))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .font(.caption)
                            // 1.6 (build 238) : la version de md Viewer sur l'appareil, en orange si
                            // ce n'est pas celle de ce Mac.
                            if let v = a.version {
                                let ici = ServeurMCPCoffre.versionApp
                                Text(v == ici ? tr("Version %@", v) : tr("Version %@ — ce Mac : %@", v, ici))
                                    .font(.caption)
                                    .foregroundStyle(v == ici ? Color.secondary : Color.orange)
                            }
                        }
                        Spacer()
                        Button(tr("Retirer"), role: .destructive) { relies.retirer(a.id) }
                            .buttonStyle(.borderless)
                    }
                }
                Button(tr("Relier un appareil…")) { relier = true }
                    .disabled(serveur.adressesTailscale.isEmpty)
            } header: {
                HStack {
                    Text(tr("Appareils reliés"))
                    Spacer()
                    let n = relies.nombreConnectes(maintenant: maintenant)
                    if n > 0 { Text(tr("Connectés : %d", n)).foregroundStyle(.green) }
                }
            }
        }
        .navigationTitle(tr("Appareils reliés"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { serveur.actualiserTailscale() }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                maintenant = Date()
            }
        }
        .sheet(isPresented: $relier) { RelierAppareilView() }
    }
}

/// Un nouvel appareil : son nom, puis le code QR à viser avec l'appareil photo de l'iPhone.
private struct RelierAppareilView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var serveur = ServeurMCPCoffre.partage
    @State private var nom = ""
    @State private var lien: URL?

    var body: some View {
        NavigationStack {
            Form {
                if let lien {
                    Section {
                        HStack {
                            Spacer()
                            if let image = Self.codeQR(lien.absoluteString) {
                                Image(uiImage: image)
                                    .interpolation(.none)
                                    .resizable()
                                    .frame(width: 240, height: 240)
                                    .accessibilityLabel(tr("Code de l’appareil"))
                            }
                            Spacer()
                        }
                    } footer: {
                        Text(tr("Sur l’iPhone ou l’iPad, visez ce code avec l’appareil photo : md Viewer s’ouvre et se relie à ce Mac."))
                    }
                } else {
                    Section {
                        TextField(tr("Nom de l’appareil"), text: $nom)
                        Button(tr("Créer le code")) {
                            guard let hote = serveur.adressesTailscale.first else { return }
                            let a = AppareilsRelies.partage.ajouter(nom: nom.isEmpty ? "iPhone" : nom)
                            lien = AppareilsRelies.lienAppairage(a, hote: hote, nomMac: AppareilsRelies.nomDeCeMac)
                        }
                    }
                }
            }
            .navigationTitle(tr("Relier un appareil"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(tr("Terminé")) { dismiss() } }
            }
        }
        #if targetEnvironment(macCatalyst)
        .frame(minWidth: 420, minHeight: 460)
        #endif
    }

    static func codeQR(_ texte: String) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(texte.utf8)
        f.correctionLevel = "M"
        guard let ci = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cg = CIContext().createCGImage(ci, from: ci.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
