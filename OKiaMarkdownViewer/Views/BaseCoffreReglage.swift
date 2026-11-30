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
                .onChange(of: mode) { _, _ in ServeurMCPCoffre.partage.appliquerReglage(); ClientMac.partage.demarrer() }
                if ModeCoffre.courant == .fournisseur {
                    NavigationLink(tr("Appareils reliés")) { AppareilsReliesView() }
                }
                if ModeCoffre.courant == .client {
                    ClientMacLignes()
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

/// 1.6 — L'appareil client : son Mac, l'état de la synchronisation, et se relier ou se délier
/// (`ClientMac`).
private struct ClientMacLignes: View {
    @ObservedObject private var client = ClientMac.partage
    @State private var saisir = false

    var body: some View {
        if let lien = client.lien {
            LabeledContent(tr("Mac relié"), value: lien.nomMac)
            LabeledContent(tr("Adresse"), value: lien.hote)
            // La dernière mise à jour du coffre sur le Mac : ce que l'appareil a reçu.
            if let maj = client.majSurLeMac {
                LabeledContent(tr("Mis à jour sur le Mac"),
                               value: maj.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Localization.shared.locale)))
            }
            switch client.etat {
            case .synchro(let fait, let total):
                Text(tr("Synchronisation… %d sur %d", fait, total)).foregroundStyle(.secondary)
            case .injoignable(let depuis, let message):
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Mac injoignable depuis %@", depuis.formatted(date: .omitted, time: .shortened)))
                        .foregroundStyle(.orange)
                    Text(message).font(.caption).foregroundStyle(.secondary)
                }
            case .aJour:
                if let d = client.derniereSynchro {
                    Text(tr("À jour, %@", d.formatted(date: .omitted, time: .shortened))).foregroundStyle(.secondary)
                }
            case .inactif:
                EmptyView()
            }
            Button(tr("Synchroniser maintenant")) { Task { await client.synchroniser() } }
            Button(tr("Se délier"), role: .destructive) { client.delier() }
        } else {
            Button(tr("Se relier à un Mac…")) { saisir = true }
                .sheet(isPresented: $saisir) { SaisieLienMac() }
        }
    }
}

/// Se relier sans code QR : l'adresse du Mac et le code de l'appareil, tels que les montre le Mac.
private struct SaisieLienMac: View {
    @Environment(\.dismiss) private var dismiss
    @State private var adresse = ""
    @State private var code = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(tr("Adresse du Mac"), text: $adresse)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    SecureField(tr("Code de l’appareil"), text: $code)
                } footer: {
                    Text(tr("Sur le Mac : Réglages ▸ Base locale du coffre ▸ Appareils reliés ▸ Relier un appareil."))
                }
            }
            .navigationTitle(tr("Se relier à un Mac…"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Annuler")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Se relier")) {
                        let h = adresse.trimmingCharacters(in: .whitespaces)
                        ClientMac.partage.relier(.init(hote: h, port: Int(ServeurMCPCoffre.port), nomMac: h),
                                                 jeton: code.trimmingCharacters(in: .whitespacesAndNewlines))
                        dismiss()
                    }
                    .disabled(adresse.isEmpty || !code.hasPrefix("mdva_"))
                }
            }
        }
    }
}
