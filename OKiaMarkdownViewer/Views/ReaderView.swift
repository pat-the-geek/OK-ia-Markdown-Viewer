import SwiftUI
import WebKit
import StoreKit
import NaturalLanguage
#if canImport(FoundationModels)
import FoundationModels   // Apple Intelligence on-device model (iOS 26 / macOS 26+)
#endif

/// Displays a rendered Markdown document with a title bar (TOC, search, share, open),
/// an in-document search bar, and the full-screen diagram zoom overlay.
struct ReaderView: View {
    let document: MarkdownDocument
    var onOpen: () -> Void
    var onHome: () -> Void

    @EnvironmentObject private var store: DocumentStore

    @StateObject private var web = ReaderWebController()
    @State private var tapped: TappedDiagram?
    @State private var tappedImage: TappedImage?
    @State private var presenting = false
    @State private var title: String = ""

    @State private var showTOC = false
    @State private var isSearching = false
    @State private var searchText = ""
    @State private var sharePayload: SharePayload?
    /// 1.6 : « Envoyer à un assistant », ce document seul.
    @State private var dossierAssistant: DemandeDossier?
    /// « Enregistrer dans le coffre » : le chemin de la copie, pour le dire.
    @State private var enregistreDansCoffre: String?
    /// 1.7 : le document ouvert dans l'éditeur.
    @State private var edition: MarkdownDocument?
    /// Les menus du Mac de l'éditeur présenté, qu'il confie au lecteur (`MenusMac`).
    @StateObject private var relaisMenus = RelaisMenus()
    @State private var externalLink: ExternalLink?
    /// Une vidéo YouTube ou Vimeo jouée dans md Viewer (1.7).
    @State private var video: VideoIntegree?
    @State private var showTextSize = false
    @State private var showSummary = false
    @State private var showChat = false
    /// Conversion en présentation (1.3). La présentation produite attend la fermeture de la
    /// feuille avant de s'ouvrir au diaporama : deux présentations modales ne se chevauchent pas.
    @State private var showConverter = false
    @State private var presentationEnAttente: MarkdownDocument?
    @State private var presentationConvertie: MarkdownDocument?
    /// 1.7 (1 bis) : la présentation convertie, retouchée dans l'éditeur — en attente que la
    /// feuille du convertisseur se referme, puis ouverte.
    @State private var conversionAModifier: MarkdownDocument?
    @State private var conversionEnEdition: MarkdownDocument?
    /// La conversion en cours, partagée par la feuille et la seconde partie.
    @StateObject private var conversion = ConversionEnCours()
    /// Option Analytic (1.4) : les entités du document, partagées par la feuille et la seconde
    /// partie, et gardées tant que le document reste ouvert.
    @StateObject private var analyseEntites = AnalyseEntites()
    @State private var showEntites = false
    /// La fiche d'une entité touchée dans la page (1.5).
    @State private var ficheTouchee: EntiteDocument?
    /// Le nom touché pendant que l'analyse du document tourne encore : la fiche s'ouvre dès qu'elle
    /// l'a trouvé.
    @State private var entiteAttendue: String?
    /// Option Analytic (1.4) : les annotations du document, et le calque du mode « Annoter ».
    @StateObject private var annotationsDoc = AnnotationsDocument()
    @State private var calques: [CalqueAnnotation] = []
    @ObservedObject private var achat = AchatAnalytic.partage
    /// 1.4 : la demande de note, après quelques documents ouverts (`DemandeAvis`).
    @Environment(\.requestReview) private var demanderNote
    /// Vrai sur un appareil pliable (Duo) : sa colonne réservée à droite est alors rendue au
    /// texte, au lieu de rester une marge vide sur toute la hauteur.
    @State private var appareilPliable = false
    /// La charnière est ouverte : l'écran intérieur, assez grand pour deux parties.
    @State private var charniereOuverte = false
    /// Partiellement repliée : le système coupe l'écran à la pliure. Sans panneau ouvert, la
    /// partie droite devient la page suivante — le mode livre.
    @State private var charnierePartielle = false
    /// La pliure du Duo dans le repère du lecteur (région de division du système), s'il y en a une.
    @State private var regionPli: CGRect?
    /// La même, lue sur tout l'écran : en « mini-ordinateur », la partie du haut ne touche pas la
    /// pliure et n'en reçoit aucune région (1.7, Patrick : le texte tassé dans une colonne à gauche).
    @State private var regionPliEcran: CGRect?
    private var pliConnu: CGRect? {
        if let r = regionPli, r.width > 0 || r.height > 0 { return r }
        if let r = regionPliEcran, r.width > 0 || r.height > 0 { return r }
        return nil
    }
    /// Le livre dans l'écran : son bord gauche et la largeur de l'écran, en points globaux.
    @State private var origineLivre: CGFloat = 0
    @State private var largeurEcranLivre: CGFloat = 0
    /// Largeur de la fenêtre de l'app, lue sur la scène : la référence du milieu de l'écran.
    @State private var largeurFenetre: CGFloat = 0
    @State private var hauteurFenetre: CGFloat = 0
    @State private var origineLivreY: CGFloat = 0

    /// Duo mi-replié tourné, en « mini-ordinateur » : la pliure est horizontale (plus large que
    /// haute) — une page en haut, une page en bas (Patrick).
    private var livreVertical: Bool {
        if let r = pliConnu { return r.width > r.height }
        // Aucune région lue : la forme de la fenêtre. Le Duo tourné en « mini-ordinateur » est plus
        // haut que large, sa pliure en travers ; tenu en livre, il est plus large que haut.
        return appareilPliable && hauteurFenetre > largeurFenetre
    }

    /// Hauteur de la page du haut, quand la pliure est horizontale : elle s'arrête au début de la
    /// pliure, centrée sur le milieu de la fenêtre comme la pliure verticale.
    private var hauteurPageHaute: CGFloat {
        let pli = (pliConnu?.height ?? 0) > 0 && livreVertical ? pliConnu!.height : 40
        let ecran = hauteurFenetre > 0 ? hauteurFenetre : tailleEcran.height
        return max(0, ecran / 2 - pli / 2 - origineLivreY)
    }

    /// Largeur de la page de gauche et de la pliure, pour le livre du Duo : la page s'arrête où
    /// la pliure commence. Sans région connue, la moitié de l'écran et 40 points.
    private var pagesDuLivre: (gauche: CGFloat, pli: CGFloat) {
        // La pliure du Duo est au MILIEU PHYSIQUE de l'écran : l'écart entre les pages s'y centre.
        // La région du système ne fournit que sa largeur — sa position, lue dans un autre repère,
        // décalait encore la page de droite vers la gauche sur l'appareil réel (Patrick).
        let pli = (regionPli?.width ?? 0) > 0 && !livreVertical ? regionPli!.width : 40
        // La largeur de la FENÊTRE, pas celle du lecteur : sur le Duo réel mi-replié, le système
        // réduit le lecteur à la moitié gauche, et le livre s'y tassait tout entier (Patrick).
        let ecran = largeurFenetre > 0 ? largeurFenetre : tailleEcran.width
        return (max(0, ecran / 2 - pli / 2 - origineLivre), pli)
    }
    @StateObject private var livre = LivreController()
    /// Le livre est un choix du lecteur (panneau Apparence) sur iPad, grand iPhone en paysage et
    /// Mac ; seul le Duo mi-replié l'ouvre de lui-même (Patrick). Un écran large ne veut pas dire
    /// qu'on veut tourner des pages.
    @AppStorage("okia.modeLivre") private var livreChoisi = false
    @AppStorage(CodeQRLien.cleOption) private var codesQRLiens = false
    /// Sur Mac, la barre de la fenêtre reste visible dans le livre.
    private static let surMac: Bool = {
        #if targetEnvironment(macCatalyst)
        return true
        #else
        return ProcessInfo.processInfo.isiOSAppOnMac
        #endif
    }()
    @State private var paginationLivre = PaginationLivre()
    @State private var tappedCarte: TappedCarte?
    /// Ce que la seconde partie montre, à côté du document ; nil : une seule partie.
    @State private var panneauDuo: PanneauDuo?
    @State private var tailleEcran: CGSize = .zero
    /// La colonne du système (Duo) est à gauche : l'appareil tourné dans l'autre sens.
    @State private var colonneAGauche = false
    @State private var barHeight: CGFloat = 0
    @AppStorage("okia.fontScale") private var fontScale: Double = 1.0
    /// Thème de lecture (1.3), retenu comme la taille du texte. Clé d'un `ReaderTheme`.
    @AppStorage("okia.readerTheme") private var readerTheme = ReaderTheme.okia.rawValue
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var tailleHorizontale
    @AppStorage("okia.autoTranslate") private var autoTranslate = false
    @StateObject private var translator = DocumentTranslator()
    /// Faux quand le lecteur a demandé à revoir l'original. La traduction reste en
    /// mémoire : la bascule ne recalcule rien.
    @State private var afficheTraduction = true
    /// 1.6 : ce qui a changé depuis la dernière lecture de ce document (`VersionsLues`).
    @State private var changements: VersionsLues.Changements?
    /// 1.6 : l'écoute du document (`LecteurVocal`).
    @StateObject private var ecoute = LecteurVocal()
    @State private var detailsChangements = false
    /// 1.7 : reprendre la lecture (`PositionsLecture`) — où ranger la position du fichier affiché,
    /// le fichier dont la page est rendue, celui déjà repris, celui ouvert sur un endroit précis.
    @State private var placeLecture: (chemin: String, place: PositionsLecture.Place)?
    @State private var renduPour: String?
    @State private var repriseFaite: String?
    @State private var cibleOuverture: String?
    @State private var repriseMontree = false
    /// 1.7 : le compteur des notes pour l'assistant, fermé pour ce document.
    @State private var compteurNotesFerme = false
    /// 1.7 : les révisions inscrites dans le fichier (`RevisionsDocument`), et leur liste.
    @State private var revisionsDoc: (journal: RevisionsDocument.Journal, date: Date?)?
    @State private var afficheRevisions = false
    /// 1.7 : les statistiques du document.
    @State private var afficheStatistiques = false
    /// 1.7 : le texte de la note pour l'assistant qu'on est en train de poser.
    @State private var texteNote = ""
    /// La langue du document, devinée dès le rendu. Elle sert à griser la langue d'arrivée
    /// qui n'aurait rien à traduire, et à annoncer d'où l'on part.
    @State private var langueDetectee: String?
    @ObservedObject private var loc = Localization.shared

    private let minScale = 0.7, maxScale = 2.0, scaleStep = 0.1

    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    /// La demande de note, juste après une réussite (`DemandeAvis`) : une seconde après la
    /// fermeture du diaporama ou de la feuille, et seulement si rien d'autre ne s'est ouvert.
    private func proposerAvis() {
        guard DemandeAvis.momentVenu() else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            guard !presenting, sharePayload == nil, presentationConvertie == nil, !showConverter,
                  !showEntites, !annotationsDoc.actif else { return }
            DemandeAvis.noteDemandee()
            demanderNote()
        }
    }

    /// True when the document is made of at least two slides — i.e. it contains a
    /// top-level "---" separator after any YAML frontmatter and outside code fences.
    private var hasSlides: Bool { Self.slideCount(in: document.text) >= 2 }

    static func slideCount(in markdown: String) -> Int {
        var text = markdown
        // Drop a leading YAML frontmatter block.
        if let r = text.range(of: "^---\\r?\\n[\\s\\S]*?\\r?\\n---\\r?\\n?",
                              options: .regularExpression), r.lowerBound == text.startIndex {
            text.removeSubrange(r)
        }
        var separators = 0, content = 0, inFence = false
        for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") || line.hasPrefix("~~~") { inFence.toggle(); continue }
            if inFence { if !line.isEmpty { content += 1 }; continue }
            if line.range(of: #"^-{3,}$"#, options: .regularExpression) != nil { separators += 1 }
            else if !line.isEmpty { content += 1 }
        }
        return (separators > 0 && content > 0) ? separators + 1 : (content > 0 ? 1 : 0)
    }

    var body: some View {
        #if DUO_SDK && !targetEnvironment(macCatalyst)
        if #available(iOS 27.1, *) {
            // Duo : le lecteur et, à côté, une seconde partie — de l'autre côté de la pliure quand
            // l'appareil est déplié. L'ArrangementView est toujours là, même vide : changer la
            // structure au moment d'ouvrir la seconde partie recréerait la vue web, et le
            // document repartirait de zéro.
            ArrangementView {
                // Le livre se pose de part et d'autre de la PLIURE RÉELLE, lue dans les régions de
                // division du système. Confié au partage automatique des parties, il se coupait au
                // milieu de la zone utile — colonne de l'heure exclue — : juste sur le simulateur,
                // décalé vers la gauche sur le Duo réel (Patrick, 23/10/2026). Le lecteur reste le
                // premier enfant de la pile : passer en livre ne recrée pas sa vue web.
                // Sur le Duo réel mi-replié, le système donne à cette partie la moitié gauche ET la
                // pliure (495 points sur 951, diagnostic de Patrick) : la page de gauche s'arrête au
                // début de la pliure, le reste demeure vide. La page de droite est la seconde partie,
                // que le système pose de l'autre côté. Sur le simulateur, la partie s'arrête au pli.
                // Pliure horizontale : la page du haut s'arrête au début de la pliure, de même.
                lecteur
                    .frame(width: modeLivre && !livreVertical ? pagesDuLivre.gauche : nil,
                           height: modeLivre && livreVertical ? hauteurPageHaute : nil)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .onGeometryChange(for: CGRect?.self) { proxy in
                    let regions = proxy.reservedRegions(kind: .division, options: .includeInactive)
                    return (regions.first(where: \.isActive) ?? regions.first)?.frame
                } action: { regionPli = $0 }
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minX } action: { origineLivre = $0 }
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { origineLivreY = $0 }
                .onGeometryChange(for: CGSize.self) { $0.size } action: { _ in
                    let fenetre = UIApplication.shared.connectedScenes
                        .compactMap { ($0 as? UIWindowScene)?.keyWindow?.bounds.size }.first ?? .zero
                    largeurFenetre = fenetre.width
                    hauteurFenetre = fenetre.height
                }
                // La pliure qui passe de verticale à horizontale (l'appareil tourné) : le livre se refait.
                .onChange(of: livreVertical) { _, _ in
                    poserCoinLibre()
                    guard modeLivre else { return }
                    demarrerLivre()
                    // La page vient de changer de forme : mesurée tout de suite, la largeur du texte
                    // restait celle de l'ancienne page de gauche.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        if modeLivre { poserCoinLibre(); demarrerLivre() }
                    }
                }
                .background {
                    GeometryReader { p in
                        Color.clear
                            .onAppear { largeurEcranLivre = p.size.width + p.safeAreaInsets.leading + p.safeAreaInsets.trailing }
                            .onChange(of: p.size) { _, _ in largeurEcranLivre = p.size.width + p.safeAreaInsets.leading + p.safeAreaInsets.trailing }
                    }
                    .ignoresSafeArea()
                }
                // Seul, le lecteur prend tout : sans cela, la seconde partie vide gardait sa moitié.
                .splitArrangementLayoutRatio(deuxParties || modeLivre ? nil : 1)
            } secondary: {
                if let panneau = panneauDuo, deuxParties {
                    secondePartie(panneau)
                } else if modeLivre {
                    PageLivre(livre: livre, surPret: { demarrerLivre() },
                              surDiagramme: { tapped = $0 }, surImage: { tappedImage = $0 },
                              surCarte: { tappedCarte = $0 }, surEntite: { toucherEntite($0) })
                        .ignoresSafeArea(edges: [.bottom, .horizontal])
                }
            }
            .arrangementViewStyle(.split)
            .onChange(of: modeLivre) { _, actif in
                poserCoinLibre()
                if actif { demarrerLivre() } else { arreterLivre() }
            }
            // La taille de tout l'écran, mesurée hors des parties : mesurer le lecteur ferait
            // osciller la décision — deux parties le réduisent de moitié, il ne serait plus large.
            .onGeometryChange(for: CGSize.self) { $0.size } action: { tailleEcran = $0 }
            .onGeometryChange(for: CGRect?.self) { proxy in
                let regions = proxy.reservedRegions(kind: .division, options: .includeInactive)
                return (regions.first(where: \.isActive) ?? regions.first)?.frame
            } action: { regionPliEcran = $0 }
        } else {
            coteACote
        }
        #else
        coteACote
        #endif
    }

    /// Deux parties sans `ArrangementView` — iOS 27.1 n'existe que pour le Duo : un iPhone Pro Max
    /// ou un iPad en paysage, sous iOS 26 et 27.0, met la seconde partie à droite du document. Le
    /// document reste le premier enfant de la pile : l'ouvrir ou la fermer ne recrée pas sa vue web.
    private var coteACote: some View {
        HStack(spacing: 0) {
            lecteur
            if deuxParties, let panneau = panneauDuo {
                Divider().ignoresSafeArea()
                secondePartie(panneau)
                    .frame(width: max(320, tailleEcran.width * 0.4))
            } else if modeLivre {
                // Le livre sur grand écran en paysage : la page de droite prend la moitié. Elle passe
                // sous la barre de l'heure comme celle de gauche : les deux pages commencent à la
                // même hauteur, et l'iPad n'y montre plus une bande noire.
                PageLivre(livre: livre, surPret: { demarrerLivre() },
                              surDiagramme: { tapped = $0 }, surImage: { tappedImage = $0 },
                              surCarte: { tappedCarte = $0 }, surEntite: { toucherEntite($0) })
                    .frame(width: tailleEcran.width / 2)
                    // Sur Mac, la page de droite commence sous la barre de la fenêtre, comme celle
                    // de gauche : passée dessous, son haut se lisait derrière les commandes.
                    .ignoresSafeArea(edges: Self.surMac ? [.bottom, .horizontal] : [.top, .bottom, .horizontal])
            }
        }
        .onChange(of: modeLivre) { _, actif in
                poserCoinLibre()
                if actif { demarrerLivre() } else { arreterLivre() }
            }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { tailleEcran = $0 }
    }

    /// Le lecteur, sous la barre d'outils du système : le titre, la maison, les commandes en
    /// groupes de Liquid Glass — l'allure d'une app iOS ou macOS, sur le modèle de fornews, et
    /// non plus celle d'une page web. Le document défile sous la barre, que le système voile.
    // Coupé en quatre tronçons effacés en AnyView (pile, présentations, feuilles, réactions) :
    // d'un seul tenant, ses quelque 80 modificateurs donnaient un type emboîté sur 80 niveaux, que le
    // runtime Swift décode récursivement au premier affichage. Avec la barre d'outils, ça a fait
    // déborder la pile du fil principal (1 Mo sur iPhone) au build 277 (Patrick, 10/12/2026) ;
    // à 768 Ko, le seul type de `lecteur` y suffisait encore.
    private var lecteurPile: some View {
        NavigationStack {
        ZStack(alignment: .top) {
            MarkdownWebView(document: document, tapped: $tapped, tappedImage: $tappedImage,
                            onTitle: { title = $0 },
                            webController: web, onExternalLink: handleExternalLink,
                            // Le Duo ne compte pas toute la rangée du titre dans la marge de la vue
                            // web : on lui donne ce qui manque, pour que la page défile sous le verre
                            // sans s'y cacher.
                            topInset: appareilPliable ? margeHauteDuo : 0,
                            casesModifiables: NotesOrateur.modifiable(document))
                // 1.7 : tirer la page vers la droite revient en arrière, comme « < » (`retourEnTirant`).
                // Rien en annotation (le doigt dessine), ni dans le livre (le doigt tourne les pages).
                .retourEnTirant(actif: !annotationsDoc.actif && !modeLivre) { retourOuAccueil() }
                .background { raccourciRetour }
                // La page passe sous la barre, où le défilement se voile ; sur le Duo, aussi sous la
                // colonne de droite, où le système range les commandes. Ailleurs, la marge latérale
                // protège l'encoche de la caméra.
                .ignoresSafeArea(edges: appareilPliable ? [.top, .bottom, .horizontal] : [.top, .bottom])
                // 1.7 — La page du document choisi pas encore dessinée : « Ouverture en cours… » au
                // centre, au lieu d'une page vide ou de l'ancien document (Patrick, 19/12/2026).
                .overlay {
                    if web.cleRendue != MarkdownWebView.cle(document) {
                        IndicateurOuverture(retard: 0.25, plafond: 20)
                    }
                }
            // Le haut réel du contenu, sous la barre : sur le Duo, la vue web n'en reçoit qu'une
            // partie dans sa marge, et le haut du document se cachait sous la rangée du titre.
            Color.clear
                .background(
                    GeometryReader { proxy in
                        Color.clear
                            .onAppear { barHeight = proxy.frame(in: .global).minY }
                            .onChange(of: proxy.frame(in: .global).minY) { _, h in barHeight = h }
                    }
                )
                // Ce calque reste dans la zone sûre : décalé vers la droite, il a la colonne du
                // système à sa gauche (Patrick : les boutons couvraient le texte, la marge restait
                // vide à droite).
                .onGeometryChange(for: Bool.self) { $0.frame(in: .global).minX > 20 } action: { colonneAGauche = $0 }
                .allowsHitTesting(false)
            #if DUO_SDK && !targetEnvironment(macCatalyst)
            .background {
                if #available(iOS 27.1, *) {
                    // Sur toute la surface du lecteur, et non plus en un point : sur l'appareil réel,
                    // la charnière n'est peut-être signalée qu'aux vues qui la traversent.
                    // ⛔ Attaché au calque plein écran juste au-dessus, jamais à une vue qui peut
                    // disparaître : posé sous la palette des annotations (B89–B91), il n'existait
                    // qu'en mode Annoter, et le Duo ne passait plus en livre (Patrick, 26/10/2026).
                    DetecteurCharniere { pliable, ouverte, partielle in
                        appareilPliable = pliable
                        charniereOuverte = ouverte
                        charnierePartielle = partielle
                    }
                        .allowsHitTesting(false)
                }
            }
            #endif
            paletteAnnotations
            flecheHaut
            rechercheDuo
            .onChange(of: appareilPliable) { _, _ in poserCoinLibre() }
            .onChange(of: colonneAGauche) { _, _ in poserCoinLibre() }
            // Tout de suite, puis une fois la rotation posée : la vue web n'a pas encore sa
            // nouvelle taille quand l'écran change.
            .onChange(of: tailleEcran) { _, _ in
                poserCoinLibre()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { poserCoinLibre() }
            }
            .onChange(of: barHeight) { _, _ in poserCoinLibre() }

            TranslationHostView(translator: translator)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                bandeauTraduction
                // 1.7 : la lecture reprise là où on l'avait laissée.
                bandeauReprise
                bandeauChangements
                bandeauNotes
                // 1.7 : les images voisines d'un document hors du coffre, faute d'accès au dossier.
                BandeauImagesDossier(document: document)
                // 1.7 : l'option Analytic, proposée sur un document riche en noms (une fois par semaine).
                BandeauAnalytic(texte: document.text)
            }
        }
        .navigationTitle(title.isEmpty ? document.filename : title)
        .navigationBarTitleDisplayMode(.inline)
        .barreSansReduction()
        // Sur Mac, une barre « éditeur » se range dans la barre de la fenêtre.
        .toolbarRole(.editor)
        #if !targetEnvironment(macCatalyst)
        // Le titre passe dans la barre, en verre comme les commandes : nu, il se lisait par-dessus
        // le grand titre du document qui défilait dessous (Patrick). Sur Mac, la fenêtre garde le sien.
        .toolbar(removing: titreEnVerre ? .title : nil)
        #endif
        .toolbar { barreOutils }
        // La barre de verre reste aussi dans le livre : effacée, on ne savait plus où étaient la
        // maison et les commandes (Patrick).
        // La recherche du système, réduite à un bouton tant qu'on ne cherche pas.
        .searchable(text: $searchText, isPresented: $isSearching, prompt: tr("Rechercher dans le document"))
        .searchToolbarBehavior(.minimize)
        .onSubmit(of: .search) { web.searchNext() }
        .onChange(of: searchText) { _, q in web.search(q) }
        .onChange(of: isSearching) { _, actif in
            if !actif { searchText = ""; web.clearSearch() }
        }
        }
    }

    private var lecteurPresentations: some View {
        AnyView(lecteurPile)
        .fullScreenCover(item: $tapped) { diagram in
            DiagramZoomView(diagram: diagram)
        }
        .fullScreenCover(item: $tappedImage) { image in
            ImageZoomView(image: image)
        }
        .fullScreenCover(item: $tappedCarte) { carte in
            CarteZoomView(carte: carte)
        }
        // 1.7 : le code QR d'une carte de lien, en grand, pour le viser avec un autre appareil.
        .sheet(item: $web.codeQR) { CodeQRLienView(lien: $0) }
        // 1.7 : l'éditeur. Au retour, le lecteur montre le texte enregistré.
        .fullScreenCover(item: $edition) { d in
            EditeurDocumentView(document: d) { fini in
                edition = nil
                // Renommé d'après son titre (1.7) : le lecteur suit le nouveau fichier.
                if let avant = document.sourceURL, let apres = fini.sourceURL, avant != apres {
                    store.remplacerRenomme(par: fini, ancienne: avant)
                } else if fini.text != document.text { store.document = fini }
            }
            .environment(\.relaisMenus, relaisMenus)
        }
        // Le diaporama a pu annoter le document : le lecteur relit ses annotations au retour.
        .onChange(of: presenting) { _, ouvert in if !ouvert { annotationsDoc.charger(document) } }
        .fullScreenCover(isPresented: $presenting) {
            // Le diaporama reçoit le traducteur du lecteur, pas un neuf : sa mémoire
            // porte déjà tout ce que la lecture a traduit, et la même diapositive ne se
            // paiera pas une seconde fois.
            // Avec les notes de l'orateur écrites lors d'un diaporama précédent (1.5) : le lecteur
            // garde le texte qu'il a ouvert.
            PresentationView(document: NotesOrateur.aJour(document),
                             memoireHeritee: translator.memoire,
                             langueSource: translator.demandeSource,
                             traduire: traductionActive)
        }
        #if DEBUG
        // OKIA_DUO_PANNEAU ouvre la seconde partie du Duo au lancement : sommaire, resume, discussion.
        .onAppear {
            // OKIA_ORIENTATION=paysage tourne l'app en paysage, pour essayer les deux parties d'un
            // grand écran sans toucher au simulateur (l'écran du Mac peut être verrouillé).
            #if !targetEnvironment(macCatalyst)
            if ProcessInfo.processInfo.environment["OKIA_ORIENTATION"] == "paysage",
               let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { _ in }
                // L'iPad ignore la demande ci-dessus (app multitâche) : on tourne l'appareil lui-même.
                UIDevice.current.setValue(UIInterfaceOrientation.landscapeRight.rawValue, forKey: "orientation")
                UIViewController.attemptRotationToDeviceOrientation()
            }
            // « portrait » remet droit un simulateur qu'un essai précédent a laissé couché.
            if ProcessInfo.processInfo.environment["OKIA_ORIENTATION"] == "portrait",
               let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait)) { _ in }
                UIDevice.current.setValue(UIInterfaceOrientation.portrait.rawValue, forKey: "orientation")
                UIViewController.attemptRotationToDeviceOrientation()
            }
            #endif
            // OKIA_THEME fixe le thème de lecture ; OKIA_APPARENCE ouvre le panneau « Aa » — les
            // captures des thèmes, sans toucher à l'écran.
            if let theme = ProcessInfo.processInfo.environment["OKIA_THEME"], ReaderTheme(rawValue: theme) != nil {
                readerTheme = theme
            }
            // OKIA_FONT_SCALE fixe la taille du texte le temps des captures, en gardant de côté celle
            // de l'utilisateur ; « restaurer » la lui rend. Le conteneur de l'app est protégé : le
            // script ne peut pas la rétablir lui-même.
            if let echelle = ProcessInfo.processInfo.environment["OKIA_FONT_SCALE"] {
                let cle = "okia.fontScale.avantCapture", d = UserDefaults.standard
                if echelle == "restaurer" {
                    if d.object(forKey: cle) != nil { fontScale = d.double(forKey: cle); d.removeObject(forKey: cle) }
                } else if let v = Double(echelle) {
                    if d.object(forKey: cle) == nil { d.set(fontScale, forKey: cle) }
                    fontScale = v
                }
            }
            if ProcessInfo.processInfo.environment["OKIA_APPARENCE"] != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { showTextSize = true }
            }
            // OKIA_EXPORT_WORD : de même pour le Word, avec les annotations (1.4).
            if ProcessInfo.processInfo.environment["OKIA_EXPORT_WORD"] != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                    web.buildExportModel { model in
                        guard let model else { return }
                        OOXMLExportBridge.buildDocx(title: document.filename, model: model,
                                                    annotations: annotationsDoc.annotations) { data in
                            guard let data, let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
                            try? data.write(to: docs.appendingPathComponent("export-essai.docx"))
                        }
                    }
                }
            }
            // OKIA_EXPORT_EPUB : de même pour l'ePub (1.5.1), dans export-essai.epub.
            if ProcessInfo.processInfo.environment["OKIA_EXPORT_EPUB"] != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                    exportEpub { url in
                        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
                        let cible = docs.appendingPathComponent("export-essai.epub")
                        try? FileManager.default.removeItem(at: cible)
                        try? FileManager.default.copyItem(at: url, to: cible)
                    }
                }
            }
            // OKIA_EXPORT_PDF : exporte le document en PDF dans les documents de l'app, sans la feuille
            // de partage — pour vérifier ce que le PDF garde (les annotations, 1.4).
            if ProcessInfo.processInfo.environment["OKIA_EXPORT_PDF"] != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                    web.exportPDF { url in
                        guard let url, let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
                        let cible = docs.appendingPathComponent("export-essai.pdf")
                        try? FileManager.default.removeItem(at: cible)
                        try? FileManager.default.copyItem(at: url, to: cible)
                    }
                }
            }
            switch ProcessInfo.processInfo.environment["OKIA_DUO_PANNEAU"] {
            case "sommaire":   panneauDuo = .sommaire
            case "resume":     panneauDuo = .resume
            case "discussion": panneauDuo = .discussion
            case "conversion": panneauDuo = .conversion
            case "entites":    panneauDuo = .entites
            default: break
            }
            // OKIA_WIKIDATA pose le choix sur Wikidata sans passer par la question (oui, non,
            // « demander » pour la revoir, « vider » pour accepter et oublier le cache).
            switch ProcessInfo.processInfo.environment["OKIA_WIKIDATA"] {
            case "oui":      UserDefaults.standard.set(ConsentementWikidata.accepte.rawValue, forKey: ConsentementWikidata.cle)
            case "non":      UserDefaults.standard.set(ConsentementWikidata.refuse.rawValue, forKey: ConsentementWikidata.cle)
            case "demander": UserDefaults.standard.removeObject(forKey: ConsentementWikidata.cle)
            case "vider":    // accepté, cache oublié : la résolution repart de zéro
                UserDefaults.standard.set(ConsentementWikidata.accepte.rawValue, forKey: ConsentementWikidata.cle)
                CacheEntites.partage.vider()
            default: break
            }
            // OKIA_ANALYTIC=entites|galerie|carte ouvre les entités dans cet affichage (« entites » :
            // celui qui était retenu).
            // OKIA_ANNOTER=surligner|souligner|ecrire|gomme ouvre le mode « Annoter » avec cet outil.
            if let o = ProcessInfo.processInfo.environment["OKIA_ANNOTER"], let outil = AnnotationsDocument.Outil(rawValue: o) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { annotationsDoc.outil = outil; annotationsDoc.actif = true }
            }
            if let vue = ProcessInfo.processInfo.environment["OKIA_ANALYTIC"] {
                if let v = EntitesView.Vue(rawValue: vue) { UserDefaults.standard.set(v.rawValue, forKey: "okia.analytic.vue") }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { ouvrir(.entites) }
            }
            // OKIA_CHERCHER=<texte> cherche dans le document, comme « Voir dans le document ».
            if let q = ProcessInfo.processInfo.environment["OKIA_CHERCHER"], !q.isEmpty {
                chercher(q, apres: 2)
            }
        }
        // Harnais de capture (Debug uniquement, absent du binaire livré) : OKIA_OPEN_SLIDES
        // ouvre le diaporama dès l'affichage, ce qu'aucune variable ne savait faire — la
        // présentation n'était atteignable que par un bouton, donc impossible à capturer
        // sans piloter l'interface.
        .onAppear {
            let env = ProcessInfo.processInfo.environment
            if env["OKIA_OPEN_SLIDES"] != nil && hasSlides {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { presenting = true }
            }
            // OKIA_AI ouvre le résumé, la discussion ou la conversion au lancement. Le contenu
            // affiché reste celui du vrai modèle : le harnais ouvre la porte, il n'écrit pas la
            // réponse — contrairement à OKIA_FAKE_AI, dont le texte est fabriqué et n'a
            // donc rien à faire sur une capture publiée.
            // « convert » ouvre la conversion en présentation, dont l'entrée est un menu qu'on ne
            // pilote pas en arrière-plan. OKIA_AI_DELAY la retarde (en secondes), le temps de
            // filmer le rapport qu'on parcourt avant.
            let delai = Double(env["OKIA_AI_DELAY"] ?? "") ?? 0.5
            switch env["OKIA_AI"] {
            case "summary": DispatchQueue.main.asyncAfter(deadline: .now() + delai) { ouvrir(.resume) }
            case "chat":    DispatchQueue.main.asyncAfter(deadline: .now() + delai) { ouvrir(.discussion) }
            case "convert": DispatchQueue.main.asyncAfter(deadline: .now() + delai) { ouvrir(.conversion) }
            default: break
            }
        }
        #endif
    }

    private var lecteurFeuilles: some View {
        AnyView(lecteurPresentations)
        // La barre des menus du Mac et de l'iPad (`MenusMac`) : celles du lecteur, ou celles de l'éditeur ouvert.
        .focusedSceneValue(\.menusLecteur, BarreDesMenus.presente && edition == nil && conversionEnEdition == nil ? menusMac : nil)
        .background(PublierMenusEditeur(relais: relaisMenus))
        .sheet(isPresented: $showTOC) {
            TableOfContentsView(items: web.toc) { item in web.scrollToHeading(item.id) }
                .fermerEnTirant()
        }
        .sheet(isPresented: $detailsChangements) {
            if let c = changements {
                ChangementsView(changements: c, revisions: ChangementsView.depuis(c, journal: revisionsDoc?.journal)) { i in
                    detailsChangements = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { web.allerAuNouveau(i) }
                }
            }
        }
        // 1.6 : le petit lecteur de l'écoute, en bas, tant qu'elle n'est pas arrêtée.
        .overlay(alignment: .bottom) { barreEcoute }
        .task(id: document.sourceURL) {
            web.suivreLecture(false)
            placeLecture = nil
            repriseMontree = false
            guard let url = document.sourceURL else { return }
            let place = await PositionsLecture.partage.place(pour: url)
            guard !Task.isCancelled else { return }
            placeLecture = (url.standardizedFileURL.path, place)
            reprendreSiPret()
        }
        // 1.7 : le document modifié ailleurs (un autre appareil, un autre éditeur) paraît sans le rouvrir.
        .task(id: document.sourceURL) { await suivreFichier() }
        .onDisappear { if ModeCoffre.courant == .client { ClientMac.partage.documentLu = nil } }
        // 1.7 : les révisions du fichier, pour le bouton « Révisions ».
        .task(id: document.id) { await chargerRevisions() }
        // 1.7 : un assistant vient d'écrire ce document par MCP : on le relit, la retouche paraît
        // sans rouvrir le document (Patrick voyait l'ancien texte jusqu'à la réouverture).
        .onReceive(NotificationCenter.default.publisher(for: .okiaDocumentEcrit)) { n in
            guard !presenting, let url = document.sourceURL, let chemin = n.userInfo?["chemin"] as? String,
                  url.cheminComparable == chemin else { return }
            relireApresAssistant(url)
        }
        // 1.7 : renommé sur le Mac depuis un autre appareil (un « Sans titre » qui a pris son titre).
        .onReceive(NotificationCenter.default.publisher(for: .okiaDocumentRenomme)) { n in
            guard let url = document.sourceURL, let de = n.userInfo?["de"] as? String, url.cheminComparable == de,
                  let vers = n.userInfo?["vers"] as? URL else { return }
            store.document = MarkdownDocument(filename: vers.lastPathComponent, text: document.text, sourceURL: vers,
                                              integrees: document.integrees)
        }
        .sheet(isPresented: $afficheRevisions) {
            if let r = revisionsDoc, let url = document.sourceURL {
                RevisionsView(url: url, journal: r.journal, actuel: document.text, dateFichier: r.date,
                              lectureSeule: !EditionDocument.modifiable(document)) { texte in
                    if let texte { store.document = MarkdownDocument(filename: document.filename, text: texte, sourceURL: url) }
                    else { revisionsDoc = (RevisionsDocument.Journal(revisions: []), r.date) }
                }
            }
        }
        .sheet(isPresented: $afficheStatistiques) {
            StatistiquesView(texte: document.text, url: document.sourceURL)
                .fermerEnTirant()
        }
        // 1.7 : une note pour l'assistant — à poser sur le passage choisi, ou touchée dans la page.
        .alert(tr("Note pour l’assistant"),
               isPresented: Binding(get: { annotationsDoc.noteEnAttente != nil }, set: { _ in })) {
            TextField(tr("Ce que l’assistant doit faire ici"), text: $texteNote, axis: .vertical)
            Button(tr("Annuler"), role: .cancel) { annotationsDoc.noteEnAttente = nil; texteNote = "" }
            Button(tr("Poser la note")) { annotationsDoc.poserNote(texteNote); texteNote = "" }
        } message: {
            Text(passageEnAttente)
        }
        .sheet(item: $annotationsDoc.noteMontree) { a in
            NoteAssistantView(annotation: a,
                              modifier: { annotationsDoc.modifierNote(a.id, texte: $0) },
                              supprimer: { annotationsDoc.supprimer(a.id) })
        }
        // 1.6 : à l'ouverture, ce document comparé à la version lue la dernière fois (option Analytic).
        .task(id: document.id) {
            // Un autre document : l'écoute du précédent s'arrête (sa position est gardée).
            ecoute.arreter()
            changements = nil
            web.effacerNouveaux()
            guard achat.acces, let url = document.sourceURL else { return }
            let texte = document.text
            let c = await Task.detached(priority: .utility) { VersionsLues.comparerEtGarder(texte, url: url) }.value
            guard !Task.isCancelled, let c else { return }
            changements = c
            // La page peut ne pas être encore rendue : de nouveau un peu après.
            marquerChangements()
            for delai in [0.8, 2.0] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delai) { marquerChangements() }
            }
        }
        .sheet(isPresented: $showEntites) {
            EntitesView(document: document, analyse: analyseEntites, surChoix: chercherEntite)
                .fermerEnTirant()
        }
        .sheet(item: $sharePayload) { payload in
            ShareSheet(items: [payload.url], enregistrer: payload.enregistrer) { sharePayload = nil }
        }
        .sheet(item: $dossierAssistant) { d in EnvoyerAssistantView(demande: d) }
        .alert(tr("Enregistré dans le coffre"),
               isPresented: Binding(get: { enregistreDansCoffre != nil }, set: { if !$0 { enregistreDansCoffre = nil } })) {
            Button("OK", role: .cancel) { enregistreDansCoffre = nil }
        } message: {
            Text(tr("Une copie est dans « %@ ». L’original n’a pas bougé ; ce que vous annotez ou modifiez maintenant va dans le coffre.",
                    enregistreDansCoffre ?? ""))
        }
        .sheet(isPresented: $showSummary) {
            DocumentSummaryView(sourceTitle: title.isEmpty ? document.filename : title,
                                sourceMarkdown: document.text)
                .fermerEnTirant()
        }
        .sheet(isPresented: $showChat) {
            DocumentChatView(sourceTitle: title.isEmpty ? document.filename : title,
                             sourceMarkdown: document.text)
        }
        .sheet(isPresented: $showConverter, onDismiss: {
            if let d = presentationEnAttente { presentationEnAttente = nil; presentationConvertie = d }
            if let d = conversionAModifier { conversionAModifier = nil; conversionEnEdition = d }
        }) {
            PresentationConverterView(document: document,
                                      titreAffiche: title.isEmpty ? document.filename : title,
                                      onPresenter: { d in presentationEnAttente = d },
                                      onModifier: { d in conversionAModifier = d },
                                      conversion: conversion)
        }
        // La présentation convertie est un document neuf, dans la langue du rapport : rien à
        // hériter de la traduction du lecteur.
        .fullScreenCover(item: $presentationConvertie) { d in
            PresentationView(document: d, memoireHeritee: [:], langueSource: nil, traduire: false)
        }
        // 1.7 (1 bis) : la présentation convertie, retouchée dans l'éditeur ; elle s'ouvre ensuite
        // dans le lecteur, d'où on la présente ou l'enregistre dans le coffre.
        .fullScreenCover(item: $conversionEnEdition) { d in
            EditeurDocumentView(document: d) { fini in
                conversionEnEdition = nil
                conversion.apresEdition()
                if let u = fini.sourceURL { store.ouvrirHorsFil(url: u) }
            }
            .environment(\.relaisMenus, relaisMenus)
        }
        .sheet(item: $video) { v in
            LecteurVideoView(video: v)
        }
