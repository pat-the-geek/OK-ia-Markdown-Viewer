import SwiftUI

/// 1.6 — Le graphe du coffre (`GrapheCoffre`), une vue de l'analyse du coffre : les entités les plus
/// présentes, reliées par leurs documents communs. Toucher un nom ouvre sa fiche.
///
/// **Vivant, sur une toile sans bord**, comme le graphe d'Obsidian (Patrick, 30/11/2026 : « qu'il
/// bouge comme dans Obsidian. Il ne devrait pas être bloqué dans un rectangle mais s'étendre ») :
/// la physique est dans `SimulationGraphe` ; ici, une caméra place le monde à l'écran. Elle suit
/// l'envol à l'ouverture (le graphe entier en vue, sans trop rapetisser), puis on la mène : glisser
/// le fond déplace, pincer zoome autour des doigts, + et − (Mac, une main), « Recentrer ». Un nœud
/// se prend du doigt.
///
/// Le zoom écarte les nœuds plutôt qu'il n'agrandit l'image (Patrick, 30/11/2026) : photos et noms
/// restent nets ; en dézoomant, les photos rapetissent un peu. Un nom qui en recouvrirait un plus
/// présent attend qu'on zoome pour s'afficher.
///
/// La vue ne se recalcule que si les entités ou le genre changent (`Equatable`) : publiée à chaque
/// document lu ou fiche arrivée, l'analyse la faisait redessiner sans cesse (Patrick, 30/11/2026).
struct GrapheCoffreView: View, Equatable {
    /// Change quand les entités changent.
    let revision: Int
    /// Le genre choisi dans le filtre (nil : tous).
    let genre: TypeEntite?
    var ouvrir: (AnalyseCoffre.EntiteCoffre) -> Void
    @ObservedObject private var loc = Localization.shared
    @AppStorage("okia.coffre.graphe.noms") private var nombre = 40
    // Repris de la mémoire de la session (`MemoireGraphe`) : revenu d'une fiche, le graphe est tel
    // qu'on l'a laissé.
    @State private var graphe: GrapheCoffre? = MemoireGraphe.partage.graphe
    @State private var calcul = false
    /// Le graphe vivant, gardé le temps de la session.
    @ObservedObject private var sim = MemoireGraphe.partage.sim
    @Environment(\.accessibilityReduceMotion) private var mouvementReduit

    // La caméra : écran = centre + translation + monde × échelle.
    @State private var echelle: CGFloat = MemoireGraphe.partage.echelle
    @State private var translation: CGSize = MemoireGraphe.partage.translation
    /// Le glissement du fond en cours.
    @State private var glisse: CGSize = .zero
    /// Le pincement en cours, et le point du monde qui reste sous les doigts.
    @State private var pincement: CGFloat = 1
    @State private var ancre: (monde: CGPoint, ecran: CGPoint)?
    /// Tant qu'on n'a pas touché la caméra, elle suit le graphe qui s'étend.
    @State private var suivre = MemoireGraphe.partage.suivre
    private static let zoomMin: CGFloat = 0.2, zoomMax: CGFloat = 5

    /// Le graphe se recalcule si les noms changent, ou quand la vue a enfin sa taille (la première
    /// mesure peut être nulle).
    private struct Cle: Equatable { let ids: [String]; let mesuree: Bool }

    static func == (a: GrapheCoffreView, b: GrapheCoffreView) -> Bool {
        a.revision == b.revision && a.genre == b.genre
    }

