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
        // Les copies se recomptent quand la liste du coffre arrive ou change (la base se lit après
        // l'apparition de l'accueil) : avant, la liste était vide, et aucune carte n'était marquée.
        contenu.task(id: recherche.documents.count) { client.recompterCopies() }
    }

    @ViewBuilder private var contenu: some View {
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
            EtatLiaisonMac(repliable: true)
        }
        .enTeteAccueil()
    }

    private var groupes: [GroupeDate<RechercheCoffre.Fiche>] {
        // 1.7 : par la date du document (son en-tête, son nom), que le Mac envoie avec la fiche.
        // 1.7 : les pensées ont leur page à l'accueil.
        let noms = PenseesStore.partage.noms
        let fiches = recherche.documents.values.filter { !FichiersPensees.estPensee($0.id, noms: noms) }
            .sorted { $0.date > $1.date }.prefix(plafond)
        return DecoupageParDate.grouper(Array(fiches), date: \.date)
    }

    private func carte(_ f: RechercheCoffre.Fiche) -> some View {
        CarteDocument(nom: f.titre, mention: DecoupageParDate.mention(pour: f.date), apercuID: f.id,
                      nonLu: lectures.nonLu(f.id, modifie: f.modifie),
                      sansCopie: client.sansCopie.contains(f.id), garde: client.gardes.contains(f.id),
                      action: { store.ouvrirTrouve(f.id) }) {
            boutonGarder(f)
            boutonLien(f)
            boutonSupprimer(f)
        }
    }

    /// 1.7 : « Garder hors connexion » — en plus du choix automatique (les lectures en cours, les
    /// derniers fichiers du coffre), ceux que l'on veut toujours avoir sans réseau (Patrick,
    /// 15/12/2026 : « on propose automatiquement un choix de fichiers à conserver hors connexion, mais
    /// on peut en ajouter »).
    /// 1.7 : le lien md Viewer d'un document du Mac, comme sur le Mac lui-même : il l'ouvre sur
    /// chaque appareil relié au même coffre.
    @ViewBuilder private func boutonLien(_ f: RechercheCoffre.Fiche) -> some View {
        if f.id.hasPrefix("coffre:") {
            Button {
                let chemin = String(f.id.dropFirst("coffre:".count).drop(while: { $0 == "/" }))
                UIPasteboard.general.string = RessourcesMCPCoffre.uriDocument(chemin.precomposedStringWithCanonicalMapping)
            } label: {
                Label(tr("Copier le lien md Viewer"), systemImage: "link")
            }
        }
    }

    @ViewBuilder private func boutonGarder(_ f: RechercheCoffre.Fiche) -> some View {
        if client.gardes.contains(f.id) {
            Button { client.garder(f.id, false) } label: { Label(tr("Ne plus garder hors connexion"), systemImage: "pin.slash") }
        } else {
            Button { client.garder(f.id, true) } label: { Label(tr("Garder hors connexion"), systemImage: "pin") }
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
        .overlay(alignment: .trailing) {
            MarqueHorsConnexion(sansCopie: client.sansCopie.contains(f.id), garde: client.gardes.contains(f.id))
        }
        .swipeActions(edge: .trailing) { boutonSupprimer(f) }
        .contextMenu { boutonGarder(f); boutonLien(f); boutonSupprimer(f) }
    }
}

/// L'état de la liaison avec le Mac, et sa progression : la synchronisation, le téléchargement
/// des documents pour les lire sans le Mac, ou ce qui est à jour — sur l'accueil et dans les
/// réglages.
struct EtatLiaisonMac: View {
    @ObservedObject private var client = ClientMac.partage
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)
    /// 1.7 — Sur l'accueil, les messages du coffre se replient (Patrick, 16/12/2026 : « Les messages
    /// d'information du coffre doivent être placés dans une section rétractable : ouvrir / fermer ») :
    /// l'état reste en vue (« À jour, 13:47 », une progression), le reste s'ouvre d'un chevron. Un
    /// avertissement replié se signale par son triangle. Les réglages montrent tout.
    var repliable = false
    @AppStorage("okia.accueil.detailsCoffre") private var ouvert = false
    private var montrer: Bool { !repliable || ouvert }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            switch client.etat {
            case .synchro(let fait, let total):
                ligne(Text(tr("Synchronisation : %d sur %d", fait, total)).font(.footnote).foregroundStyle(.secondary))
                ProgressView(value: Double(fait), total: Double(max(total, 1))).tint(orange)
            case .injoignable(let depuis, _):
                ligne(Text(tr("Mac injoignable depuis %@", depuis.formatted(date: .omitted, time: .shortened)))
                    .font(.footnote).foregroundStyle(orange))
                if montrer { horsConnexion }
            case .coffreIndisponible:
                Text(tr("Le coffre du Mac ne se lit pas pour l’instant (le Mac démarre, ou son disque est absent). Les documents déjà reçus restent ici."))
                    .font(.footnote).foregroundStyle(orange)
                if montrer { horsConnexion }
            default:
                if let t = client.telechargement {
                    ligne(Text(tr("Pour lire sans le Mac : %d sur %d documents", t.fait, t.total))
                        .font(.footnote).foregroundStyle(.secondary))
                    ProgressView(value: Double(t.fait), total: Double(max(t.total, 1))).tint(orange)
                } else if client.demande {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text(tr("Demande au Mac…")).font(.footnote).foregroundStyle(.secondary)
                    }
                } else if let d = client.derniereSynchro {
                    ligne(Text(tr("À jour, %@", d.formatted(date: .omitted, time: .shortened)))
                        .font(.footnote).foregroundStyle(.secondary))
                    if montrer { horsConnexion }
                }
            }
            // 1.7 : le Mac du coffre, ou cet appareil, en retard d'une version.
            if montrer || !aUnChevron { VersionDuMacAvertissement() }
        }
        .animation(.default, value: ouvert)
    }

    /// La ligne d'état, avec le chevron qui ouvre ou ferme le reste.
    @ViewBuilder private func ligne(_ texte: some View) -> some View {
        if repliable {
            Button { ouvert.toggle() } label: {
                HStack(spacing: 6) {
                    texte
                    if !ouvert, VersionDuMacAvertissement.aSignaler(client) {
                        Image(systemName: "exclamationmark.triangle").font(.footnote).foregroundStyle(orange)
                    }
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(ouvert ? 0 : -90))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(tr(ouvert ? "Masquer les détails" : "Afficher les détails"))
        } else {
            texte
        }
    }

    /// Une ligne d'état porte le chevron : sans elle, rien ne se replie.
    private var aUnChevron: Bool {
        guard repliable else { return false }
        switch client.etat {
        case .synchro, .injoignable: return true
        case .coffreIndisponible: return false
        default: return client.telechargement != nil || (!client.demande && client.derniereSynchro != nil)
        }
    }

    @ViewBuilder private var horsConnexion: some View {
        if let h = client.horsConnexion, h.total > 0 {
            Text(h.disponibles >= h.total ? tr("Tous les documents se lisent sans le Mac.")
                                          : tr("%d documents sur %d se lisent sans le Mac.", h.disponibles, h.total))
                .font(.footnote).foregroundStyle(.secondary)
            // 1.7 : ce qui se garde d'abord, et ce que l'on ajoute soi-même.
            Text(tr("D’abord les lectures en cours et les derniers fichiers du coffre ; « Garder hors connexion », dans le menu d’un document, en ajoute."))
                .font(.footnote).foregroundStyle(.secondary)
            if !client.gardes.isEmpty {
                Text(tr("%d documents gardés hors connexion.", client.gardes.count))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}
