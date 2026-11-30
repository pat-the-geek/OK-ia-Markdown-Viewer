import SwiftUI

/// 1.6 — Le graphe du coffre (`GrapheCoffre`), une vue de l'analyse du coffre : les entités les plus
/// présentes, reliées par leurs documents communs. Pincer pour zoomer, glisser pour se déplacer ;
/// toucher un nom ouvre sa fiche.
struct GrapheCoffreView: View {
    /// Les entités retenues (le genre choisi), les plus présentes d'abord.
    let entites: [AnalyseCoffre.EntiteCoffre]
    /// Change quand les entités changent : le graphe se recalcule.
    let revision: Int
    var ouvrir: (AnalyseCoffre.EntiteCoffre) -> Void
    @ObservedObject private var loc = Localization.shared
    @AppStorage("okia.coffre.graphe.noms") private var nombre = 40
    @State private var graphe: GrapheCoffre?
    @State private var calcul = false
    @State private var echelle: CGFloat = 1
    @State private var echelleGeste: CGFloat = 1
    @State private var decalage: CGSize = .zero
    @State private var decalageGeste: CGSize = .zero

    private struct Cle: Equatable { let revision: Int; let ids: [String]; let nombre: Int }

    var body: some View {
        let retenues = Array(entites.filter { $0.presences.count > 0 }.prefix(nombre))
        let parId = Dictionary(retenues.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        GeometryReader { geo in
            ZStack {
                if let g = graphe, !g.noeuds.isEmpty {
                    dessin(g, parId: parId, taille: geo.size)
                        .scaleEffect(echelle * echelleGeste)
                        .offset(x: decalage.width + decalageGeste.width, y: decalage.height + decalageGeste.height)
                } else if !calcul {
                    ContentUnavailableView(tr("Aucun lien"), systemImage: "point.3.connected.trianglepath.dotted",
                                           description: Text(tr("Deux noms se relient quand ils paraissent dans un même document.")))
                }
                if calcul { ProgressView() }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(
                SimultaneousGesture(
                    MagnifyGesture()
                        .onChanged { echelleGeste = $0.magnification }
                        .onEnded { v in
                            echelle = min(max(echelle * v.magnification, 0.5), 4)
                            echelleGeste = 1
                        },
                    DragGesture(minimumDistance: 4)
                        .onChanged { decalageGeste = $0.translation }
                        .onEnded { v in
                            decalage.width += v.translation.width
                            decalage.height += v.translation.height
                            decalageGeste = .zero
                        }
                )
            )
            .clipped()
        }
        .overlay(alignment: .bottomLeading) { legende }
        .task(id: Cle(revision: revision, ids: retenues.map(\.id), nombre: nombre)) {
            calcul = true
            let entrees = retenues.map { GrapheCoffre.Entree(id: $0.id, documents: Set($0.presences.map(\.document))) }
            let g = await Task.detached(priority: .userInitiated) { GrapheCoffre.construire(entrees) }.value
            guard !Task.isCancelled else { return }
            graphe = g
            calcul = false
        }
    }

    /// Les liens dessinés d'un trait, les nœuds par-dessus, chacun un bouton.
    private func dessin(_ g: GrapheCoffre, parId: [String: AnalyseCoffre.EntiteCoffre], taille: CGSize) -> some View {
        let marge: CGFloat = 48
        let w = max(taille.width - 2 * marge, 10), h = max(taille.height - 2 * marge, 10)
        func point(_ n: GrapheCoffre.Noeud) -> CGPoint { CGPoint(x: marge + n.x * w, y: marge + n.y * h) }
        let maxPoids = Double(g.noeuds.map(\.poids).max() ?? 1)
        let maxCommuns = Double(g.liens.map(\.communs).max() ?? 1)
        return ZStack {
            Canvas { ctx, _ in
                for l in g.liens {
                    var chemin = Path()
                    chemin.move(to: point(g.noeuds[l.a]))
                    chemin.addLine(to: point(g.noeuds[l.b]))
                    let force = Double(l.communs) / maxCommuns
                    ctx.stroke(chemin, with: .color(.secondary.opacity(0.18 + 0.45 * force)),
                               lineWidth: 0.6 + 4.4 * force)
                }
            }
            ForEach(g.noeuds) { n in
                if let e = parId[n.id] {
                    let diametre = 22 + 34 * sqrt(Double(n.poids) / maxPoids)
                    Button { ouvrir(e) } label: {
                        VStack(spacing: 3) {
                            VignetteEntite(entite: e.entite, taille: diametre)
                                .overlay(Circle().strokeBorder(e.entite.type.couleur, lineWidth: 2))
                                .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
                            Text(e.entite.nom)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .fixedSize()
                                .padding(.horizontal, 4)
                                .background(.background.opacity(0.75), in: Capsule())
                        }
                    }
                    .buttonStyle(.plain)
                    .position(point(n))
                    .accessibilityLabel(e.entite.nom)
                    .accessibilityHint(tr("%d documents", e.presences.count))
                }
            }
        }
    }

    private var legende: some View {
        HStack(spacing: 10) {
            if let g = graphe {
                Text(tr("%d noms · %d liens", g.noeuds.count, g.liens.count)
                     + (g.isolees > 0 ? " · " + tr("%d sans lien", g.isolees) : ""))
            }
            Menu {
                Picker(tr("Noms"), selection: $nombre) {
                    ForEach([20, 40, 80, 120], id: \.self) { Text(tr("%d noms", $0)).tag($0) }
                }
                if echelle != 1 || decalage != .zero {
                    Button { withAnimation { echelle = 1; decalage = .zero } } label: {
                        Label(tr("Recentrer"), systemImage: "arrow.down.right.and.arrow.up.left")
                    }
                }
            } label: {
                Image(systemName: "slider.horizontal.3")
            }
            .accessibilityLabel(tr("Noms"))
        }
        .font(.footnote.weight(.semibold))
        .padding(.horizontal, 12).padding(.vertical, 7)
        .glassEffect(.regular, in: .capsule)
        .padding(12)
    }
}