#if !targetEnvironment(macCatalyst)
        .sheet(item: $externalLink) { link in
            SafariView(url: link.url).ignoresSafeArea()
        }
#endif
    }

    private var lecteur: some View {
        AnyView(lecteurFeuilles)
        // Reset transient UI when the document changes.
        .onChange(of: document.id) { _, _ in
            isSearching = false; searchText = ""; web.clearSearch(); showTOC = false
            web.loinDuHaut = false
            conversion.annuler()
            if panneauDuo == .conversion { panneauDuo = nil }
            // Un autre document ouvert depuis la fiche d'une entité (« Dans le coffre ») : la feuille
            // des entités se referme sur l'ancien.
            showEntites = false
            analyseEntites.annuler()
            annotationsDoc.actif = false
        }
        // Les annotations du document, à l'ouverture et à chaque changement de document.
        .task(id: document.id) {
            annotationsDoc.web = web
            annotationsDoc.livre = livre
            web.onAnnotationsOrphelines = { [weak annotationsDoc] in annotationsDoc?.signalerOrphelines($0) }
            web.onNoteTouchee = { [weak annotationsDoc] in annotationsDoc?.montrerNote($0) }
            annotationsDoc.charger(document)
            // 1.7 : « Nouveau document » ouvre le document créé dans l'éditeur.
            if let u = store.editionDemandee, u.cheminSansDisque == document.sourceURL?.cheminSansDisque {
                store.editionDemandee = nil
                modifier()
            }
            web.onEntite = { toucherEntite($0) }
            web.onCaseCochee = { rang, coche, indice in cocherCase(rang, coche: coche, indice: indice) }
            web.onChampRempli = { rang, libelle, reponse in remplirChamp(rang, libelle: libelle, reponse: reponse) }
            // 1.6 : un [[Titre]] ouvre le document du coffre de ce nom, sinon la fiche de l'entité.
            web.onWikiLien = { nom in
                if let r = LiensCoffre.resoudre(nom: nom, vault: store.vault) {
                    store.ouvrirRapportHorsFil(r)
                } else {
                    toucherEntite(nom)
                }
            }
        }
        // Un document du coffre ouvert depuis la fiche d'une entité (« Dans le coffre ») : les feuilles
        // des entités se ferment, sinon le document s'ouvre dessous, caché (Patrick, 12/11/2026 :
        // « On devrait pouvoir ouvrir les documents »).
        .modifier(RouvrirFiche(store: store, fiche: $ficheTouchee))
        .modifier(SurOuvertureRapport(store: store) {
            ficheTouchee = nil
            showEntites = false
            if panneauDuo == .entites { panneauDuo = nil }
        })
        // La fiche d'une entité touchée dans la page, et celle qu'on attendait de l'analyse.
        .sheet(item: $ficheTouchee) { e in
            NavigationStack {
                FicheEntiteView(entite: analyseEntites.entite(nommee: e.nom) ?? e, analyse: analyseEntites,
                                voirDansLeDocument: { x in ficheTouchee = nil; chercher(x.nom, apres: 0.5) })
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(tr("Fermer")) { ficheTouchee = nil }
                        }
                    }
            }
        }
        .onChange(of: analyseEntites.entites) { _, _ in montrerEntiteAttendue() }
        .onChange(of: analyseEntites.etat) { _, _ in montrerEntiteAttendue() }
        // Un vrai document (pas l'exemple) compte pour la demande de note. Depuis la 1.5.1, elle ne
        // vient plus à l'ouverture, en pleine lecture : elle attend une réussite (diaporama mené au
        // bout, export enregistré ou partagé) et la fermeture de ce qui la portait.
        .task(id: document.id) {
            if document.sourceURL != nil { DemandeAvis.documentOuvert() }
        }
        .onChange(of: presenting) { _, ouvert in if !ouvert { proposerAvis() } }
        .onChange(of: sharePayload == nil) { _, ferme in if ferme { proposerAvis() } }
        .onChange(of: presentationConvertie == nil) { _, ferme in if ferme { proposerAvis() } }
        .onChange(of: annotationsDoc.actif) { _, actif in basculerAnnotation(actif) }
        .onChange(of: annotationsDoc.outil) { _, _ in calques.forEach { $0.outilChange() } }
        .onChange(of: annotationsDoc.couleur) { _, _ in calques.forEach { $0.outilChange() } }
        // Le livre s'ouvre ou se referme : les pages changent, le mode « Annoter » se referme.
        .onChange(of: modeLivre) { _, _ in annotationsDoc.actif = false }
        .onChange(of: translator.state) { _, etat in
            // La barre du lecteur montre le titre du document : quand le document passe
            // en allemand, elle le suit. Le coffre et les Récents, eux, indexent des
            // fichiers par leur nom — ils ne bougent pas, sans quoi le même document
            // apparaîtrait sous deux noms selon un réglage.
            if case .finished = etat {
                web.titreCourant { t in if !t.isEmpty { title = t } }
            }
        }
        .onChange(of: fontScale) { _, v in web.setFontScale(v) }
        .onChange(of: codesQRLiens) { _, v in web.codesQRLiens(v) }
        .onChange(of: readerTheme) { _, v in web.setTheme(v) }
        // Jour ou nuit : la page change de fond d'elle-même, la vue suit, le temps que WebKit l'ait repeinte.
        .onChange(of: colorScheme) { _, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { web.teindreFond() }
        }
        // `[web]` est explicite : la tâche tient le contrôleur le temps de s'exécuter — il le
        // faut bien pour former les captures `[weak web]` ci-dessous —, et Swift 27 demande
        // qu'on le dise. Les fermetures confiées au traducteur, elles, restent faibles.
        .task { [web] in
            web.setTheme(readerTheme)
            web.setFontScale(fontScale)
            // Chaque bloc traduit se réécrit dès qu'il arrive : le document se traduit
            // sous les yeux du lecteur au lieu d'apparaître d'un coup après l'attente.
            translator.onBloc = { [weak web] bloc in web?.appliquerTraduction(bloc) }
            translator.extras = { [weak web] in await web?.collecterExtras() ?? [] }
            translator.onExtras = { [weak web] table in web?.appliquerExtras(table) }
            web.onRendered = { analyserPuisTraduire(); servirExportDemande(); reprendreSiPret(rendu: true); servirLiens() }
            web.onPositionLecture = { d in
                guard let (chemin, place) = placeLecture, repriseFaite == chemin,
                      store.document?.sourceURL?.standardizedFileURL.path == chemin else { return }
                PositionsLecture.partage.noter(d, place: place)
            }
        }
        // Changer de langue ou décocher l'option en cours de lecture doit se voir tout de
        // suite : c'est le même document, il n'y aura pas de nouveau rendu pour rattraper.
        .onChange(of: autoTranslate) { _, actif in
            if actif { traduireSiDemandé() } else { translator.annuler(); web.restaurerOriginaux() }
        }
        .onChange(of: loc.language) { _, _ in
            translator.annuler()
            web.restaurerOriginaux()
            traduireSiDemandé()
        }
        // An App Intent (Siri/Shortcuts) asked to summarise the opened report.
        .onAppear {
            if store.summaryRequested { showSummary = true; store.summaryRequested = false }
        }
        .onChange(of: store.summaryRequested) { _, requested in
            if requested { showSummary = true; store.summaryRequested = false }
        }
        // Un document trouvé par la recherche du coffre s'ouvre sur ce qu'on cherchait — une fois la
        // page rendue et la feuille de recherche fermée.
        .onAppear {
            if let q = store.rechercheDemandee { store.rechercheDemandee = nil; ouvertSurUneCible(); chercher(q, apres: 1.2) }
        }
        .onChange(of: store.rechercheDemandee) { _, q in
            if let q { store.rechercheDemandee = nil; ouvertSurUneCible(); chercher(q, apres: 1.2) }
        }
        // Une annotation touchée dans la liste de toutes les annotations : la page y défile.
        .onAppear {
            if let id = store.annotationDemandee { store.annotationDemandee = nil; ouvertSurUneCible(); web.montrerAnnotation(id) }
        }
        .onChange(of: store.annotationDemandee) { _, id in
            if let id { store.annotationDemandee = nil; ouvertSurUneCible(); web.montrerAnnotation(id) }
        }
        // Les actions de Raccourcis (1.4) : analyser le document, l'exporter en PDF.
        .onAppear {
            if store.entitesDemandees { store.entitesDemandees = false; ouvrir(.entites) }
        }
        .onChange(of: store.entitesDemandees) { _, demande in
            if demande { store.entitesDemandees = false; ouvrir(.entites) }
        }
        // 1.6 : « Envoyer à un assistant » demandé par Raccourcis ou Siri.
        .onAppear {
            if store.envoiAssistantDemande {
                store.envoiAssistantDemande = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { envoyerAUnAssistant() }
            }
        }
        .onChange(of: store.envoiAssistantDemande) { _, demande in
            if demande {
                store.envoiAssistantDemande = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { envoyerAUnAssistant() }
            }
        }
        .onChange(of: store.exportPDFDemande?.id) { _, id in
            // Le document déjà affiché ne se rend pas de nouveau : passé ce délai, il est prêt.
            guard id != nil else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { servirExportDemande() }
        }
    }

    // MARK: Reprendre la lecture (1.7)

    /// Une fois la page rendue et la place du fichier connue — dans un ordre ou dans l'autre —, la
    /// page revient où l'on s'était arrêté, une fois par fichier ouvert, puis suit la lecture. Un
    /// document ouvert sur un endroit précis (un chapitre, une recherche, une annotation) y reste.
    private func reprendreSiPret(rendu: Bool = false) {
        guard let url = store.document?.sourceURL else { return }
        let chemin = url.standardizedFileURL.path
        if rendu { renduPour = chemin }
        guard renduPour == chemin, let (pour, place) = placeLecture, pour == chemin,
              repriseFaite != chemin else { return }
        repriseFaite = chemin
        web.suivreLecture(true)
        guard store.sectionDemandee == nil, cibleOuverture != chemin,
              let p = PositionsLecture.partage.position(place) else { return }
        web.reprendreLecture(p.pourLaPage)
        withAnimation { repriseMontree = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { withAnimation { repriseMontree = false } }
    }

    private func ouvertSurUneCible() {
        cibleOuverture = store.document?.sourceURL?.standardizedFileURL.path
    }

    /// La flèche « Revenir en haut » (Patrick, 13/12/2026 : « Le bouton pour revenir en haut du doc
    /// a disparu ») — celle de l'accueil : un rond de verre clair, en bas à droite, qui paraît une fois
    /// le document descendu de plus d'un écran. Dans la pile du lecteur, au-dessus de la vue web :
    /// posée dans le bandeau du haut, un toucher atteignait aussi la page dessous.
    private var flecheHaut: some View {
        ZStack {
            if web.loinDuHaut && !modeLivre && !presenting {
                Button { web.allerEnHaut() } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 48, height: 48)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .glassEffect(.clear.interactive(), in: Circle())
                .accessibilityLabel(tr("Revenir en haut du document"))
                .help(tr("Revenir en haut du document"))
                .padding(.trailing, 16)
                .padding(.bottom, 12)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: web.loinDuHaut)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
    }

    /// Un avis, sans bouton : sur le Duo, un toucher sur ce bandeau atteignait aussi la page dessous
    /// (« Revenir au début » ouvrait l'illustration placée là). La flèche « Revenir en haut » ramène en haut.
    @ViewBuilder private var bandeauReprise: some View {
        if repriseMontree {
            HStack(spacing: 10) {
                Image(systemName: "bookmark.fill")
                    .font(.caption)
                    .foregroundStyle(orange)
                Text(tr("Reprise là où vous en étiez"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(.bar)
            .overlay(alignment: .bottom) { Divider().opacity(0.5) }
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    /// Exporte le PDF qu'une action de Raccourcis attend, si c'est bien le document affiché. Les
    /// annotations et les cartes se posent juste après le rendu : un instant de plus.
    /// 1.6 (`LiensCoffre`) : la section d'un lien `mdviewer://coffre/…#section`, et « Cité par » au
    /// pied d'un document du coffre.
    private func servirLiens() {
        if let section = store.sectionDemandee {
            store.sectionDemandee = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { web.scrollToHeading(section) }
        }
        // Le document affiché maintenant : cette fonction est posée une fois, à l'apparition du
        // lecteur, et un lien suivi change de document sans changer de lecteur — `document` serait
        // resté le premier (« Cité par » d'un autre document, vu au simulateur).
        // Relié au coffre du Mac (16/12/2026 — Patrick : « J'ai ajouté un lien sur le plan de test et je
        // ne le vois pas ») : l'appareil n'a pas le coffre sur son disque, c'est le Mac qui sait qui
        // cite ce document (`mdviewer_get_links`).
        if ModeCoffre.courant == .client {
            servirCiteParDuMac()
            return
        }
        guard let actuel = store.document,
              let rapport = LiensCoffre.rapport(pour: actuel.sourceURL, vault: store.vault) else {
            web.poserCitePar([], titre: "")
            return
        }
        let vault = store.vault
        Task { @MainActor in
            await LiensCoffre.partage.actualiser(vault)
            let citant = LiensCoffre.partage.citePar(rapport, vault: vault)
            var elements: [[String: String]] = []
            for r in citant.prefix(50) {
                // Une pensée se nomme par sa première ligne, pas par son nom de fichier (« 2026-12-15 20.45 2 »).
                let titre = FichiersPensees.estFichierPensee(LiensCoffre.chemin(r))
                    ? await OutilsMCPCoffre.titre(r, racine: vault.resolveFolder())
                    : LiensCoffre.sansExtension(r.name)
                var e = ["titre": titre, "lien": LiensCoffre.lien(r),
                         "mention": DecoupageParDate.mention(pour: r.modified)]
                // 1.7 (Patrick, 14/12/2026) : la vignette de chaque document qui cite celui-ci.
                if let u = URL(string: e["lien"] ?? ""), let c = await LienWeb.carteCoffre(u),
                   let i = LienWeb.donneesPage(c, cote: 120)["image"] { e["image"] = i }
                elements.append(e)
            }
            web.poserCitePar(elements, titre: tr("Cité par") + " · \(citant.count)")
        }
    }

    /// « Cité par » sur un appareil relié : les documents du Mac qui citent celui-ci, tels que le Mac
    /// les donne. Un Mac qui ne répond pas, ou d'avant la 1.6, laisse le pied du document vide.
    private func servirCiteParDuMac() {
        // L'index du cache d'abord : il suit un renommage tout de suite, la base de recherche
        // seulement à la synchronisation suivante (essai client / serveur du 16/12/2026).
        guard let actuel = store.document, let u = actuel.sourceURL,
              let id = ClientMac.idDuCache(u) ?? ClientMac.partage.idPourNomDeFichier(u.lastPathComponent),
              id.hasPrefix("coffre:") else {
            web.poserCitePar([], titre: "")
            return
        }
        let chemin = String(id.dropFirst("coffre:".count))
        Task { @MainActor in
            guard let r = try? await ClientMac.partage.appeler("mdviewer_get_links", ["path": chemin], delai: 15),
                  let entrants = r["links_in"] as? [[String: Any]], store.document?.id == actuel.id else {
                if store.document?.id == actuel.id { web.poserCitePar([], titre: "") }
                return
            }
            let jour = DateFormatter()
            jour.locale = Locale(identifier: "en_US_POSIX")
            jour.dateFormat = "yyyy-MM-dd"
            var elements: [[String: String]] = []
            for d in entrants.prefix(50) {
                guard let lien = d["uri"] as? String else { continue }
                var e = ["titre": d["title"] as? String ?? "", "lien": lien]
                // Le Mac ne donne que le jour : « Aujourd'hui », « Hier », pas une heure de minuit.
                if let j = d["date"] as? String, let date = jour.date(from: j) {
                    let c = Calendar.current
                    e["mention"] = c.isDateInToday(date) ? tr("Aujourd'hui")
                        : c.isDateInYesterday(date) ? tr("Hier") : DecoupageParDate.mention(pour: date)
                }
                if let u = URL(string: lien), let c = await LienWeb.carteCoffre(u),
                   let i = LienWeb.donneesPage(c, cote: 120)["image"] { e["image"] = i }
                elements.append(e)
            }
            guard store.document?.id == actuel.id else { return }
            web.poserCitePar(elements, titre: elements.isEmpty ? "" : tr("Cité par") + " · \(entrants.count)")
        }
    }

    private func servirExportDemande() {
        guard let demande = store.exportPDFDemande, !demande.servie,
              demande.document == store.document?.id else { return }
        store.exportPDFDemande = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            web.avecMentionExport(mentionExport) { fini in
                web.exportPDF { url in
                    fini()
                    demande.servir(url)
                }
            }
        }
    }

    // MARK: L'écoute (1.6)

    /// Lit le document à voix haute, depuis là où l'écoute s'était arrêtée.
    private func ecouter() {
        ecoute.surPhrase = { [weak web] p in web?.surlignerLecture(p) }
        ecoute.surArret = { [weak web] in web?.effacerLecture() }
        let cle = document.sourceURL?.standardizedFileURL.path ?? document.filename
        let titreDoc = title.isEmpty ? document.filename : title
        web.blocsLecture { blocs in
            guard !blocs.isEmpty else { return }
            ecoute.preparer(blocs, cle: cle, titre: titreDoc)
            ecoute.lire(depuis: ecoute.positionGardee)
        }
    }

    @ViewBuilder private var barreEcoute: some View {
        if ecoute.etat != .arret {
            HStack(spacing: 18) {
                Button { ecoute.precedent() } label: { Image(systemName: "backward.fill") }
                    .accessibilityLabel(tr("Paragraphe précédent"))
                Button { ecoute.basculer() } label: {
                    Image(systemName: ecoute.etat == .lecture ? "pause.fill" : "play.fill").font(.title3)
                }
                .accessibilityLabel(ecoute.etat == .lecture ? tr("Pause") : tr("Lecture"))
                Button { ecoute.suivant() } label: { Image(systemName: "forward.fill") }
                    .accessibilityLabel(tr("Paragraphe suivant"))
                Text("\(ecoute.index + 1) / \(ecoute.phrases.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                Menu {
                    Picker(tr("Vitesse"), selection: $ecoute.vitesse) {
                        ForEach(LecteurVocal.vitesses, id: \.self) { v in
                            Text(v.formatted(.number.precision(.fractionLength(0...1))) + "×").tag(v)
                        }
                    }
                } label: {
                    Text(ecoute.vitesse.formatted(.number.precision(.fractionLength(0...1))) + "×")
                        .font(.callout.weight(.semibold).monospacedDigit())
                }
                .accessibilityLabel(tr("Vitesse"))
                Button { ecoute.arreter() } label: { Image(systemName: "xmark") }
                    .accessibilityLabel(tr("Arrêter l’écoute"))
            }
            .tint(orange)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .glassEffect(.regular.interactive(), in: .capsule)
            .padding(.bottom, 14)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    /// 1.7 : le passage choisi pour une note pour l'assistant, cité dans la demande.
    private var passageEnAttente: String {
        let t = (annotationsDoc.noteEnAttente?.ancre.exact ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        guard !t.isEmpty else { return tr("Ce que vous écrivez ici, l’assistant le lira par MCP.") }
        return "« " + (t.count > 160 ? String(t.prefix(160)) + "…" : t) + " »"
    }

    // MARK: Ce qui a changé (1.6)

    private func marquerChangements() {
        guard let c = changements else { return }
        // 1.7 — Les paragraphes retirés reparaissent en rouge, barrés, à leur place (Patrick,
        // 14/12/2026 : « la suppression n'est pas apparue ni signalée en rouge »).
        let retires = c.retires.enumerated().map { i, p in
            (texte: VersionsLues.texteSimple(p), apres: i < c.retiresApres.count ? c.retiresApres[i] : nil)
        }
        web.marquerNouveaux(c.ajoutes.map(VersionsLues.texteSimple), retires: retires)
    }

    /// « Depuis votre lecture du 28 nov. : 3 paragraphes nouveaux ou modifiés · 1 retiré ».
    @ViewBuilder private var bandeauChangements: some View {
        if let c = changements {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.caption)
                    .foregroundStyle(orange)
                Text(ChangementsView.resume(c, revisions: ChangementsView.depuis(c, journal: revisionsDoc?.journal)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Spacer(minLength: 8)
                if !c.vide {
                    Button(tr("Aller au premier")) { web.allerAuNouveau(0) }
                        .font(.caption.weight(.medium))
                        .buttonStyle(.plain)
                        .foregroundStyle(orange)
                }
                Button(tr("Détails")) { detailsChangements = true }
                    .font(.caption.weight(.medium))
                    .buttonStyle(.plain)
                    .foregroundStyle(orange)
                Button {
                    changements = nil
                    web.effacerNouveaux()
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
        }
    }

    // MARK: Relire après un assistant (1.7)

    /// 1.7 — Le document lu suit ses modifications faites ailleurs (Patrick, 14/12/2026 : « Je suis
    /// en train de modifier un document sur iPad et je le consulte sur iPhone. Je ne vois pas les
    /// modifications arriver sur iPhone »). Un document du Mac, sur un appareil relié : le client
    /// relève le Mac toutes les 4 s et renouvelle sa copie (`ClientMac.documentLu`). Un fichier du
    /// coffre d'ici (iCloud, dossier local) : sa date est relevée toutes les 3 s — un fichier iCloud
    /// est d'abord demandé dans sa dernière version — et le lecteur le relit quand elle change.
    private func suivreFichier() async {
        guard let url = document.sourceURL else { return }
        if ModeCoffre.courant == .client, let id = ClientMac.idDuCache(url) {
            ClientMac.partage.documentLu = id
            return
        }
        if ModeCoffre.courant == .client { ClientMac.partage.documentLu = nil }
        let racine = VaultStore.partage.resolveFolder()
        let lireDate = { () async -> Date? in
            await Task.detached(priority: .utility) { () -> Date? in
                let acces = racine?.startAccessingSecurityScopedResource() ?? false
                defer { if acces { racine?.stopAccessingSecurityScopedResource() } }
                var u = url
                u.removeAllCachedResourceValues()
                if let v = try? u.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
                   v.isUbiquitousItem == true, v.ubiquitousItemDownloadingStatus != .current {
                    try? FileManager.default.startDownloadingUbiquitousItem(at: u)
                }
                return (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            }.value
        }
        // 1.7 : chaque seconde tant qu'un autre appareil écrit, de moins en moins souvent quand il
        // s'arrête (`RythmeSuivi`).
        var rythme = RythmeSuivi(repos: 3)
        var connue = await lireDate()
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(Int(rythme.intervalle * 1000)))
            guard !Task.isCancelled else { return }
            guard let d = await lireDate(), d != connue else { rythme.rienDeNeuf(); continue }
            connue = d
            rythme.changement()
            if !presenting { relireApresAssistant(url) }
        }
    }

    private func relireApresAssistant(_ url: URL) {
        let nom = document.filename
        let racine = VaultStore.partage.resolveFolder()
        Task {
            let lu = await Task.detached(priority: .userInitiated) { () -> (String, AnnotationsIntegrees.Bloc?)? in
                let acces = racine?.startAccessingSecurityScopedResource() ?? false
                defer { if acces { racine?.stopAccessingSecurityScopedResource() } }
                var resultat: (String, AnnotationsIntegrees.Bloc?)?
                var erreur: NSError?
                NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &erreur) { u in
                    guard let d = try? Data(contentsOf: u) else { return }
                    let (texte, bloc) = AnnotationsIntegrees.separer(MarkdownLoader.decode(d))
                    resultat = (texte, bloc)
                }
                return resultat
            }.value
            guard let (texte, integrees) = lu, texte != document.text,
                  store.document?.sourceURL?.cheminComparable == url.cheminComparable else { return }
            store.document = MarkdownDocument(filename: nom, text: texte, sourceURL: url, integrees: integrees)
        }
    }

    // MARK: Notes pour l'assistant (1.7)

    /// « 2 notes pour l’assistant à traiter » en tête du document ; « Voir » mène à la première.
    @ViewBuilder private var bandeauNotes: some View {
        let aTraiter = annotationsDoc.notes.filter { $0.traitee == nil }
        if !aTraiter.isEmpty && !compteurNotesFerme && !presenting {
            HStack(spacing: 10) {
                Image(systemName: "text.bubble.fill")
                    .font(.caption)
                    .foregroundStyle(orange)
                Text(aTraiter.count == 1 ? tr("Une note pour l’assistant à traiter")
                                         : tr("%@ notes pour l’assistant à traiter", "\(aTraiter.count)"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Spacer(minLength: 8)
                Button(tr("Voir")) {
                    guard let n = aTraiter.first else { return }
                    web.montrerAnnotation(n.id)
                    annotationsDoc.montrerNote(n.id)
                }
                .font(.caption.weight(.medium))
                .buttonStyle(.plain)
                .foregroundStyle(orange)
                Button {
                    compteurNotesFerme = true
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
        }
    }

    // MARK: Traduction

    /// Une traduction automatique se signale — comme le résumé le fait déjà — et
    /// l'original reste à un geste. Le bandeau dit trois choses et pas une de plus :
    /// que le texte est traduit, d'où il vient, et que rien n'est sorti de l'appareil.
    @ViewBuilder private var bandeauTraduction: some View {
        switch translator.state {
        case .attente(let source, let cible):
            bandeauProposition(source: source, cible: cible)
        case .running(let faits, let total):
            bandeau(progression: total > 0 ? Double(faits) / Double(total) : 0,
                    texte: avecAnnotations(tr("Traduction en cours…")))
        case .finished(_, let echecs):
            bandeau(progression: nil,
                    texte: avecAnnotations(echecs == 0
                        ? tr("Traduit sur l’appareil · %@", nomLangueSource)
                        : tr("Traduit, sauf %d passage", echecs)))
        default:
            EmptyView()
        }
    }

    /// Option Analytic (1.4) : les annotations tiennent au texte d'origine — sur la traduction, la
    /// page ne les retrouve pas et elles disparaissent. Le bandeau le dit, et « Voir l'original »,
    /// juste à côté, les rend.
    private func avecAnnotations(_ texte: String) -> String {
        let n = annotationsDoc.orphelines.count
        guard afficheTraduction, n > 0 else { return texte }
        return texte + " · " + tr("%d annotation sur l’original", n)
    }

    /// Le bandeau qui demande avant de télécharger. Il dit le prix — un dictionnaire à
    /// récupérer — plutôt que de laisser une invite système l'annoncer à sa place.
    private func bandeauProposition(source: String, cible: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.down.circle")
                .font(.caption)
                .foregroundStyle(orange)
            Text(tr("Ce document est en %@. Le traduire en %@ demande un téléchargement.",
                    nomDeLangue(source), nomDeLangue(cible)))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer(minLength: 8)
            Button(tr("Traduire")) { accepterTraduction(cible: cible) }
                .font(.caption.weight(.medium))
                .buttonStyle(.plain)
                .foregroundStyle(orange)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider().opacity(0.5) }
    }

    private func bandeau(progression: Double?, texte: String) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "character.book.closed")
                    .font(.caption)
                    .foregroundStyle(orange)
                Text(texte)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Spacer(minLength: 8)
                Button(afficheTraduction ? tr("Voir l’original") : tr("Voir la traduction")) {
                    afficheTraduction.toggle()
                    web.afficherTraduction(afficheTraduction)
                    // Les diagrammes et les marqueurs suivent : un document « original »
                    // qui garderait ses libellés traduits ne serait pas l'original.
                    if afficheTraduction { web.reappliquerExtras() } else { web.restaurerExtras() }
                    web.titreCourant { t in if !t.isEmpty { title = t } }
                }
                .font(.caption.weight(.medium))
                .buttonStyle(.plain)
                .foregroundStyle(orange)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)

            // La barre du diaporama, au même trait : elle se remplit et disparaît à la
            // fin. Elle mesure des caractères et non des blocs — un titre et un
            // paragraphe de trente lignes ne pèsent pas pareil, et une barre qui avance
            // par à-coups ne dit rien du temps restant.
            if let p = progression {
                GeometryReader { proxy in
                    Rectangle()
                        .fill(orange)
                        .frame(width: proxy.size.width * max(0, min(1, p)))
                        .animation(.linear(duration: 0.25), value: p)
                }
                .frame(height: 2)
            }
        }
        .background(.bar)
        .overlay(alignment: .bottom) { Divider().opacity(0.5) }
    }

    /// Le nom de la langue d'origine, dit dans la langue du lecteur.
    private var nomLangueSource: String {
        guard let code = translator.demandeSource else { return "" }
        let locale = Locale(identifier: Localization.shared.code)
        let nom = locale.localizedString(forLanguageCode: code) ?? code
        // « français » en début de segment se capitalise, comme le fait le système.
        return nom.prefix(1).uppercased() + nom.dropFirst()
    }


    /// Décide s'il y a lieu de traduire, et lance la vague. Trois refus possibles, et
    /// chacun est un refus rapide : l'option est éteinte, le document est déjà dans la
    /// langue du lecteur, ou l'appareil ne sait pas faire cette paire.
    /// L'option, telle qu'elle vaut vraiment. Le harnais existe parce qu'une app
    /// sandboxée ne voit pas les préférences écrites de l'extérieur : un lancement
    /// scripté n'a que l'environnement pour cocher la case. Il ouvre la porte, il
    /// n'invente pas de traduction — le texte affiché reste celui du vrai modèle.
    /// Le nom ne doit ressembler à aucun objet livré : `window.OKIA.translation` est
    /// une API de production, et c'est cette confusion-là qui avait bloqué toute
    /// livraison du temps de OKIA_PRESENT.
    private var traductionActive: Bool {
        #if DEBUG
        if let forcee = ProcessInfo.processInfo.environment["OKIA_AUTO_TR"], !forcee.isEmpty {
            return forcee != "off"
        }
        #endif
        return autoTranslate
    }

    /// Le lecteur a accepté le téléchargement : on repart d'une collecte fraîche plutôt
    /// que de rejouer celle de tout à l'heure, qu'une recherche entre-temps aurait pu
    /// rendre caduque.
    private func accepterTraduction(cible: String) {
        guard case .attente(let source, _) = translator.state else { return }
        web.collecterTraduisible { blocs, defilement in
            guard !blocs.isEmpty else { return }
            afficheTraduction = true
            translator.demarrer(blocs: blocs, defilement: defilement,
                                source: source, cible: cible)
        }
    }

    /// La langue d'arrivée en cours, ou celle des réglages tant que rien n'a été demandé.
    private var cibleActive: String { translator.demandeCible ?? Localization.shared.code }

    /// Le nom d'une langue, dit dans celle du lecteur, première lettre en capitale.
    private func nomDeLangue(_ code: String) -> String {
        let locale = Locale(identifier: Localization.shared.code)
        let nom = locale.localizedString(forLanguageCode: code) ?? code
        return nom.prefix(1).uppercased() + nom.dropFirst()
    }

    /// Traduire vers la langue demandée depuis le bouton, que l'option automatique soit
    /// active ou non — c'est un geste explicite, il n'a pas à passer par les Réglages.
    private func traduireVers(_ cible: String) {
        web.collecterTraduisible { blocs, defilement in
            guard !blocs.isEmpty,
                  let source = langueDetectee ?? DocumentTranslator.langue(de: blocs),
                  source != cible else { return }
            Task { @MainActor in
                switch await DocumentTranslator.aptitude(de: source, vers: cible) {
                case .impossible:
                    return
                case .aTelecharger, .pret:
                    // Pas de bandeau ici : le lecteur vient de désigner une langue, son
                    // geste vaut demande. Si un dictionnaire manque, c'est l'invite du
                    // système qui le dira — la doubler serait demander deux fois.
                    // La mémoire est indexée par le texte d'origine seulement : changer de
                    // langue d'arrivée sans l'oublier reposerait de l'allemand sur un
                    // document qu'on vient de demander en espagnol.
                    if translator.demandeCible != cible { translator.oublier() }
                    afficheTraduction = true
                    translator.demarrer(blocs: blocs, defilement: defilement,
                                        source: source, cible: cible)
                }
            }
        }
    }

    /// Devine la langue du document dès le rendu — pour le bouton — puis traduit si
    /// l'option automatique le demande. Une seule collecte sert aux deux.
    private func analyserPuisTraduire() {
        let cible = Localization.shared.code
        web.collecterTraduisible { blocs, defilement in
            guard !blocs.isEmpty else { langueDetectee = nil; return }
            let source = DocumentTranslator.langue(de: blocs)
            langueDetectee = source
            guard traductionActive, let source, source != cible else { return }
            Task { @MainActor in
                switch await DocumentTranslator.aptitude(de: source, vers: cible) {
                case .impossible: return
                case .aTelecharger: translator.attendre(source: source, cible: cible)
                case .pret:
                    afficheTraduction = true
                    translator.demarrer(blocs: blocs, defilement: defilement,
                                        source: source, cible: cible)
                }
            }
        }
    }

    private func traduireSiDemandé() {
        guard traductionActive else { return }
        let cible = Localization.shared.code
        web.collecterTraduisible { blocs, defilement in
            guard !blocs.isEmpty else { return }
            guard let source = DocumentTranslator.langue(de: blocs) else { return }
            // Un document déjà dans la langue du lecteur n'a rien à gagner à un
            // aller-retour par le modèle, qui le réécrirait sans le traduire.
            guard source != cible else { return }
            Task { @MainActor in
                // `status(from:to:)` fait foi et répond en quelques dizaines de
                // millisecondes ; il évite d'ouvrir une session qui ne mènerait à rien.
                afficheTraduction = true
                switch await DocumentTranslator.aptitude(de: source, vers: cible) {
                case .impossible:
                    return
                case .pret:
                    translator.demarrer(blocs: blocs, defilement: defilement,
                                        source: source, cible: cible)
                case .aTelecharger:
                    // Le dictionnaire manque. Le télécharger fait tomber une invite
                    // système : elle doit répondre à un geste, pas surprendre un lecteur
                    // au milieu d'une page. On propose, on n'impose pas.
                    translator.attendre(source: source, cible: cible)
                }
            }
        }
    }

    // MARK: Title bar

    /// Plus de coin à contourner. Il réservait, en haut de la page, la place de la caméra et de
    /// l'heure du Duo quand notre barre flottait sur la page ; la barre du système range
    /// désormais ses commandes dans la colonne réservée, et la page garde les marges que le
    /// système lui donne. Le coin, lui, rognait le titre et les images : de la place perdue.
    private func poserCoinLibre() {
        web.setCoinLibre(largeur: 0, hauteur: 0)
        // Sur le Duo, barre visible, la page passe sous la colonne du système, où sont rangés les
        // boutons de verre : le texte s'arrête juste avant eux, du côté où est la colonne. 52 points
        // fixes ne suffisaient pas — le texte passait sous les boutons — et, l'appareil tourné, la
        // marge restait à droite pendant que les boutons couvraient la gauche (Patrick). Le livre
        // gère la sienne.
        // Duo mi-replié : la barre, toujours visible depuis le build 85, range sa colonne au bord
        // droit de la page de gauche — sur le texte. La page lui laisse sa place ; la page de
        // droite, de même largeur, s'arrête d'autant avant l'heure.
        let colonneDansLeLivre = appareilPliable && modeLivre && !livreVertical
        web.setMargeOutils(appareilPliable && !modeLivre ? largeurSousColonne() : (colonneDansLeLivre ? 76 : 0),
                           aGauche: colonneAGauche)
    }

    /// Ce que la vue web a sous la colonne du système, moins 16 points : les boutons de verre
    /// commencent environ 24 points après le bord de la colonne, le texte s'arrête 8 points avant eux.
    private func largeurSousColonne() -> CGFloat {
        guard let vue = web.webView, let fenetre = vue.window else { return 52 }
        let cadre = vue.convert(vue.bounds, to: fenetre), marges = fenetre.safeAreaInsets
        // Jamais plus que la colonne elle-même : pendant une rotation, la vue web garde un instant
        // son ancienne largeur, et la marge prenait toute la différence — tourné en portrait, le
        // texte restait serré dans les trois cinquièmes de l'écran (Patrick, Duo). En portrait,
        // la colonne passe en haut : plus de marge sur les côtés.
        let fin = min(cadre.maxX, fenetre.bounds.width), debut = max(cadre.minX, 0)
        let dessous = colonneAGauche ? min(marges.left - debut, marges.left)
                                     : min(fin - (fenetre.bounds.width - marges.right), marges.right)
        return dessous > 20 ? dessous - 16 : 0
    }

    /// L'écran a-t-il la place de deux parties ? Le Duo déplié, de part et d'autre de sa pliure ;
    /// ailleurs, un grand écran en paysage — iPhone Pro Max, iPad : au moins 800 points de large,
    /// plus large que haut. Un iPhone en portrait, ou le Duo plié, n'en a pas la place.
    private var deuxPartiesPossibles: Bool {
        #if targetEnvironment(macCatalyst)
        // Le Mac, dès que sa fenêtre est assez large : la conversion, le résumé et la discussion
        // s'ouvrent à côté du document. Une fenêtre étroite garde ses feuilles.
        return tailleEcran.width >= 900
        #else
        if appareilPliable { return charniereOuverte }
        return tailleEcran.width > tailleEcran.height && tailleEcran.width >= 800
        #endif
    }

    /// Ce que la marge native de la vue web ne couvre pas de la barre, sur le Duo.
    private var margeHauteDuo: CGFloat {
        max(0, barHeight - (web.webView?.scrollView.safeAreaInsets.top ?? 0))
    }

    /// Le mode livre : le Duo partiellement replié, ou un iPad ou un grand iPhone en paysage, sans
    /// panneau ouvert. La partie droite montre la suite du document, et l'on tourne les doubles
    /// pages d'un balayage.
    private var modeLivre: Bool {
        guard panneauDuo == nil else { return false }
        if appareilPliable { return charnierePartielle }
        // iPad et grand iPhone tenus en paysage, Mac à fenêtre large : deux pages côte à côte,
        // comme un livre ouvert — si le lecteur l'a choisi.
        return livreChoisi && deuxPartiesPossibles
    }

    /// Ouvre le livre : la page de gauche envoie sa copie à celle de droite, les deux prennent la
    /// même largeur de texte — la plus petite des deux —, puis leur défilement se lie.
    private func demarrerLivre() {
        guard modeLivre else { return }
        let livre = self.livre, web = self.web, pagination = paginationLivre
        #if DUO_SDK && !targetEnvironment(macCatalyst)
        pagination.vertical = livreVertical
        #endif
        web.onMiroir = { livre.poser($0); pagination.recalculerPlusTard() }
        web.onRecouper = { pagination.recalculerPlusTard() }
        web.onCarte = { tappedCarte = $0 }
        web.suivreMiroir(true)
        // Les annotations, sur la page de droite aussi (1.4).
        annotationsDoc.poser()
        // La marge de la colonne avant la mesure : posée quand la page n'était pas encore prête,
        // elle s'était perdue, et la page de gauche passait sous les commandes.
        web.setMargeOutils(CGFloat(web.margeOutils), aGauche: web.outilsAGauche)
        web.largeurNaturelle { a in
            livre.largeurNaturelle { b in
                let largeur = min(a, b)
                if largeur > 0 {
                    web.setLargeurLivre(largeur)
                    livre.setLargeurLivre(largeur)
                }
                // Le temps que la copie se pose et se mette en page.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    pagination.relier(gauche: web.webView, droite: livre.webView)
                }
            }
        }
    }

    private func arreterLivre() {
        paginationLivre.delier()
        web.teindreFond()
        web.onTapPage = nil
        web.suivreMiroir(false)
        web.onMiroir = nil
        web.onRecouper = nil
        web.setLargeurLivre(0)
    }

    /// Deux parties : quand l'écran en a la place et qu'une seconde partie est demandée.
    private var deuxParties: Bool { deuxPartiesPossibles && panneauDuo != nil }

    /// Ouvre le sommaire, le résumé ou la discussion : dans la seconde partie quand l'écran en a la
    /// place — à côté du document, qu'on continue de lire — sinon dans une feuille, comme avant.
    private func ouvrir(_ panneau: PanneauDuo) {
        if deuxPartiesPossibles {
            panneauDuo = panneau
            return
        }
        switch panneau {
        case .sommaire:   showTOC = true
        case .resume:     showSummary = true
        case .discussion: showChat = true
        case .conversion: showConverter = true
        case .entites:    showEntites = true
        }
    }

    /// La seconde partie du Duo.
    @ViewBuilder private func secondePartie(_ panneau: PanneauDuo) -> some View {
        Group {
            switch panneau {
            case .sommaire:
                TableOfContentsView(items: web.toc) { item in web.scrollToHeading(item.id) }
            case .resume:
                DocumentSummaryView(sourceTitle: title.isEmpty ? document.filename : title,
                                    sourceMarkdown: document.text)
            case .discussion:
                DocumentChatView(sourceTitle: title.isEmpty ? document.filename : title,
                                 sourceMarkdown: document.text)
            case .conversion:
                // La présentation se construit à côté du rapport, qu'on continue de lire.
                PresentationConverterView(document: document,
                                          titreAffiche: title.isEmpty ? document.filename : title,
                                          onPresenter: { d in presentationConvertie = d },
                                          onModifier: { d in conversionEnEdition = d },
                                          conversion: conversion)
            case .entites:
                EntitesView(document: document, analyse: analyseEntites, surChoix: chercherEntite)
            }
        }
        .environment(\.fermerPanneau, { panneauDuo = nil })
    }

    /// 1.7 — Un seul bouton « < » à la place de la maison et du retour (Patrick, 16/12/2026 : « À la
    /// place de la maison : ne devrait-on pas mettre le signe < », puis « Oui fais » pour un bouton
    /// unique) : le geste de retour d'iOS. Après un lien, il revient au document précédent (⌘[ sur
    /// Mac, comme dans Safari) ; sinon, à l'accueil. Un appui long ouvre l'accueil et l'historique.
    private var boutonRetour: some View {
        let avant = store.precedents
        let nom: (DocumentStore.Precedent) -> String = { $0.entite?.nom ?? ($0.document.filename as NSString).deletingPathExtension }
        return Menu {
            Button(action: onHome) { Label(tr("Écran d’accueil"), systemImage: "house") }
            if !avant.isEmpty {
                Section {
                    ForEach(Array(avant.indices.reversed()), id: \.self) { i in
                        Button { store.revenir(a: i) } label: {
                            Label(nom(avant[i]), systemImage: avant[i].entite == nil ? "doc.text" : "person.text.rectangle")
                        }
                    }
                }
            }
        } label: {
            Label(avant.last.map { tr("Revenir à « %@ »", nom($0)) } ?? tr("Écran d’accueil"), barre: "chevron.backward")
        } primaryAction: {
            retourOuAccueil()
        }
        .accessibilityLabel(avant.last.map { tr("Revenir à « %@ »", nom($0)) } ?? tr("Écran d’accueil"))
    }

    /// ⌘[ : le raccourci d'un bouton caché, un menu n'en porte pas. Derrière la page, et non plus
    /// derrière « < » : avec lui, le bouton n'était plus un simple bouton, et le Duo le sortait de
    /// sa colonne pour la rangée du haut.
    private var raccourciRetour: some View {
        Button { store.revenir() } label: { EmptyView() }
            // Sur Mac et sur iPad, ⌘[ est dans Présentation (`menusMac`).
                        .keyboardShortcut(BarreDesMenus.presente ? nil : KeyboardShortcut("[", modifiers: .command))
            .disabled(store.precedents.isEmpty)
            .opacity(0)
            .accessibilityHidden(true)
    }

    /// Le Duo, hors recherche : « < » dans la colonne de droite, en haut.
    private var retourEnColonne: Bool { appareilPliable && !isSearching }

    /// Le document précédent, sinon l'accueil : le bouton « < » et le glissement depuis le bord.
    private func retourOuAccueil() {
        if store.precedents.isEmpty { onHome() } else { store.revenir() }
    }

    /// La barre d'outils du système. Les commandes y vont par groupes — chacun sa capsule de
    /// Liquid Glass —, en icônes monochromes, comme dans fornews. Sur un iPhone tenu droit, trois
    /// icônes, et le reste dans un menu « … » : iOS laisse tomber sans rien dire ce qui ne tient
    /// pas dans la barre.
    @ToolbarContentBuilder private var barreOutils: some ToolbarContent {
        // Sur le Duo, « < » est en haut de la colonne de droite (`retourEnColonne`) ; pendant une
        // recherche, le système vide la colonne : il revient en haut à gauche.
        if !retourEnColonne {
            ToolbarItem(placement: .topBarLeading) { boutonRetour.teinteBarre().accessibilityIdentifier("lecteur.retour") }
        }
        #if !targetEnvironment(macCatalyst)
        if titreEnVerre {
        ToolbarItem(placement: .topBarLeading) {
            let texte = title.isEmpty ? document.filename : title
            // Sa largeur naturelle, plafonnée : laissée à la barre, elle le réduisait à « f… » ;
            // imposée entière, elle faisait tomber une commande sur iPhone.
            let naturelle = ceil((texte as NSString).size(withAttributes: [.font: UIFont.preferredFont(forTextStyle: .headline)]).width) + 2
            Text(texte)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: min(naturelle, largeurTitre), alignment: .leading)
                .padding(.horizontal, 6)
                .accessibilityAddTraits(.isHeader)
        }
        }
        #endif
        if isSearching {
            // Pendant une recherche : le compte et les flèches, rien d'autre.
            ToolbarItemGroup(placement: .primaryAction) {
                Text(compteRecherche)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
                Button { web.searchPrev() } label: { Image.barre("chevron.up") }
                    .inactifDansLaBarre(web.searchResult.count == 0)
                    .accessibilityLabel(tr("Précédent"))
                Button { web.searchNext() } label: { Image.barre("chevron.down") }
                    .inactifDansLaBarre(web.searchResult.count == 0)
                    .accessibilityLabel(tr("Suivant"))
            }
        } else if tailleHorizontale == .compact && !appareilPliable {
            // Sur le Duo, jamais de menu « … » : sa colonne a la hauteur de toutes les commandes,
            // à portée d'un seul toucher (Patrick — pas de sous-sous-menu pour traduire).
            ToolbarItemGroup(placement: .primaryAction) {
                if DocumentSummarizer.isAvailable { boutonIntelligence.accessibilityIdentifier("lecteur.intelligence") }
                boutonApparence.accessibilityIdentifier("lecteur.apparence")
                menuPlus.accessibilityIdentifier("lecteur.plus")
            }
        } else if tailleHorizontale == .compact || appareilPliable {
            // Le Duo replié : sa colonne ne tient plus toutes les commandes depuis « Modifier »
            // (1.7). Le système rangeait alors le reste dans son propre « … », et la recherche
            // avec, en laissant sa bulle vide en bas (Patrick, capture du 10/12/2026, build 282) :
            // les commandes moins courantes vont dans un « … » à nous, la loupe reste en bas.
            // Le Duo déplié aussi : sa colonne est moins haute encore (Patrick, capture du
            // 13/12/2026, build 308 : « Regarde le bas du menu »).
            // Sur le Duo, le Sommaire passe aussi dans le « … » : une activité en direct (un lecteur
            // de musique) allonge la pastille en haut de la colonne et poussait la loupe hors de
            // l'écran (Patrick, capture du 14/12/2026, build 317 ; « Sommaire » choisi par lui).
            // « < » en haut de la colonne, sous le pouce, avec les autres commandes (Patrick,
            // 16/12/2026 : « Je propose de remettre le bouton < en haut de la toolbar de droite »).
            if retourEnColonne {
                ToolbarItemGroup(placement: .primaryAction) { boutonRetour.teinteBarre().accessibilityIdentifier("lecteur.retour") }
                ToolbarSpacer(.fixed, placement: .primaryAction)
            }
            ToolbarItemGroup(placement: .primaryAction) {
                boutonEcoute.accessibilityIdentifier("lecteur.ecoute")
                if DocumentSummarizer.isAvailable { boutonIntelligence.accessibilityIdentifier("lecteur.intelligence") }
            }
            ToolbarSpacer(.fixed, placement: .primaryAction)
            // Les Entités, sur le Duo, en haut, avec leur nom, comme « Analyse » à l'accueil (Patrick,
            // 14/12/2026) : un bouton avec un texte quitte la colonne pour la rangée du haut.
            if appareilPliable {
                ToolbarItemGroup(placement: .primaryAction) { boutonEntitesNomme.accessibilityIdentifier("lecteur.entites") }
                ToolbarSpacer(.fixed, placement: .primaryAction)
            }
            ToolbarItemGroup(placement: .primaryAction) {
                boutonApparence.accessibilityIdentifier("lecteur.apparence")
                if !appareilPliable {
                    boutonSommaire.accessibilityIdentifier("lecteur.sommaire")
                    boutonEntites.accessibilityIdentifier("lecteur.entites")
                }
            }
            ToolbarSpacer(.fixed, placement: .primaryAction)
            ToolbarItemGroup(placement: .primaryAction) { menuDuo.accessibilityIdentifier("lecteur.plus") }
        } else {
            ToolbarItemGroup(placement: .primaryAction) {
                if hasSlides { boutonDiaporama.accessibilityIdentifier("lecteur.diaporama") }
                boutonEcoute.accessibilityIdentifier("lecteur.ecoute")
                if DocumentSummarizer.isAvailable { boutonIntelligence.accessibilityIdentifier("lecteur.intelligence") }
            }
            ToolbarSpacer(.fixed, placement: .primaryAction)
            ToolbarItemGroup(placement: .primaryAction) {
                boutonApparence.accessibilityIdentifier("lecteur.apparence")
                boutonSommaire.accessibilityIdentifier("lecteur.sommaire")
                boutonEntites.accessibilityIdentifier("lecteur.entites")
                boutonAnnoter.accessibilityIdentifier("lecteur.annoter")
                if langueDetectee != nil { menuTraduction.accessibilityIdentifier("lecteur.traduction") }
            }
            ToolbarSpacer(.fixed, placement: .primaryAction)
            ToolbarItemGroup(placement: .primaryAction) {
                // La condition hors de l'AnyView : un AnyView vide reste dans la barre en bulle
                // vide, que le menu de débordement ne peut pas prendre (Duo replié, build 282).
                if EditionDocument.modifiable(document) || EditionDocument.copiable(document) { boutonModifier.accessibilityIdentifier("lecteur.modifier") }
                if revisionsDoc != nil { boutonRevisions.accessibilityIdentifier("lecteur.revisions") }
                boutonPartage.accessibilityIdentifier("lecteur.partage")
                // Sur iPad, le « … » prend la place du dossier, et ses commandes : un bouton de plus
                // ne tenait pas, iPad tenu droit, et iOS le laissait tomber sans rien dire.
                #if targetEnvironment(macCatalyst)
                boutonOuvrir.accessibilityIdentifier("lecteur.ouvrir")
                #endif
                menuPlusLarge.accessibilityIdentifier("lecteur.plus")
            }
        }
    }

    /// 1.7 — Le « … » de la barre large (iPad, Mac) : ce qui n'y a pas de bouton. Sans lui, les
    /// Statistiques ne s'ouvraient que sur iPhone et sur le Duo (Patrick, 18/12/2026 : « le bouton …
    /// n'est pas visible », sur Mac).
    private var menuPlusLarge: some View {
        Menu {
            Button { afficheStatistiques = true } label: { Label(tr("Statistiques"), systemImage: "chart.bar.doc.horizontal") }
            Divider()
            #if !targetEnvironment(macCatalyst)
            Button(action: onOpen) { Label(tr("Ouvrir un fichier"), systemImage: "folder") }
            #endif
            ElementsNouveauDocument(store: store)
            Button { ImportEnCours.demander(pour: store) } label: {
                Label(tr("Importer un document…"), systemImage: "square.and.arrow.down.on.square")
            }
            #if !targetEnvironment(macCatalyst)
            // Pour comparer (1.4, iPad) : ce document dans une autre fenêtre, où en ouvrir un autre.
            BoutonNouvelleFenetre { store.reference() }
            #endif
        } label: {
            Image.barre("ellipsis")
        }
        .teinteBarre()
        .accessibilityLabel(tr("Plus"))
    }

    /// Le titre en verre, à côté de la maison, là où la barre a la place : iPad, grand iPhone en
    /// paysage. Sur iPhone tenu droit, il ferait tomber une commande ; sur le Duo, les commandes
    /// sont en colonne et le titre garde sa rangée.
    private var titreEnVerre: Bool { tailleHorizontale != .compact && !appareilPliable && largeurTitre >= 120 }

    /// Ce que la barre peut laisser au titre : maison et commandes en prennent environ 920 points
    /// (820 avant le bouton d’écoute, 870 avant « Modifier », 1.7 ; le « … » a pris la place du dossier). Sur iPad tenu droit, un titre trop large faisait tomber le
    /// groupe du bouton Aa — et avec lui la taille du texte et le livre (Patrick).
    /// « Révisions » (1.7), quand le document en a, en prend 50 de plus.
    private var largeurTitre: CGFloat { min(360, max(0, tailleEcran.width - 920 - (revisionsDoc != nil ? 50 : 0))) }

    // MARK: Les commandes

    /// 1.6 : l'écoute, à un toucher. Rangée dans le panneau Aa, elle ne se trouvait pas (Patrick,
    /// 30/11/2026 : « Je ne vois pas comment écouter un article », sur le Duo).
    private var boutonEcoute: some View {
        Button { if ecoute.etat == .arret { ecouter() } else { ecoute.arreter() } } label: {
            Label(ecoute.etat == .arret ? tr("Écouter le document") : tr("Arrêter l’écoute"),
                  barre: ecoute.etat == .arret ? "speaker.wave.2" : "speaker.slash")
        }
        .teinteBarre()
        .accessibilityLabel(ecoute.etat == .arret ? tr("Écouter le document") : tr("Arrêter l’écoute"))
    }

    private var boutonDiaporama: some View {
        // Diaporama — present the document as full-screen slides (split on "---").
        Button { presenting = true } label: { Label(tr("Diaporama"), barre: "play.rectangle") }
            .teinteBarre()
            .accessibilityLabel(tr("Diaporama"))
    }

    /// Apple Intelligence — résumé, discussion et conversion sous un seul glyphe. Le menu entier
    /// disparaît quand le modèle de l'appareil n'est pas disponible : ni entrée grisée, ni
    /// feuille qui ne ferait qu'échouer.
    // Effacés en AnyView : le type de `barreOutils` emboîte toutes ses branches (menu « … »,
    // Partager deux fois, Traduire…), et le runtime Swift le décode récursivement au premier
    // affichage du lecteur. Au build 277, une ligne de plus au menu Partager a fait déborder la pile
    // du fil principal (1 Mo sur iPhone, 8 au simulateur et sur Mac) : SIGSEGV à l'ouverture de
    // chaque document sur le Duo de Patrick (10/12/2026). Chaque morceau est maintenant décodé à part.
    private var boutonIntelligence: AnyView { AnyView(boutonIntelligenceContenu) }
    @ViewBuilder private var boutonIntelligenceContenu: some View {
        if DocumentSummarizer.isAvailable {
            Menu {
                Button { ouvrir(.resume) } label: {
                    Label(tr("Résumé du document"), systemImage: "doc.text")
                }
                Button { ouvrir(.discussion) } label: {
                    Label(tr("Discuter avec le document"), systemImage: "text.bubble")
                }
                Button { ouvrir(.conversion) } label: {
                    Label(tr("Convertir en présentation"), systemImage: "rectangle.on.rectangle.angled")
                }
            } label: {
                Label("Apple Intelligence", barre: "apple.intelligence")
            }
            .teinteBarre()
            .accessibilityLabel("Apple Intelligence")
        }
    }

    private var boutonApparence: some View {
        Button { showTextSize = true } label: { Label(tr("Apparence"), barre: "textformat.size") }
            .teinteBarre()
            .accessibilityLabel(tr("Apparence"))
            .popover(isPresented: $showTextSize) {
                appearanceControls
                    .presentationCompactAdaptation(.popover)
            }
    }

    private var boutonSommaire: some View {
        Button { if !web.toc.isEmpty { ouvrir(.sommaire) } } label: { Label(tr("Sommaire"), barre: "list.bullet") }
            .teinteBarre()
            .inactifDansLaBarre(web.toc.isEmpty)
            .accessibilityLabel(tr("Sommaire (accessibilité)"))
    }

    /// Option Analytic (1.4) : les entités du document. Le même glyphe que l'onglet de fornews.
    private var boutonEntites: some View {
        // Ouvertes à côté du document, un second toucher les referme.
        Button { if panneauDuo == .entites { panneauDuo = nil } else { ouvrir(.entites) } } label: {
            Label(tr("Entités"), barre: panneauDuo == .entites ? "person.2.fill" : "person.2")
        }
            .teinteBarre()
            .accessibilityLabel(tr("Entités"))
    }

    /// Les Entités avec leur nom (Duo) : la barre ne garde que l'icône d'un `Label`, d'où l'icône et
    /// le texte côte à côte.
    private var boutonEntitesNomme: some View {
        Button { if panneauDuo == .entites { panneauDuo = nil } else { ouvrir(.entites) } } label: {
            HStack(spacing: 6) {
                Image(systemName: panneauDuo == .entites ? "person.2.fill" : "person.2")
                Text(tr("Entités")).lineLimit(1)
            }
        }
            .teinteBarre()
            .accessibilityLabel(tr("Entités"))
    }

    /// « 3/12 » pendant une recherche ; « 0 » quand rien n'est trouvé.
    private var compteRecherche: String {
        web.searchResult.count > 0 ? "\(web.searchResult.index)/\(web.searchResult.count)"
                                   : (searchText.isEmpty ? "" : "0")
    }

    /// Le Duo plié, pendant une recherche : le système vide sa colonne de commandes (le compte et
    /// les flèches de la barre n'y paraissent pas), et l'on restait sur la première mention d'une
    /// entité (Patrick, B123). Les mêmes, dans la colonne, juste au-dessus du bouton qui ferme la
    /// recherche.
    @ViewBuilder private var rechercheDuo: some View {
        if appareilPliable && !charniereOuverte && isSearching {
            // La largeur de la colonne : ce que la vue web a dessous, plus les 16 points retirés par
            // `largeurSousColonne` (la zone sûre d'un calque plein écran vaut zéro).
            let colonne = CGFloat(web.margeOutils) + 16
            VStack(spacing: 2) {
                Button { web.searchPrev() } label: {
                    Image(systemName: "chevron.up").font(.title3.weight(.semibold)).frame(width: 48, height: 44)
                }
                .disabled(web.searchResult.count == 0)
                .accessibilityLabel(tr("Précédent"))
                Text(compteRecherche)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: 44)
                Button { web.searchNext() } label: {
                    Image(systemName: "chevron.down").font(.title3.weight(.semibold)).frame(width: 48, height: 44)
                }
                .disabled(web.searchResult.count == 0)
                .accessibilityLabel(tr("Suivant"))
            }
            .teinteBarre()
            .padding(.vertical, 4)
            .glassEffect(.regular.interactive(), in: .capsule)
            // Au-dessus du bouton de fermeture du système, en bas, sur le même axe : il est centré
            // 7 points plus près du texte que la colonne (simulateur du Duo).
            .frame(width: max(colonne + 14, 56))
            .padding(.bottom, 96)
            .frame(maxWidth: .infinity, maxHeight: .infinity,
                   alignment: colonneAGauche ? .bottomLeading : .bottomTrailing)
            .ignoresSafeArea(.container)
        }
    }

    /// La palette du mode « Annoter », en bas du lecteur. À part du corps du lecteur, que le
    /// compilateur ne savait plus vérifier avec elle.
    @ViewBuilder private var paletteAnnotations: some View {
        if annotationsDoc.actif {
            PaletteAnnotation(annotations: annotationsDoc)
                // Sur iPhone, la recherche du système est en bas : la palette passe au-dessus.
                .padding(.bottom, tailleHorizontale == .compact ? 78 : 20)
                // Hors de la colonne d'outils du Duo, et dans la largeur qui reste : la palette
                // choisit sa mise en page d'après elle.
                .padding(web.outilsAGauche ? .leading : .trailing, CGFloat(web.margeOutils))
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
    }

    /// Option Analytic (1.4) : le mode « Annoter », dans le livre aussi — sur ses deux pages.
    /// Les boutons de la colonne ont un titre, que la barre n'affiche pas : sur le Duo replié, ceux
    /// qui ne tiennent pas passent dans le menu « … » du système, qui laissait de côté un bouton
    /// sans titre — Annoter n'y était plus (Patrick, 31/10/2026).
    private var boutonAnnoter: some View {
        Button { annoter() } label: {
            Label(tr("Annoter"), barre: annotationsDoc.actif ? "pencil.tip.crop.circle.fill" : "pencil.tip.crop.circle")
        }
        .teinteBarre()
        .accessibilityLabel(tr("Annoter"))
    }

    /// 1.7 : les révisions du document, quand il en a.
    private var boutonRevisions: AnyView { AnyView(boutonRevisionsContenu) }
    @ViewBuilder private var boutonRevisionsContenu: some View {
        if revisionsDoc != nil {
            Button { afficheRevisions = true } label: { Label(tr("Révisions"), barre: "clock.arrow.circlepath") }
                .teinteBarre()
                .accessibilityLabel(tr("Révisions"))
        }
    }

    private func chargerRevisions() async {
        revisionsDoc = nil
        // Tout document lu depuis un fichier : un document que l'app n'écrit pas montre aussi ses
        // révisions, en lecture seule (Patrick, 10/12/2026 : aussi dans l'app qui ne fait que lire).
        guard let u = document.sourceURL, u.isFileURL else { return }
        let racine = VaultStore.partage.resolveFolder()
        let lu = await Task.detached(priority: .utility) { RevisionsFichier.lire(u, racine: racine) }.value
        // Toujours le bouton, même sans révision (Patrick, 12/12/2026 : « on doit toujours afficher
        // révision ») : la liste vide dit ce qui s'y inscrira.
        guard !Task.isCancelled else { return }
        revisionsDoc = (lu.journal ?? RevisionsDocument.Journal(revisions: []), lu.date)
        #if DEBUG
        // Harnais : OKIA_REVISIONS ouvre les révisions du document (les badges des IA, 1.7).
        if ProcessInfo.processInfo.environment["OKIA_REVISIONS"] != nil { afficheRevisions = true }
        if ProcessInfo.processInfo.environment["OKIA_STATISTIQUES"] != nil { afficheStatistiques = true }
        #endif
    }

    /// 1.7 : écrire le document — pour tous, dans un fichier Markdown où l'app peut écrire.
    private var boutonModifier: AnyView { AnyView(boutonModifierContenu) }
    @ViewBuilder private var boutonModifierContenu: some View {
        if EditionDocument.modifiable(document) {
            Button { modifier() } label: { Label(tr("Modifier"), barre: "square.and.pencil") }
                .teinteBarre()
                                .keyboardShortcut(BarreDesMenus.presente ? nil : KeyboardShortcut("e", modifiers: .command))
                .accessibilityLabel(tr("Modifier"))
        } else if EditionDocument.copiable(document) {
            // Un exemple, une pièce jointe, un document converti : on écrit dans une copie.
            Button { modifierUneCopie() } label: { Label(tr("Modifier une copie"), barre: "square.and.pencil") }
                .teinteBarre()
                                .keyboardShortcut(BarreDesMenus.presente ? nil : KeyboardShortcut("e", modifiers: .command))
                .accessibilityLabel(tr("Modifier une copie"))
                .help(tr("Ce document ne peut pas être modifié ici : une copie s’enregistre dans le coffre."))
        }
    }

    /// Le document recopié dans le coffre (au mois en cours), puis ouvert dans l'éditeur.
    private func modifierUneCopie() {
        let texte = document.text
        let nom = document.filename
        Task {
            let resultat = await Task.detached(priority: .userInitiated) { () -> Result<URL, Error> in
                Result { try EditionDocument.copierDansCoffre(texte: texte, nom: nom) }
            }.value
            switch resultat {
            case .success(let u):
                store.editionDemandee = u
                store.ouvrirHorsFil(url: u)
                VaultStore.partage.refresh()
            case .failure(let e):
                store.errorMessage = e.localizedDescription
            }
        }
    }

    private func modifier() {
        guard EditionDocument.modifiable(document) else { return }
        annotationsDoc.actif = false
        isSearching = false
        ecoute.arreter()
        edition = NotesOrateur.aJour(document)
    }

    /// Avant l'achat, l'option se présente (l'aperçu des entités) au lieu d'ouvrir la palette.
    private func annoter() {
        guard achat.acces else { ouvrir(.entites); return }
        annotationsDoc.actif.toggle()
    }

    private func basculerAnnotation(_ actif: Bool) {
        if actif, let vue = web.webView, calques.isEmpty {
            isSearching = false
            // Dans le livre, un calque sur chaque page ; le doigt qui dessine n'y tourne plus les pages.
            let pages = modeLivre ? [vue, livre.webView].compactMap { $0 } : [vue]
            calques = pages.map { page in
                let c = CalqueAnnotation(annotations: annotationsDoc)
                c.installer(sur: page)
                return c
            }
            if modeLivre { paginationLivre.annoter(true, crayonSeul: CalqueAnnotation.crayonSeul) }
        } else if !actif {
            calques.forEach { $0.retirer() }
            calques = []
            paginationLivre.annoter(false, crayonSeul: false)
        }
    }

    /// Toucher une entité la cherche dans le document : la recherche du lecteur la surligne et y va.
    /// La recherche part une fois la feuille fermée. Le clavier, qui s'ouvre avec elle, est
    /// aussitôt replié : on veut lire le passage surligné, pas taper — les flèches mènent aux
    /// suivants. ⚠️ Replier le clavier change les marges de la vue web, ce qui interrompt le
    /// défilement doux vers la première mention (essai du 25/10/2026 : 15 mentions trouvées, la
    /// page restée en haut) : on cherche donc une seconde fois, le clavier parti.
    /// Une entité colorée touchée dans la page : sa fiche, celle du panneau des entités. L'analyse
    /// du document se lance au besoin, et la fiche s'ouvre quand elle a trouvé le nom. Sans l'option
    /// Analytic, le panneau des entités, qui la présente. En mode Annoter, le toucher sert à annoter.
    /// 1.7 : une case touchée dans la page se coche dans le fichier (`CasesACocher`). Un fichier qui
    /// ne correspond plus à la page n'est pas touché, et la case reprend son état.
    private func cocherCase(_ rang: Int, coche: Bool, indice: String) {
        ecrireDansLeFichier({ CasesACocher.basculer($0, rang: rang, coche: coche, indice: indice) }) {
            web.remettreCase(rang, coche: !coche)
        }
    }

    /// 1.7 : un champ de formulaire rempli dans la page s'écrit dans le fichier (`ChampsFormulaire`).
    private func remplirChamp(_ rang: Int, libelle: String, reponse: String) {
        let ecrit = ecrireDansLeFichier({
            ChampsFormulaire.remplir($0, rang: rang, libelle: libelle, reponse: reponse,
                                     videDate: tr("AAAA-MM-JJ"), videHeure: tr("HH:MM"))
        }) {
            store.errorMessage = tr("Ce champ ne se retrouve plus dans le fichier : rouvrez le document.")
        }
        if let ecrit { nommerParLesChamps(ecrit) }
    }

    /// 1.7 : un document dont l'en-tête dit `filename_from` (« {{Prénom}} {{Nom de famille}} ») prend
    /// le nom que forment ses champs, dès qu'ils sont remplis — fichier et titre (`NomDepuisChamps`).
    /// Patrick, 16/12/2026 : le contact restait « Nouveau contact », et `[[Claire Morel]]` ne menait
    /// nulle part. Sur un appareil relié, c'est le Mac qui renomme son fichier.
    private func nommerParLesChamps(_ texte: String) {
        guard NomDepuisChamps.motif(texte) != nil, let u = document.sourceURL else { return }
        let ancien = document
        Task { @MainActor in
            let nouvelle: URL?
            if ClientMac.idDuCache(u) != nil {
                nouvelle = await ClientMac.partage.renommerSelonTitre(fichier: u, texte: texte)
            } else {
                let defaut = tr("Sans titre")
                nouvelle = await Task.detached(priority: .userInitiated) {
                    EditionDocument.renommerSelonTitre(u, texte: texte, defaut: defaut)
                }.value
            }
            guard let n = nouvelle, store.document?.id == ancien.id,
                  let relu = try? MarkdownLoader.load(from: n) else { return }
            if RecentFilesStore.partage.contient(url: u) {
                RecentFilesStore.partage.retirer(url: u)
                RecentFilesStore.partage.add(url: n)
            }
            VaultStore.partage.refresh()
            // Le titre repris est notre propre écriture, pas un changement « Depuis votre lecture… ».
            if achat.acces {
                let texteLu = relu.text
                await Task.detached(priority: .utility) { VersionsLues.garder(texteLu, pour: n) }.value
            }
            store.remplacerRenomme(par: relu, ancienne: u)
        }
    }

    /// Le texte du document (sans ses blocs de fin), transformé, écrit à la place du fichier. Les
    /// annotations suivent le document (son empreinte change avec le texte) ; sur un appareil relié,
    /// le texte part aussi au Mac. `siEchec` : la transformation ne s'applique pas, ou l'écriture a
    /// échoué.
    @discardableResult
    private func ecrireDansLeFichier(_ transformer: (String) -> String?, siEchec: () -> Void) -> String? {
        let avant = NotesOrateur.aJour(document)
        let texte = AnnotationsIntegrees.sans(avant.text)
        guard let u = avant.sourceURL, let nouveau = transformer(texte) else {
            siEchec()
            return nil
        }
        guard nouveau != texte else { return nil }
        web.texteDejaAffiche = nouveau
        do {
            try NotesOrateur.enregistrer(nouveau, document: document)
        } catch {
            web.texteDejaAffiche = nil
            siEchec()
            store.errorMessage = error.localizedDescription
            return nil
        }
        if ClientMac.idDuCache(u) != nil {
            ClientMac.partage.envoyerTexte(fichier: u, avant: texte, texte: nouveau)
        }
        // 1.7 : ce que l'on vient d'écrire soi-même (un champ, une case) est lu : le bandeau
        // « Depuis votre lecture… » ne le montre pas comme un changement (essai du 16/12/2026).
        if achat.acces { VersionsLues.garder(nouveau, pour: u) }
        let apres = NotesOrateur.aJour(document)
        AnnotationsStore.relier(cle: IdentiteDocument(avant).cle, a: apres)
        annotationsDoc.charger(apres)
        return nouveau
    }

    private func toucherEntite(_ nom: String) {
        guard !annotationsDoc.actif, ficheTouchee == nil, !showEntites else { return }
        guard achat.acces else { showEntites = true; return }
        if let e = analyseEntites.entite(nommee: nom) { ficheTouchee = e; return }
        entiteAttendue = nom
        let brut = UserDefaults.standard.string(forKey: ConsentementWikidata.cle) ?? ""
        analyseEntites.analyser(document, wikidata: ConsentementWikidata(rawValue: brut) ?? .jamaisDemande)
        montrerEntiteAttendue()
    }

    private func montrerEntiteAttendue() {
        guard let nom = entiteAttendue else { return }
        if let e = analyseEntites.entite(nommee: nom) {
            entiteAttendue = nil
            ficheTouchee = e
        } else if analyseEntites.etat == .fini {
            // Un nom que l'analyse n'a pas retenu (un mot seul écarté, une correction) : le panneau
            // des entités, plutôt que rien.
            entiteAttendue = nil
            showEntites = true
        }
    }

    private func chercherEntite(_ e: EntiteDocument) {
        chercher(e.nom, apres: panneauDuo == .entites ? 0 : 0.5)
    }

    /// Cherche un texte dans le document, le clavier replié : une entité choisie, ou un document
    /// trouvé par la recherche du coffre (option Analytic, 1.4).
    private func chercher(_ texte: String, apres delai: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delai) {
            isSearching = true
            if searchText == texte { web.search(texte) } else { searchText = texte }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    if searchText == texte { web.search(texte) }
                }
            }
        }
    }

    /// Partager — un menu, d'un seul toucher. Le dialogue d'avant ne s'affichait pas sur iPad ni
    /// sur le Duo (Patrick) : sans ancre, sa bulle n'avait nulle part où se poser.
    private var boutonPartage: AnyView { AnyView(boutonPartageContenu) }
    private var boutonPartageContenu: some View {
        Menu { elementsPartage } label: { Label(tr("Partager"), barre: "square.and.arrow.up") }
            .teinteBarre()
            .accessibilityLabel(tr("Partager"))
    }

    private var elementsPartage: AnyView { AnyView(elementsPartageContenu) }
    @ViewBuilder private var elementsPartageContenu: some View {
        if EditionDocument.enregistrableDansCoffre(document) {
            Button { enregistrerDansCoffre() } label: { Label(tr("Enregistrer dans le coffre"), systemImage: "tray.and.arrow.down") }
            Divider()
        }
        Button { exportPDF() } label: { Label(tr("Exporter en PDF"), systemImage: "doc.richtext") }
        Button { exportWord() } label: { Label(tr("Exporter en Word (.docx)"), systemImage: "doc.text") }
        Button { exportEpub() } label: { Label(tr("Exporter en ePub"), systemImage: "book") }
        Button { shareMarkdown() } label: { Label(tr("Partager le Markdown (.md)"), systemImage: "number") }
        // 1.6 : un lien qui rouvre ce document du coffre, à coller dans un autre document, Notes ou Mail.
        if let rapport = LiensCoffre.rapport(pour: document.sourceURL, vault: store.vault) {
            Button { UIPasteboard.general.string = LiensCoffre.lien(rapport) } label: {
                Label(tr("Copier le lien md Viewer"), systemImage: "link")
            }
        }
        Divider()
        Button { envoyerAUnAssistant() } label: { Label(tr("Envoyer à un assistant"), systemImage: "paperplane") }
    }

    /// 1.7 : une copie du document dans le coffre, au mois en cours, puis cette copie dans le
    /// lecteur : ce qu'on y annote ou modifie ensuite reste dans le coffre. L'original ne bouge pas.
    /// Sur un appareil relié, le Mac la crée dans son coffre.
    private func enregistrerDansCoffre() {
        guard let source = document.sourceURL else { return }
        let repli = document.text
        let nom = document.filename
        Task {
            let texte = await Task.detached(priority: .userInitiated) {
                EditionDocument.texteDuFichier(source, repli: repli)
            }.value
            if ModeCoffre.courant == .client {
                let titre = (nom as NSString).deletingPathExtension
                ClientMac.partage.creerDocument(titre: titre.isEmpty ? "document" : titre, texte: texte, store: store,
                                                editer: false) { chemin in enregistreDansCoffre = chemin }
                return
            }
            let resultat = await Task.detached(priority: .userInitiated) { () -> Result<URL, Error> in
                Result { try EditionDocument.copierDansCoffre(texte: texte, nom: nom) }
            }.value
            switch resultat {
            case .success(let u):
                store.ouvrirHorsFil(url: u)
                enregistreDansCoffre = u.pathComponents.suffix(4).joined(separator: "/")
                await VaultStore.partage.rafraichirEnArrierePlan(forcee: true)
            case .failure(let e):
                store.errorMessage = e.localizedDescription
            }
        }
    }

    private func envoyerAUnAssistant() {
        let source = DossierAssistant.source(document: document, titre: title, vault: VaultStore.partage)
        dossierAssistant = DemandeDossier(titre: source.titre, sources: [source])
    }

    /// Un toucher ouvre un fichier, comme toujours ; un appui long propose aussi l'import de Word,
    /// PDF et PowerPoint. Le Mac a sa commande de menu (⇧⌘I).
    private var boutonOuvrir: some View {
        #if targetEnvironment(macCatalyst)
        Button(action: onOpen) { Image(systemName: "folder") }
            .teinteBarre()
            .accessibilityLabel(tr("Ouvrir un fichier"))
        #else
        Menu {
            Button(action: onOpen) { Label(tr("Ouvrir un fichier"), systemImage: "folder") }
            // 1.7 : créer un document sans repasser par l'accueil (Patrick, 8/12/2026).
            ElementsNouveauDocument(store: store)
            Button { ImportEnCours.demander(pour: store) } label: {
                Label(tr("Importer un document…"), systemImage: "square.and.arrow.down.on.square")
            }
            // Pour comparer (1.4, iPad) : ce document dans une autre fenêtre, où en ouvrir un autre.
            BoutonNouvelleFenetre { store.reference() }
        } label: {
            Label(tr("Ouvrir un fichier"), barre: "folder")
        } primaryAction: {
            onOpen()
        }
        .teinteBarre()
        .accessibilityLabel(tr("Ouvrir un fichier"))
        #endif
    }

    /// Traduire — le geste ponctuel, à côté du réglage qui, lui, traduit tout seul. Il n'apparaît
    /// que si l'appareil sait traduire ET que la langue du document est connue.
    private var menuTraduction: AnyView { AnyView(menuTraductionContenu) }
    @ViewBuilder private var menuTraductionContenu: some View {
        if let source = langueDetectee {
            Menu {
                elementsTraduction(source)
            } label: {
                Label(tr("Traduire"), barre: "character.book.closed")
            }
            .teinteBarre()
            .accessibilityLabel(tr("Traduire"))
        }
    }

    @ViewBuilder private func elementsTraduction(_ source: String) -> some View {
        Section(tr("Traduire depuis %@", nomDeLangue(source))) {
            ForEach(AppLanguage.allCases.filter { $0 != .system }) { langue in
                Button {
                    traduireVers(langue.rawValue)
                } label: {
                    Label {
                        Text("\(langue.drapeau)  \(langue.nativeName)")
                    } icon: {
                        if cibleActive == langue.rawValue { Image(systemName: "checkmark") }
                    }
                }
                .disabled(langue.rawValue == source)
            }
        }
        if translator.demandeCible != nil {
            Divider()
            Button {
                afficheTraduction.toggle()
                web.afficherTraduction(afficheTraduction)
                if afficheTraduction { web.reappliquerExtras() } else { web.restaurerExtras() }
                web.titreCourant { t in if !t.isEmpty { title = t } }
            } label: {
                Label(afficheTraduction ? tr("Voir l’original") : tr("Voir la traduction"),
                      systemImage: afficheTraduction ? "arrow.uturn.backward" : "character.book.closed")
            }
        }
    }

    /// iPhone tenu droit : ce qui ne tient pas dans la barre.
    /// Le « … » du Duo replié : ce que sa colonne n'a pas la place de montrer.
    private var menuDuo: AnyView { AnyView(menuDuoContenu) }
    private var menuDuoContenu: some View {
        Menu {
            if EditionDocument.modifiable(document) {
                Button { modifier() } label: { Label(tr("Modifier"), systemImage: "square.and.pencil") }
            } else if EditionDocument.copiable(document) {
                Button { modifierUneCopie() } label: { Label(tr("Modifier une copie"), systemImage: "square.and.pencil") }
            }
            if appareilPliable {
                Button { ouvrir(.sommaire) } label: { Label(tr("Sommaire"), systemImage: "list.bullet") }
                    .disabled(web.toc.isEmpty)
            }
            if hasSlides {
                Button { presenting = true } label: { Label(tr("Diaporama"), systemImage: "play.rectangle") }
            }
            Button { annoter() } label: { Label(tr("Annoter"), systemImage: "pencil.tip.crop.circle") }
            if let source = langueDetectee {
                Menu {
                    elementsTraduction(source)
                } label: {
                    Label(tr("Traduire"), systemImage: "character.book.closed")
                }
            }
            if revisionsDoc != nil {
                Button { afficheRevisions = true } label: { Label(tr("Révisions"), systemImage: "clock.arrow.circlepath") }
            }
            Button { afficheStatistiques = true } label: { Label(tr("Statistiques"), systemImage: "chart.bar.doc.horizontal") }
            Divider()
            Menu { elementsPartage } label: { Label(tr("Partager"), systemImage: "square.and.arrow.up") }
            Button(action: onOpen) { Label(tr("Ouvrir un fichier"), systemImage: "folder") }
            ElementsNouveauDocument(store: store)
            Button { ImportEnCours.demander(pour: store) } label: {
                Label(tr("Importer un document…"), systemImage: "square.and.arrow.down.on.square")
            }
        } label: {
            Image.barre("ellipsis")
        }
        .teinteBarre()
        .accessibilityLabel(tr("Plus"))
    }

    private var menuPlus: AnyView { AnyView(menuPlusContenu) }
    private var menuPlusContenu: some View {
        Menu {
            if hasSlides {
                Button { presenting = true } label: { Label(tr("Diaporama"), systemImage: "play.rectangle") }
            }
            Button { ouvrir(.sommaire) } label: { Label(tr("Sommaire"), systemImage: "list.bullet") }
                .disabled(web.toc.isEmpty)
            Button { ouvrir(.entites) } label: { Label(tr("Entités"), systemImage: "person.2") }
            Button { annoter() } label: { Label(tr("Annoter"), systemImage: "pencil.tip.crop.circle") }
            if EditionDocument.modifiable(document) {
                Button { modifier() } label: { Label(tr("Modifier"), systemImage: "square.and.pencil") }
            } else if EditionDocument.copiable(document) {
                Button { modifierUneCopie() } label: { Label(tr("Modifier une copie"), systemImage: "square.and.pencil") }
            }
            if revisionsDoc != nil {
                Button { afficheRevisions = true } label: { Label(tr("Révisions"), systemImage: "clock.arrow.circlepath") }
            }
            Button { afficheStatistiques = true } label: { Label(tr("Statistiques"), systemImage: "chart.bar.doc.horizontal") }
            // 1.6 : l'écoute du document.
            Button { if ecoute.etat == .arret { ecouter() } else { ecoute.arreter() } } label: {
                Label(ecoute.etat == .arret ? tr("Écouter le document") : tr("Arrêter l’écoute"),
                      systemImage: ecoute.etat == .arret ? "speaker.wave.2" : "speaker.slash")
            }
            if let source = langueDetectee {
                Menu {
                    elementsTraduction(source)
                } label: {
                    Label(tr("Traduire"), systemImage: "character.book.closed")
                }
            }
            Divider()
            Menu { elementsPartage } label: { Label(tr("Partager"), systemImage: "square.and.arrow.up") }
            Button(action: onOpen) { Label(tr("Ouvrir un fichier"), systemImage: "folder") }
            ElementsNouveauDocument(store: store)
            Button { ImportEnCours.demander(pour: store) } label: {
                Label(tr("Importer un document…"), systemImage: "square.and.arrow.down.on.square")
            }
        } label: {
            Image.barre("ellipsis")
        }
        .teinteBarre()
        .accessibilityLabel(tr("Plus"))
    }

    // MARK: Text size

    /// Le menu « Aa » : le thème de lecture puis la taille du texte. Les réunir évite un
    /// neuvième bouton dans une barre qui en compte déjà huit — et l'on règle d'un même geste
    /// tout ce qui touche à l'aspect de la page.
    private var appearanceControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(tr("Thème"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            VStack(spacing: 4) {
                ForEach(ReaderTheme.allCases) { theme in themeRow(theme) }
            }
            Divider()
            Text(tr("Taille du texte"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            textSizeControls
                .frame(maxWidth: .infinity)
            // 1.7 : un petit code QR dans chaque carte de lien (Patrick, 14/12/2026).
            Divider()
            Toggle(tr("Codes QR des liens dans la page"), isOn: $codesQRLiens)
                .tint(orange)
            Text(tr("Un petit code QR dans chaque carte de lien, aussi à l’impression et dans les PDF."))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            // Le Duo n'en a pas besoin : mi-replié, il est toujours un livre.
            if !appareilPliable {
                Divider()
                Toggle(tr("Deux pages, comme un livre"), isOn: $livreChoisi)
                    .tint(orange)
                Text(tr("En paysage sur iPad et grand iPhone, et dans une fenêtre large sur Mac."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(width: 290)
    }

    /// Une ligne du choix de thème : une vignette aux couleurs du thème — dans le mode clair ou
    /// sombre en cours —, son nom, et une coche sur celui qui est actif.
    private func themeRow(_ theme: ReaderTheme) -> some View {
        let v = theme.vignette(colorScheme)
        let actif = readerTheme == theme.rawValue
        return Button { readerTheme = theme.rawValue } label: {
            HStack(spacing: 12) {
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 6).fill(v.fond)
                    RoundedRectangle(cornerRadius: 6).strokeBorder(Color.secondary.opacity(0.3))
                    Text("Aa")
                        .font(.system(size: 15, weight: .bold, design: theme.dessinTitre))
                        .foregroundStyle(v.titre)
                        .padding(.leading, 6).padding(.bottom, 5)
                    Capsule().fill(v.accent)
                        .frame(width: 10, height: 3)
                        .offset(x: 30, y: -9)
                }
                .frame(width: 48, height: 32)
                Text(theme.nom)
                    .foregroundStyle(.primary)
                Spacer()
                if actif {
                    Image(systemName: "checkmark").foregroundStyle(orange)
                }
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(actif ? .isSelected : [])
    }

    private var textSizeControls: some View {
        HStack(spacing: 16) {
            Button { setScale(fontScale - scaleStep) } label: {
                Image(systemName: "minus").font(.headline).frame(width: 34, height: 34)
            }
            .buttonStyle(.bordered)
            .disabled(fontScale <= minScale + 0.001)

            VStack(spacing: 2) {
                Text("\(Int((fontScale * 100).rounded()))%")
                    .font(.headline.monospacedDigit())
                Button(tr("Réinitialiser")) { setScale(1.0) }
                    .font(.caption)
                    .disabled(abs(fontScale - 1.0) < 0.001)
            }
            .frame(minWidth: 72)

            Button { setScale(fontScale + scaleStep) } label: {
                Image(systemName: "plus").font(.headline).frame(width: 34, height: 34)
            }
            .buttonStyle(.bordered)
            .disabled(fontScale >= maxScale - 0.001)
        }
        .tint(orange)
    }

    private func setScale(_ value: Double) {
        fontScale = (min(maxScale, max(minScale, value)) * 100).rounded() / 100
    }

    // MARK: External links

    private func handleExternalLink(_ url: URL) {
        let scheme = url.scheme?.lowercased() ?? ""
        // 1.6 : un lien vers un document du coffre ou une entité s'ouvre dans md Viewer.
        if scheme == "mdviewer" { store.handleIncoming(url); return }
        // 1.7 : une vidéo YouTube ou Vimeo joue ici, sans ouvrir le site.
        if let v = VideoIntegree(url) { video = v; return }
        #if targetEnvironment(macCatalyst)
        UIApplication.shared.open(url)                      // open in the default macOS browser
        #else
        if scheme == "http" || scheme == "https" {
            externalLink = ExternalLink(url: url)          // in-app Safari with "Done"
        } else {
            UIApplication.shared.open(url)                 // mailto:, tel: → system handler
        }
        #endif
    }

    // MARK: Share actions

    /// Un export porte ce que le lecteur voit — c'est la règle la moins surprenante, et
    /// la bascule « Voir l'original » la rend explicite : ce qui est à l'écran est ce qui
    /// sortira. Mais un document exporté circule sans le bandeau qui l'annonce, alors la
    /// mention voyage avec lui, et le nom du fichier porte la langue.
    private var mentionExport: String? {
        guard afficheTraduction, case .finished = translator.state,
              let source = translator.demandeSource else { return nil }
        let locale = Locale(identifier: Localization.shared.code)
        let nom = locale.localizedString(forLanguageCode: source) ?? source
        return tr("Traduit automatiquement sur l’appareil · %@", nom.prefix(1).uppercased() + nom.dropFirst())
    }

    /// Le suffixe de langue du fichier exporté, pour que deux versions du même rapport ne
    /// se recouvrent pas dans un dossier de téléchargements.
    private var suffixeLangue: String {
        mentionExport == nil ? "" : " (\(Localization.shared.code))"
    }

    private func exportPDF() {
        web.avecMentionExport(mentionExport) { fini in
            web.exportPDF { url in
                fini()
                if let url { sharePayload = SharePayload(url: url, enregistrer: true) }
            }
        }
    }

    private func exportWord() {
        let base = title.isEmpty ? document.filename.replacingOccurrences(of: ".md", with: "") : title
        let name = base + suffixeLangue
        web.avecMentionExport(mentionExport) { fini in
            web.buildExportModel { model in
                fini()
                guard let model else { return }
                OOXMLExportBridge.buildDocx(title: base, model: model, annotations: annotationsDoc.annotations) { data in
                    guard let data else { return }
                    let safe = name.replacingOccurrences(of: "/", with: "-")
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe).docx")
                    do { try data.write(to: url); sharePayload = SharePayload(url: url, enregistrer: true) } catch { /* ignore */ }
                }
            }
        }
    }

    /// Un livre ePub 3 (1.5.1 ; Patrick, 19/11/2026, pour les dossiers de fornews) : les blocs de
    /// l'export Word, images embarquées, table des matières tirée des # et des ##. Titre, langue,
    /// date et auteur viennent de l'en-tête YAML s'il y en a un. Une traduction affichée porte la
    /// langue de la traduction.
    private func exportEpub(vers fin: ((URL) -> Void)? = nil) {
        let base = title.isEmpty ? document.filename.replacingOccurrences(of: ".md", with: "") : title
        let name = base + suffixeLangue
        let traduit = mentionExport != nil
        let texte = document.text
        web.avecMentionExport(mentionExport) { fini in
            web.buildExportModel { model in
                fini()
                guard let model else { return }
                var meta = EpubMeta.depuis(markdown: texte, titre: base,
                                           langue: Self.langueDominante(texte) ?? Localization.shared.code)
                if traduit { meta.langue = Localization.shared.code; meta.titre = base }
                OOXMLExportBridge.buildEpub(meta: meta, model: model) { data in
                    guard let data else { return }
                    let safe = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe).epub")
                    do {
                        try data.write(to: url)
                        if let fin { fin(url) } else { sharePayload = SharePayload(url: url, enregistrer: true) }
                    } catch { /* ignore */ }
                }
            }
        }
    }

    /// La langue du texte (code ISO 639-1), pour l'ePub d'un document sans en-tête.
    private static func langueDominante(_ texte: String) -> String? {
        let r = NLLanguageRecognizer()
        r.processString(String(texte.prefix(4000)))
        return r.dominantLanguage.map { $0.rawValue }.flatMap { $0 == "und" ? nil : $0 }
    }

    /// Le Markdown partagé reste la source, toujours : c'est le fichier lui-même, et il
    /// n'a pas changé de langue. Exporter une traduction en .md ferait croire à un
    /// original.
    private func shareMarkdown() {
        let name = document.filename.hasSuffix(".md") ? document.filename : document.filename + ".md"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            // Avec ses annotations à la fin, comme dans le fichier (`AnnotationsIntegrees`) : elles
            // voyagent avec lui.
            let annotations = AnnotationsStore.lire(IdentiteDocument(document), document: document)
            try AnnotationsIntegrees.avec(document.text, annotations: annotations).data(using: .utf8)?.write(to: url)
            sharePayload = SharePayload(url: url)
        } catch { /* ignore */ }
    }
}

// MARK: - Apple Intelligence — Résumé du document

/// A small "Apple Intelligence"-style mark: a sparkle with the signature
/// multicolour gradient. An adapted glyph, not Apple's trademark.
struct AppleIntelligenceGlyph: View {
    var size: CGFloat = 17
    var body: some View {
        Image(systemName: "sparkles")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(
                LinearGradient(
                    colors: [Color(red: 0.96, green: 0.30, blue: 0.55),
                             Color(red: 0.60, green: 0.34, blue: 0.96),
                             Color(red: 0.27, green: 0.60, blue: 0.99),
                             Color(red: 0.99, green: 0.65, blue: 0.30)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
            .accessibilityHidden(true)
    }
}

/// Generates a **formatted Markdown** summary (chapters, themes, bold, sizes) of a
/// document using Apple Intelligence's on-device model (Foundation Models).
/// Available only when Apple Intelligence is enabled (iOS 26 / macOS 26+).
@MainActor
final class DocumentSummarizer: ObservableObject {
    enum State: Equatable {
        case idle, loading
        case done(String)        // Markdown
        case failed(String)
    }
    @Published var state: State = .idle

    /// True when on-device summarisation can run right now.
    static var isAvailable: Bool {
        #if DEBUG
        // UI/screenshot harness (Debug only, like OKIA_RENDER_CONTENT): Foundation Models
        // needs a real Apple-Intelligence device, so the simulator can never exercise these
        // screens. This flag shows them with canned content. Absent from release builds.
        // "off" forces the unavailable state — the simulator reports Apple Intelligence as
        // available (it borrows the host Mac's model) yet generation fails there, so this is
        // the only way to exercise the hidden-options path. Ce drapeau ne fait que doubler le
        // modèle : c'est OKIA_AI qui ouvre l'écran.
        if let flag = ProcessInfo.processInfo.environment["OKIA_FAKE_AI"], !flag.isEmpty {
            return flag != "off"
        }
        #endif
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability { return true }
        }
        #endif
        return false
    }

    /// True when the document was too long to be read whole, so the summary covers its
    /// opening only. Surfaced to the reader rather than left implicit.
    @Published private(set) var partialDocument = false

    func summarize(_ markdown: String) {
        #if DEBUG
        // Harnais : le simulateur échoue à générer. OKIA_FAKE_AI pose un résumé factice, assez
        // long pour éprouver le défilement de la seconde partie.
        if let flag = ProcessInfo.processInfo.environment["OKIA_FAKE_AI"], !flag.isEmpty, flag != "off" {
            partialDocument = true
            let chapitre = (1...8).map { "Paragraphe \($0) du chapitre, assez long pour remplir l’écran et obliger à défiler jusqu’en bas de la seconde partie." }
                .joined(separator: "\n\n")
            state = .done("# Résumé factice\n\n" + (1...4).map { "## Chapitre \($0)\n\n" + chapitre }.joined(separator: "\n\n"))
            return
        }
        #endif
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            state = .loading
            let condensed = Self.condensed(from: markdown, limit: 8000)
            partialDocument = condensed.truncated
            Task { await run(condensed.text) }
            return
        }
        #endif
        state = .failed(tr("Apple Intelligence n’est pas disponible sur cet appareil."))
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, macOS 26.0, *)
    private func run(_ text: String) async {
        do {
            let session = LanguageModelSession(instructions: Self.instructions(partial: partialDocument))
            let prompt = LangueIA.texte("Voici le document à résumer :")
            // La règle de langue est répétée *après* le document, comme dans la discussion :
            // les instructions la posent une fois, mais un document rédigé dans une autre
            // langue tire fortement le modèle vers elle — un résumé demandé en français sur
            // un rapport anglais revenait moitié-moitié, « Introduction » puis « Field
            // Overview ». La dernière ligne lue est celle qui pèse le plus.
            let response = try await session.respond(
                to: "\(prompt)\n\n\(text)\n\n(\(DocumentChat.languageRule))")
            // Same stutter guard as the chat: asked for 3 to 5 chapters, the on-device model
            // can emit one of them several times over.
            state = .done(DocumentChat.dropRepeatedSections(Self.cleanMarkdown(response.content)))
        } catch {
            state = .failed(tr("Le résumé n’a pas pu être généré (%@).", error.localizedDescription))
        }
    }

    /// Summarising instructions, one per shipped language. These are model prompts, not UI
    /// strings: each is written natively (not translated word-for-word) and names its own
    /// language explicitly, so the model answers in the language the reader chose.
    private static func instructions(partial: Bool) -> String {
        let note = partial ? "\n\n" + excerptNote : ""
        let code = LangueIA.code
        switch code {
        case "en": return resumeEnAnglais(langue: "English", enBref: "In brief") + note
        case "de": return """
    Du bist ein Assistent, der Dokumente auf Deutsch zusammenfasst. VERDICHTE stark:
    schreibe den Text nicht ab, formuliere das Wesentliche neu.
    Erstelle eine STRUKTURIERTE Zusammenfassung in Markdown, direkt anzeigefertig:
    - beginne mit einem fett gesetzten Aufhänger-Satz (**…**);
    - gliedere in 3 bis 5 Kapitel mit Überschriften der Ebene 2, exakt als „## Titel“
      geschrieben (nur ein „##“, niemals „## ##“);
    - unter jedem Kapitel 2 bis 4 knappe Stichpunkte, Schlüsselbegriffe, Eigennamen und
      Zahlen **fett** hervorgehoben;
    - schließe mit einem Kapitel „## Kurz gefasst“ aus 2 bis 3 Punkten.
    Bleibe dem Dokument treu, erfinde nichts. Antworte NUR mit dem Markdown der Zusammenfassung.
    """ + note
        case "es": return """
    Eres un asistente que resume documentos en español. CONDENSA con fuerza:
    no copies el texto, reformula lo esencial.
    Produce un resumen ESTRUCTURADO en formato Markdown, listo para mostrarse:
    - empieza con una frase gancho en negrita (**…**);
    - organiza en 3 a 5 capítulos con títulos de nivel 2, escritos exactamente «## Título»
      (una sola «##», nunca «## ##»);
    - bajo cada capítulo, de 2 a 4 viñetas concisas, con los términos, nombres propios
      y cifras clave en **negrita**;
    - termina con un capítulo «## En resumen» de 2 a 3 puntos.
    Cíñete al documento, no inventes nada. Responde ÚNICAMENTE con el Markdown del resumen.
    """ + note
        case "it": return """
    Sei un assistente che riassume documenti in italiano. CONDENSA con decisione:
    non ricopiare il testo, riformula l'essenziale.
    Produci un riassunto STRUTTURATO in formato Markdown, pronto da visualizzare:
    - inizia con una frase d'aggancio in grassetto (**…**);
    - organizza in 3-5 capitoli con titoli di livello 2, scritti esattamente «## Titolo»
      (un solo «##», mai «## ##»);
    - sotto ogni capitolo, da 2 a 4 punti elenco concisi, con termini, nomi propri
      e cifre chiave in **grassetto**;
    - concludi con un capitolo «## In breve» di 2 o 3 punti.
    Resta fedele al documento, non inventare nulla. Rispondi SOLO con il Markdown del riassunto.
    """ + note
        case "fr": return """
    Tu es un assistant qui résume des documents en français. CONDENSE fortement :
    ne recopie pas le texte, reformule l’essentiel.
    Produis un résumé STRUCTURÉ au format Markdown, prêt à être affiché :
    - commence par une phrase d’accroche en gras (**…**) ;
    - organise en 3 à 5 chapitres avec des titres de niveau 2, écris exactement « ## Titre »
      (un seul « ## », jamais « ## ## ») ;
    - sous chaque chapitre, 2 à 4 puces concises, en mettant en **gras** les termes,
      noms propres et chiffres clés ;
    - termine par un chapitre « ## En bref » de 2 à 3 points.
    Reste fidèle au document, n’invente rien. Réponds UNIQUEMENT avec le Markdown du résumé.
    """ + note
        // Les langues ajoutées en 1.4 : la consigne anglaise, qui nomme la langue du résumé, et
        // le titre du dernier chapitre déjà dans cette langue.
        default: return resumeEnAnglais(langue: AppLanguage.nomAnglais(code), enBref: LangueIA.texte("En bref")) + note
        }
    }

    private static func resumeEnAnglais(langue: String, enBref: String) -> String {
        """
    You are an assistant that summarises documents in \(langue). CONDENSE aggressively:
    do not copy the text, rephrase the essentials.
    Produce a STRUCTURED summary in Markdown, ready to display:
    - start with a bold hook sentence (**…**);
    - organise into 3 to 5 chapters with level-2 headings, written exactly as "## Title"
      (a single "##", never "## ##");
    - under each chapter, 2 to 4 concise bullets, with key terms, proper nouns and
      figures in **bold**;
    - end with a "## \(enBref)" chapter of 2 to 3 points.
    Write everything in \(langue), whatever language the document is in.
    Stay faithful to the document, invent nothing. Reply ONLY with the summary's Markdown.
    """
    }

    /// Tidy the model's Markdown: drop wrapping ```-fences and collapse any doubled
    /// heading markers (`## ## Titre` → `## Titre`).
    static func cleanMarkdown(_ s: String) -> String {
        var out = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if out.hasPrefix("```") {
            out = out.replacingOccurrences(of: #"^```[a-zA-Z]*\n"#, with: "", options: .regularExpression)
            if out.hasSuffix("```") { out = String(out.dropLast(3)) }
        }
        out = out.replacingOccurrences(of: #"(?m)^(#{1,6})[ \t]+#{1,6}[ \t]+"#, with: "$1 ", options: .regularExpression)
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    #endif

    /// Reduce a Markdown document to **plain prose** (no Markdown markers) and cap its length
    /// for the model's context window. Stripping the `#`/`>`/`*` markers is important: if the
    /// source headings keep their `##`, the model wraps them in its own `##` → "## ## Titre".
    static func plainText(from markdown: String, limit: Int = 8000) -> String {
        condensed(from: markdown, limit: limit).text
    }

    /// Reduce the document to what fits, and report whether the cap actually bit.
    ///
    /// When it does, a blind prefix is the worst possible sample: on a 858-article briefing it
    /// is the first four articles, and the model then answers "what are the main themes" from
    /// 0.4 % of the text. The headings map the *whole* document for one line each, so the
    /// excerpt keeps the opening for substance and adds an outline for coverage. Even the
    /// outline can overflow — 859 headings are 54 KB against a 6 000-character budget — so it
    /// is sampled at a regular stride, which keeps the sample spread over the entire document
    /// instead of stopping partway.
    static func condensed(from markdown: String, limit: Int) -> (text: String, truncated: Bool) {
        let prose = plainProse(from: markdown)
        if prose.count <= limit { return (prose, false) }

        let outline = headings(in: markdown)
        guard !outline.isEmpty else { return (String(prose.prefix(limit)), true) }

        let averageLine = max(1, outline.reduce(0) { $0 + $1.count + 1 } / outline.count)
        let capacity = max(1, (limit * 3 / 5) / averageLine)
        let stride = max(1, Int((Double(outline.count) / Double(capacity)).rounded(.up)))

        var kept: [String] = []
        var index = 0
        while index < outline.count && kept.count < capacity {
            kept.append(outline[index])
            index += stride
        }

        // The marker is deliberately terse and in English: it is read by the model, and the
        // per-language instructions are what explain the excerpt to it.
        let outlineText = "\n\n----- OUTLINE (\(kept.count)/\(outline.count) headings) -----\n"
            + kept.map { "- " + $0 }.joined(separator: "\n")
        let proseBudget = max(0, limit - outlineText.count)
        return (String(prose.prefix(proseBudget)) + outlineText, true)
    }

    /// Handed to the model whenever `condensed` had to cut. Without it the model treats an
    /// opening as the whole document and answers "the main themes" from the first few
    /// sections. Shared by the summary and the chat so the wording cannot drift apart.
    static var excerptNote: String {
        // Les langues ajoutées en 1.4 lisent la note anglaise : elle ne dit rien de la langue de
        // la réponse, que la consigne principale fixe.
        let code = LangueIA.code
        switch ["fr", "de", "es", "it"].contains(code) ? code : "en" {
        case "en": return """
    The document is too long to be sent whole. You are given its OPENING, then an OUTLINE — \
    headings taken from across the entire document — under "----- OUTLINE -----". The outline \
    tells you what the document covers as a whole; the opening is the only text you have \
    actually read. If a question bears on a part you do not have, say so instead of guessing.
    """
        case "de": return """
    Das Dokument ist zu lang, um vollständig übergeben zu werden. Du erhältst seinen ANFANG \
    und danach eine GLIEDERUNG — Überschriften aus dem gesamten Dokument — unter \
    "----- OUTLINE -----". Die Gliederung sagt dir, worum es insgesamt geht; der Anfang ist \
    der einzige Text, den du wirklich gelesen hast. Betrifft eine Frage einen Teil, den du \
    nicht hast, sage das, statt zu raten.
    """
        case "es": return """
    El documento es demasiado largo para enviarse entero. Recibes su INICIO y después un \
    ÍNDICE — títulos tomados de todo el documento — bajo "----- OUTLINE -----". El índice te \
    dice de qué trata el conjunto; el inicio es el único texto que has leído de verdad. Si una \
    pregunta se refiere a una parte que no tienes, dilo en lugar de suponer.
    """
        case "it": return """
    Il documento è troppo lungo per essere trasmesso per intero. Ricevi il suo INIZIO e poi un \
    INDICE — titoli presi da tutto il documento — sotto "----- OUTLINE -----". L'indice ti dice \
    di che cosa tratta l'insieme; l'inizio è l'unico testo che hai davvero letto. Se una domanda \
    riguarda una parte che non hai, dillo invece di supporre.
    """
        default: return """
    Le document est trop long pour être transmis en entier. Tu reçois son DÉBUT, puis un PLAN — \
    des titres prélevés sur tout le document — sous « ----- OUTLINE ----- ». Le plan te dit ce \
    que couvre l'ensemble ; le début est le seul texte que tu aies réellement lu. Si une question \
    porte sur une partie que tu n'as pas, dis-le au lieu de supposer.
    """
        }
    }

    /// Every heading in document order, markers stripped — `##` left in place would come back
    /// as "## ## Titre" in the model's own output.
    private static func headings(in markdown: String) -> [String] {
        var out: [String] = []
        var inFence = false
        for raw in markdown.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") || line.hasPrefix("~~~") { inFence.toggle(); continue }
            if inFence { continue }
            guard let marker = line.range(of: #"^#{1,3}[ \t]+"#, options: .regularExpression) else { continue }
            let title = line[marker.upperBound...].trimmingCharacters(in: .whitespaces)
            if !title.isEmpty { out.append(title) }
        }
        return out
    }

    /// Markdown reduced to plain prose, uncapped.
    private static func plainProse(from markdown: String) -> String {
        var s = markdown
        s = s.replacingOccurrences(of: #"```[\s\S]*?```"#, with: " ", options: .regularExpression)        // code/mermaid/leaflet
        s = s.replacingOccurrences(of: #"!\[[^\]]*\]\([^)]*\)"#, with: " ", options: .regularExpression)   // images
        s = s.replacingOccurrences(of: #"\[\[([^\]|]+)(\|[^\]]+)?\]\]"#, with: "$1", options: .regularExpression) // wiki-links
        s = s.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]*\)"#, with: "$1", options: .regularExpression)        // md links → text
        s = s.replacingOccurrences(of: #"(?m)^[ \t]*#{1,6}[ \t]+"#, with: "", options: .regularExpression)        // headings
        s = s.replacingOccurrences(of: #"(?m)^[ \t]*>[ \t]?"#, with: "", options: .regularExpression)             // quotes/callouts
        s = s.replacingOccurrences(of: #"[*_`~]"#, with: "", options: .regularExpression)                          // inline emphasis/code
        s = s.replacingOccurrences(of: #"[ \t]{2,}"#, with: " ", options: .regularExpression)
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return s
    }
}

/// Sheet showing the Apple-Intelligence summary, rendered with the app's own Markdown
/// engine so it keeps the OK-ia typography (chapter headings, bold, sizes).
struct DocumentSummaryView: View {
    let sourceTitle: String
    let sourceMarkdown: String

    @StateObject private var summarizer = DocumentSummarizer()
    @StateObject private var web = ReaderWebController()
    @State private var ignoredTap: TappedDiagram?
    @State private var ignoredImage: TappedImage?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.fermerPanneau) private var fermerPanneau

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(tr("Résumé du document"))
                .toolbar {
                    // Dans la seconde partie, les deux à gauche : voir `fermerPanneau` (TableOfContentsView).
                    if fermerPanneau != nil {
                        ToolbarItemGroup(placement: .topBarLeading) { boutonOK; boutonRegenerer }
                    } else {
                        ToolbarItem(placement: .confirmationAction) { boutonOK }
                        ToolbarItem(placement: .cancellationAction) { boutonRegenerer }
                    }
                }
        }
        .task { if case .idle = summarizer.state { summarizer.summarize(sourceMarkdown) } }
    }

    private var boutonOK: some View {
        Button("OK") { (fermerPanneau ?? { dismiss() })() }
    }

    private var boutonRegenerer: some View {
        Button { if !isWorking { summarizer.summarize(sourceMarkdown) } } label: { Image(systemName: "arrow.clockwise") }
            .inactifDansLaBarre(isWorking)
            .accessibilityLabel(tr("Régénérer le résumé"))
    }

    private var isWorking: Bool {
        if case .loading = summarizer.state { return true }
        return false
    }

    @ViewBuilder private var content: some View {
        switch summarizer.state {
        case .idle, .loading:
            VStack(spacing: 14) {
                AppleIntelligenceGlyph(size: 34)
                ProgressView()
                Text(tr("Apple Intelligence rédige le résumé…"))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .failed(let message):
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.largeTitle).foregroundStyle(.secondary)
                Text(message)
                    .font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).padding(.horizontal, 24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .done(let summary):
            VStack(spacing: 0) {
                MarkdownWebView(document: MarkdownDocument(filename: tr("Résumé — %@", sourceTitle), text: summary),
                                tapped: $ignoredTap, tappedImage: $ignoredImage, onTitle: { _ in },
                                webController: web, onExternalLink: { _ in })
                summaryDisclaimer
            }
        }
    }

    private var summaryDisclaimer: some View {
        HStack(spacing: 6) {
            AppleIntelligenceGlyph(size: 12)
            Text((summarizer.partialDocument
                 ? tr("Résumé généré sur l’appareil par Apple Intelligence. Peut contenir des erreurs.")
                   + " " + tr("Document trop long pour être lu en entier : seul son début a été analysé.")
                 : tr("Résumé généré sur l’appareil par Apple Intelligence. Peut contenir des erreurs.")) + LangueIA.mention)
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
    }
}

// MARK: - Diaporama (slideshow)

/// Full-screen slideshow of the document. Hosts a dedicated web view running the
/// OK-ia slideshow engine (slides split on "---"). The end button or the Esc key
/// dismisses back to the normal Markdown reader. Tapping an image or diagram opens
/// the existing full-screen zoom viewers on top of the slideshow.
struct PresentationView: View {
    let document: MarkdownDocument
    /// La mémoire du lecteur, reprise telle quelle : ce qu'il a déjà traduit ne se
    /// repaiera pas ici, à 171 caractères par seconde.
    var memoireHeritee: [String: String]
    var langueSource: String?
    var traduire: Bool
    /// 1.7 (1 bis) : ouvert depuis l'éditeur, la place du curseur dans le fichier — le diaporama
    /// part de sa diapositive.
    var positionDepart: Int? = nil
    @Environment(\.dismiss) private var dismiss

    /// Le diaporama a son propre traducteur. Le partager avec le lecteur enverrait les
    /// blocs traduits ici vers le DOM de l'autre WebView — une autre page, d'autres
    /// nœuds — et il faut de toute façon une vue hôte vivante dans cette hiérarchie-ci
    /// pour que le framework rende une session.
    @StateObject private var trad = DocumentTranslator()
    @State private var tappedDiagram: TappedDiagram?
    @State private var tappedImage: TappedImage?
    @State private var sharePayload: SharePayload?
    /// Option Analytic (1.4) : les annotations du document, sur ses diapositives — les mêmes que
    /// dans le lecteur (même fichier, relu au retour) — et le mode « Annoter » du diaporama.
    @StateObject private var annotations = AnnotationsDocument()
    @State private var annoter = false
    @State private var calque: CalqueAnnotation?
    /// Le mode présentateur (1.4) : la séance que l'écran du public et l'aperçu suivent.
    @ObservedObject private var seance = SeancePresentation.partage
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @ObservedObject private var achat = AchatAnalytic.partage
    /// La note de l'orateur qu'on écrit (1.5), et ce qui l'a empêchée d'être enregistrée.
    @State private var noteEnCours: NoteEnCours?
    @State private var erreurNote: String?
    /// 1.7 (1 bis) : le plan des diapositives ouvert, depuis la vue d'ensemble.
    @State private var planEnCours: PlanEnCours?
    /// Option Analytic (1.6) : répéter, polycopié, thème à vos couleurs, télécommande.
    @StateObject private var repetition = RepetitionDiaporama()
    @State private var reglageRepetition = false
    @State private var reglagePolycopie = false
    @State private var reglageMarque = false
    @State private var polycopie: (fait: Int, total: Int)?
    /// Pour tous (25/11/2026) : les diapositives en images. La photo passe par le même chemin que
    /// le polycopié (`polycopie` en suit l'avancement).
    @State private var reglageImages = false
    @State private var captureImages = false
    @State private var imagesExportees: ImagesExportees?
    @ObservedObject private var hote = TelecommandeHote.partage

    var body: some View {
        // Le diaporama garde sa place (et son état) quand la colonne du présentateur s'ouvre.
        GeometryReader { geo in
            HStack(spacing: 0) {
                diaporama
                    .overlay { CalqueTelecommande() }
                    .overlay(alignment: .bottom) {
                        // En bas : en haut, le toucher partait au système, et les boutons du
                        // diaporama y sont déjà.
                        if repetition.active {
                            BandeauRepetition(repetition: repetition, terminer: terminerRepetition).padding(.bottom, 34)
                        }
                    }
                    .overlay {
                        if let p = polycopie {
                            Label(captureImages ? tr("Images… %d / %d", p.fait, p.total) : tr("Polycopié… %d / %d", p.fait, p.total),
                                  systemImage: captureImages ? "photo.on.rectangle" : "doc.richtext")
                                .font(.headline.monospacedDigit())
                                .padding(.horizontal, 18).padding(.vertical, 12)
                                .glassEffect(.regular, in: .capsule)
                        }
                    }
                    .frame(width: seance.presentateur ? geo.size.width * 0.62 : geo.size.width)
                if seance.presentateur {
                    PanneauPresentateur(seance: seance, arreter: { dismissWindow(id: "public") },
                                        modifierNotes: notesModifiables ? { ouvrirNote(seance.index) } : nil)
                }
            }
        }
            .ignoresSafeArea()
            .overlay(alignment: .bottom) {
                if annoter {
                    PaletteAnnotation(annotations: annotations,
                                      terminer: { annoter = false },
                                      precedente: { diaporama("prev") },
                                      suivante: { diaporama("next") })
                        .padding(.bottom, 24)
                }
            }
            .onChange(of: annoter) { _, actif in basculerAnnotation(actif) }
            // Une pause du chronomètre : la télécommande se recale sur lui.
            .onChange(of: seance.pause) { _, _ in if hote.actif { envoyerTelecommande() } }
            .onChange(of: annotations.outil) { _, _ in calque?.outilChange() }
            .onChange(of: annotations.couleur) { _, _ in calque?.outilChange() }
            .statusBarHidden(true)
            .persistentSystemOverlays(.hidden)
            .fullScreenCover(item: $tappedDiagram) { DiagramZoomView(diagram: $0) }
            .fullScreenCover(item: $tappedImage) { ImageZoomView(image: $0) }
            .sheet(item: $sharePayload) { payload in ShareSheet(items: [payload.url]) }
            .sheet(item: $noteEnCours) { note in
                EditeurNoteOrateur(note: note, enregistrer: { enregistrerNote(note.index, $0) })
            }
            .sheet(item: $planEnCours) { plan in
                PlanDiapositivesView(depart: plan.elements, enregistrer: { enregistrerPlan($0) })
            }
            .sheet(isPresented: $reglageRepetition) {
                RepetitionReglageView(total: seance.total) { commencerRepetition($0) }
            }
            .sheet(item: $repetition.rapport) { RapportRepetitionView(rapport: $0) }
            .sheet(isPresented: $reglagePolycopie) {
                PolycopieReglageView { creerPolycopie(parPage: $0, disposition: $1) }
            }
            .sheet(isPresented: $reglageImages) {
                ImagesReglageView { creerImages($0) }
            }
            .sheet(item: $imagesExportees) { lot in
                #if targetEnvironment(macCatalyst)
                // Sur Mac : le dossier des images, à enregistrer où l'on veut.
                ShareSheet(items: [lot.dossier], enregistrer: true, fini: { imagesExportees = nil })
                #else
                // Sur iPhone et iPad : les images elles-mêmes, pour Photos, Mastodon ou Fichiers.
                ShareSheet(items: lot.fichiers)
                #endif
            }
            .sheet(isPresented: $reglageMarque) { MarqueView() }
            .alert(tr("Télécommande"), isPresented: Binding(get: { hote.demande != nil },
                                                            set: { if !$0, let d = hote.demande { d.reponse(false) } })) {
                Button(tr("Autoriser")) { hote.demande?.reponse(true) }
                Button(tr("Refuser"), role: .cancel) { hote.demande?.reponse(false) }
            } message: {
                Text(tr("« %@ » demande à piloter ce diaporama : avancer, reculer, dessiner sur les diapositives et montrer un pointeur.", hote.demande?.nom ?? ""))
            }
            .alert(tr("Note non enregistrée"), isPresented: Binding(get: { erreurNote != nil },
                                                                   set: { if !$0 { erreurNote = nil } })) {
                Button(tr("OK"), role: .cancel) {}
            } message: { Text(erreurNote ?? "") }
            .onAppear {
                requestLandscapeIfPhone()
                trad.absorber(memoireHeritee)
                barreDeFenetre(visible: false)
                seance.commencer(document)
                seance.annotations = annotations
                // La télécommande (1.6) : le diaporama s'annonce aux appareils proches.
                if achat.acces {
                    hote.surCommande = { diaporama($0) }
                    hote.surConnexion = { envoyerTelecommande() }
                    hote.demarrer(titre: (document.filename as NSString).deletingPathExtension)
                }
                #if DEBUG
                // OKIA_PRESENTATEUR : sur iPad et iPhone, fait comme si un écran externe était branché
                // (la colonne du présentateur sans second écran, au simulateur) ; sur Mac, ouvre la
                // vraie fenêtre du public, comme le bouton.
                // OKIA_NOTE=<rang>|<texte> : écrit cette note de l'orateur par le chemin du bouton
                // « Enregistrer » (1.5), le clavier du simulateur ne tapant pas de texte.
                if let essai = ProcessInfo.processInfo.environment["OKIA_NOTE"],
                   let barre = essai.firstIndex(of: "|"), let rang = Int(essai[..<barre]) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                        enregistrerNote(rang, String(essai[essai.index(after: barre)...]).replacingOccurrences(of: "\\n", with: "\n"))
                    }
                }
                // OKIA_OUTIL_DIAPO=repeter|polycopie|marque|images : ouvre l'outil (1.6) ; OKIA_POLYCOPIE=<1-3> :
                // crée le polycopié (OKIA_POLYCOPIE_DISPO=dessous|cote|lignes|seules, les notes dessous
                // sinon) ; OKIA_IMAGES=16:9|carre|portrait : crée les images ; OKIA_REPETER=<minutes> :
                // lance la répétition.
                let envD = ProcessInfo.processInfo.environment
                // OKIA_PIED=numero,date|<texte> : le thème à vos couleurs, avec ce pied de page.
                if let pied = envD["OKIA_PIED"] {
                    var t = ThemeMarque.actuel ?? ThemeMarque()
                    t.piedNumero = pied.contains("numero")
                    t.piedDate = pied.contains("date")
                    if let b = pied.firstIndex(of: "|") { t.piedTexte = String(pied[pied.index(after: b)...]) }
                    t.defaut = true
                    ThemeMarque.actuel = t
                }
                switch envD["OKIA_OUTIL_DIAPO"] {
                case "repeter": DispatchQueue.main.asyncAfter(deadline: .now() + 3) { reglageRepetition = true }
                case "polycopie": DispatchQueue.main.asyncAfter(deadline: .now() + 3) { reglagePolycopie = true }
                case "marque": DispatchQueue.main.asyncAfter(deadline: .now() + 3) { reglageMarque = true }
                case "images": DispatchQueue.main.asyncAfter(deadline: .now() + 3) { reglageImages = true }
                default: break
                }
                if let n = envD["OKIA_POLYCOPIE"].flatMap(Int.init) {
                    let dispo = envD["OKIA_POLYCOPIE_DISPO"].flatMap(DispositionPolycopie.init(rawValue:)) ?? .dessous
                    DispatchQueue.main.asyncAfter(deadline: .now() + 4) { creerPolycopie(parPage: n, disposition: dispo) }
                }
                if let f = envD["OKIA_IMAGES"].flatMap(FormatImages.init(rawValue:)) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 4) { creerImages(f) }
                }
                // OKIA_TELECOM_ESSAI : ce qu'enverrait une télécommande — un cercle, un trait, un coup
                // de surligneur, le pointeur, puis la diapositive suivante.
                if envD["OKIA_TELECOM_ESSAI"] != nil {
                    let h = hote
                    // La photo et le cadre, comme à la connexion d'une télécommande.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { envoyerTelecommande() }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                        h.essai(PaquetTelecommande(type: "trait", trait: TraitTelecommande(id: "c", points: [[0.08, 0.36], [0.62, 0.46]], outil: "cercle")))
                        h.essai(PaquetTelecommande(type: "trait", trait: TraitTelecommande(id: "t", points: [[0.12, 0.62], [0.3, 0.6], [0.55, 0.61]], outil: "crayon")))
                        h.essai(PaquetTelecommande(type: "trait", trait: TraitTelecommande(id: "s", points: [[0.11, 0.585], [0.7, 0.585]], outil: "surligneur")))
                        h.essai(PaquetTelecommande(type: "pointeur", point: [0.8, 0.3]))
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 9) { h.essai(PaquetTelecommande(type: "suivante")) }
                    // Retour à la première : ses traits doivent revenir.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 14) { h.essai(PaquetTelecommande(type: "precedente")) }
                }
                if let m = envD["OKIA_REPETER"].flatMap(Int.init) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { commencerRepetition(m) }
                }
                if ProcessInfo.processInfo.environment["OKIA_PRESENTATEUR"] != nil {
                    #if targetEnvironment(macCatalyst)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { openWindow(id: "public") }
                    #else
                    seance.ecranExterne = true
                    #endif
                }
                #endif
            }
            .onDisappear {
                barreDeFenetre(visible: true)
                calque?.retirer()
                calque = nil
                if seance.fenetrePublique { dismissWindow(id: "public") }
                seance.terminer()
                hote.arreter()
                repetition.abandonner()
            }
            .overlay { TranslationHostView(translator: trad) }
    }

    private var diaporama: some View {
        PresentationWebView(document: document,
                            translator: trad,
                            langueSource: langueSource,
                            traduire: traduire,
                            annotations: annotations,
                            positionDepart: positionDepart,
                            onExit: { dismiss() },
                            onDiagram: { tappedDiagram = $0 },
                            onImage: { tappedImage = $0 },
                            onExportReady: { sharePayload = SharePayload(url: $0) },
                            onAnnoter: { annoter.toggle() },
                            onDiapositive: { i, total in
                                // Le polycopié parcourt les diapositives : ni le public ni la
                                // répétition ne le suivent.
                                guard polycopie == nil else { return }
                                // Arrivé à la dernière diapositive : une réussite, pour la
                                // demande de note qui viendra à la fermeture (`DemandeAvis`).
                                if total >= 2 && i == total - 1 { DemandeAvis.succes() }
                                seance.changerDiapo(i)
                                if seance.total != total { seance.total = total; prevoirTemps() }
                                repetition.changer(i)
                                // Les traits de la télécommande restent sur leur diapositive, et
                                // reviennent avec elle.
                                hote.changerDiapositive(i)
                                if hote.actif { envoyerTelecommande() }
                                annotations.diaporama?.evaluateJavaScript("window.OKIA_PRESENT ? window.OKIA_PRESENT.notes(\(i)) : ''") { r, _ in
                                    seance.notes = (r as? String) ?? ""
                                }
                            },
                            onChoix: { seance.choix = $0 },
                            onPresentateur: { openWindow(id: "public") },
                            onNotes: { ouvrirNote($0) },
                            onPlan: { ouvrirPlan() },
                            onRepeter: { reglageRepetition = true },
                            onPolycopie: { reglagePolycopie = true },
                            onMarque: { reglageMarque = true },
                            onImages: { reglageImages = true })
    }

    // MARK: Option Analytic (1.6)

    private func commencerRepetition(_ minutes: Int) {
        diaporamaJS("window.OKIA_PRESENT.aller(0, true)")
        repetition.commencer(minutes: minutes, total: seance.total, depart: 0)
        // La durée visée devient le temps prévu de ce document, pour la couleur du temps.
        UserDefaults.standard.set(minutes * 60, forKey: SeancePresentation.cleVisee(document))
        prevoirTemps()
    }

    /// La couleur du temps (option Analytic, 26/11/2026) : le temps prévu de chaque diapositive,
    /// d'après les notes (`dureeEstimee`) et la durée visée de la dernière répétition.
    private func prevoirTemps() {
        guard achat.acces, let vue = annotations.diaporama else { return }
        vue.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.dureeEstimee ? window.OKIA_PRESENT.dureeEstimee() : null") { r, _ in
            guard let d = r as? [String: Any], let par = d["parDiapo"] as? [NSNumber] else { return }
            let visee = UserDefaults.standard.double(forKey: SeancePresentation.cleVisee(document))
            seance.prevoir(estimation: par.map(\.doubleValue), avecNotes: (d["avecNotes"] as? Bool) ?? false,
                           visee: visee > 0 ? visee : nil)
            if hote.actif { envoyerTelecommande() }
        }
    }

    private func terminerRepetition() {
        annotations.diaporama?.evaluateJavaScript("window.OKIA_PRESENT.titres()") { r, _ in
            repetition.terminer(titres: (r as? [String]) ?? [])
        }
    }

    private func creerPolycopie(parPage: Int, disposition: DispositionPolycopie) {
        guard let vue = annotations.diaporama, polycopie == nil else { return }
        let total = seance.total
        captureImages = false
        polycopie = (0, total)
        Task {
            let diapos = await Polycopie.capturer(vue, total: total) { polycopie = ($0, total) }
            polycopie = nil
            let nom = (document.filename as NSString).deletingPathExtension
            let data = Polycopie.pdf(diapos, parPage: parPage, disposition: disposition, titre: nom)
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent(nom.replacingOccurrences(of: "/", with: "-") + " — " + tr("polycopié") + ".pdf")
            if (try? data.write(to: url)) != nil { sharePayload = SharePayload(url: url) }
        }
    }

    /// Pour tous (25/11/2026) : chaque diapositive photographiée au format choisi, en PNG.
    private func creerImages(_ format: FormatImages) {
        guard let vue = annotations.diaporama, polycopie == nil else { return }
        let total = seance.total
        captureImages = true
        polycopie = (0, total)
        Task {
            let diapos = await Polycopie.capturer(vue, total: total, format: format.rawValue, largeur: format.largeur) {
                polycopie = ($0, total)
            }
            polycopie = nil
            captureImages = false
            let nom = (document.filename as NSString).deletingPathExtension
            if let lot = FormatImages.ecrire(diapos, nom: nom) {
                imagesExportees = ImagesExportees(dossier: lot.dossier, fichiers: lot.fichiers)
            }
        }
    }

    /// La diapositive en cours vers la télécommande : son image (réduite), son rang, ses notes.
    private func envoyerTelecommande() {
        guard let vue = annotations.diaporama else { return }
        let i = seance.index, total = seance.total
        let titre = (document.filename as NSString).deletingPathExtension
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            vue.evaluateJavaScript("window.OKIA_PRESENT ? window.OKIA_PRESENT.notes(\(i)) : ''") { r, _ in
                let notes = (r as? String) ?? ""
                // La diapositive seule, sans les boutons du diaporama (Patrick, 13/11/2026 : « il y a
                // encore trop de place perdue ») ; ses dessins se posent dans le même cadre.
                vue.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.cadreTelecommande ? window.OKIA_PRESENT.cadreTelecommande() : null") { c, _ in
                    let reglage = WKSnapshotConfiguration()
                    var cadre = CGRect(x: 0, y: 0, width: 1, height: 1)
                    if let c = c as? [String: Any],
                       let x = (c["x"] as? NSNumber)?.doubleValue, let y = (c["y"] as? NSNumber)?.doubleValue,
                       let w = (c["w"] as? NSNumber)?.doubleValue, let h = (c["h"] as? NSNumber)?.doubleValue,
                       let vw = (c["vw"] as? NSNumber)?.doubleValue, let vh = (c["vh"] as? NSNumber)?.doubleValue,
                       w > 0, h > 0, vw > 0, vh > 0 {
                        let r = CGRect(x: x, y: y, width: w, height: h).intersection(CGRect(x: 0, y: 0, width: vw, height: vh))
                        if !r.isNull, r.width > 0, r.height > 0 {
                            reglage.rect = r
                            cadre = CGRect(x: r.minX / vw, y: r.minY / vh, width: r.width / vw, height: r.height / vh)
                        }
                    }
                    // Le temps que les boutons cachés disparaissent de l'écran.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { vue.takeSnapshot(with: reglage) { image, _ in
                        vue.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.finirCadreTelecommande && window.OKIA_PRESENT.finirCadreTelecommande(); 0")
                        let donnees = image.flatMap { Self.reduire($0, largeur: 1280)?.jpegData(compressionQuality: 0.7) }
                        #if DEBUG
                        // OKIA_TELECOM_ESSAI : la photo envoyée, gardée pour la regarder (tmp/telecommande.jpg).
                        if ProcessInfo.processInfo.environment["OKIA_TELECOM_ESSAI"] != nil {
                            try? donnees?.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("telecommande.jpg"))
                        }
                        #endif
                        let s = seance
                        hote.envoyerEtat(index: i, total: total, titre: titre, notes: notes, image: donnees, cadre: cadre,
                                         temps: (s.prevu(i), s.prevus.isEmpty ? nil : s.prevuTotal, s.ecoule(), s.ecouleDiapo()))
                    } }
                }
            }
        }
    }

    private static func reduire(_ image: UIImage, largeur: CGFloat) -> UIImage? {
        let echelle = min(1, largeur / max(image.size.width, 1))
        let taille = CGSize(width: image.size.width * echelle, height: image.size.height * echelle)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: taille, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: taille)) }
    }

    private func diaporamaJS(_ js: String) {
        annotations.diaporama?.evaluateJavaScript("window.OKIA_PRESENT && " + js + ";")
    }

    /// Les notes s'écrivent avec l'option, dans un fichier Markdown (1.5).
    private var notesModifiables: Bool { achat.acces && NotesOrateur.modifiable(document) }

    /// Ouvre l'éditeur sur la note de la diapositive affichée `i`, telle que le diaporama la lit.
    private func ouvrirNote(_ i: Int) {
        guard notesModifiables else { return }
        annotations.diaporama?.evaluateJavaScript("window.OKIA_PRESENT ? window.OKIA_PRESENT.notes(\(i)) : ''") { r, _ in
            noteEnCours = NoteEnCours(index: i, texte: (r as? String) ?? "")
        }
    }

    /// Le diaporama retouche le fichier (`ecrireNote`) ; on l'enregistre.
    private func enregistrerNote(_ i: Int, _ texte: String) {
        guard let vue = annotations.diaporama else { return }
        vue.callAsyncJavaScript("return window.OKIA_PRESENT.ecrireNote(index, texte);",
                                arguments: ["index": i, "texte": texte], in: nil, in: .page) { resultat in
            guard case .success(let valeur) = resultat, let md = valeur as? String else {
                erreurNote = NotesOrateur.Erreur.diapositiveIntrouvable.localizedDescription
                return
            }
            do {
                try NotesOrateur.enregistrer(md, document: document)
            } catch {
                erreurNote = error.localizedDescription
            }
            if i == seance.index {
                vue.evaluateJavaScript("window.OKIA_PRESENT ? window.OKIA_PRESENT.notes(\(i)) : ''") { r, _ in
                    seance.notes = (r as? String) ?? ""
                }
            }
        }
    }

    /// 1.7 (1 bis) — Le plan des diapositives, tel que le diaporama découpe le fichier.
    private func ouvrirPlan() {
        guard NotesOrateur.modifiable(document) else { return }
        annotations.diaporama?.evaluateJavaScript("window.OKIA_PRESENT ? window.OKIA_PRESENT.plan() : []") { r, _ in
            let lignes = (r as? [[String: Any]]) ?? []
            let elements = lignes.enumerated().map { rang, d in
                ElementPlan(source: rang, titre: (d["titre"] as? String) ?? "", masquee: (d["masquee"] as? Bool) ?? false)
            }
            guard !elements.isEmpty else { return }
            planEnCours = PlanEnCours(elements: elements)
        }
    }

    /// Le diaporama réécrit le fichier selon le plan et repart de lui ; on l'enregistre. Les
    /// annotations du document le suivent (son empreinte change avec l'ordre).
    private func enregistrerPlan(_ elements: [ElementPlan]) {
        guard let vue = annotations.diaporama else { return }
        let avant = NotesOrateur.aJour(document)
        let plan: [[String: Any]] = elements.map { e in
            ["source": e.source.map { $0 as Any } ?? NSNull(), "masquee": e.masquee]
        }
        vue.callAsyncJavaScript("return window.OKIA_PRESENT.appliquerPlan(elements);",
                                arguments: ["elements": plan], in: nil, in: .page) { resultat in
            guard case .success(let valeur) = resultat, let md = valeur as? String else {
                erreurNote = NotesOrateur.Erreur.diapositiveIntrouvable.localizedDescription
                return
            }
            do {
                try NotesOrateur.enregistrer(md, document: document)
                AnnotationsStore.relier(cle: IdentiteDocument(avant).cle, a: NotesOrateur.aJour(document))
                annotations.charger(NotesOrateur.aJour(document))
            } catch {
                erreurNote = error.localizedDescription
            }
        }
    }

    private func diaporama(_ geste: String) {
        annotations.diaporama?.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.\(geste)();")
    }

    /// Le calque sur la diapositive : le doigt dessine, les flèches de la palette (et le clavier)
    /// changent de diapositive.
    private func basculerAnnotation(_ actif: Bool) {
        annotations.diaporama?.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.annotationActive(\(actif));")
        if actif, let vue = annotations.diaporama, calque == nil {
            let c = CalqueAnnotation(annotations: annotations)
            c.installer(sur: vue)
            calque = c
        } else if !actif {
            calque?.retirer()
            calque = nil
        }
    }

    /// Sur Mac, la barre de la fenêtre reste au-dessus d'une présentation plein écran et en cache
    /// le haut : le diaporama la retire le temps de la séance.
    private func barreDeFenetre(visible: Bool) {
        #if targetEnvironment(macCatalyst)
        for scene in UIApplication.shared.connectedScenes {
            guard let titlebar = (scene as? UIWindowScene)?.titlebar else { continue }
            titlebar.toolbar?.isVisible = visible
            titlebar.titleVisibility = visible ? .visible : .hidden
        }
        #endif
    }

    /// On iPhone, the deck reads best in landscape ("en largeur"); nudge the scene.
    private func requestLandscapeIfPhone() {
        #if !targetEnvironment(macCatalyst)
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        for scene in UIApplication.shared.connectedScenes {
            if let ws = scene as? UIWindowScene {
                ws.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight)) { _ in }
            }
        }
        #endif
    }
}

