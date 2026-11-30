import SwiftUI

/// 1.6 — L'accueil d'un appareil client (PLAN-FOURNISSEUR-CLIENT.md, étape 6) : à la place du
/// coffre de l'appareil, celui du Mac relié — ses documents du plus récent au plus ancien, avec les
/// aperçus et vignettes reçus, et l'état de la liaison (« Mac injoignable depuis … »). Rien ne se
/// lit sur le disque : la liste vient de la base, que le Mac remplit (`ClientMac`).
struct CoffreDuMacSection: View {
    @ObservedObject private var client = ClientMac.partage
    @ObservedObject private var recherche = RechercheCoffre.partage
    @EnvironmentObject private var store: DocumentStore
    @Environment(\.accueilEnGrille) private var enGrille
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
                Text(etatTexte ?? tr("Synchronisation…")).foregroundStyle(.secondary).ligneAccueil()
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
                        Text(tr("Les autres documents du Mac se trouvent par la recherche."))
                            .font(enGrille ? .footnote : nil)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    /// « Coffre de iMac » et l'état de la liaison.
    private var entete: some View {
        HStack(spacing: 8) {
            Image(systemName: "desktopcomputer").foregroundStyle(orange)
            Text(tr("Coffre de %@", client.lien?.nomMac ?? "Mac")).foregroundStyle(.secondary)
            if let t = etatTexte {
                Text("· " + t).foregroundStyle(estInjoignable ? orange : .secondary)
            }
        }
        .enTeteAccueil()
    }

    private var estInjoignable: Bool {
        if case .injoignable = client.etat { return true }
        return false
    }

    private var etatTexte: String? {
        switch client.etat {
        case .injoignable(let depuis, _):
            return tr("Mac injoignable depuis %@", depuis.formatted(date: .omitted, time: .shortened))
        case .synchro(let fait, let total):
            return tr("Synchronisation… %d sur %d", fait, total)
        default:
            return nil
        }
    }

    private var groupes: [GroupeDate<RechercheCoffre.Fiche>] {
        let fiches = recherche.documents.values.sorted { $0.modifie > $1.modifie }.prefix(plafond)
        return DecoupageParDate.grouper(Array(fiches), date: \.modifie)
    }

    private func carte(_ f: RechercheCoffre.Fiche) -> some View {
        CarteDocument(nom: f.titre, mention: DecoupageParDate.mention(pour: f.modifie), apercuID: f.id,
                      action: { store.ouvrirTrouve(f.id) }) {
            EmptyView()
        }
    }

    private func ligne(_ f: RechercheCoffre.Fiche) -> some View {
        Button { store.ouvrirTrouve(f.id) } label: {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.titre).foregroundStyle(.primary).lineLimit(1)
                    Text(DecoupageParDate.mention(pour: f.modifie)).font(.caption).foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "doc.text").foregroundStyle(orange)
            }
        }
        .tint(.primary)
    }
}
