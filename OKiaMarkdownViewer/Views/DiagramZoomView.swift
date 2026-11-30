import SwiftUI
import WebKit

/// Controls the zoom web view (fit-to-screen, double-tap toggle).
final class ZoomController: ObservableObject {
    weak var scrollView: UIScrollView?
    weak var webView: WKWebView?
    /// Le contenu tiré vers le bas (points) : la vue le suit, puis se ferme au-delà d'un seuil.
    @Published var tirage: CGFloat = 0
    /// Ferme la vue de zoom (le `dismiss` de la vue SwiftUI qui l'affiche).
    var fermer: (() -> Void)?

    /// L'échelle d'ouverture : la page de zoom est mise en page pour tenir à l'échelle 1 (le zoom
    /// lui-même est celui de WebKit, dont le minimum, 0,5, rapetisserait l'objet dans un coin).
    func fitToScreen(animated: Bool = true) {
        guard let sv = scrollView else { return }
        sv.setZoomScale(1, animated: animated)
        sv.setContentOffset(CGPoint(x: -sv.adjustedContentInset.left, y: -sv.adjustedContentInset.top),
                            animated: animated)
    }

    /// Le bouton « Ajuster » : à l'échelle d'ouverture si l'on a zoomé ; sinon, de l'image qui
    /// remplit l'écran à l'image entière, et retour (`okiaZoomMode` dans la page).
    func basculerAjustement() {
        if let sv = scrollView, abs(sv.zoomScale - 1) > 0.02 {
            fitToScreen()
            return
        }
        webView?.evaluateJavaScript("window.okiaZoomMode && okiaZoomMode()")
        fitToScreen(animated: false)
    }

    func zoomIn()  { zoomBy(1.4) }
    func zoomOut() { zoomBy(1 / 1.4) }

    private func zoomBy(_ factor: CGFloat) {
        guard let sv = scrollView else { return }
        let target = min(sv.maximumZoomScale, max(sv.minimumZoomScale, sv.zoomScale * factor))
        sv.setZoomScale(target, animated: true)
    }

    func toggleZoom(at point: CGPoint) {
        guard let sv = scrollView else { return }
        if sv.zoomScale > 1.05 {
            fitToScreen()
        } else {
            let target = min(sv.maximumZoomScale, 3)
            let size = sv.bounds.size
            let w = size.width / target, h = size.height / target
            let rect = CGRect(x: point.x - w / 2, y: point.y - h / 2, width: w, height: h)
            sv.zoom(to: rect, animated: true)
        }
    }
}

/// Full-screen, vector-crisp diagram viewer. The SVG is rendered inside a WKWebView whose
/// scroll view provides native pinch-to-zoom and pan; double-tap toggles fit ↔ zoom.
struct DiagramZoomView: View {
    let diagram: TappedDiagram
    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller = ZoomController()
    @State private var dragOffset: CGFloat = 0

    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(1 - min(Double(decalage) / 400, 0.6))
                .ignoresSafeArea()

            ZoomWebView(bodyHTML: diagram.svg, controller: controller)
                .ignoresSafeArea()
                .offset(y: decalage)

            chrome
        }
        .overlay(alignment: .bottom) { zoomBar }
        .statusBarHidden(true)
        .defersSystemGestures(on: .vertical)
        .onAppear { controller.fermer = { dismiss() } }
    }

    /// Tiré par le bandeau du haut ou par le contenu lui-même (Patrick, 27/11/2026).
    private var decalage: CGFloat { max(dragOffset, controller.tirage) }

    private var zoomBar: some View {
        HStack(spacing: 0) {
            Button { controller.zoomOut() } label: {
                Image(systemName: "minus.magnifyingglass")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 56, height: 44)
            }
            .accessibilityLabel(tr("Dézoomer"))

            Divider().frame(height: 24).overlay(Color.white.opacity(0.25))

            Button { controller.zoomIn() } label: {
                Image(systemName: "plus.magnifyingglass")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 56, height: 44)
            }
            .accessibilityLabel(tr("Zoomer"))
        }
        .tint(orange)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.15)))
        .padding(.bottom, 28)
        .offset(y: decalage)
    }

    private var chrome: some View {
        HStack {
            Button(action: { controller.basculerAjustement() }) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel(tr("Ajuster à l’écran"))

            Spacer()

            if !diagram.title.isEmpty {
                Text(diagram.title)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
            }

            Spacer()

            Button(action: { dismiss() }) {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .bold))
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel(tr("Fermer (accessibilité)"))
        }
        .tint(orange)
        .padding(.horizontal, 16)
        // Assez bas pour sortir du bord haut, où le geste du Centre de notifications prend les
        // touchers sur un vrai écran — les boutons ne répondaient plus sur le Duo replié en paysage.
        .padding(.top, 16)
        // Swipe-down on the top chrome dismisses, without fighting the pan gesture below.
        // En parallèle : le glisser ne doit jamais avaler le toucher d'un bouton.
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture()
                .onChanged { value in
                    if value.translation.height > 0 { dragOffset = value.translation.height }
                }
                .onEnded { value in
                    if value.translation.height > 120 { dismiss() }
                    else { withAnimation(.spring()) { dragOffset = 0 } }
                }
        )
    }
}