/// A WKWebView that captures hardware-keyboard navigation (←/→, space, page up/down,
/// Esc) for the slideshow, reliably on Mac Catalyst and iPad with a keyboard.
final class KeyCapturingWebView: WKWebView {
    var onKey: ((String) -> Void)?

    override var canBecomeFirstResponder: Bool { true }

    override var keyCommands: [UIKeyCommand]? {
        let inputs = [UIKeyCommand.inputRightArrow, UIKeyCommand.inputLeftArrow,
                      UIKeyCommand.inputEscape, " ",
                      UIKeyCommand.inputPageUp, UIKeyCommand.inputPageDown]
        return inputs.map { input in
            let cmd = UIKeyCommand(input: input, modifierFlags: [], action: #selector(handleKey(_:)))
            cmd.wantsPriorityOverSystemBehavior = true
            return cmd
        }
    }

    @objc private func handleKey(_ command: UIKeyCommand) {
        onKey?(command.input ?? "")
    }
}

struct PresentationWebView: UIViewRepresentable {
    let document: MarkdownDocument
    var translator: DocumentTranslator
    var langueSource: String?
    /// Vrai quand l'option est active. Le diaporama n'a pas de bandeau — il est en plein
    /// écran, sans chrome — donc pas de bascule vers l'original : on sort du diaporama
    /// pour retrouver le document.
    var traduire: Bool
    var annotations: AnnotationsDocument
    /// 1.7 (1 bis) : la place du curseur de l'éditeur dans le fichier ; le diaporama part de sa
    /// diapositive (`rangDe`).
    var positionDepart: Int? = nil
    /// Le mode présentateur (1.4) : « public » (l'écran du public) et « apercu » (la diapositive
    /// suivante) montrent la diapositive `cible`, sans bouton, et suivent les choix du présentateur.
    var mode: ModeDiaporama = .complet
    var cible: Int = 0
    var choix: [String: String] = [:]
    var tableTraduction: [String: String]?
    var onExit: () -> Void
    var onDiagram: (TappedDiagram) -> Void
    var onImage: (TappedImage) -> Void
    var onExportReady: (URL) -> Void
    var onAnnoter: () -> Void
    var onDiapositive: ((Int, Int) -> Void)?
    var onChoix: (([String: String]) -> Void)?
    var onPresentateur: (() -> Void)?
    /// Le bouton « Notes » (1.5) : écrire la note de la diapositive affichée.
    var onNotes: ((Int) -> Void)?
    /// 1.7 (1 bis) : « Modifier le plan », dans la vue d'ensemble.
    var onPlan: (() -> Void)?
    /// Option Analytic (1.6) : le menu « Présenter » du diaporama.
    var onRepeter: (() -> Void)?
    var onPolycopie: (() -> Void)?
    var onMarque: (() -> Void)?
    /// Pour tous (25/11/2026) : « Export › Images (PNG)… ».
    var onImages: (() -> Void)?

