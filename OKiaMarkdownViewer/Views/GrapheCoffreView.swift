import SwiftUI

/// 1.6 — Le graphe du coffre (`GrapheCoffre`), une vue de l'analyse du coffre : les entités les plus
/// présentes, reliées par leurs documents communs. Toucher un nom ouvre sa fiche.
///
/// Le zoom écarte les nœuds au lieu d'agrandir l'image (Patrick, 30/11/2026 : « On doit pouvoir zoomer
/// dans le diagramme ») : photos et noms gardent leur taille et restent nets, la grappe du milieu
/// s'ouvre ; on se déplace en faisant défiler. Pincer, ou les boutons + et − (Mac, une main).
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
    /// Le zoom retenu, et celui du pincement en cours.
    @State private var echelle: CGFloat = 1
    @State private var pincement: CGFloat = 1
    /// Le point du contenu sous les doigts au début du pincement, et où il était à l'écran.
    @State private var ancre: (contenu: CGPoint, ecran: CGPoint)?
    @State private var position = ScrollPosition()
    @State private var decalage: CGPoint = .zero
    private static let zoomMax: CGFloat = 6

    private struct Cle: Equatable { let revision: Int; let ids: [String]; let nombre: Int }

    var body: some View {
        let retenues = Array(entites.filter { $0.presences.count > 0 }.prefix(nombre))
        let parId = Dictionary(retenues.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        GeometryReader { geo in
            let z = zoom
            let taille = CGSize(width: geo.size.width * z, height: geo.size.height * z)
            ZStack {
                if let g = graphe, !g.noeuds.isEmpty {
                    ScrollView([.horizontal, .vertical]) {
                        dessin(g, parId: parId, taille: taille)
                            .frame(width: taille.width, height: taille.height)
                    }
                    .scrollIndicators(z > 1 ? .automatic : .hidden)
                    .scrollPosition($position)
                    .onScrollGeometryChange(for: CGPoint.self) { $0.contentOffset } action: { _, o in decalage = o }
                    .simultaneousGesture(
                        MagnifyGesture()
                            .onChanged { v in
                                if ancre == nil {
                                    let p = v.startLocation
                                    ancre = (CGPoint(x: (decalage.x + p.x) / echelle, y: (decalage.y + p.y) / echelle), p)
                                }
                                pincement = v.magnification
                                garderAncre(taille: geo.size)
                            }
                            .onEnded { _ in
                                echelle = zoom
                                pincement = 1
                                ancre = nil
                            }
                    )
                } else if !calcul {
                    ContentUnavailableView(tr("Aucun lien"), systemImage: "point.3.connected.trianglepath.dotted",
                                           description: Text(tr("Deux noms se relient quand ils paraissent dans un même document.")))
                }
                if calcul { ProgressView() }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .overlay(alignment: .bottomLeading) { legende(taille: geo.size) }
        }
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

    /// Le zoom affiché : le retenu, multiplié par le pincement en cours.
    private var zoom: CGFloat { min(max(echelle * pincement, 1), Self.zoomMax) }

    /// Le point du contenu qui était sous les doigts y reste.
    private func garderAncre(taille: CGSize) {
        guard let ancre else { return }
        let z = zoom
        let x = ancre.contenu.x * z - ancre.ecran.x, y = ancre.contenu.y * z - ancre.ecran.y
        let maxX = max(taille.width * z - taille.width, 0), maxY = max(taille.height * z - taille.height, 0)
        let cible = CGPoint(x: min(max(x, 0), maxX), y: min(max(y, 0), maxY))
        // Au tour suivant : demandé tout de suite, le défilement était rogné à la taille d'avant le
        // zoom (le contenu agrandi n'était pas encore mis en page) et le point visé dérivait.
        DispatchQueue.main.async { position.scrollTo(point: cible) }
    }

    /// Zoomer d'un cran, autour du centre de ce qu'on voit.
    private func zoomer(_ facteur: CGFloat, taille: CGSize) {
        let avant = echelle
        let apres = min(max(echelle * facteur, 1), Self.zoomMax)
        guard apres != avant else { return }
        let centre = CGPoint(x: (decalage.x + taille.width / 2) / avant, y: (decalage.y + taille.height / 2) / avant)
        echelle = apres
        let x = centre.x * apres - taille.width / 2, y = centre.y * apres - taille.height / 2
        let maxX = max(taille.width * apres - taille.width, 0), maxY = max(taille.height * apres - taille.height, 0)
        let cible = CGPoint(x: min(max(x, 0), maxX), y: min(max(y, 0), maxY))
        DispatchQueue.main.async { position.scrollTo(point: cible) }
    }

    private func legende(taille: CGSize) -> some View {
        HStack(spacing: 10) {
            if let g = graphe {
                Text(tr("%d noms · %d liens", g.noeuds.count, g.liens.count)
                     + (g.isolees > 0 ? " · " + tr("%d sans lien", g.isolees) : ""))
            }
            Menu {
                Picker(tr("Noms"), selection: $nombre) {
                    ForEach([20, 40, 80, 120], id: \.self) { Text(tr("%d noms", $0)).tag($0) }
                }
                if echelle != 1 {
                    Button { echelle = 1; position.scrollTo(point: .zero) } label: {
                        Label(tr("Recentrer"), systemImage: "arrow.down.right.and.arrow.up.left")
                    }
                }
            } label: {
                Image(systemName: "slider.horizontal.3")
            }
            .accessibilityLabel(tr("Noms"))
            Divider().frame(height: 16)
            Button { zoomer(1 / 1.6, taille: taille) } label: { Image(systemName: "minus.magnifyingglass") }
                .disabled(echelle <= 1)
                .accessibilityLabel(tr("Zoom arrière"))
            Button { zoomer(1.6, taille: taille) } label: { Image(systemName: "plus.magnifyingglass") }
                .disabled(echelle >= Self.zoomMax)
                .accessibilityLabel(tr("Zoom avant"))
        }
        .font(.footnote.weight(.semibold))
        .padding(.horizontal, 12).padding(.vertical, 7)
        .glassEffect(.regular, in: .capsule)
        .padding(12)
    }
}