    var body: some View {
        let entites = AnalyseCoffre.partage.entites.filter { genre == nil || $0.entite.type == genre }
        let retenues = Array(entites.filter { $0.presences.count > 0 }.prefix(nombre))
        let parId = Dictionary(retenues.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        GeometryReader { geo in
            // En bas, la place de la légende.
            let vue = CGSize(width: geo.size.width, height: max(geo.size.height - 48, 100))
            ZStack {
                if let g = graphe, !g.noeuds.isEmpty, sim.x.count == g.noeuds.count {
                    // Posé, le graphe reste vivant : chaque nom flotte doucement (Patrick, 6/12/2026 :
                    // « il faut aussi laisser vivantes les entités de la partie analytique du
                    // coffre »). Rien ne bouge si l'on a demandé moins de mouvement.
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: mouvementReduit)) { temps in
                        toile(g, parId: parId, vue: vue,
                              t: mouvementReduit ? nil : temps.date.timeIntervalSinceReferenceDate)
                    }
                } else if !calcul && graphe != nil {
                    ContentUnavailableView(tr("Aucun lien"), systemImage: "point.3.connected.trianglepath.dotted",
                                           description: Text(tr("Deux noms se relient quand ils paraissent dans un même document.")))
                }
                if calcul { ProgressView() }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .overlay(alignment: .bottomLeading) { legende(vue: vue) }
            .task(id: Cle(ids: retenues.map(\.id), mesuree: geo.size.width > 100 && geo.size.height > 100)) {
                guard geo.size.width > 100, geo.size.height > 100 else { return }
                // Revenu d'une fiche (Patrick, 1/12/2026 : « si je choisis une entité pour
                // l'afficher et que je reviens sur le graphe, le graphe se recalcule et je perds
                // l'affichage que j'avais avant ») : les mêmes noms, le même graphe, rien ne bouge.
                let ids = retenues.map(\.id)
                let memoire = MemoireGraphe.partage
                if memoire.ids == ids, let g = memoire.graphe, sim.x.count == g.noeuds.count {
                    if graphe == nil { graphe = g }
                    return
                }
                calcul = graphe == nil
                let entrees = retenues.map {
                    GrapheCoffre.Entree(id: $0.id, nom: $0.entite.nom, documents: Set($0.presences.map(\.document)))
                }
                let l = Double(vue.width), h = Double(vue.height)
                let g = await Task.detached(priority: .userInitiated) {
                    GrapheCoffre.construire(entrees, largeur: l, hauteur: h)
                }.value
                guard !Task.isCancelled else { return }
                graphe = g
                memoire.ids = ids
                memoire.graphe = g
                sim.charger(g, entree: !mouvementReduit)
                suivre = true
                echelle = 1; translation = .zero
                calcul = false
            }
            .onDisappear {
                let m = MemoireGraphe.partage
                m.echelle = echelle; m.translation = translation; m.suivre = suivre
            }
        }
    }

    // MARK: - La caméra

    /// La caméra du moment : celle qui suit le graphe, ou celle qu'on mène (pincement et glissement
    /// en cours compris).
    private func camera(vue: CGSize) -> (s: CGFloat, t: CGSize) {
        if suivre { return cadrage(vue: vue) }
        let s = min(max(echelle * pincement, Self.zoomMin), Self.zoomMax)
        if let ancre {
            let c = CGPoint(x: vue.width / 2, y: vue.height / 2)
            return (s, CGSize(width: ancre.ecran.x - c.x - ancre.monde.x * s,
                              height: ancre.ecran.y - c.y - ancre.monde.y * s))
        }
        return (s, CGSize(width: translation.width + glisse.width, height: translation.height + glisse.height))
    }

    /// Le graphe entier en vue, centré, sans l'agrandir ni trop le rapetisser : au-delà, il s'étend
    /// hors de l'écran et l'on s'y promène.
    private func cadrage(vue: CGSize) -> (s: CGFloat, t: CGSize) {
        guard let r = sim.emprise(), r.width > 0, r.height > 0 else { return (1, .zero) }
        let s = min(max(min((vue.width - 24) / r.width, (vue.height - 24) / r.height), 0.55), 1)
        return (s, CGSize(width: -r.midX * s, height: -r.midY * s))
    }

    /// La caméra devient la nôtre : on fige celle qui suivait.
    private func prendreLaMain(vue: CGSize) {
        guard suivre else { return }
        let c = cadrage(vue: vue)
        echelle = c.s; translation = c.t
        suivre = false
    }

    private func versEcran(_ x: Double, _ y: Double, _ cam: (s: CGFloat, t: CGSize), vue: CGSize) -> CGPoint {
        CGPoint(x: vue.width / 2 + cam.t.width + x * cam.s, y: vue.height / 2 + cam.t.height + y * cam.s)
    }

    private func versMonde(_ p: CGPoint, _ cam: (s: CGFloat, t: CGSize), vue: CGSize) -> CGPoint {
        CGPoint(x: (p.x - vue.width / 2 - cam.t.width) / cam.s, y: (p.y - vue.height / 2 - cam.t.height) / cam.s)
    }