    enum ModeDiaporama: String { case complet, `public`, apercu }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        for name in ["presentReady", "presentStarted", "presentExit", "diagramTapped", "imageTapped", "exportPptx", "slideRendered", "annoter", "fichesEntites",
                     "diapositive", "choix", "presentateur", "notes", "plan", "repeter", "polycopie", "marque", "images"] {
            controller.add(context.coordinator, name: name)
        }
        // Hand the app language to the slideshow engine (menu labels, aria labels).
        controller.addUserScript(WKUserScript(
            source: Localization.shared.scriptLangue,
            injectionTime: .atDocumentStart, forMainFrameOnly: true))
        // Option Analytic : les tableaux des diapositives peuvent devenir des graphiques.
        controller.addUserScript(WKUserScript(
            source: AchatAnalytic.partage.scriptPage,
            injectionTime: .atDocumentStart, forMainFrameOnly: true))

        let config = WKWebViewConfiguration()
        config.userContentController = controller
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        // Les images rangées à côté du document (`okia-image://`, 13/12/2026) : sans ce serveur, une
        // photo `images/photo.jpg` manquait au diaporama et à son export PowerPoint.
        config.setURLSchemeHandler(ServeurImages(), forURLScheme: ImagesServies.schema)

        let webView = KeyCapturingWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        // Les marges de sécurité vont toutes à la page (env(safe-area-inset-*)), qui place ses
        // boutons en dehors : sans cela, sur le Duo, la croix du haut à droite tombait sous la
        // caméra et sa pastille système, et ne fermait plus le diaporama (Patrick).
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.onKey = { [weak coordinator = context.coordinator] key in
            coordinator?.handleNativeKey(key)
        }

