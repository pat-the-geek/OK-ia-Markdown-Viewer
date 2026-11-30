import SwiftUI

/// 1.6 — Le graphe du coffre (`GrapheCoffre`), une vue de l'analyse du coffre : les entités les plus
/// présentes, reliées par leurs documents communs. Toucher un nom ouvre sa fiche.
///
/// Le zoom écarte les nœuds au lieu d'agrandir l'image (Patrick, 30/11/2026 : « On doit pouvoir zoomer
/// dans le diagramme ») : photos et noms gardent leur taille et restent nets, la grappe du milieu
/// s'ouvre ; on se déplace en faisant défiler. Pincer, ou les boutons + et − (Mac, une main). Un nom
/// qui en recouvrirait un plus présent attend qu'on zoome pour s'afficher.
///
/// La vue ne se redessine que si les entités ou le genre changent (`Equatable`) : publiée à chaque
/// document lu ou fiche arrivée, l'analyse la faisait redessiner sans cesse, et l'interface collait
/// pendant le chargement (Patrick, 30/11/2026). La disposition ne se refait que si les noms changent.
struct GrapheCoffreView: View, Equatable {
    /// Change quand les entités changent.
    let revision: Int
    /// Le genre choisi dans le filtre (nil : tous).
    let genre: TypeEntite?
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
    /// Le graphe vivant : les nœuds jaillissent, se prennent du doigt, se posent.
    @StateObject private var sim = SimulationGraphe()
    @Environment(\.accessibilityReduceMotion) private var mouvementReduit
    private static let zoomMax: CGFloat = 6

    static func == (a: GrapheCoffreView, b: GrapheCoffreView) -> Bool {
        a.revision == b.revision && a.genre == b.genre
    }

    /// La disposition se refait si les noms, leur nombre ou la taille du cadre changent.
    private struct Cle: Equatable { let ids: [String]; let largeur: Int; let hauteur: Int }