/// WKWebView hosting arbitrary centred content (an SVG diagram or an `<img>`)
/// with native scroll-view zoom/pan.
private struct ZoomWebView: UIViewRepresentable {
    let bodyHTML: String
    let controller: ZoomController

    func makeCoordinator() -> Coordinator { Coordinator(controller) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        // Rien à sélectionner dans une vue de zoom : l'interaction de texte de WebKit (et son
        // analyse d'image) ne doit pas disputer les touchers aux boutons.
        config.preferences.isTextInteractionEnabled = false
        let webView = VueSousBoutons(frame: .zero, configuration: config)
        // Le bandeau du haut (Ajuster, titre, Fermer) et la barre de zoom du bas.
        webView.zonesDesBoutons = { b, m in [
            CGRect(x: 0, y: 0, width: b.width, height: m.top + 16 + 44 + 12),
            CGRect(x: b.midX - 80, y: b.height - m.bottom - 28 - 44 - 10, width: 160, height: m.bottom + 28 + 44 + 10),
        ] }
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        // Le zoom reste celui de WebKit (viewport) : remplacer le délégué de son défilement pour
        // choisir la vue zoomée déréglait WebKit, et sur l'appareil réel, après un pincement, les
        // boutons de la vue ne recevaient plus rien (Patrick, Duo). Les boutons agissent sur le
        // même défilement, par setZoomScale.
        webView.scrollView.maximumZoomScale = 6
        webView.scrollView.minimumZoomScale = 0.5
        webView.scrollView.bouncesZoom = true
        // Le fond clair va d'un bord à l'autre : sans cela, la vue gardait les marges de sécurité
        // et le noir de dessous bordait la page en haut et en bas.
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        controller.scrollView = webView.scrollView
        controller.webView = webView

        // Double-tap toggle (added on top of the web content).
        let dbl = UITapGestureRecognizer(target: context.coordinator,
                                         action: #selector(Coordinator.handleDoubleTap(_:)))
        dbl.numberOfTapsRequired = 2
        webView.scrollView.addGestureRecognizer(dbl)

        // Tirer le contenu vers le bas ferme la vue, comme le bandeau du haut (Patrick,
        // 27/11/2026). Un doigt seulement : le pincement reste au zoom. Sur Mac, la souris ne tire
        // rien : le bouton Fermer suffit.
        #if !targetEnvironment(macCatalyst)
        let tirer = UIPanGestureRecognizer(target: context.coordinator,
                                           action: #selector(Coordinator.handleTirage(_:)))
        tirer.maximumNumberOfTouches = 1
        tirer.delegate = context.coordinator
        webView.addGestureRecognizer(tirer)
        #endif

        let baseURL = Bundle.main.url(forResource: "renderer", withExtension: "html", subdirectory: "Web")?
            .deletingLastPathComponent()
        webView.loadHTMLString(Self.wrap(bodyHTML: bodyHTML), baseURL: baseURL)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func wrap(bodyHTML: String) -> String {
        // Les couleurs du lecteur : son thème de lecture, et le jour ou la nuit de l'appareil
        // (style.css suit prefers-color-scheme, que la vue web reçoit de l'app).
        let theme = (UserDefaults.standard.string(forKey: "okia.readerTheme") ?? "okia").filter(\.isLetter)
        let attribut = theme.isEmpty || theme == "okia" ? "" : " data-okia-theme=\"\(theme)\""
        return """
        <!DOCTYPE html><html\(attribut)><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1, minimum-scale=0.5, maximum-scale=6, user-scalable=yes, viewport-fit=cover">
        <link rel="stylesheet" href="style.css">
        <style>
          html,body{margin:0;height:100%;}
          /* Le fond du lecteur, clair le jour, sombre la nuit. */
          body{background:var(--bg);color:var(--fg);display:flex;align-items:safe center;justify-content:safe center;}
          .wrap{min-width:100%;min-height:100%;display:flex;align-items:safe center;justify-content:safe center;
                padding:24px;box-sizing:border-box;}
          /* Un bloc plus haut que l'écran commence sous les boutons du haut et finit au-dessus
             de ceux du zoom : le fond va d'un bord à l'autre, pas le contenu. */
          .wrap{padding:calc(env(safe-area-inset-top) + 64px) max(24px, env(safe-area-inset-right))
                calc(env(safe-area-inset-bottom) + 88px) max(24px, env(safe-area-inset-left));}
          /* Une largeur toujours définie : un SVG à largeur « auto » dans ce cadre souple sortait
             réduit à rien. */
          .wrap > svg{width:100% !important;max-height:none !important;height:auto;display:block;}
          /* Un diagramme garde sa carte claire, comme dans le lecteur : la palette OK-ia est
             dessinée pour un fond clair. */
          .wrap > svg{background:var(--diagram-frame);border-radius:12px;padding:16px;box-sizing:border-box;}
          .wrap img{max-width:100%;max-height:100%;height:auto;display:block;border-radius:8px;}
          /* L'image agrandie n'est qu'à regarder : ni Live Text, ni menu d'image, qui prenaient
             les touchers sur l'appareil réel. Le pincement reste au défilement. */
          img{pointer-events:none;-webkit-touch-callout:none;-webkit-user-select:none;user-select:none;}
          body{-webkit-user-select:none;user-select:none;-webkit-touch-callout:none;}
          /* Un bloc de texte agrandi — chronologie, tableau : en entier, sans retour à la ligne. */
          .okia-zoom-bloc{max-width:none;margin:0;padding:0;font-size:17px;}
          .okia-zoom-bloc pre{white-space:pre;overflow:visible;margin:0;cursor:auto;}
          .okia-zoom-bloc pre::after{content:none;}
          .okia-zoom-bloc table{width:auto;margin:0;cursor:auto;}
          .okia-zoom-bloc .okia-ligne{display:block;}
          /* Écran étroit : la chronologie passe à la ligne, chaque suite alignée après la flèche. */
          .okia-zoom-bloc.okia-replie{font-size:14px;}
          .okia-zoom-bloc.okia-replie pre{white-space:pre-wrap;}
          .okia-zoom-bloc.okia-replie .okia-ligne{padding-left:var(--retrait);text-indent:calc(-1 * var(--retrait));}
          .okia-zoom-bloc.okia-replie .okia-ligne + .okia-ligne{margin-top:.5em;}
        </style></head>
        <body><div class="wrap">\(bodyHTML)</div>
        <script>
          // Un bloc plus large que l'écran (une chronologie aux longues lignes) s'ouvre en entier,
          // réduit à la largeur ; le pincement l'agrandit ensuite. Si la réduction le rendait
          // illisible (iPhone en portrait), une chronologie passe plutôt à la ligne, et un tableau
          // garde une taille lisible et défile. Mesuré au chargement et à chaque rotation : au
          // premier passage, la vue n'a pas encore sa taille.
          (function () {
            var b = document.querySelector('.okia-zoom-bloc');
            if (!b) return;
            var pre = b.querySelector('pre'), code = pre && (pre.querySelector('code') || pre);
            var lignes = false;
            if (code && code.children.length === 0) {
              var texte = code.textContent.replace(/\\n$/, '').split('\\n');
              var fleche = texte[0].indexOf('→');
              pre.style.setProperty('--retrait', (fleche > 0 ? fleche + 2 : 4) + 'ch');
              code.textContent = '';
              texte.forEach(function (l) {
                var s = document.createElement('span');
                s.className = 'okia-ligne';
                s.textContent = l || ' ';
                code.appendChild(s);
              });
              lignes = true;
            }
            // Une chronologie de fornews (frise, déroulé, agenda) se dessine en pourcentages de
            // sa largeur : elle prend tout l'écran, et sa frise défile si l'écran est étroit.
            var fornews = !!b.querySelector('.fornews-frise, .fornews-deroule, .fornews-agenda');
            function ajuster() {
              var dispo = window.innerWidth - 48;
              if (!(dispo > 0)) return;
              if (fornews) {
                // Écran étroit (iPhone en portrait) : la frise, plus large que lui, se réduit pour
                // tenir en entier plutôt que de défiler — tant qu'elle reste lisible.
                b.style.zoom = ''; b.style.width = dispo + 'px';
                var f = b.querySelector('.fornews-frise');
                if (f && f.scrollWidth > f.clientWidth + 1) {
                  var zf = f.clientWidth / f.scrollWidth;
                  if (zf >= 0.55) { b.style.zoom = zf.toFixed(3); b.style.width = (dispo / zf) + 'px'; }
                }
                return;
              }
              b.style.zoom = ''; b.style.width = ''; b.classList.remove('okia-replie');
              var l = b.scrollWidth;
              if (l <= dispo) return;
              var z = dispo / l;
              if (z >= 0.6) { b.style.zoom = z.toFixed(3); return; }
              if (lignes) { b.classList.add('okia-replie'); b.style.width = dispo + 'px'; return; }
              b.style.zoom = '0.6';
            }
            ajuster();
            window.addEventListener('load', ajuster);
            window.addEventListener('resize', ajuster);
          })();
        </script>
        <script>
          // Une image ou un dessin remplit l'écran (Patrick, 30/11/2026 : « il faut zoomer en
          // hauteur et on peut scroller dans l'image ») : plus large que l'écran, il en prend la
          // hauteur et défile de gauche à droite ; plus haut, il en prend la largeur et défile de
          // haut en bas. « Ajuster » bascule vers l'image entière, et retour.
          (function () {
            if (document.querySelector('.okia-zoom-bloc')) return;
            var el = document.querySelector('.wrap > svg, .wrap > img, .wrap img');
            if (!el) return;
            var mode = 'remplir';
            function taille() {
              if (el.tagName.toLowerCase() === 'img') return [el.naturalWidth, el.naturalHeight];
              var vb = el.viewBox && el.viewBox.baseVal;
              if (vb && vb.width > 0 && vb.height > 0) return [vb.width, vb.height];
              return [parseFloat(el.getAttribute('width')), parseFloat(el.getAttribute('height'))];
            }
            function poser() {
              var d = taille();
              if (!(d[0] > 0 && d[1] > 0)) return;
              var cs = getComputedStyle(el.closest('.wrap'));
              // Deux pixels de marge : les arrondis de WebKit faisaient défiler l'autre sens pour rien.
              var W = window.innerWidth - parseFloat(cs.paddingLeft) - parseFloat(cs.paddingRight) - 2;
              var H = window.innerHeight - parseFloat(cs.paddingTop) - parseFloat(cs.paddingBottom) - 2;
              if (!(W > 0 && H > 0)) return;
              var k = mode === 'remplir' ? Math.max(W / d[0], H / d[1]) : Math.min(W / d[0], H / d[1]);
              el.style.setProperty('width', Math.floor(d[0] * k) + 'px', 'important');
              el.style.setProperty('height', Math.floor(d[1] * k) + 'px', 'important');
              el.style.setProperty('max-width', 'none', 'important');
              el.style.setProperty('max-height', 'none', 'important');
              el.style.setProperty('flex', 'none');
            }
            window.okiaZoomMode = function (m) {
              mode = m || (mode === 'remplir' ? 'entier' : 'remplir');
              poser();
              window.scrollTo(0, 0);
              return mode;
            };
            if (el.tagName.toLowerCase() === 'img' && !el.complete) el.addEventListener('load', poser);
            poser();
            window.addEventListener('load', poser);
            window.addEventListener('resize', poser);
            // Les marges de l'écran (encoche, barre du bas : env(safe-area-inset-…)) n'arrivent
            // qu'après le premier passage : la hauteur était prise trop grande, et l'image passait
            // sous la barre du zoom. On recalcule une fois la mise en page posée.
            [50, 250, 800].forEach(function (t) { setTimeout(poser, t); });
          })();
        </script></body></html>
        """
    }

    final class Coordinator: NSObject, UIScrollViewDelegate, UIGestureRecognizerDelegate {
        let controller: ZoomController
        init(_ controller: ZoomController) { self.controller = controller }

        @objc func handleDoubleTap(_ gr: UITapGestureRecognizer) {
            let point = gr.location(in: gr.view)
            controller.toggleZoom(at: point)
        }

        /// Le contenu suit le doigt vers le bas ; lâché assez bas, ou lancé, la vue se ferme.
        @objc func handleTirage(_ gr: UIPanGestureRecognizer) {
            guard let vue = gr.view else { return }
            let dy = max(0, gr.translation(in: vue).y)
            switch gr.state {
            case .began, .changed:
                controller.tirage = dy
            case .ended:
                let vitesse = gr.velocity(in: vue).y
                if dy > 120 || (dy > 40 && vitesse > 900) {
                    controller.fermer?()
                } else {
                    withAnimation(.spring()) { controller.tirage = 0 }
                }
                controller.scrollView?.panGestureRecognizer.isEnabled = true
            default:
                withAnimation(.spring()) { controller.tirage = 0 }
                controller.scrollView?.panGestureRecognizer.isEnabled = true
            }
        }

        /// Le tirage ne commence que vers le bas, le contenu à sa taille d'ouverture (ou plus
        /// petit) et en haut de son défilement : un diagramme agrandi se déplace, un long tableau
        /// défile, comme avant.
        func gestureRecognizerShouldBegin(_ gr: UIGestureRecognizer) -> Bool {
            guard let pan = gr as? UIPanGestureRecognizer, let sv = controller.scrollView else { return true }
            let v = pan.velocity(in: pan.view)
            guard v.y > 0, v.y > abs(v.x) * 1.5 else { return false }
            guard sv.zoomScale <= 1.01 else { return false }
            guard sv.contentOffset.y <= -sv.adjustedContentInset.top + 1 else { return false }
            // Le défilement s'arrête pendant le tirage : le contenu descend d'un seul bloc, sans
            // rebond par-dessus. Il revient à la fin du geste.
            sv.panGestureRecognizer.isEnabled = false
            return true
        }

        func gestureRecognizer(_ gr: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith autre: UIGestureRecognizer) -> Bool { true }
    }
}

// MARK: - Full-screen image viewer

/// An image the user tapped, ready to be shown full-screen.
struct TappedImage: Identifiable, Equatable {
    let id = UUID()
    let src: String
}

/// Full-screen, pinch-to-zoom image viewer. Reuses the same zoom web view as the
/// diagram viewer, wrapping the source in an `<img>` on a dark canvas.
struct ImageZoomView: View {
    let image: TappedImage
    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller = ZoomController()
    @State private var dragOffset: CGFloat = 0

    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(1 - min(Double(decalage) / 400, 0.6))
                .ignoresSafeArea()

            ZoomWebView(bodyHTML: Self.imgTag(image.src), controller: controller)
                .ignoresSafeArea()
                .offset(y: decalage)

            chrome
        }
        .overlay(alignment: .bottom) { zoomBar }
        .statusBarHidden(true)
        .defersSystemGestures(on: .vertical)
        .onAppear { controller.fermer = { dismiss() } }
    }

    /// Tiré par le bandeau du haut ou par le contenu lui-même (Patrick, 27/11/2026).
    private var decalage: CGFloat { max(dragOffset, controller.tirage) }

    private static func imgTag(_ src: String) -> String {
        let escaped = src
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;")
        return "<img src=\"\(escaped)\" alt=\"\">"
    }

    private var zoomBar: some View {
        HStack(spacing: 0) {
            Button { controller.zoomOut() } label: {
                Image(systemName: "minus.magnifyingglass")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 56, height: 44)
            }
            .accessibilityLabel(tr("Dézoomer"))

            Divider().frame(height: 24).overlay(Color.white.opacity(0.25))

            Button { controller.zoomIn() } label: {
                Image(systemName: "plus.magnifyingglass")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 56, height: 44)
            }
            .accessibilityLabel(tr("Zoomer"))
        }
        .tint(orange)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.15)))
        .padding(.bottom, 28)
        .offset(y: decalage)
    }

    private var chrome: some View {
        HStack {
            Button(action: { controller.basculerAjustement() }) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel(tr("Ajuster à l’écran"))

            Spacer()

            Button(action: { dismiss() }) {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .bold))
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel(tr("Fermer (accessibilité)"))
        }
        .tint(orange)
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture()
                .onChanged { value in
                    if value.translation.height > 0 { dragOffset = value.translation.height }
                }
                .onEnded { value in
                    if value.translation.height > 120 { dismiss() }
                    else { withAnimation(.spring()) { dragOffset = 0 } }
                }
        )
    }
}