        context.coordinator.webView = webView
        loadRenderer(into: webView)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.suivreSeance()
    }

    private func loadRenderer(into webView: WKWebView) {
        guard let webDir = Bundle.main.url(forResource: "presentation", withExtension: "html", subdirectory: "Web")
                ?? Bundle.main.url(forResource: "presentation", withExtension: "html") else { return }
        webView.loadFileURL(webDir, allowingReadAccessTo: webDir.deletingLastPathComponent())
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        var parent: PresentationWebView
        weak var webView: WKWebView?
        // Ce que l'écran du public ou l'aperçu montre déjà.
        private var pret = false
        private var cibleAffichee: Int?
        private var choixAppliques: [String: String] = [:]
        private var traductionAppliquee: [String: String]?

        private var observateurMarque: NSObjectProtocol?

        init(_ parent: PresentationWebView) {
            self.parent = parent
            super.init()
            // Le thème « à vos couleurs » change (1.6) : toutes les vues du diaporama le reprennent.
            observateurMarque = NotificationCenter.default.addObserver(forName: .okiaMarqueChangee, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.appliquerMarque() }
            }
        }

        deinit { if let o = observateurMarque { NotificationCenter.default.removeObserver(o) } }

        @MainActor func appliquerMarque() {
            webView?.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.setMarque && window.OKIA_PRESENT.setMarque(\(ThemeMarque.json));")
        }