    var body: some View {
        let entites = AnalyseCoffre.partage.entites.filter { genre == nil || $0.entite.type == genre }
        let retenues = Array(entites.filter { $0.presences.count > 0 }.prefix(nombre))
        let parId = Dictionary(retenues.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        GeometryReader { geo in
            let z = zoom
            let taille = CGSize(width: geo.size.width * z, height: geo.size.height * z)
            ZStack {
                if let g = graphe, !g.noeuds.isEmpty {
                    ScrollView([.horizontal, .vertical]) {
                        dessin(g, parId: parId, zoom: z)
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
            .task(id: Cle(ids: retenues.map(\.id), largeur: Int(geo.size.width / 20), hauteur: Int(geo.size.height / 20))) {
                guard geo.size.width > 100, geo.size.height > 100 else { return }
                calcul = graphe == nil
                let entrees = retenues.map {
                    GrapheCoffre.Entree(id: $0.id, nom: $0.entite.nom, documents: Set($0.presences.map(\.document)))
                }
                // En bas, la place de la légende.
                let l = Double(geo.size.width), h = Double(geo.size.height) - 48
                let g = await Task.detached(priority: .userInitiated) {
                    GrapheCoffre.construire(entrees, largeur: l, hauteur: h)
                }.value
                guard !Task.isCancelled else { return }
                graphe = g
                sim.charger(g, cadre: CGSize(width: l, height: h), entree: !mouvementReduit)
                calcul = false
            }
        }
    }

    /// Les liens dessinés d'un trait, les nœuds par-dessus, chacun un bouton. Positions en points au
    /// zoom 1, multipliées par le zoom : les nœuds s'écartent, leur taille ne change pas.
    private func dessin(_ g: GrapheCoffre, parId: [String: AnalyseCoffre.EntiteCoffre], zoom z: CGFloat) -> some View {
        // Les positions vivantes de la simulation (la disposition, tant qu'elle n'est pas chargée).
        let vivant = sim.x.count == g.noeuds.count
        let px = vivant ? sim.x : g.noeuds.map(\.x)
        let py = vivant ? sim.y : g.noeuds.map(\.y)
        func point(_ i: Int) -> CGPoint { CGPoint(x: px[i] * z, y: py[i] * z) }
        let maxCommuns = Double(g.liens.map(\.communs).max() ?? 1)
        let nomsVisibles = nomsSansConflit(g, px: px, py: py, zoom: z)
        let tenu = sim.tenu
        return ZStack {
            Canvas { ctx, _ in
                for l in g.liens {
                    var chemin = Path()
                    chemin.move(to: point(l.a))
                    chemin.addLine(to: point(l.b))
                    let force = Double(l.communs) / maxCommuns
                    // Les liens du nœud tenu, soulignés : on voit qui suit.
                    if let tenu, l.a == tenu || l.b == tenu {
                        ctx.stroke(chemin, with: .color(orange.opacity(0.85)), lineWidth: 1.5 + 3 * force)
                    } else if g.noeuds[l.a].groupe != g.noeuds[l.b].groupe {
                        // D'une grappe à l'autre : un trait léger, qui ne brouille pas les grappes.
                        ctx.stroke(chemin, with: .color(.secondary.opacity(0.13)), lineWidth: 0.7)
                    } else {
                        ctx.stroke(chemin, with: .color(.secondary.opacity(0.22 + 0.45 * force)),
                                   lineWidth: 0.8 + 4 * force)
                    }
                }
            }
            ForEach(Array(g.noeuds.enumerated()), id: \.element.id) { i, n in
                if let e = parId[n.id] {
                    Button { ouvrir(e) } label: {
                        VStack(spacing: 3) {
                            VignetteEntite(entite: e.entite, taille: n.diametre)
                                .overlay(Circle().strokeBorder(e.entite.type.couleur, lineWidth: 2))
                                .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
                            Text(e.entite.nom)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .fixedSize()
                                .padding(.horizontal, 4)
                                .background(.background.opacity(0.8), in: Capsule())
                                .opacity(nomsVisibles.contains(n.id) ? 1 : 0)
                        }
                        // Le centre de la photo sur le point du nœud, le nom en dessous.
                        .offset(y: 8)
                    }
                    .buttonStyle(.plain)
                    .scaleEffect(tenu == i ? 1.15 : 1)
                    .position(point(i))
                    // Prendre un nœud du doigt (ailleurs, le doigt fait défiler).
                    .highPriorityGesture(
                        DragGesture(minimumDistance: 6, coordinateSpace: .named("graphe"))
                            .onChanged { v in sim.tenir(i, en: CGPoint(x: v.location.x / z, y: v.location.y / z)) }
                            .onEnded { _ in sim.lacher() }
                    )
                    .accessibilityLabel(e.entite.nom)
                    .accessibilityHint(tr("%d documents", e.presences.count))
                }
            }
        }
        .coordinateSpace(.named("graphe"))
    }

    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    /// Les noms qui s'affichent à ce zoom : du plus présent au moins présent, un nom ne s'affiche
    /// que s'il ne recouvre ni un nom déjà placé ni la photo d'un autre nœud.
    private func nomsSansConflit(_ g: GrapheCoffre, px: [Double], py: [Double], zoom z: CGFloat) -> Set<String> {
        let ordre = g.noeuds.indices.sorted { g.noeuds[$0].poids > g.noeuds[$1].poids }
        func cercle(_ i: Int) -> CGRect {
            let r = g.noeuds[i].diametre / 2
            return CGRect(x: px[i] * z - r, y: py[i] * z - r, width: 2 * r, height: 2 * r)
        }
        func nom(_ i: Int) -> CGRect {
            let n = g.noeuds[i]
            return CGRect(x: px[i] * z - n.largeurNom / 2, y: py[i] * z + n.diametre / 2 + 2, width: n.largeurNom, height: 15)
        }
        let cercles = g.noeuds.indices.map(cercle)
        var places: [CGRect] = []
        var visibles = Set<String>()
        for i in ordre {
            let n = g.noeuds[i]
            let r = nom(i).insetBy(dx: 1, dy: 1)
            if places.contains(where: { $0.intersects(r) }) { continue }
            if cercles.indices.contains(where: { $0 != i && cercles[$0].intersects(r) }) { continue }
            places.append(r)
            visibles.insert(n.id)
        }
        return visibles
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
