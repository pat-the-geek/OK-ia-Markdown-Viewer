import SwiftUI

/// 1.7 — L'option Analytic proposée au bon moment (Patrick, 11/12/2026 : « suggérer plus souvent
/// d'acheter l'option Analytic »), sans insister : un bandeau discret en haut du lecteur, sur un
/// document qui cite beaucoup de personnes, de lieux et d'organisations — ce que l'option montre.
///
/// - Au plus une fois par semaine, et jamais tant que les achats ne sont pas lus.
/// - Les noms sont comptés sur l'appareil (`SectionEntites.detecter`, comme la liste des entités
///   de l'éditeur) ; rien ne part.
/// - « Découvrir » ouvre la présentation de l'option ; la croix le referme pour la semaine.
struct BandeauAnalytic: View {
    let texte: String

    @EnvironmentObject private var store: DocumentStore
    @ObservedObject private var achat = AchatAnalytic.partage
    /// Quand le bandeau s'est montré pour la dernière fois (secondes depuis 1970).
    @AppStorage("okia.analytic.bandeau.montreLe") private var montreLe: Double = 0
    @State private var noms = 0

    static let semaine: TimeInterval = 7 * 24 * 3600
    /// Assez de noms pour que l'option ait quelque chose à montrer.
    static let seuil = 8
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    private var permis: Bool {
        !achat.acces && achat.accesConnu && Date().timeIntervalSince1970 - montreLe > Self.semaine
            && texte.count > 800
    }

    var body: some View {
        Group {
            if noms >= Self.seuil, !achat.acces {
                HStack(spacing: 10) {
                    Image(systemName: "sparkle.magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(orange)
                    Text(tr("Ce document cite %d personnes, lieux et organisations. L’option Analytic les montre, sur une carte et avec leurs fiches.", noms))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Spacer(minLength: 8)
                    Button(tr("Découvrir")) { store.avecOption {} }
                        .font(.caption.weight(.medium))
                        .buttonStyle(.plain)
                        .foregroundStyle(orange)
                    Button {
                        noms = 0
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
            } else {
                // Une vue vide ne lance pas sa tâche : un support invisible, sans hauteur.
                Color.clear.frame(height: 0)
            }
        }
        .task(id: texte.count) {
            noms = 0
            guard permis else { return }
            let extrait = String(texte.prefix(8_000))
            let n = await SectionEntites.detecter(extrait)
                .filter { [.person, .org, .gpe, .loc].contains($0.type) }.count
            guard !Task.isCancelled, n >= Self.seuil, permis else { return }
            noms = n
            // Montré : pas avant une semaine sur un autre document.
            montreLe = Date().timeIntervalSince1970
        }
    }
}