        /// L'écran du public et l'aperçu suivent le présentateur : la diapositive (avec sa
        /// transition pour le public, d'un coup pour l'aperçu), la transition et le thème choisis,
        /// la traduction.
        func suivreSeance() {
            guard parent.mode != .complet, pret, let webView else { return }
            if parent.choix != choixAppliques, let d = try? JSONSerialization.data(withJSONObject: parent.choix),
               let j = String(data: d, encoding: .utf8) {
                choixAppliques = parent.choix
                webView.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.appliquerChoix(\(j));")
            }
            if parent.tableTraduction != traductionAppliquee {
                traductionAppliquee = parent.tableTraduction
                envoyerTraduction(parent.tableTraduction ?? [:], actif: parent.tableTraduction != nil)
            }
            if parent.cible != cibleAffichee {
                let instantane = cibleAffichee == nil || parent.mode == .apercu
                cibleAffichee = parent.cible
                webView.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.aller(\(parent.cible), \(instantane));")
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard parent.mode == .complet else {
                // L'écran du public, l'aperçu : la diapositive seule, qui suit la séance.
                startPresentation()
                webView.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.mode('\(parent.mode.rawValue)');")
                appliquerMarque()
                pret = true
                suivreSeance()
                parent.annotations.suivre(webView)
                return
            }
            // Chaque bloc traduit alimente la table que le diaporama repose sur ses
            // diapositives — et que l'export PowerPoint relira.
            parent.translator.onBloc = { [weak self] _ in
                guard let self else { return }
                Task { @MainActor in
                    self.envoyerTraduction(self.parent.translator.memoire, actif: true)
                }
            }
            // Les libellés qui ne sont pas du texte : nœuds Mermaid, bulles de marqueurs.
            // Ils vivent dans le SVG, la collecte de texte les ignore, et sans ce
            // branchement le diaporama gardait ses diagrammes dans la langue d'origine
            // pendant que tout le reste passait — vu sur iPhone, pas au développement.
            parent.translator.extras = { [weak self] in
                guard let self else { return [] }
                return await self.collecterExtrasDiapositives()
            }
            parent.translator.onExtras = { [weak self] table in
                guard let self else { return }
                self.parent.translator.absorber(table)
                self.envoyerTraduction(self.parent.translator.memoire, actif: true)
            }
            startPresentation()
            // Les annotations du document sur ses diapositives ; le bouton « Annoter », avec l'option.
            parent.annotations.diaporama = webView
            parent.annotations.charger(parent.document)
            webView.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.permettreAnnotation(\(AchatAnalytic.partage.acces));")
            webView.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.permettrePresentateur(\(AchatAnalytic.partage.acces && SeancePresentation.fenetrePossible));")
            // Les notes de l'orateur s'écrivent dans le fichier (1.5) : avec l'option, et un fichier
            // Markdown à retoucher.
            let notes = AchatAnalytic.partage.acces && parent.onNotes != nil && NotesOrateur.modifiable(parent.document)
            webView.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.permettreNotes(\(notes));")
            // Le plan des diapositives (1.7) : pour tous, quand le fichier peut s'écrire — écrire
            // un document est pour tous (13/11/2026).
            let plan = parent.onPlan != nil && NotesOrateur.modifiable(parent.document)
            webView.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.permettrePlan && window.OKIA_PRESENT.permettrePlan(\(plan));")
            // Option Analytic (1.6) : le menu « Présenter », et le thème « à vos couleurs ».
            webView.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.permettreAnalytic && window.OKIA_PRESENT.permettreAnalytic(\(AchatAnalytic.partage.acces && parent.onRepeter != nil));")
            appliquerMarque()
            #if DEBUG
            // OKIA_EXPORT_PPTX : exporte le PowerPoint au lancement (son fichier, dans le dossier
            // temporaire de l'app), pour en vérifier les pages de notes sans piloter le menu.
            if ProcessInfo.processInfo.environment["OKIA_EXPORT_PPTX"] != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in self?.exportPptx() }
            }
            #endif
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak webView] in
                webView?.becomeFirstResponder()
            }
        }

        /// Traduit une diapositive qui vient d'apparaître. Le rendu du diaporama est
        /// paresseux ; la traduction l'est donc aussi — on ne traduit pas six diapositives
        /// que personne ne regarde encore.
        ///
        /// Le résultat repart en table « texte d'origine → traduction » plutôt qu'en blocs
        /// numérotés : une diapositive qu'on rouvre, et l'export qui les rend toutes une
        /// seconde fois hors écran, se resservent alors sans repasser par le modèle. Le
        /// prix est qu'un morceau déplacé par la syntaxe d'arrivée reste à sa place —
        /// une diapositive est courte, la gêne est moindre que d'attendre.
        func traduireDiapositive(_ index: Int) {
            guard parent.traduire, let webView else { return }
            let cible = Localization.shared.code
            let js = "return JSON.stringify(window.OKIA_PRESENT.collectSlide(\(index)));"
            webView.callAsyncJavaScript(js, arguments: [:], in: nil, in: .page) { [weak self] result in
                guard let self, case .success(let value) = result, let json = value as? String,
                      let data = json.data(using: .utf8),
                      let blocs = try? JSONDecoder().decode([TranslationBlock].self, from: data),
                      !blocs.isEmpty else { return }
                Task { @MainActor in
                    let translator = self.parent.translator
                    // La langue du lecteur si elle est connue, sinon devinée sur cette
                    // diapositive : le diaporama peut s'ouvrir avant que la lecture ait
                    // fini de deviner la sienne, et il ne doit pas en dépendre.
                    guard let source = self.parent.langueSource
                            ?? DocumentTranslator.langue(de: blocs),
                          source != cible else { return }

                    // Ce que la lecture a déjà traduit se repose sans rien demander.
                    self.envoyerTraduction(translator.memoire, actif: true)
                    let manquants = blocs.filter { bloc in
                        bloc.parts.contains { !$0.protege && translator.memoire[$0.texte] == nil }
                    }
                    guard !manquants.isEmpty,
                          case .pret = await DocumentTranslator.aptitude(de: source, vers: cible)
                    else { return }
                    DocumentTranslator.journal.debug(
                        "diapositive \(index) : \(manquants.count) blocs à traduire")
                    translator.demarrer(blocs: manquants, defilement: 0,
                                        source: source, cible: cible)
                }
            }
        }

        /// Les libellés hors texte de toutes les diapositives déjà rendues. On ne se limite
        /// pas à la diapositive courante : le lecteur avance, et un aller-retour par
        /// diapositive coûterait cher pour un gain nul — la mémoire écarte de toute façon
        /// ce qui a déjà été traduit.
        func collecterExtrasDiapositives() async -> [String] {
            guard let webView else { return [] }
            // Toutes les diapositives, pas seulement celles déjà affichées : le rendu du
            // diaporama est paresseux, et un diagramme jamais dessiné n'a pas de libellé à
            // collecter — il serait resté en langue d'origine jusque dans le PowerPoint.
            let js = "return JSON.stringify(await window.OKIA_PRESENT.collectAllSlidesExtras());"
            return await withCheckedContinuation { suite in
                webView.callAsyncJavaScript(js, arguments: [:], in: nil, in: .page) { result in
                    guard case .success(let v) = result, let json = v as? String,
                          let d = json.data(using: .utf8),
                          let liste = try? JSONDecoder().decode([String].self, from: d) else {
                        suite.resume(returning: [])
                        return
                    }
                    suite.resume(returning: liste)
                }
            }
        }

        func envoyerTraduction(_ table: [String: String], actif: Bool) {
            // Le public voit la même traduction que le présentateur.
            if parent.mode == .complet {
                let seance = SeancePresentation.partage
                if seance.traduction != table { seance.traduction = table }
                if seance.traductionActive != actif { seance.traductionActive = actif }
            }
            guard let webView,
                  let data = try? JSONSerialization.data(withJSONObject: table),
                  let json = String(data: data, encoding: .utf8) else { return }
            webView.evaluateJavaScript(
                "window.OKIA_PRESENT && window.OKIA_PRESENT.setTranslation(\(actif), \(json));")
        }

        func startPresentation() {
            // Les images rangées à côté du document : la page ne lit que ses propres fichiers. Leurs
            // adresses sont réécrites hors du fil principal, comme pour la lecture (`MarkdownWebView`).
            let texte = parent.document.text
            guard let source = parent.document.sourceURL, source.isFileURL,
                  texte.contains("![") || texte.range(of: "<img", options: .caseInsensitive) != nil else {
                demarrer(texte)
                return
            }
            let racine = VaultStore.partage.resolveFolder()
            Task { @MainActor [weak self] in
                let t = await Task.detached(priority: .userInitiated) {
                    ImagesLocales.integrer(texte, source: source, racine: racine) ?? texte
                }.value
                self?.demarrer(t)
            }
        }

        private func demarrer(_ texte: String) {
            guard let webView,
                  let data = try? JSONEncoder().encode(texte),
                  let mdJSON = String(data: data, encoding: .utf8) else { return }
            // AVANT le démarrage, sans quoi rien ne part : le moteur n'annonce une
            // diapositive rendue que si la traduction est active, et la première est
            // rendue par `start` lui-même. L'annoncer après, c'est ne jamais traduire la
            // première diapositive — et comme c'est elle qui déclenche tout, aucune.
            // On active sur la seule option : la langue d'origine, elle, peut n'être pas
            // encore connue — le diaporama s'ouvre parfois avant que le lecteur ait fini
            // de deviner la sienne. Le tri se fait plus bas, diapositive par diapositive.
            envoyerTraduction(parent.translator.memoire, actif: parent.traduire)
            webView.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.start(\(mdJSON));",
                                       completionHandler: nil)
            // Depuis l'éditeur (1.7) : la diapositive du curseur, sans transition.
            if let p = parent.positionDepart, parent.mode == .complet {
                webView.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.allerA(\(mdJSON), \(p));",
                                           completionHandler: nil)
            }
            #if DEBUG
            // Harnais de film : le diaporama passe lui-même trois diapositives, une toutes les
            // 4 s, pour qu'on voie qu'on est dans une présentation.
            if ProcessInfo.processInfo.environment["OKIA_DEMO_DIAPORAMA"] != nil {
                for i in 1...3 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 4.0 * Double(i)) { [weak webView] in
                        webView?.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.next();")
                    }
                }
            }
            #endif
        }

        func handleNativeKey(_ key: String) {
            switch key {
            case UIKeyCommand.inputRightArrow, " ", UIKeyCommand.inputPageDown:
                webView?.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.next();")
            case UIKeyCommand.inputLeftArrow, UIKeyCommand.inputPageUp:
                webView?.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.prev();")
            case UIKeyCommand.inputEscape:
                // Let the slideshow handle Esc: it closes the overview/menu first,
                // and posts presentExit (→ onExit) only when nothing is open.
                webView?.evaluateJavaScript("window.OKIA_PRESENT && window.OKIA_PRESENT.escape();")
            default: break
            }
        }

        // Open external links (e.g. an article URL on a slide) in the system browser.
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if navigationAction.navigationType == .linkActivated,
               let url = navigationAction.request.url,
               let scheme = url.scheme?.lowercased(),
               ["http", "https", "mailto", "tel"].contains(scheme) {
                decisionHandler(.cancel)
                UIApplication.shared.open(url)
                return
            }
            decisionHandler(.allow)
        }

        func userContentController(_ controller: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            switch message.name {
            case "fichesEntites":
                // Le diagramme des entités d'une diapositive : types, couleurs et photos.
                guard AchatAnalytic.partage.acces else { return }
                FichesDiagramme.repondre(message.body, vue: message.webView)
            case "annoter":
                parent.onAnnoter()
            case "diapositive":
                if let d = message.body as? [String: Any] {
                    let i = (d["index"] as? Int) ?? (d["index"] as? Double).map(Int.init) ?? 0
                    let t = (d["total"] as? Int) ?? (d["total"] as? Double).map(Int.init) ?? 0
                    parent.onDiapositive?(i, t)
                }
            case "choix":
                if let d = message.body as? [String: String] { parent.onChoix?(d) }
            case "presentateur":
                parent.onPresentateur?()
            case "repeter": parent.onRepeter?()
            case "polycopie": parent.onPolycopie?()
            case "marque": parent.onMarque?()
            case "images": parent.onImages?()
            case "plan":
                parent.onPlan?()
            case "notes":
                let d = message.body as? [String: Any]
                parent.onNotes?((d?["index"] as? Int) ?? (d?["index"] as? Double).map(Int.init) ?? 0)
            case "presentExit":
                parent.onExit()
            case "diagramTapped":
                if let dict = message.body as? [String: Any], let svg = dict["svg"] as? String {
                    parent.onDiagram(TappedDiagram(svg: svg, title: (dict["title"] as? String) ?? ""))
                }
            case "imageTapped":
                if let dict = message.body as? [String: Any], let src = dict["src"] as? String {
                    parent.onImage(TappedImage(src: src))
                }
            case "slideRendered":
                if let dict = message.body as? [String: Any] {
                    let index = (dict["index"] as? Int) ?? Int((dict["index"] as? Double) ?? 0)
                    traduireDiapositive(index)
                }
            case "exportPptx":
                exportPptx()
            default:
                break
            }
        }

        /// Avant d'exporter, s'assurer que TOUTES les diapositives sont traduites — pas
        /// seulement celles que le lecteur a ouvertes. Sans cette passe, le fichier
        /// sortirait à moitié traduit, ce qui est pire que pas traduit du tout : rien ne
        /// dirait au destinataire où s'arrête la traduction.
        private func exportPptx() {
            guard parent.traduire else { exportPptxMaintenant(); return }
            guard let webView else { return }
            let cible = Localization.shared.code
            let js = "return JSON.stringify(await window.OKIA_PRESENT.collectAllSlides());"
            webView.callAsyncJavaScript(js, arguments: [:], in: nil, in: .page) { [weak self] result in
                guard let self else { return }
                guard case .success(let value) = result, let json = value as? String,
                      let data = json.data(using: .utf8),
                      let blocs = try? JSONDecoder().decode([TranslationBlock].self, from: data),
                      !blocs.isEmpty else {
                    self.exportPptxMaintenant()
                    return
                }
                Task { @MainActor in
                    let translator = self.parent.translator
                    guard let source = self.parent.langueSource
                            ?? DocumentTranslator.langue(de: blocs),
                          source != cible,
                          case .pret = await DocumentTranslator.aptitude(de: source, vers: cible)
                    else {
                        self.exportPptxMaintenant()
                        return
                    }
                    let manquants = blocs.filter { bloc in
                        bloc.parts.contains { !$0.protege && translator.memoire[$0.texte] == nil }
                    }
                    if !manquants.isEmpty {
                        DocumentTranslator.journal.debug(
                            "export : \(manquants.count) blocs encore à traduire")
                        translator.demarrer(blocs: manquants, defilement: 0,
                                            source: source, cible: cible)
                        await translator.attendreFin()
                        self.envoyerTraduction(translator.memoire, actif: true)
                    }
                    self.exportPptxMaintenant()
                }
            }
        }

        private func exportPptxMaintenant() {
            guard let webView else { return }
            let name = (parent.document.filename as NSString).deletingPathExtension
            webView.callAsyncJavaScript("return await window.OKIA_PRESENT.exportModel();",
                                        arguments: [:], in: nil, in: .page) { [weak self] result in
                guard let self, case .success(let value) = result,
                      let model = value as? [String: Any] else { return }
                OOXMLExportBridge.buildPptx(model: model) { data in
                    guard let data else { return }
                    let safe = name.isEmpty ? tr("Présentation")
                                            : name.replacingOccurrences(of: "/", with: "-")
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe).pptx")
                    do { try data.write(to: url); self.parent.onExportReady(url) } catch { /* ignore */ }
                }
            }
        }
    }
}