    // MARK: - Le dessin

    /// Le fond (qui se glisse et se pince), les liens d'un trait, les nœuds par-dessus.
    private func toile(_ g: GrapheCoffre, parId: [String: AnalyseCoffre.EntiteCoffre], vue: CGSize,
                       t: TimeInterval?) -> some View {
        let cam = camera(vue: vue)
        let px = sim.x, py = sim.y
        let tenuMaintenant = sim.tenu
        func point(_ i: Int) -> CGPoint {
            let p = versEcran(px[i], py[i], cam, vue: vue)
            guard let t, i != tenuMaintenant else { return p }
            let f = Self.flottement(g.noeuds[i].id, t)
            return CGPoint(x: p.x + f.width, y: p.y + f.height)
        }
        // Dézoomé, les photos rapetissent un peu ; zoomé, elles gardent leur taille.
        let taille = min(1, max(0.5, cam.s))
        let maxCommuns = Double(g.liens.map(\.communs).max() ?? 1)
        let nomsVisibles = nomsSansConflit(g, points: g.noeuds.indices.map(point), taille: taille)
        let tenu = sim.tenu
        return ZStack(alignment: .topLeading) {
            // Le fond : glisser déplace la toile.
            Color.clear
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 2)
                        .onChanged { v in prendreLaMain(vue: vue); glisse = v.translation }
                        .onEnded { v in
                            translation.width += v.translation.width
                            translation.height += v.translation.height
                            glisse = .zero
                        }
                )
            Canvas { ctx, _ in
                for l in g.liens {
                    var chemin = Path()
                    chemin.move(to: point(l.a))
                    chemin.addLine(to: point(l.b))
                    let force = Double(l.communs) / maxCommuns
                    if let tenu, l.a == tenu || l.b == tenu {
                        // Les liens du nœud tenu, soulignés : on voit qui suit.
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
            .allowsHitTesting(false)
            ForEach(Array(g.noeuds.enumerated()), id: \.element.id) { i, n in
                if let e = parId[n.id] {
                    Button { ouvrir(e) } label: {
                        VStack(spacing: 3) {
                            VignetteEntite(entite: e.entite, taille: n.diametre * taille)
                                .overlay(Circle().strokeBorder(e.entite.type.couleur, lineWidth: 2))
                                .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
                            Text(e.entite.nom)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .fixedSize()
                                .padding(.horizontal, 4)
                                .background(.background.opacity(0.8), in: Capsule())
                                .opacity(nomsVisibles.contains(n.id) || tenu == i ? 1 : 0)
                        }
                        // Le centre de la photo sur le point du nœud, le nom en dessous.
                        .offset(y: 8)
                    }
                    .buttonStyle(.plain)
                    .scaleEffect(tenu == i ? 1.15 : 1)
                    .position(point(i))
                    // Prendre un nœud du doigt : le réseau suit.
                    .highPriorityGesture(
                        DragGesture(minimumDistance: 4, coordinateSpace: .named("graphe"))
                            .onChanged { v in
                                prendreLaMain(vue: vue)
                                sim.tenir(i, en: versMonde(v.location, camera(vue: vue), vue: vue))
                            }
                            .onEnded { _ in sim.lacher() }
                    )
                    .accessibilityLabel(e.entite.nom)
                    .accessibilityHint(tr("%d documents", e.presences.count))
                }
            }
        }
        .frame(width: vue.width, height: vue.height)
        .coordinateSpace(.named("graphe"))
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { v in
                    prendreLaMain(vue: vue)
                    if ancre == nil {
                        ancre = (versMonde(v.startLocation, camera(vue: vue), vue: vue), v.startLocation)
                    }
                    pincement = v.magnification
                }
                .onEnded { _ in
                    let c = camera(vue: vue)
                    echelle = c.s; translation = c.t
                    pincement = 1
                    ancre = nil
                }
        )
    }

    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    /// Le flottement d'un nom, en points d'écran : une ellipse de deux ou trois points parcourue en
    /// sept à onze secondes, d'une phase propre au nom (toujours la même), comme dans le diagramme
    /// des entités d'un document (`entites-graphe.js`).
    private static func flottement(_ id: String, _ t: TimeInterval) -> CGSize {
        var h: UInt32 = 0
        for u in id.unicodeScalars { h = h &* 31 &+ u.value }
        let ax = 2 + Double(h % 7) / 6, ay = 1.6 + Double((h >> 3) % 7) / 6
        let w = 2 * Double.pi / (7 + Double(h % 41) / 10), ph = Double(h % 628) / 100
        return CGSize(width: ax * sin(t * w + ph), height: ay * cos(t * w * 0.83 + ph * 1.7))
    }

