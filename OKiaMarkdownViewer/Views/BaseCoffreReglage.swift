import SwiftUI

/// 1.6 — Réglages ▸ la base locale du coffre (`BaseCoffre`) : sa taille, et la régénérer depuis
/// les fichiers du coffre (Patrick, 30/11/2026 : « Il faut prévoir dans les réglages une option
/// pour régénérer la base de donnée depuis le coffre de fichier »). Les textes et les vignettes
/// sont vidés puis relus ; l'analyse des entités est gardée (elle a son propre bouton, et la refaire
/// prend longtemps sur un grand coffre).
struct BaseCoffreSection: View {
    @ObservedObject private var recherche = RechercheCoffre.partage
    @State private var taille: (octets: Int64, documents: Int, vignettes: Int)?
    @State private var confirmer = false
    @State private var enCours = false
    /// 1.6 : autonome, fournisseur (Mac), client (PLAN-FOURNISSEUR-CLIENT.md).
    @AppStorage(ModeCoffre.cle) private var mode = ModeCoffre.autonome.rawValue

    var body: some View {
        Section {
            if ModeCoffre.disponibles.count > 1 {
                Picker(tr("Mode"), selection: $mode) {
                    ForEach(ModeCoffre.disponibles) { m in Text(m.libelle).tag(m.rawValue) }
                }
                .onChange(of: mode) { _, _ in ServeurMCPCoffre.partage.appliquerReglage() }
                if ModeCoffre.courant == .fournisseur {
                    NavigationLink(tr("Appareils reliés")) { AppareilsReliesView() }
                }
            }
            LabeledContent(tr("Taille")) {
                if let taille {
                    Text(ByteCountFormatter.string(fromByteCount: taille.octets, countStyle: .file))
                } else {
                    ProgressView()
                }
            }
            if let taille {
                LabeledContent(tr("Documents"), value: "\(taille.documents)")
                LabeledContent(tr("Vignettes"), value: "\(taille.vignettes)")
            }
            if case .lecture(let fait, let total) = recherche.etat {
                Text(tr("Lecture des documents… %d sur %d", fait, total))
                    .foregroundStyle(.secondary)
            }
            Button(tr("Régénérer la base")) { confirmer = true }
                .disabled(enCours)
                .confirmationDialog(tr("Régénérer la base locale ?"), isPresented: $confirmer, titleVisibility: .visible) {
                    Button(tr("Régénérer"), role: .destructive) {
                        enCours = true
                        Task {
                            await recherche.regenerer()
                            enCours = false
                            await mesurer()
                        }
                    }
                    Button(tr("Annuler"), role: .cancel) {}
                } message: {
                    Text(tr("Les textes et les vignettes sont relus depuis les fichiers du coffre. L’analyse des entités est gardée."))
                }
        } header: {
            Text(tr("Base locale du coffre"))
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text(tr("Une copie de travail sur cet appareil, pour chercher et afficher le coffre vite. Les fichiers du coffre restent la référence ; la base ne quitte pas l’appareil."))
                if ModeCoffre.disponibles.count > 1 {
                    Text(tr("Autonome : cet appareil lit le coffre lui-même. Fournisseur : ce Mac sert aussi vos autres appareils, par Tailscale. Client : cet appareil reçoit tout du Mac relié."))
                }
            }
        }
        // La lecture et les vignettes avancent en arrière-plan : la mesure suit, toutes les trois
        // secondes, tant que le réglage est à l'écran.
        .task {
            while !Task.isCancelled {
                await mesurer()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private func mesurer() async {
        taille = await Task.detached(priority: .utility) { BaseCoffre.partage.taille() }.value
    }
}