#if DUO_SDK && !targetEnvironment(macCatalyst)
/// Dit si l'appareil a une charnière (Duo). `UIHingeInteraction` reçoit l'état de la charnière
/// dès qu'elle entre dans la hiérarchie, puis à chaque changement ; sans charnière, `hinge` est
/// nil. Plus sûr que de deviner l'appareil à ses marges : un iPhone en paysage en a aussi.
@available(iOS 27.1, *)
struct DetecteurCharniere: UIViewRepresentable {
    /// (appareil pliable, charnière ouverte, partiellement repliée)
    var surChangement: (Bool, Bool, Bool) -> Void

    func makeUIView(context: Context) -> UIView {
        let vue = UIView()
        vue.isUserInteractionEnabled = false
        let suivi = surChangement
        vue.addInteraction(UIHingeInteraction { _, maj in
            suivi(maj.hinge != nil, maj.hinge.map { $0.status != .closed } ?? false,
                  maj.hinge.map { $0.status == .partiallyOpen } ?? false)
        })
        return vue
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
#endif

/// Ce que la seconde partie du Duo peut montrer à côté du document.
/// Un document du coffre demandé depuis la fiche d'une entité (`.okiaOuvrirRapport`).
private struct SurOuvertureRapport: ViewModifier {
    let store: DocumentStore
    let action: () -> Void
    func body(content: Content) -> some View {
        content.onReceive(NotificationCenter.default.publisher(for: .okiaOuvrirRapport)) { note in
            if note.estPour(store) { action() }
        }
    }
}

/// 1.6 : le retour vers un document quitté depuis la fiche d'une entité rouvre cette fiche, une
/// fois le document affiché (`DocumentStore.revenir`).
private struct RouvrirFiche: ViewModifier {
    @ObservedObject var store: DocumentStore
    @Binding var fiche: EntiteDocument?
    func body(content: Content) -> some View {
        content.onChange(of: store.ficheARouvrir?.id) { _, id in
            guard id != nil, let e = store.ficheARouvrir else { return }
            store.ficheARouvrir = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { fiche = e }
        }
    }
}

enum PanneauDuo: Hashable {
    case sommaire, resume, discussion, conversion, entites
}

extension Image {
    /// Un symbole de barre au trait fin (1.7, Patrick, 15/12/2026) : la graisse est fixée dans l'image,
    /// la colonne du Duo et la barre d'iOS 27 redessinant un symbole nommé à leur propre graisse.
    static func barre(_ nom: String) -> Image {
        #if targetEnvironment(macCatalyst)
        Image(systemName: nom)
        #else
        // Dessiné une fois en image plate : un symbole, la barre lui réimpose parfois sa graisse
        // (le bouton Accueil restait gras). La taille est celle de la barre (17 points, échelle large).
        if let u = UIImage(systemName: nom, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .regular, scale: .large)) {
            let format = UIGraphicsImageRendererFormat.preferred()
            format.scale = max(3, format.scale)
            let plat = UIGraphicsImageRenderer(size: u.size, format: format).image { _ in u.draw(at: .zero) }
            return Image(uiImage: plat.withRenderingMode(.alwaysTemplate))
        }
        return Image(systemName: nom)
        #endif
    }
}

extension Label where Title == Text, Icon == Image {
    /// Un bouton de barre au trait fin, avec son titre (que lisent VoiceOver et le menu de débordement).
    init(_ titre: String, barre nom: String) {
        self.init { Text(titre) } icon: { Image.barre(nom) }
    }
}

extension View {
    /// Les icônes de la barre en monochrome sur iPhone et iPad — sans quoi elles prendraient
    /// l'orange de l'app. Sur Mac, la barre de la fenêtre les dessine elle-même ; une teinte
    /// imposée les posait sur des pastilles noires.
    /// Le trait fin (1.7, Patrick, 15/12/2026 : « les nouveaux agents ont des illustrations plus
    /// fines dans les toolbars ») : les symboles en graisse « regular » plutôt que celle, plus
    /// épaisse, que la barre leur donnait (« light » puis « thin » étaient trop fins), en gris
    /// plutôt qu'en noir, « la couleur grisée » des barres des nouveaux agents.
    /// 1.7 — Un bouton de barre inactif. Sur Mac, jamais `.disabled` dans une barre : macOS 27.3
    /// plante en reconstruisant un bouton désactivé quand l'apparence passe du clair au sombre
    /// (« Unable to install constraint on view… NSToolbarButton.trailing ==
    /// NSToolbarItemGroupLayoutWrapper.trailing »). L'iMac de Patrick plantait seul au lever et au
    /// coucher du soleil (15, 16 et 17/12/2026). Essayé sur le MacBook Air : un bouton grisé dans la
    /// barre de la fenêtre ou d'un écran plein plante, seul ou en groupe ; dans une feuille, ou un
    /// élément de menu grisé, non. Sur Mac le bouton reste donc actif, estompé : son action vérifie
    /// elle-même qu'elle a de quoi faire.
    @ViewBuilder func inactifDansLaBarre(_ inactif: Bool) -> some View {
        #if targetEnvironment(macCatalyst)
        opacity(inactif ? 0.35 : 1)
        #else
        disabled(inactif)
        #endif
    }