// MARK: - Carte en plein écran

/// Une carte touchée dans le livre, à ouvrir en plein écran : sa configuration, telle que la page
/// l'a reçue (base64 du JSON).
struct TappedCarte: Identifiable, Equatable {
    let id = UUID()
    let cfg: String
}

/// La carte seule, sur tout l'écran : la même pile que le lecteur (Leaflet + MapLibre), sa
/// navigation à deux doigts, et un bouton pour revenir au livre.
struct CarteZoomView: View {
    let carte: TappedCarte
    @Environment(\.dismiss) private var dismiss
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    var body: some View {
        CarteWebView(cfg: carte.cfg)
            .ignoresSafeArea()
            .overlay(alignment: .topTrailing) {
                Button(action: { dismiss() }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 18, weight: .bold))
                        .padding(12)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .tint(orange)
                .padding(16)
                .padding(.top, 8)
                .accessibilityLabel(tr("Fermer (accessibilité)"))
            }
            .statusBarHidden(true)
            .defersSystemGestures(on: .vertical)
    }
}

/// Une carte seule, dessinée par la pile du lecteur (Leaflet + MapLibre, OpenFreeMap) à partir de
/// sa configuration (base64 du JSON de `parseLeafletBlock`). Le plein écran du lecteur s'en sert,
/// et l'option Analytic (1.4) pour la carte des entités, qui se redessine quand Wikidata situe un
/// lieu de plus et rend le marqueur touché.
struct CarteWebView: UIViewRepresentable {
    let cfg: String
    /// Le lien `[[cible]]` d'un marqueur touché ; nil : les marqueurs n'ouvrent que leur bulle.
    var surMarqueur: ((String) -> Void)? = nil
    /// Laisse la place du bouton Fermer du plein écran, en haut à droite.
    var sousBoutonFermer = true

