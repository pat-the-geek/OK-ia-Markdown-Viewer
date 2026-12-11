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
    @ObservedObject private var relies = AppareilsRelies.partage
    /// 1.7 : le coffre en lecture seule pour les appareils reliés et les assistants.
    @AppStorage(OutilsMCPCoffre.cleLectureSeule) private var lectureSeule = false
    @ObservedObject private var journal = JournalOperations.partage
    /// Le pas à pas du site, dans la langue de l'app (le site parle français et anglais).
    private static var pageGuide: URL {
        URL(string: "https://ok-ia.ch/mdviewer/partage-mac.html" + (Localization.shared.code == "fr" ? "" : "?lang=en"))!
    }

    var body: some View {
        Section {
            if ModeCoffre.disponibles.count > 1 {
                Picker(tr("Mode"), selection: $mode) {
                    ForEach(ModeCoffre.disponibles) { m in Text(m.libelle).tag(m.rawValue) }
                }
                .onChange(of: mode) { _, _ in ServeurMCPCoffre.partage.appliquerReglage(); ClientMac.partage.demarrer() }
                if ModeCoffre.courant == .fournisseur {
                    NavigationLink { AppareilsReliesView().boutonFermerReglages() } label: {
                        // 1.6 (build 238) : combien d'appareils sont connectés en ce moment.
                        LabeledContent(tr("Appareils reliés")) {
                            let n = relies.nombreConnectes()
                            if n > 0 { Text(tr("Connectés : %d", n)).foregroundStyle(.green) }
                        }
                    }
                }
                if ModeCoffre.courant == .client {
                    ClientMacLignes()
                }
            }
            if ServeurMCPCoffre.possible, ModeCoffre.courant != .client {
                Toggle(tr("Coffre en lecture seule"), isOn: $lectureSeule)
                NavigationLink { JournalOperationsView().boutonFermerReglages() } label: {
                    LabeledContent(tr("Journal des opérations")) {
                        let n = journal.entrees.count
                        if n > 0 { Text("\(n)") }
                    }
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
                if ServeurMCPCoffre.possible, ModeCoffre.courant != .client {
                    Text(tr("En lecture seule, ni les appareils reliés ni les assistants n’écrivent dans le coffre : aucun document créé, modifié ou supprimé, aucune annotation. Sur ce Mac, vous écrivez comme d’habitude."))
                }
                if ModeCoffre.disponibles.count > 1 {
                    Text(tr("Autonome : cet appareil lit le coffre lui-même. Fournisseur : ce Mac sert aussi vos autres appareils, par Tailscale. Client : cet appareil reçoit tout du Mac relié."))
                    // 1.6 (6/12/2026) : l'app ne disait nulle part qu'il faut Tailscale, des deux côtés.
                    Text(tr("Fournisseur et Client passent par Tailscale : installez-le sur le Mac et sur chaque appareil, connecté au même compte."))
                    Link(tr("Partager le coffre de votre Mac, pas à pas"), destination: Self.pageGuide)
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
            // 1.6 (build 238) : les deux versions de md Viewer, et l'écart s'il y en a un (Patrick,
            // 4/12/2026 : « afficher aussi la version du client »).
            LabeledContent(tr("Version du Mac"), value: client.versionMac ?? tr("Inconnue"))
            LabeledContent(tr("Version de cet appareil"), value: ServeurMCPCoffre.versionApp)
            if let v = client.versionMac, v != ServeurMCPCoffre.versionApp {
                Label(tr("Le Mac et cet appareil n’ont pas la même version de md Viewer : mettez-les à jour tous les deux."),
                      systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            } else if client.versionMac == nil, client.derniereSynchro != nil {
                Label(tr("Le Mac a une version plus ancienne de md Viewer : mettez-le à jour."),
                      systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
            // La dernière mise à jour du coffre sur le Mac : ce que l'appareil a reçu.
            if let maj = client.majSurLeMac {
                LabeledContent(tr("Mis à jour sur le Mac"),
                               value: maj.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Localization.shared.locale)))
            }
            EtatLiaisonMac()
            if client.macLectureSeule {
                Label(tr("Le Mac garde le coffre en lecture seule : ce que vous écrivez ici attend, et part quand il le rouvre."),
                      systemImage: "lock")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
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