    /// Les noms qui s'affichent : du plus présent au moins présent, un nom ne s'affiche que s'il ne
    /// recouvre ni un nom déjà placé ni la photo d'un autre nœud.
    private func nomsSansConflit(_ g: GrapheCoffre, points: [CGPoint], taille: CGFloat) -> Set<String> {
        let ordre = g.noeuds.indices.sorted { g.noeuds[$0].poids > g.noeuds[$1].poids }
        let cercles = g.noeuds.indices.map { i -> CGRect in
            let r = g.noeuds[i].diametre * taille / 2
            return CGRect(x: points[i].x - r, y: points[i].y - r, width: 2 * r, height: 2 * r)
        }
        var places: [CGRect] = []
        var visibles = Set<String>()
        for i in ordre {
            let n = g.noeuds[i]
            let r = CGRect(x: points[i].x - n.largeurNom / 2, y: points[i].y + n.diametre * taille / 2 + 2,
                           width: n.largeurNom, height: 15).insetBy(dx: 1, dy: 1)
            if places.contains(where: { $0.intersects(r) }) { continue }
            if cercles.indices.contains(where: { $0 != i && cercles[$0].intersects(r) }) { continue }
            places.append(r)
            visibles.insert(n.id)
        }
        return visibles
    }

    /// Zoomer d'un cran, autour du centre de l'écran.
    private func zoomer(_ facteur: CGFloat, vue: CGSize) {
        prendreLaMain(vue: vue)
        let apres = min(max(echelle * facteur, Self.zoomMin), Self.zoomMax)
        let k = apres / echelle
        echelle = apres
        translation = CGSize(width: translation.width * k, height: translation.height * k)
    }

    private func legende(vue: CGSize) -> some View {
        HStack(spacing: 10) {
            if let g = graphe {
                Text(tr("%d noms · %d liens", g.noeuds.count, g.liens.count)
                     + (g.isolees > 0 ? " · " + tr("%d sans lien", g.isolees) : ""))
            }
            Menu {
                Picker(tr("Noms"), selection: $nombre) {
                    ForEach([20, 40, 80, 120], id: \.self) { Text(tr("%d noms", $0)).tag($0) }
                }
            } label: {
                Image(systemName: "slider.horizontal.3")
            }
            .accessibilityLabel(tr("Noms"))
            Divider().frame(height: 16)
            Button { zoomer(1 / 1.5, vue: vue) } label: { Image(systemName: "minus.magnifyingglass") }
                .disabled(!suivre && echelle <= Self.zoomMin)
                .accessibilityLabel(tr("Zoom arrière"))
            Button { zoomer(1.5, vue: vue) } label: { Image(systemName: "plus.magnifyingglass") }
                .disabled(!suivre && echelle >= Self.zoomMax)
                .accessibilityLabel(tr("Zoom avant"))
            // Tout le graphe en vue, et la caméra le suit de nouveau.
            Button { withAnimation(.easeInOut(duration: 0.35)) { suivre = true } } label: {
                Image(systemName: "scope")
            }
            .disabled(suivre)
            .accessibilityLabel(tr("Recentrer"))
        }
        .font(.footnote.weight(.semibold))
        .padding(.horizontal, 12).padding(.vertical, 7)
        .glassEffect(.regular, in: .capsule)
        .padding(12)
    }
}

/// 1.6 — Le graphe du coffre gardé le temps de la session : la simulation (positions comprises), le
/// graphe, ses noms et la caméra. Revenu d'une fiche d'entité, on retrouve le graphe tel qu'on l'a
/// laissé ; il ne se refait que si les noms changent (analyse, genre, nombre de noms).
@MainActor
final class MemoireGraphe {
    static let partage = MemoireGraphe()
    let sim = SimulationGraphe()
    var ids: [String] = []
    var graphe: GrapheCoffre?
    var echelle: CGFloat = 1
    var translation: CGSize = .zero
    var suivre = true
}