    @ViewBuilder func teinteBarre() -> some View {
        #if targetEnvironment(macCatalyst)
        self
        #else
        tint(Color.primary.opacity(0.68)).fontWeight(.light)
        #endif
    }

    /// La barre du lecteur ne se réduit pas au défilement. iOS 27 la réduit quand on descend et la
    /// rétablit quand le sens s'inverse ; la zone sûre suit, la marge du haut de la page aussi, et
    /// WebKit remet la page en place : un saut que le système prenait pour un défilement inverse.
    /// La barre se rétablissait, se réduisait, quinze fois par seconde — le document tremblait
    /// (Patrick, Duo replié, vidéo du 28/10/2026 : titre de la barre 9 points plus haut une image
    /// sur deux, texte 12 points).
    @ViewBuilder func barreSansReduction() -> some View {
        #if targetEnvironment(macCatalyst)
        self
        #else
        if #available(iOS 27.0, *) {
            toolbarMinimizationBehavior(.never, for: .navigationBar)
        } else {
            self
        }
        #endif
    }
}

/// Les images d'un diaporama, prêtes à partager (iPhone, iPad) ou à enregistrer (Mac).
struct ImagesExportees: Identifiable {
    let id = UUID()
    let dossier: URL
    let fichiers: [URL]
}

// MARK: La barre des menus du Mac et de l'iPad (`MenusMac`)
extension ReaderView {
    fileprivate var menusMac: MenusEcran {
        MenusEcran(fichier: AnyView(menuMacFichier), edition: AnyView(menuMacEdition),
                   presentation: AnyView(menuMacPresentation), document: AnyView(menuMacDocument))
    }

    @ViewBuilder private var menuMacFichier: some View {
        Menu(tr("Partager")) { elementsPartageContenu }
    }

    @ViewBuilder private var menuMacEdition: some View {
        if EditionDocument.modifiable(document) {
            Button(tr("Modifier")) { modifier() }
                .keyboardShortcut("e", modifiers: .command)
        } else if EditionDocument.copiable(document) {
            Button(tr("Modifier une copie")) { modifierUneCopie() }
                .keyboardShortcut("e", modifiers: .command)
        }
        Button(tr("Rechercher dans le document")) { isSearching = true }
            .keyboardShortcut("f", modifiers: .command)
    }

    @ViewBuilder private var menuMacPresentation: some View {
        let avant = store.precedents.last
        Button(tr("Écran d’accueil"), action: onHome)
        Button(avant.map { tr("Revenir à « %@ »", $0.entite?.nom ?? ($0.document.filename as NSString).deletingPathExtension) } ?? tr("Revenir")) {
            store.revenir()
        }
        .keyboardShortcut("[", modifiers: .command)
        .disabled(avant == nil)
        Divider()
        Button(tr("Sommaire")) { ouvrir(.sommaire) }
            .disabled(web.toc.isEmpty)
        Button(tr("Entités")) { if panneauDuo == .entites { panneauDuo = nil } else { ouvrir(.entites) } }
        Button(tr("Annoter")) { annoter() }
        Button(tr("Apparence")) { showTextSize = true }
        if let source = langueDetectee {
            Menu(tr("Traduire")) { elementsTraduction(source) }
        }
        Divider()
        Button(ecoute.etat == .arret ? tr("Écouter le document") : tr("Arrêter l’écoute")) {
            if ecoute.etat == .arret { ecouter() } else { ecoute.arreter() }
        }
        // « Lancer le diaporama » : « Diaporama » est déjà un modèle de Nouveau document, et un même
        // titre dans deux menus fait tomber l'un d'eux (`MenusMac`).
        if hasSlides {
            Button(tr("Lancer le diaporama")) { presenting = true }
        }
        if revisionsDoc != nil {
            Button(tr("Révisions")) { afficheRevisions = true }
        }
        Button(tr("Statistiques")) { afficheStatistiques = true }
    }

    @ViewBuilder private var menuMacDocument: some View {
        Section("Apple Intelligence") {
            Button(tr("Résumé du document")) { ouvrir(.resume) }
            Button(tr("Discuter avec le document")) { ouvrir(.discussion) }
            Button(tr("Convertir en présentation")) { ouvrir(.conversion) }
        }
        .disabled(!DocumentSummarizer.isAvailable)
    }
}