    func makeCoordinator() -> Coordinator { Coordinator(cfg: cfg) }

    func makeUIView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        controller.addUserScript(WKUserScript(
            source: Localization.shared.scriptLangue,
            injectionTime: .atDocumentStart, forMainFrameOnly: true))
        if surMarqueur != nil { controller.add(context.coordinator, name: "wikiTapped") }
        context.coordinator.surMarqueur = surMarqueur
        let config = WKWebViewConfiguration()
        config.userContentController = controller
        let vue = VueSousBoutons(frame: .zero, configuration: config)
        // Le bouton Fermer, en haut à droite.
        if sousBoutonFermer {
            vue.zonesDesBoutons = { b, m in [
                CGRect(x: b.width - m.right - 90, y: 0, width: m.right + 90, height: m.top + 90),
            ] }
        }
        vue.navigationDelegate = context.coordinator
        vue.scrollView.isScrollEnabled = false
        vue.scrollView.contentInsetAdjustmentBehavior = .never
        vue.isOpaque = false
        if let page = Bundle.main.url(forResource: "renderer", withExtension: "html", subdirectory: "Web")
            ?? Bundle.main.url(forResource: "renderer", withExtension: "html") {
            vue.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        }
        return vue
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        context.coordinator.surMarqueur = surMarqueur
        guard context.coordinator.cfg != cfg else { return }
        context.coordinator.cfg = cfg
        if context.coordinator.chargee { context.coordinator.dessiner(uiView) }
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "wikiTapped")
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var cfg: String
        var chargee = false
        var surMarqueur: ((String) -> Void)?
        init(cfg: String) { self.cfg = cfg }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            chargee = true
            dessiner(webView)
        }

        func dessiner(_ webView: WKWebView) {
            let sur = cfg.filter { $0.isLetter || $0.isNumber || "+/=".contains($0) }
            webView.evaluateJavaScript("window.OKIA && window.OKIA.carteSeule('\(sur)')")
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let corps = message.body as? [String: Any], let cible = corps["target"] as? String else { return }
            surMarqueur?(cible)
        }
    }
}


/// Une vue web plein écran, sous des boutons SwiftUI. Là où sont les boutons, elle ne prend aucun
/// toucher : sur l'appareil réel, les gestes de WebKit (pincement, défilement, carte Leaflet)
/// attrapaient souvent le doigt avant le bouton, et Fermer restait sans effet (Patrick, Duo).
/// Les zones se calculent à chaque toucher, depuis la taille et les marges de sécurité du moment.
final class VueSousBoutons: WKWebView {
    var zonesDesBoutons: (CGRect, UIEdgeInsets) -> [CGRect] = { _, _ in [] }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if zonesDesBoutons(bounds, safeAreaInsets).contains(where: { $0.contains(point) }) { return nil }
        return super.hitTest(point, with: event)
    }
}
