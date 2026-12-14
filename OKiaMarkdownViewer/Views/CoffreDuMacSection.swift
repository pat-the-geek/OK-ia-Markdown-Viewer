import SwiftUI

/// 1.6 — L'accueil d'un appareil client (PLAN-FOURNISSEUR-CLIENT.md, étape 6) : à la place du
/// coffre de l'appareil, celui du Mac relié — ses documents du plus récent au plus ancien, avec les
/// aperçus et vignettes reçus, et l'état de la liaison (« Mac injoignable depuis … »). Rien ne se
/// lit sur le disque : la liste vient de la base, que le Mac remplit (`ClientMac`).
struct CoffreDuMacSection: View {
    @ObservedObject private var client = ClientMac.partage
    @ObservedObject private var recherche = RechercheCoffre.partage
    @ObservedObject private var lectures = LecturesCoffre.partage
    @EnvironmentObject private var store: DocumentStore
    @Environment(\.accueilEnGrille) private var enGrille
    /// 1.7 : supprimer un document, vers la Corbeille du Mac ; la confirmation est sur l'accueil.
    var supprimer: ((RechercheCoffre.Fiche) -> Void)? = nil
    /// Les plus récents ; les autres se trouvent par la recherche.
    private let plafond = 30
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    var body: some View {
        if client.lien == nil {
            Section {
                Text(tr("Aucun Mac relié.")).foregroundStyle(.secondary).ligneAccueil()
            } header: { entete }
        } else if groupes.isEmpty {
            Section {
                Text(tr("Synchronisation…")).foregroundStyle(.secondary).ligneAccueil()
            } header: { entete }
        } else {
            ForEach(Array(groupes.enumerated()), id: \.element.id) { rang, groupe in
                Section {
                    if enGrille {
                        GrilleCartes { ForEach(groupe.elements) { f in carte(f) } }
                    } else {
                        ForEach(groupe.elements) { f in ligne(f) }
                    }
                } header: {
                    if rang == 0 {
                        VStack(alignment: .leading, spacing: 4) {
                            entete
                            Text(groupe.titre).foregroundStyle(.secondary)
                        }
                    } else {
                        Text(groupe.titre).foregroundStyle(.secondary).enTeteAccueil()
                    }
                } footer: {
                    if rang == groupes.count - 1, recherche.documents.count > plafond {
                        // Les autres : dans « Fichiers du coffre » (1.6), par dossier.
                        Button {
                            NotificationCenter.default.post(name: .okiaFichiersCoffre, object: store)
                        } label: {
                            Label(tr("Tous les fichiers du Mac (%d)", recherche.documents.count),
                                  systemImage: "list.bullet.rectangle")
                                .font(enGrille ? .footnote : nil)
                        }
                        .tint(orange)
                    }
                }
            }
        }
    }

    /// « Coffre de iMac » et l'état de la liaison, avec la progression (Patrick, 30/11/2026 : « je
    /// ne sais pas où en est la synchronisation, on voit juste le texte »).
    private var entete: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "desktopcomputer").foregroundStyle(orange)
                Text(tr("Coffre de %@", client.lien?.nomMac ?? "Mac")).foregroundStyle(.secondary)
                Spacer()
                // Le Mac relit son coffre, puis l'appareil reprend ce qui a changé (Patrick,
                // 12/12/2026). Pendant une demande, la roue tourne à sa place.
                if client.lien != nil {
                    if client.demande {
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityLabel(tr("Demande au Mac…"))
                    } else {
                        Button { Task { await client.synchroniser(forcee: true) } } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .tint(orange)
                        .accessibilityLabel(tr("Recharger le coffre"))
                        .help(tr("Recharger le coffre"))
                    }
                }
            }
            EtatLiaisonMac()
        }
        .enTeteAccueil()
    }

    private var groupes: [GroupeDate<RechercheCoffre.Fiche>] {
        // 1.7 : par la date du document (son en-tête, son nom), que le Mac envoie avec la fiche.
        let fiches = recherche.documents.values.sorted { $0.date > $1.date }.prefix(plafond)
        return DecoupageParDate.grouper(Array(fiches), date: \.date)
    }

    private func carte(_ f: RechercheCoffre.Fiche) -> some View {
        CarteDocument(nom: f.titre, mention: DecoupageParDate.mention(pour: f.date), apercuID: f.id,
                      nonLu: lectures.nonLu(f.id, modifie: f.modifie),
                      action: { store.ouvrirTrouve(f.id) }) {
            boutonSupprimer(f)
        }
    }

    /// Pas de Supprimer quand le Mac garde son coffre en lecture seule.
    @ViewBuilder private func boutonSupprimer(_ f: RechercheCoffre.Fiche) -> some View {
        if let supprimer, !UserDefaults.standard.bool(forKey: ClientMac.cleMacLectureSeule) {
            Button(role: .destructive) { supprimer(f) } label: { Label(tr("Supprimer"), systemImage: "trash") }
        }
    }

    private func ligne(_ f: RechercheCoffre.Fiche) -> some View {
        Button { store.ouvrirTrouve(f.id) } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.titre).foregroundStyle(.primary).lineLimit(1)
                    Text(DecoupageParDate.mention(pour: f.date)).font(.caption).foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "doc.text").foregroundStyle(orange)
            }
        }
        .tint(.primary)
        .swipeActions(edge: .trailing) { boutonSupprimer(f) }
        .contextMenu { boutonSupprimer(f) }
    }
}

/// L'état de la liaison avec le Mac, et sa progression : la synchronisation, le téléchargement
/// des documents pour les lire sans le Mac, ou ce qui est à jour — sur l'accueil et dans les
/// réglages.
struct EtatLiaisonMac: View {
    @ObservedObject private var client = ClientMac.partage
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            switch client.etat {
            case .synchro(let fait, let total):
                Text(tr("Synchronisation : %d sur %d", fait, total)).font(.footnote).foregroundStyle(.secondary)
                ProgressView(value: Double(fait), total: Double(max(total, 1))).tint(orange)
            case .injoignable(let depuis, _):
                Text(tr("Mac injoignable depuis %@", depuis.formatted(date: .omitted, time: .shortened)))
                    .font(.footnote).foregroundStyle(orange)
                horsConnexion
            case .coffreIndisponible:
                Text(tr("Le coffre du Mac ne se lit pas pour l’instant (le Mac démarre, ou son disque est absent). Les documents déjà reçus restent ici."))
                    .font(.footnote).foregroundStyle(orange)
                horsConnexion
            default:
                if let t = client.telechargement {
                    Text(tr("Pour lire sans le Mac : %d sur %d documents", t.fait, t.total))
                        .font(.footnote).foregroundStyle(.secondary)
                    ProgressView(value: Double(t.fait), total: Double(max(t.total, 1))).tint(orange)
                } else if client.demande {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text(tr("Demande au Mac…")).font(.footnote).foregroundStyle(.secondary)
                    }
                } else if let d = client.derniereSynchro {
                    Text(tr("À jour, %@", d.formatted(date: .omitted, time: .shortened)))
                        .font(.footnote).foregroundStyle(.secondary)
                    horsConnexion
                }
            }
            // 1.7 : le Mac du coffre, ou cet appareil, en retard d'une version.
            VersionDuMacAvertissement()
        }
    }

    @ViewBuilder private var horsConnexion: some View {
        if let h = client.horsConnexion, h.total > 0 {
            Text(h.disponibles >= h.total ? tr("Tous les documents se lisent sans le Mac.")
                                          : tr("%d documents sur %d se lisent sans le Mac.", h.disponibles, h.total))
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}
