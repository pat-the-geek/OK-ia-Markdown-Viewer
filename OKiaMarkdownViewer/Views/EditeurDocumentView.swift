import AppIntents
import SwiftUI
import UIKit
import AudioToolbox
import os
import PhotosUI
import UniformTypeIdentifiers

// 1.7 — L'éditeur de documents (TACHES-1.7.md, point 1). Le modèle est dans `EditionDocument.swift`.
//
// Le texte Markdown, coloré, dans une vue TextKit 2 ; à côté, l'aperçu rendu par `render.js`,
// rafraîchi pendant la frappe et qui suit le curseur (le titre de la section où il se trouve).
// Côte à côte sur iPad, Mac et Duo déplié ; sur iPhone et Duo plié, une bascule « Texte / Aperçu ».

struct EditeurDocumentView: View {
    /// Appelé à la fermeture avec le document tel qu'il est enregistré.
    var onFin: (MarkdownDocument) -> Void

    @StateObject private var session: SessionEdition
    @StateObject private var texte = ControleurTexte()
    @StateObject private var web = ReaderWebController()
    /// Le choix de l'affichage, gardé d'une ouverture à l'autre sur un écran large ; sur l'iPhone,
    /// l'éditeur s'ouvre toujours sur le texte.
    @State private var mode: Mode = Mode(rawValue: UserDefaults.standard.string(forKey: Mode.cle) ?? "") ?? .lesDeux
    @State private var proprietes = false
    /// Le choix du conflit, ouvert à sa détection ; « Plus tard » le referme, l'icône le rouvre.
    @State private var alerteConflit = false
    @State private var diagrammeTouche: TappedDiagram?
    @State private var imageTouchee: TappedImage?
    @State private var largeur: CGFloat = 0
    /// 1.7 — La pliure du Duo (région de division du système), la fenêtre et l'origine de
    /// l'éditeur dans la fenêtre : de quoi poser le texte et l'aperçu de part et d'autre.
    @State private var regionPli: CGRect?
    /// Le Duo : ses commandes sont en colonne, à droite ; « Terminé » reste en haut, loin du pouce.
    @State private var appareilPliable = false
    /// Le clavier à l'écran (il ne compte que sur le Duo, pour la colonne).
    @State private var clavierVisible = false
    /// Le Duo, clavier sorti : la colonne n'a la place que d'un bouton (Patrick, 15/12/2026, le Duo
    /// plié : les boutons qui débordaient partaient dans une capsule « ••• » vide, posée sur la
    /// barre de mise en forme). Annuler, Rétablir et Fermer passent alors dans « … ».
    private var colonneSerree: Bool { appareilPliable && clavierVisible && !laptopMode }
    /// Un iPhone de moins de 420 points de large (14 Pro, 16, 17, 18 Pro : 393 à 402) : la barre ne
    /// tenait pas ✓, le sélecteur, Annuler, Rétablir, « … » et Terminé, et iOS laissait tomber le
    /// sélecteur sans rien dire — plus moyen de passer à l'aperçu (test des barres sur un 14 Pro,
    /// 19/12/2026). Annuler et Rétablir y passent dans « … », comme dans la colonne serrée du Duo.
    private var iPhoneEtroit: Bool { !appareilPliable && largeur > 0 && largeur < 420 }
    private var annulerDansLeMenu: Bool { colonneSerree || iPhoneEtroit }
    @State private var fenetre: CGSize = .zero
    @State private var origine: CGPoint = .zero
    /// Duo en Laptop Mode : le document en haut à la place du code, qu'on écrit sans le voir.
    @AppStorage("okia.editeur.documentEnHaut") private var documentEnHaut = false
    /// Duo en Laptop Mode : un clic à chaque frappe, au choix (Patrick, 8/12/2026). Le clavier reste
    /// celui du système, pour toutes ses langues, sa correction et sa dictée.
    @AppStorage("okia.editeur.sonClavier") private var sonClavier = false
    // Les images (Patrick, 8/12/2026) : un lien (web ou fichier) ou intégrée dans le .md.
    @State private var choixPhotos = false
    @State private var photo: PhotosPickerItem?
    @State private var choixFichier = false
    @State private var demandeAdresse = false
    @State private var adresseImage = "https://"
    @State private var imageChoisie: ImageChoisie?
    /// Les images déposées à plusieurs : une à une, chacune avec son choix.
    @State private var imagesEnAttente: [ImageChoisie] = []
    @State private var erreurImage: String?
    @State private var erreurFichier: String?
    /// La recherche des lieux d'une carte en cours, puis ce qu'elle n'a pas trouvé.
    @State private var lieuxEnRecherche = 0
    @State private var messageCarte: String?
    /// 1.7 : « Enregistrer comme modèle », le compte rendu.
    @State private var messageModele: String?
    /// L'image dont on demande le contenu et un libellé (« Décrire l'image… »).
    @State private var aDecrire: ControleurTexte.ImageDuTexte?
    /// « Écrire avec Apple Intelligence » : un texte, un tableau ou un diagramme rédigé sur demande.
    @State private var ecrireIA = false
    /// La feuille ouverte par le micro de la barre : elle écoute la demande dès qu'elle paraît.
    @State private var ecrireIAVoix = false
    /// Le Markdown rédigé, inséré à la fermeture de la feuille.
    @State private var aInserer: String?
    /// 1.7 : le texte à insérer a-t-il été rédigé par Private Cloud Compute ? (les révisions)
    @State private var aInsererPCC = false
    /// 1.7 (1 quinquies) : la phrase dite à exécuter une fois la feuille fermée.
    @State private var commandeDite: String?
    /// La liste des entités du document à insérer (option Analytic), et l'option qui manque.
    @State private var listeEntites = false
    /// 1.7 : la galerie des diagrammes Mermaid, et celui choisi, inséré une fois la feuille fermée.
    @State private var galerieMermaid = false
    /// 1.7 : le choix du langage d'un bloc de code, avec ses illustrations (`BadgesLangages`).
    @State private var choixLangage = false
    @State private var langageChoisi: LangageCode?
    /// 1.7 : changer le langage d'un bloc existant (son badge, dans le texte ou l'aperçu).
    @State private var blocAChanger: BlocCodeSource?
    @State private var blocEnCours: BlocCodeSource?
    @State private var nouveauLangage: LangageCode?
    /// 1.7 : les couleurs des diagrammes de ce document, dans son en-tête (`diagram-colors`).
    private var paletteDiagrammes: Binding<PaletteDiagrammes> {
        Binding(get: { PaletteDiagrammes.lue(session.entete) },
                set: { p in
                    session.entete = EnteteYAML.avec(session.entete, cle: PaletteDiagrammes.cle,
                                                    valeur: p == .okia ? nil : p.rawValue)
                })
    }
    @State private var diagrammeChoisi: String?
    @State private var optionRequise = false
    /// 1.7 (Atelier) : « Claude écrit dans ce document », quelques secondes après chaque écriture.
    @State private var bandeauAssistant: String?
    /// « Retoucher la sélection » (option Analytic) : la proposition, avant / après.
    @State private var retouche: DemandeRetouche?
    @State private var erreurRetouche: String?
    /// 1.7 — « Illustrer… » : la feuille, puis l'illustration choisie, insérée une fois fermée.
    @State private var illustration: DemandeIllustration?
    /// 1.7 : Insérer › Champ de formulaire… ; la ligne choisie s'insère à la fermeture de la feuille.
    @State private var champFormulaire = false
    /// 1.7 : « Insérer › Lien internet… » (`InsererLienWebView`), et le lien choisi, inséré à la fermeture.
    @State private var lienWeb: FeuilleLien?
    @State private var lienChoisi: LienWebChoisi?
    @State private var champChoisi: String?
    @State private var illustrationChoisie: (IllustrationChoisie, NSRange?)?
    /// 1.7 (1 ter) — « Relire… » : les remarques ; un appui sélectionne le passage.
    @State private var relecture: DemandeRelecture?
    /// Les différences entre ma version et l'autre, pendant un conflit.
    @State private var comparaison: ComparaisonConflit?
    /// 1.7 : l'historique des versions, et le retour au texte de l'ouverture.
    @State private var historique = false
    /// 1.7 : les statistiques du texte, et de la sélection.
    @State private var statistiques = false
    @State private var annulerDepuisOuverture = false
    /// 1.7 (1 bis) : le document est un diaporama (deux diapositives au moins) ; le diaporama
    /// ouvert depuis l'éditeur, et la place du curseur dans le fichier, d'où il part.
    @State private var estDiaporama = false
    /// 1.7 : le document est un prompt (`type: prompt`) : le menu Prompt paraît.
    @State private var estPrompt = false
    @State private var promptOuvert = false
    /// L'option Private Cloud Compute du document, pour les retouches du prompt (`OptionPCC`).
    @State private var pccPrompt = false
    @State private var promptCopie = false
    @State private var diaporama: DiaporamaDepuisEditeur?
    /// L'éditeur d'une diapositive, ouvert sur celle du curseur.
    @State private var diapositiveEnCours: DiapositiveAEditer?
    @State private var erreurDiapositive = false
    /// Le texte suivi : toute la présentation, le dit et le montré.
    @State private var texteSuiviOuvert: TexteAEditer?
    @Environment(\.scenePhase) private var scenePhase
    /// La barre des menus du Mac : l'éditeur y confie ses menus au lecteur (`MenusMac`).
    @Environment(\.relaisMenus) private var relaisMenus
    @AppStorage("okia.readerTheme") private var readerTheme = ReaderTheme.okia.rawValue
    @AppStorage("okia.fontScale") private var fontScale: Double = 1.0
    /// 1.7 : la taille du texte de l'éditeur, à part de celle de l'aperçu (Patrick, 18/12/2026).
    @AppStorage(TailleEditeur.cle) private var tailleTexte: Double = 1.0
    @AppStorage(ThemeEditeur.cle) private var themeEditeur = ThemeEditeur.document.rawValue
    @Environment(\.colorScheme) private var schemaAutour
    @AppStorage(ApparenceEditeur.cle) private var apparence = ApparenceEditeur.appareil.rawValue
    /// Le jour ou la nuit de l'aperçu, à part de celui du texte ; il part du réglage commun d'avant.
    @AppStorage(ApparenceEditeur.cleApercu) private var apparenceApercu =
        UserDefaults.standard.string(forKey: ApparenceEditeur.cle) ?? ApparenceEditeur.appareil.rawValue

    private var theme: ThemeEditeur { ThemeEditeur(rawValue: themeEditeur) ?? .document }

    private let document: MarkdownDocument

    /// Le texte seul, les deux côte à côte, ou l'aperçu seul (Patrick, 9/12/2026 : « comment
    /// choisir le mode d'affichage : split, code, document ? »). Côte à côte demande un écran large.
    enum Mode: String, CaseIterable, Identifiable {
        case texte, lesDeux, apercu
        var id: String { rawValue }
        static let cle = "okia.editeurAffichage"
        var libelle: String {
            switch self {
            case .texte:   return tr("Texte")
            case .lesDeux: return tr("Côte à côte")
            case .apercu:  return tr("Aperçu")
            }
        }
        var symbole: String {
            switch self {
            case .texte:   return "character.cursor.ibeam"
            case .lesDeux: return "rectangle.split.2x1"
            case .apercu:  return "eye"
            }
        }
    }

    init(document: MarkdownDocument, onFin: @escaping (MarkdownDocument) -> Void) {
        self.document = document
        self.onFin = onFin
        _session = StateObject(wrappedValue: SessionEdition(document: document))
    }

    /// Assez de place pour le texte et l'aperçu côte à côte : iPad, Mac, iPhone en paysage, et le
    /// Duo déplié (669 points) — la séparation tombe au milieu, sur la charnière.
    private var assezLarge: Bool { largeur >= 600 }
    private var coteACote: Bool { assezLarge && mode == .lesDeux }

    /// 1.7 — Le Duo déplié : le texte et l'aperçu chacun d'un côté de la charnière, jamais
    /// dessous (Patrick, 8/12/2026 : « il faut respecter la charnière et les orientations portrait
    /// et paysage. […] À gauche ou en bas le code »). Charnière verticale : le texte à gauche,
    /// l'aperçu à droite ; horizontale : l'aperçu en haut, le texte en bas. La pliure est au milieu
    /// physique de l'écran ; le système n'en donne sûrement que l'épaisseur (voir le livre du
    /// lecteur). Ailleurs, les deux moitiés comme avant.
    /// Charnière horizontale, le Duo en Laptop Mode (le nom que lui donne Anthropic pour Claude
    /// Duet ; « mini Mac » jusqu'au 8/12/2026) (Patrick, 8/12/2026 : « il faut le clavier en
    /// bas et le code en haut avec option de visualiser le mode document ») : le code en haut, le
    /// clavier sur la moitié du bas, où l'aperçu attend quand le clavier est fermé ; ou, au choix,
    /// le document en haut et le code dessous.
    private struct Disposition {
        var texte: CGRect
        var apercu: CGRect
        /// Le trait entre les deux : inutile sur le Duo, la charnière les sépare.
        var trait: Bool
        /// Charnière verticale : la barre de mise en forme reste du côté du texte.
        var barreDansLeTexte: Bool
        /// Charnière horizontale, le document en haut : la barre reste au-dessus du pli.
        var barreDansLApercu = false
    }

    /// Le Duo en Laptop Mode : la charnière est horizontale, le clavier prend la moitié du bas.
    private var laptopMode: Bool { coteACote && pliHorizontal == true }

    private var pliHorizontal: Bool? {
        guard let r = regionPli, r.width > 0 || r.height > 0, fenetre != .zero else { return nil }
        return r.width > r.height
    }

    private func disposition(_ taille: CGSize) -> Disposition {
        let tout = CGRect(origin: .zero, size: taille)
        guard coteACote else { return Disposition(texte: tout, apercu: tout, trait: false, barreDansLeTexte: false) }
        if let horizontal = pliHorizontal, let pli = regionPli {
            if horizontal {
                let haut = max(0, min(taille.height, fenetre.height / 2 - pli.height / 2 - origine.y))
                let bas = max(haut, min(taille.height, fenetre.height / 2 + pli.height / 2 - origine.y))
                let dessus = CGRect(x: 0, y: 0, width: taille.width, height: haut)
                let dessous = CGRect(x: 0, y: bas, width: taille.width, height: taille.height - bas)
                return Disposition(texte: documentEnHaut ? dessous : dessus,
                                   apercu: documentEnHaut ? dessus : dessous,
                                   trait: false, barreDansLeTexte: !documentEnHaut,
                                   barreDansLApercu: documentEnHaut)
            }
            let gauche = max(0, min(taille.width, fenetre.width / 2 - pli.width / 2 - origine.x))
            let droite = max(gauche, min(taille.width, fenetre.width / 2 + pli.width / 2 - origine.x))
            return Disposition(texte: CGRect(x: 0, y: 0, width: gauche, height: taille.height),
                               apercu: CGRect(x: droite, y: 0, width: taille.width - droite, height: taille.height),
                               trait: false, barreDansLeTexte: true)
        }
        let moitie = taille.width / 2
        return Disposition(texte: CGRect(x: 0, y: 0, width: moitie, height: taille.height),
                           apercu: CGRect(x: moitie, y: 0, width: taille.width - moitie, height: taille.height),
                           trait: true, barreDansLeTexte: false)
    }
    /// Ce qui est à l'écran : « côte à côte » sur un écran étroit montre le texte.
    private var affichage: Mode { mode == .lesDeux && !assezLarge ? .texte : mode }

    // Coupé en tronçons effacés en AnyView, comme le lecteur (build 277) : d'un seul tenant, ses quelque
    // 70 modificateurs donnaient un type emboîté que le runtime Swift décode récursivement à
    // l'ouverture ; le détecteur de charnière et le bouton Fermer du Duo (build 320) ont fait déborder
    // la pile du fil principal (1 Mo sur iPhone, 8 au simulateur) : « Modifier » plantait sur le Duo
    // de Patrick (14/12/2026).
    var body: some View { AnyView(editeurAlertes) }

    private var editeurPile: some View {
        NavigationStack {
            AnyView(GeometryReader { g in
                // Une seule structure pour les trois affichages : seules les largeurs changent. Deux
                // branches recréaient le texte et l'aperçu à chaque changement (curseur, annulations
                // et position perdus).
                let d = disposition(g.size)
                ZStack(alignment: .topLeading) {
                    editeur
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            if d.barreDansLeTexte { barreFormat }
                        }
                        .modifier(JourOuNuit(schema: schemaTexte))
                        .frame(width: d.texte.width, height: d.texte.height)
                        .offset(x: d.texte.minX, y: d.texte.minY)
                        .opacity(coteACote || affichage == .texte ? 1 : 0)
                        .allowsHitTesting(coteACote || affichage == .texte)
                    apercu
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            if d.barreDansLApercu { barreFormat }
                        }
                        .modifier(JourOuNuit(schema: schemaApercu))
                        .frame(width: d.apercu.width, height: d.apercu.height)
                        .offset(x: d.apercu.minX, y: d.apercu.minY)
                        .opacity(coteACote || affichage == .apercu ? 1 : 0)
                        .allowsHitTesting(coteACote || affichage == .apercu)
                    Rectangle().fill(Color(uiColor: .separator)).frame(width: 0.5, height: g.size.height)
                        .offset(x: d.apercu.minX)
                        .opacity(d.trait ? 1 : 0)
                        .allowsHitTesting(false)
                }
                .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
                .overlay(alignment: .top) {
                    if let bandeauAssistant {
                        Label(bandeauAssistant, systemImage: "sparkles")
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(.regularMaterial, in: Capsule())
                            .overlay(Capsule().strokeBorder(Color(red: 0xE8 / 255, green: 0x97 / 255, blue: 0x2E / 255), lineWidth: 1))
                            .padding(.top, 8)
                            .transition(.move(edge: .top).combined(with: .opacity))
                            .allowsHitTesting(false)
                    }
                }
                .animation(.easeInOut(duration: 0.25), value: bandeauAssistant)
                .overlay(alignment: .bottom) {
                    if let p = session.proposition {
                        CartePropositionAssistant(proposition: p) { session.decider($0) }
                            .padding(12)
                            .frame(maxWidth: 640)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.easeInOut(duration: 0.25), value: session.proposition)
                // 1.7 : le document suivi pendant l'édition — ce qu'un autre appareil y écrit paraît.
                .task(id: session.url) { await session.suivreLeFichier() }
                .task(id: session.repriseAilleurs) {
                    guard let d = session.repriseAilleurs, Date().timeIntervalSince(d) < 3 else { return }
                    bandeauAssistant = tr("Modifié sur un autre appareil")
                    try? await Task.sleep(for: .seconds(3))
                    guard !Task.isCancelled, bandeauAssistant == tr("Modifié sur un autre appareil") else { return }
                    bandeauAssistant = nil
                }
                .task(id: session.ecritureAssistant?.revision) {
                    guard let e = session.ecritureAssistant, Date().timeIntervalSince(e.date) < 5 else { return }
                    bandeauAssistant = e.auteur.map { tr("%@ écrit dans ce document", SessionEdition.nomCourt($0)) } ?? tr("Un assistant écrit dans ce document")
                    try? await Task.sleep(for: .seconds(4))
                    guard !Task.isCancelled else { return }
                    bandeauAssistant = nil
                }
                // Entre les deux parties (la charnière du Duo) : leur jour ou nuit s'ils sont d'accord.
                .background {
                    Color(uiColor: .systemBackground).ignoresSafeArea()
                        .modifier(JourOuNuit(schema: schemaTexte == schemaApercu ? schemaTexte : nil))
                }
                .onAppear { largeur = g.size.width }
                .onChange(of: g.size.width) { _, l in largeur = l }
                .modifier(LecturePliure(region: $regionPli))
                #if DUO_SDK && !targetEnvironment(macCatalyst)
                .background {
                    if #available(iOS 27.1, *) {
                        DetecteurCharniere { pliable, _, _ in appareilPliable = pliable }
                            .allowsHitTesting(false)
                    }
                }
                #endif
                .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { origine = $0 }
                .onGeometryChange(for: CGSize.self) { $0.size } action: { _ in
                    fenetre = UIApplication.shared.connectedScenes
                        .compactMap { ($0 as? UIWindowScene)?.keyWindow?.bounds.size }.first ?? .zero
                }
            })
            // Laptop Mode : le clavier se pose sur la moitié du bas sans rien pousser vers le haut.
            .ignoresSafeArea(.keyboard, edges: laptopMode ? .bottom : [])
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                clavierVisible = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                clavierVisible = false
            }
            .navigationTitle(titreDansLeTexte ? "" : session.nom)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { barre }
            // La barre du haut prend le jour ou la nuit de la partie qu'elle couvre : le texte, à
            // gauche ou seul ; l'aperçu quand il est seul. Rien n'est imposé au reste de l'app.
            .toolbarColorScheme(coteACote || affichage == .texte ? schemaTexte : schemaApercu, for: .navigationBar)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                // Sur le Duo, la barre est dans la partie du haut ou de gauche, jamais sur la charnière.
                if (coteACote || affichage == .texte) && !(coteACote && pliHorizontal != nil) {
                    barreFormat.modifier(JourOuNuit(schema: schemaTexte))
                }
            }
        }
        .onAppear {
            web.setTheme(readerTheme)
            web.setFontScale(fontScale)
            texte.apercu = web
            texte.apercuVisible = coteACote || affichage == .apercu
            texte.synchro.web = web
            texte.synchro.actif = { [weak texte] in texte?.apercuVisible ?? false }
            // Toucher l'aperçu place le curseur sur ce passage ; sur l'iPhone, on revient au texte.
            web.onBlocTouche = { [weak texte] titre, passage in
                guard let texte else { return }
                if !coteACote { mode = .texte }
                DispatchQueue.main.async { texte.placer(titre: titre, passage: passage) }
            }
            texte.surImageRecue = { img in recevoir(img) }
            texte.surFichierRecu = { f in recevoirFichier(f) }
            texte.surDecrireImage = { decrireImage() }
            texte.surRetoucher = { r in retoucher(r) }
            texte.surCarte = { Task { await carteDesLieux() } }
            texte.surIllustrer = { illustrer() }
            // 1.7 : le badge d'un bloc de code, dans le texte ou dans l'aperçu, change son langage.
            texte.surBadgeLangage = { b in changerLangage(b) }
            web.onLangageTouche = { [weak texte] etiquette, code in
                if let b = texte?.blocDuRendu(etiquette: etiquette, code: code) { changerLangage(b) }
            }
            #if DEBUG
            // Harnais (captures 1.7) : OKIA_ECRIRE_IA ouvre « Écrire avec Apple Intelligence » au lancement.
            if ProcessInfo.processInfo.environment["OKIA_ECRIRE_IA"] != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { ecrireIAVoix = false; ecrireIA = true }
            }
            // Harnais (1.7) : OKIA_LIEN_WEB=<adresse> ouvre « Lien internet » sur cette adresse, au lancement.
            if ProcessInfo.processInfo.environment["OKIA_LIEN_WEB"] != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { lienWeb = FeuilleLien(pensee: false) }
            }
            // Harnais (1.7) : OKIA_CHAMP_FORMULAIRE ouvre « Champ de formulaire » au lancement.
            if ProcessInfo.processInfo.environment["OKIA_CHAMP_FORMULAIRE"] != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { champFormulaire = true }
            }
            // Harnais (1.7, révisions) : OKIA_INSERTION_IA=<markdown> l'insère comme le ferait Apple
            // Intelligence, par `ecritureIA` — le simulateur n'a pas le modèle. « pcc: » en tête : par PCC.
            if let md = ProcessInfo.processInfo.environment["OKIA_INSERTION_IA"], !md.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    let pcc = md.hasPrefix("pcc:")
                    let texteIA = pcc ? String(md.dropFirst(4)) : md
                    Task { await session.ecritureIA(pcc: pcc, geste: .ajout) { texte.insererMarkdown(texteIA) } }
                }
            }
            // Harnais (1.7) : OKIA_CHOIX_LANGAGE ouvre le choix du langage d'un bloc de code ; avec une
            // étiquette (« swift »), l'insère sans la feuille.
            if let e = ProcessInfo.processInfo.environment["OKIA_CHOIX_LANGAGE"] {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    if let l = LangageCode.de(etiquette: e), !e.isEmpty { texte.insererBlocCode(l.etiquette) } else { choixLangage = true }
                }
            }
            // Harnais (1.7) : OKIA_LANGAGE_BLOC=<passage> met le curseur dans le bloc du passage et
            // ouvre le choix de son langage.
            if let p = ProcessInfo.processInfo.environment["OKIA_LANGAGE_BLOC"] {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    guard texte.selectionner(p), let tv = texte.vue,
                          let b = BlocCodeSource.autour(tv.selectedRange.location, dans: tv.text as NSString) else { return }
                    changerLangage(b)
                }
            }
            // Harnais (1.7) : OKIA_PROMPT=verifier ouvre la feuille du prompt ; OKIA_PROMPT=<retouche>
            // (plusPrecis, enPositif, exemples, versionMini), avec OKIA_PROMPT_PASSAGE=<passage> à
            // sélectionner d'abord, lance une retouche du menu Prompt.
            if let p = ProcessInfo.processInfo.environment["OKIA_PROMPT"] {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    if p == "verifier" { promptOuvert = true; return }
                    if let passage = ProcessInfo.processInfo.environment["OKIA_PROMPT_PASSAGE"] {
                        _ = texte.selectionner(passage.precomposedStringWithCanonicalMapping)
                    }
                    if let r = Retouche(rawValue: p) { retoucherPrompt(r) }
                }
            }
            // Harnais (1.7) : OKIA_STATISTIQUES_EDITEUR=<passage> sélectionne le passage et ouvre les statistiques.
            if let p = ProcessInfo.processInfo.environment["OKIA_STATISTIQUES_EDITEUR"] {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    if !p.isEmpty { _ = texte.selectionner(p.precomposedStringWithCanonicalMapping) }
                    statistiques = true
                }
            }
            // Harnais : OKIA_RETOUCHE=<passage>|<retouche> sélectionne le passage et le retouche.
            // Aussi <passage>|consigne (le curseur sur le passage, puis la consigne) et <passage>|relire.
            if let h = ProcessInfo.processInfo.environment["OKIA_RETOUCHE"]?.components(separatedBy: "|"), h.count == 2 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    guard texte.selectionner(h[0].precomposedStringWithCanonicalMapping) else { return }
                    if h[1] == "consigne" { executerConsigne() }
                    else if h[1].hasPrefix("dire") {
                        // OKIA_RETOUCHE=<passage>|dire:<phrase> (1 quinquies) : « dire* » garde la sélection.
                        if !h[1].hasPrefix("dire*:"), let tv = texte.vue { tv.selectedRange = NSRange(location: tv.selectedRange.location, length: 0) }
                        executerCommande(String(h[1].drop { $0 != ":" }.dropFirst()))
                    }
                    else if h[1] == "illustrer" { illustrer() }
                    else if h[1] == "illustrer-haut" {
                        if let tv = texte.vue { tv.selectedRange = NSRange(location: 0, length: 0) }
                        illustrer()
                    }
                    else if h[1] == "couper" || h[1] == "notesProposees" { retoucherDiapositive(Retouche(rawValue: h[1])!) }
                    else if h[1] == "relire" {
                        if let tv = texte.vue { tv.selectedRange = NSRange(location: tv.selectedRange.location, length: 0) }
                        relire()
                    }
                    else if let r = Retouche(rawValue: h[1]) { retoucher(r) }
                }
            }
            // OKIA_DIAPO=<passage>|<mise en page…, presenter ou modifier> (1.7, 1 bis) : le curseur sur le
            // passage, puis les mises en page dans l'ordre, ou le diaporama depuis là.
            if let h = ProcessInfo.processInfo.environment["OKIA_DIAPO"]?.components(separatedBy: "|"), h.count == 2 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    guard texte.selectionner(h[0].precomposedStringWithCanonicalMapping) else {
                        print("OKIA_DIAPO : passage introuvable", h[0], texte.vue == nil)
                        return
                    }
                    texte.vue?.selectedRange.length = 0
                    if h[1] == "presenter" { presenterDepuisLeCurseur(); return }
                    if h[1] == "modifier" { modifierDiapositive(); return }
                    if h[1] == "suivi" { ouvrirTexteSuivi(); return }
                    for m in h[1].split(separator: ",").compactMap({ MiseEnPageDiapositive(rawValue: String($0)) }) {
                        texte.insererDiapositive(m)
                    }
                }
            }
            #endif
            // Siri insère dans l'éditeur ouvert (`InsererDansDocumentIntent`).
            EditeurActif.controleur = texte
            EditeurActif.session = session
            EditeurActif.nom = session.nom
            EditeurActif.url = session.url
            session.revenirDansLaListe()
        }
        .onDisappear {
            if EditeurActif.controleur === texte { EditeurActif.controleur = nil; EditeurActif.session = nil; EditeurActif.nom = ""; EditeurActif.url = nil }
            session.quitterLaListe()
        }
        .onChange(of: readerTheme) { _, v in web.setTheme(v) }
        .onChange(of: fontScale) { _, v in web.setFontScale(v) }
        // Jour ou nuit : la page change de fond d'elle-même, mais une carte choisit son fond (clair ou
        // sombre) au rendu — un nouveau rendu le reprend, à la même place. Les diagrammes, eux,
        // restent sur leur cadre clair, comme dans le lecteur.
        .onChange(of: apparenceApercu) { _, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                session.rafraichirApercu()
                web.teindreFond()
            }
        }
        .onChange(of: imageChoisie?.id) { _, id in
            guard id == nil, !imagesEnAttente.isEmpty else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                if imageChoisie == nil, !imagesEnAttente.isEmpty { imageChoisie = imagesEnAttente.removeFirst() }
            }
        }
        .onChange(of: coteACote) { _, c in texte.apercuVisible = c || affichage == .apercu }
        .onChange(of: session.apercu.text, initial: true) { _, t in
            estDiaporama = ReaderView.slideCount(in: t) >= 2
        }
        .onChange(of: session.entete, initial: true) { _, e in
            estPrompt = PromptDocument.estUnPrompt(entete: e)
            pccPrompt = estPrompt && OptionPCC.disponible && OptionPCC.active(pour: session.url)
        }
    }

    private var editeurFeuilles: some View {
        AnyView(editeurPile)
        // 1.7 (1 bis) : le diaporama, depuis la diapositive du curseur ; au retour, l'éditeur
        // reprend ce qu'il a pu écrire (notes, plan).
        .sheet(item: $diapositiveEnCours) { d in
            EditeurDiapositiveView(depart: d.texte, entete: session.entete,
                                   deplier: { session.deplier($0) }) { nouveau in
                if !texte.remplacerDiapositive(d.plage, attendu: d.texte, par: nouveau) { erreurDiapositive = true }
            }
        }
        .sheet(item: $texteSuiviOuvert) { t in
            TexteSuiviView(depart: t.texte, entete: session.entete,
                           deplier: { session.deplier($0) }) { nouveau in
                if !texte.remplacerTout(attendu: t.texte, par: nouveau) { erreurDiapositive = true }
            }
        }
        .alert(tr("Diapositive non modifiée"), isPresented: $erreurDiapositive) {
            Button(tr("OK"), role: .cancel) {}
        } message: {
            Text(tr("Le texte a changé pendant que vous modifiiez la diapositive."))
        }
        .fullScreenCover(item: $diaporama, onDismiss: { session.reprendreApresDiaporama() }) { d in
            PresentationView(document: d.document, memoireHeritee: [:], langueSource: nil,
                             traduire: false, positionDepart: d.position)
        }
        // 1.7 (1 sexies) — Un assistant lance le diaporama (`mdviewer_present`), depuis une diapositive.
        .onReceive(session.$diaporamaDemande.compactMap { $0 }) { position in
            session.diaporamaDemande = nil
            Task {
                await session.enregistrer()
                guard session.etat != .conflit, diaporama == nil else { return }
                texte.vue?.resignFirstResponder()
                diaporama = DiaporamaDepuisEditeur(
                    document: MarkdownDocument(filename: session.nom, text: session.complet, sourceURL: session.url),
                    position: position)
            }
        }
        .onChange(of: laptopMode && sonClavier, initial: true) { _, oui in texte.sonDeFrappe = oui }
        // L'iPhone passe d'une vue à l'autre : celle qui arrive se place où l'on était dans l'autre.
        .onChange(of: mode) { _, m in
            if assezLarge { UserDefaults.standard.set(m.rawValue, forKey: Mode.cle) }
            texte.apercuVisible = coteACote || affichage == .apercu
            if affichage == .apercu { texte.vue?.resignFirstResponder() }
            // Les vues ont changé de largeur : le texte reprend son passage, l'aperçu le rejoint.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { texte.synchro.reprendre() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { Task { await session.enregistrer() } }
        }
        .onChange(of: session.etat) { _, e in if e == .conflit { alerteConflit = true } }
        .alert(tr("Ce document a changé ailleurs"), isPresented: $alerteConflit) {
            Button(tr("Comparer")) { comparer() }
            Button(tr("Garder les deux")) { Task { await session.garderLesDeux() } }
            Button(tr("Garder la mienne")) { Task { await session.garderLaMienne() } }
            Button(tr("Prendre l’autre"), role: .destructive) { session.prendreLAutre() }
            Button(tr("Plus tard"), role: .cancel) {}
        } message: {
            Text(tr("Le fichier a été modifié par un autre appareil ou une autre app pendant que vous l’écriviez. « Garder les deux » enregistre votre version dans une copie à côté, puis ouvre l’autre."))
        }
        .photosPicker(isPresented: $choixPhotos, selection: $photo, matching: .images)
        .onChange(of: photo) { _, p in
            guard let p else { return }
            photo = nil
            Task { await chargerPhoto(p) }
        }
        .fileImporter(isPresented: $choixFichier, allowedContentTypes: [.image]) { r in
            if case .success(let u) = r { Task { await chargerFichier(u) } }
        }
        .sheet(isPresented: $demandeAdresse) {
            AdresseImageView(adresse: $adresseImage) { integree in
                demandeAdresse = false
                if integree { Task { await integrerAdresse() } } else { lierAdresse() }
            }
        }
        .confirmationDialog(tr("Insérer l’image"), isPresented: Binding(get: { imageChoisie != nil },
                                                                       set: { if !$0 { imageChoisie = nil } }),
                            titleVisibility: .visible, presenting: imageChoisie) { img in
            if session.dansLeCoffre {
                Button(img.fichier.map { session.dansLeCoffre($0) } == true
                       ? tr("Lien vers ce fichier du coffre") : tr("Lien vers une copie à côté du document")) {
                    Task { await lier(img) }
                }
            }
            if let web = img.adresseWeb, !img.octets.isEmpty {
                Button(tr("Lien vers l’image sur le web")) {
                    texte.insererImage(legende: img.legende, adresse: web.absoluteString)
                }
            }
            Button(tr("Intégrée dans le document")) { Task { await integrer(img) } }
            Button(tr("Annuler"), role: .cancel) {}
        } message: { _ in
            Text(session.dansLeCoffre
                 ? tr("Un lien garde le document léger, mais l’image doit voyager avec lui. Intégrée, elle est dans le fichier .md : plus lourd, mais rien ne se perd.")
                 : tr("Ce document est hors du coffre : l’image ne peut qu’être intégrée dans le fichier .md."))
        }
        .alert(tr("Enregistrer comme modèle"), isPresented: Binding(get: { messageModele != nil },
                                                                     set: { if !$0 { messageModele = nil } })) {
            Button(tr("OK"), role: .cancel) {}
        } message: {
            Text(messageModele ?? "")
        }
        .alert(tr("Carte des lieux"), isPresented: Binding(get: { messageCarte != nil },
                                                           set: { if !$0 { messageCarte = nil } })) {
            Button(tr("OK"), role: .cancel) {}
        } message: {
            Text(messageCarte ?? "")
        }
    }

    private var editeurAlertes: some View {
        AnyView(editeurFeuilles)
        .onChange(of: cleMenusMac, initial: true) { if BarreDesMenus.presente { relaisMenus?.editeur = menusMac } }
        .onDisappear { relaisMenus?.editeur = nil }
        .overlay(alignment: .top) {
            if lieuxEnRecherche > 0 {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(tr("Recherche de %lld lieux…", lieuxEnRecherche)).font(.callout)
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .glassEffect(.regular, in: .capsule)
                .padding(.top, 60)
            }
        }
        .alert(tr("Fichier non lié"), isPresented: Binding(get: { erreurFichier != nil },
                                                          set: { if !$0 { erreurFichier = nil } })) {
            Button(tr("OK"), role: .cancel) {}
        } message: {
            Text(erreurFichier ?? "")
        }
        .alert(tr("Prompt copié"), isPresented: $promptCopie) {
            Button(tr("OK"), role: .cancel) {}
        } message: {
            Text(tr("%@ caractères, sans l’en-tête ni les commentaires.",
                    PromptDocument.texteACopier(session.complet).count.formatted()))
        }
        .alert(tr("Image non insérée"), isPresented: Binding(get: { erreurImage != nil },
                                                            set: { if !$0 { erreurImage = nil } })) {
            Button(tr("OK"), role: .cancel) {}
        } message: {
            Text(erreurImage ?? "")
        }
        .sheet(item: $comparaison) { c in
            ComparaisonConflitView(changements: c.changements) { choix in
                comparaison = nil
                switch choix {
                case .lesDeux: Task { await session.garderLesDeux() }
                case .laMienne: Task { await session.garderLaMienne() }
                case .lAutre: session.prendreLAutre()
                case .plusTard: break
                }
            }
        }
        .sheet(isPresented: $promptOuvert) {
            PromptView(corps: texte.vue?.text ?? "", complet: session.complet,
                       limite: PromptDocument.limite(entete: session.entete)) { plage in
                promptOuvert = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { texte.selectionnerPlage(plage) }
            }
        }
        .sheet(isPresented: $statistiques) {
            StatistiquesView(texte: session.complet, url: session.url, selection: texte.texteSelectionne())
        }
        .sheet(isPresented: $historique) {
            HistoriqueVersionsView(url: session.url, actuel: session.complet) { texteVersion in
                historique = false
                revenir(a: texteVersion)
            }
        }
        .confirmationDialog(tr("Revenir au texte de l’ouverture ?"), isPresented: $annulerDepuisOuverture,
                            titleVisibility: .visible) {
            Button(tr("Revenir au texte de l’ouverture"), role: .destructive) { revenir(a: session.texteOuverture) }
            Button(tr("Annuler"), role: .cancel) {}
        } message: {
            Text(tr("Les modifications faites depuis l’ouverture de l’éditeur sont retirées. Le texte actuel reste dans l’historique des versions, et « Annuler » le rétablit."))
        }
        // Inséré une fois la feuille fermée, comme l'écriture par l'IA : le texte reprend la main.
        .sheet(isPresented: $galerieMermaid, onDismiss: {
            if let c = diagrammeChoisi { diagrammeChoisi = nil; texte.insererMarkdown("```mermaid\n\(c)\n```") }
        }) {
            GalerieMermaidView(palette: paletteDiagrammes,
                               contexte: (session.nom) + "\n\n" + texte.passageDuCurseur(),
                               document: session.url) { diagrammeChoisi = $0 }
        }
        .sheet(isPresented: $proprietes) {
            ProprietesView(entete: $session.entete)
        }
        // Le bloc de code, inséré une fois la feuille fermée, le curseur à l'intérieur.
        .sheet(item: $blocAChanger, onDismiss: {
            if let b = blocEnCours, let l = nouveauLangage, l.etiquette != b.etiquette.lowercased() {
                texte.changerLangage(b, en: l.etiquette)
            }
            blocEnCours = nil
            nouveauLangage = nil
        }) { b in
            ChoixLangageView(choisir: { nouveauLangage = $0 }, titre: tr("Langage du bloc"),
                             actuel: b.etiquette.isEmpty ? .texte : LangageCode.de(etiquette: b.etiquette))
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $choixLangage, onDismiss: {
            if let l = langageChoisi { langageChoisi = nil; texte.insererBlocCode(l.etiquette) }
        }) {
            ChoixLangageView { langageChoisi = $0 }
                .presentationDetents([.medium, .large])
        }
        // Inséré une fois la feuille fermée : tant que son champ a le clavier, ses tirets
        // « intelligents » s'appliquent au texte inséré (« | --- | » devenait « | — | »).
        .sheet(isPresented: $ecrireIA, onDismiss: {
            if let md = aInserer {
                aInserer = nil
                let pcc = aInsererPCC
                Task { await session.ecritureIA(pcc: pcc, geste: .ajout) { texte.insererMarkdown(md) } }
            }
            if let c = commandeDite { commandeDite = nil; executerCommande(c) }
        }) {
            EcrireIAView(contexte: { (session.nom) + "\n\n" + texte.passageDuCurseur() },
                         document: session.url, aLaVoix: ecrireIAVoix,
                         aSelection: texte.selection() != nil, diaporama: estDiaporama,
                         commande: { commandeDite = $0 }) { md, pcc in
                aInserer = md
                aInsererPCC = pcc
            }
        }
        .sheet(item: $lienWeb, onDismiss: {
            guard let l = lienChoisi else { return }
            lienChoisi = nil
            Task { await insererLienWeb(l) }
        }) { f in
            InsererLienWebView(pensee: f.pensee) { lienChoisi = $0 }
        }
        .sheet(isPresented: $champFormulaire, onDismiss: {
            guard let l = champChoisi else { return }
            champChoisi = nil
            texte.insererMarkdown(l)
        }) {
            InsererChampView(texteDocument: session.nom + "\n\n" + texte.texteDuDocument(), document: session.url) {
                champChoisi = $0
            }
        }
        .sheet(item: $illustration, onDismiss: {
            guard let (choix, plage) = illustrationChoisie else { return }
            illustrationChoisie = nil
            let marque = session.ajouterImage(choix.adresse)
            Task {
                await session.ecritureIA(pcc: choix.parPCC, geste: .ajout) {
                    texte.insererIllustration(description: choix.description, adresse: marque,
                                              legende: choix.legende, place: choix.place, plage: plage)
                }
            }
        }) { d in
            IllustrerView(texteDocument: d.texte, selection: d.selection, document: session.url) {
                illustrationChoisie = ($0, d.plage)
            }
        }
        .sheet(item: $aDecrire) { img in
            DescriptionImageView(image: img, charger: { await octets(img.adresse) }) { libelle, description in
                Task {
                    await session.ecritureIA(pcc: false, geste: .retouche) {
                        texte.remplacerLibelle(img, par: libelle)
                        if let description { texte.ajouterDescription(img, description) }
                    }
                }
            }
        }
        .modifier(FeuilleEntites(ouverte: $listeEntites, optionRequise: $optionRequise,
                                 texte: { session.complet }) { md in texte.insererMarkdown(md) })
        .modifier(FeuilleRetouche(demande: $retouche, erreur: $erreurRetouche) { d, nouveau in
            // 1.7 : une retouche du modèle est notée au nom d'Apple Intelligence dans les révisions ;
            // couper une diapositive, qui ne passe pas par lui, reste une écriture.
            guard !d.genre.sansModele else {
                if !texte.remplacer(d.plage, attendu: d.texte, par: nouveau, bloc: d.genre.estUnBloc) {
                    erreurRetouche = tr("Le passage a changé pendant la retouche : rien n’est remplacé.")
                }
                return
            }
            Task {
                var remplace = true
                await session.ecritureIA(pcc: false, geste: .retouche) {
                    remplace = texte.remplacer(d.plage, attendu: d.texte, par: nouveau, bloc: d.genre.estUnBloc)
                }
                if !remplace { erreurRetouche = tr("Le passage a changé pendant la retouche : rien n’est remplacé.") }
            }
        })
        .sheet(item: $relecture) { d in
            RelectureView(demande: d) { plage in
                relecture = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { texte.selectionnerPlage(plage) }
            }
        }
        .interactiveDismissDisabled()
    }

    // MARK: La carte des lieux

    /// La carte des villes sélectionnées (`CarteDesLieux`) ; sans sélection, la carte exemple.
    /// 1.7 : le document, enregistré d'abord, recopié dans le dossier des modèles du coffre.
    private func enregistrerCommeModele() async {
        await session.enregistrer()
        let texteComplet = session.apercu.text
        let nom = (session.nom as NSString).deletingPathExtension
        let dossier = tr("Modèles")
        // Client d'un Mac (build 266, Patrick, 8/12/2026 : « Je ne vois pas l'option enregistrer
        // comme modèle ») : c'est le Mac qui le range dans son coffre.
        if ModeCoffre.courant == .client {
            do {
                let n = try await ClientMac.partage.enregistrerCommeModele(texte: texteComplet, nom: nom)
                messageModele = tr("« %@ » est dans le dossier %@ du coffre. Il se propose dans « Nouveau document », sous « Mes modèles ».", n, dossier)
            } catch {
                messageModele = tr("Le Mac n’a pas pu enregistrer le modèle : %@", error.localizedDescription)
            }
            return
        }
        let r = await Task.detached(priority: .userInitiated) { () -> Result<URL, Error> in
            Result { try EditionDocument.enregistrerCommeModele(texte: texteComplet, nom: nom, dossierModeles: dossier) }
        }.value
        switch r {
        case .success(let u):
            VaultStore.partage.refresh()
            messageModele = tr("« %@ » est dans le dossier %@ du coffre. Il se propose dans « Nouveau document », sous « Mes modèles ».",
                               u.deletingPathExtension().lastPathComponent, dossier)
        case .failure(let e):
            messageModele = e.localizedDescription
        }
    }

    /// 1.7 (1 bis) — Enregistre, puis ouvre le diaporama sur la diapositive du curseur.
    private func presenterDepuisLeCurseur() {
        let position = session.positionDansFichier(texte.curseur)
        Task {
            await session.enregistrer()
            guard session.etat != .conflit else { return }
            texte.vue?.resignFirstResponder()
            diaporama = DiaporamaDepuisEditeur(
                document: MarkdownDocument(filename: session.nom, text: session.complet, sourceURL: session.url),
                position: position)
        }
    }

    /// 1.7 (1 bis) — L'éditeur d'une diapositive, sur celle du curseur.
    private func modifierDiapositive() {
        guard let d = texte.diapositiveDuCurseur() else { return }
        texte.vue?.resignFirstResponder()
        diapositiveEnCours = DiapositiveAEditer(plage: d.plage, texte: d.texte)
    }

    /// 1.7 (1 bis) — Le texte suivi, sur tout le document. Dans l'option Analytic (le partage des
    /// idées reprises d'iA Presenter, décidé le 25/11/2026).
    private func ouvrirTexteSuivi() {
        avecOption {
            guard let t = texte.vue?.text else { return }
            texte.vue?.resignFirstResponder()
            texteSuiviOuvert = TexteAEditer(texte: t)
        }
    }

    /// 1.7 (1 bis) — Une mise en page prête, après la diapositive du curseur. La grande image se
    /// choisit ensuite dans Photos.
    private func ajouterDiapositive(_ m: MiseEnPageDiapositive) {
        texte.insererDiapositive(m)
        if m == .grandeImage { choixPhotos = true }
        if m == .carte || m == .diagramme {
            // Une carte ou un diagramme se voit dans l'aperçu : on y suit la diapositive neuve.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { texte.synchro.reprendre() }
        }
    }

    private func carteDesLieux() async {
        guard lieuxEnRecherche == 0 else { return }
        guard let selection = texte.lieuxSelectionnes() else { texte.inserer(.carte); return }
        lieuxEnRecherche = selection.noms.count
        let r = await CarteDesLieux.localiser(selection.noms)
        lieuxEnRecherche = 0
        guard !r.lieux.isEmpty else {
            messageCarte = tr("Aucun de ces lieux n’a été trouvé (il faut le réseau) : %@.",
                              selection.noms.joined(separator: ", "))
            return
        }
        texte.insererCarte(r.lieux, position: selection.position, texte: selection.texte)
        if !r.absents.isEmpty {
            messageCarte = tr("Pas trouvés, absents de la carte : %@.", r.absents.joined(separator: ", "))
        }
    }

    // MARK: Les deux parties

    private var schemaTexte: ColorScheme? { ApparenceEditeur(rawValue: apparence)?.schema }
    private var schemaApercu: ColorScheme? { ApparenceEditeur(rawValue: apparenceApercu)?.schema }

    /// 1.7 — Texte et aperçu côte à côte, l'un en nuit, l'autre en jour : la barre prend la nuit
    /// du texte, et le titre du système, écrit en blanc, filait sur l'aperçu clair où il
    /// disparaissait (« Note de veille — saison d'h… », captures du Duo, 11/12/2026). Le titre
    /// reste alors dans la colonne du texte.
    private var titreDansLeTexte: Bool {
        coteACote && pliHorizontal != true && (schemaTexte ?? schemaAutour) != (schemaApercu ?? schemaAutour)
    }

    /// La place du titre : la colonne du texte, moins l'état d'enregistrement et le sélecteur.
    private var largeurTitre: CGFloat {
        let colonne = disposition(CGSize(width: largeur, height: 100)).texte.width
        let occupe: CGFloat = 44 + (pliHorizontal == false ? (assezLarge ? 150 : 104) : 0) + 72
        return max(60, colonne - occupe)
    }

    private var editeur: some View {
        EditeurTexte(session: session, controleur: texte, theme: theme, echelle: tailleTexte)
            .background(Color(uiColor: theme.palette.fond))
    }

    private var apercu: some View {
        MarkdownWebView(document: session.apercu,
                        tapped: $diagrammeTouche,
                        tappedImage: $imageTouchee,
                        onTitle: { _ in },
                        webController: web,
                        onExternalLink: { _ in },
                        edition: true)
            .background(Color(uiColor: .secondarySystemBackground))
            .onReceive(session.$apercu) { _ in
                // Le nouveau rendu repart de la même place, puis rejoint le texte : ses titres ont
                // pu bouger avec la frappe.
                let controleur = web
                let position = controleur.webView?.scrollView.contentOffset
                controleur.onRendered = { [weak controleur, weak texte] in
                    if let position, let vue = controleur?.webView {
                        vue.scrollView.setContentOffset(position, animated: false)
                    }
                    texte?.synchro.apercuRendu()
                }
            }
    }

    /// 1.7 : le choix du langage d'un bloc existant.
    private func changerLangage(_ b: BlocCodeSource) {
        guard !b.special else { return }
        blocEnCours = b
        blocAChanger = b
    }

    // MARK: La barre

    private var selecteurAffichage: some View {
        // Sur un écran étroit, « côte à côte » n'est pas proposé : le texte ou l'aperçu.
        Picker(tr("Affichage"), selection: Binding(get: { affichage },
                                                   set: { texte.synchro.retenir(); mode = $0 })) {
            // Des icônes : la barre de l'iPhone coupait les mots (« Te… », « Ap… »).
            ForEach(Mode.allCases.filter { assezLarge || $0 != .lesDeux }) { m in
                Image(systemName: m.symbole).accessibilityLabel(m.libelle).tag(m)
            }
        }
        .pickerStyle(.segmented)
        .frame(width: assezLarge ? 150 : 104)
    }

    @ToolbarContentBuilder private var barre: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button(tr("Terminé")) { terminer() }
                .accessibilityIdentifier("editeur.termine")
                .keyboardShortcut(.escape, modifiers: [])
                // ⌘S : « Enregistrer maintenant » est rangé dans le sous-menu Document. Sur Mac et sur
                // iPad, ⌘S et ⌥⌘P sont dans la barre des menus (`menusMac`).
                .background { if !BarreDesMenus.presente {
                    Button { Task { await session.enregistrer() } } label: { EmptyView() }
                        .keyboardShortcut("s", modifiers: .command)
                        .opacity(0).accessibilityHidden(true)
                    // ⌥⌘P, comme Keynote : présenter depuis la diapositive du curseur.
                    Button { if estDiaporama { presenterDepuisLeCurseur() } } label: { EmptyView() }
                        .keyboardShortcut("p", modifiers: [.command, .option])
                        .opacity(0).accessibilityHidden(true)
                } }
        }
        // Au centre, le sélecteur tomberait sur la charnière verticale du Duo : il passe à gauche.
        // Sur Mac, la barre n'affiche pas le centre (`.principal`) : le sélecteur y manquait, et avec
        // lui le choix texte, côte à côte ou aperçu (Patrick, 18/12/2026). Il va à droite, avant ✓.
        #if targetEnvironment(macCatalyst)
        ToolbarItem(placement: .primaryAction) { selecteurAffichage.accessibilityIdentifier("editeur.affichage") }
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItem(placement: .topBarLeading) { etatEnregistrement.accessibilityIdentifier("editeur.etat") }
        #else
        if pliHorizontal == false {
            ToolbarItem(placement: .topBarLeading) { etatEnregistrement.accessibilityIdentifier("editeur.etat") }
            ToolbarItem(placement: .topBarLeading) { selecteurAffichage.accessibilityIdentifier("editeur.affichage") }
        } else {
            ToolbarItem(placement: .principal) { selecteurAffichage.accessibilityIdentifier("editeur.affichage") }
            ToolbarItem(placement: .topBarLeading) { etatEnregistrement.accessibilityIdentifier("editeur.etat") }
        }
        #endif
        if titreDansLeTexte {
            ToolbarItem(placement: .topBarLeading) {
                Text(session.nom)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(width: largeurTitre, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
            }
            .sharedBackgroundVisibility(.hidden)
        }
        ToolbarItemGroup(placement: .primaryAction) {
            if laptopMode {
                Button { documentEnHaut.toggle() } label: {
                    Image.barre(documentEnHaut ? "chevron.left.forwardslash.chevron.right" : "doc.richtext")
                }
                .teinteBarre()
                .accessibilityLabel(documentEnHaut ? tr("Le code en haut") : tr("Le document en haut"))
            }
            if !annulerDansLeMenu {
                Button { texte.vue?.undoManager?.undo() } label: { Image.barre("arrow.uturn.backward") }
                    .teinteBarre()
                    .accessibilityLabel(tr("Annuler"))
                    .accessibilityIdentifier("editeur.annuler")
                Button { texte.vue?.undoManager?.redo() } label: { Image.barre("arrow.uturn.forward") }
                    .teinteBarre()
                    .accessibilityLabel(tr("Rétablir"))
                    .accessibilityIdentifier("editeur.retablir")
            }
            // Quatre sous-menus : à plat, la quinzaine d'entrées ne tenait pas au-dessus du clavier
            // du Duo plié (Patrick, 8/12/2026 : « Le menu est tronqué »). Insérer d'abord.
            Menu {
                if annulerDansLeMenu {
                    ControlGroup {
                        Button { texte.vue?.undoManager?.undo() } label: {
                            Label(tr("Annuler"), systemImage: "arrow.uturn.backward")
                        }
                        Button { texte.vue?.undoManager?.redo() } label: {
                            Label(tr("Rétablir"), systemImage: "arrow.uturn.forward")
                        }
                    }
                }
                // Des libellés d'une ligne : le sous-menu tient au-dessus du clavier du Duo plié.
                Menu {
                    contenuInserer
                } label: {
                    Label(tr("Insérer"), systemImage: "plus.rectangle.on.rectangle")
                }
                // Les trois entrées d'Apple Intelligence en un sous-menu (Patrick, 13/12/2026 : « Lorsqu'on
                // a le clavier : est-il possible d'agrandir le menu ») — sur deux lignes chacune au Duo
                // plié, elles ne laissaient voir que trois entrées au-dessus du clavier.
                if InsertionIA.disponible {
                    Menu {
                        contenuIA
                    } label: {
                        Label("Apple Intelligence", systemImage: "apple.intelligence")
                    }
                }
                if estDiaporama {
                    Menu {
                        contenuDiapositive
                    } label: {
                        Label(tr("Diapositive"), systemImage: "rectangle.on.rectangle")
                    }
                }
                if estPrompt { menuPrompt }
                Menu {
                    contenuDocument
                    Menu {
                        contenuAffichage
                    } label: {
                        Label(tr("Affichage"), systemImage: "textformat.size")
                    }
                } label: {
                    Label(tr("Document"), systemImage: "doc.text")
                }
                if colonneSerree {
                    Divider()
                    Button { terminer() } label: { Label(tr("Fermer"), systemImage: "xmark") }
                }
            } label: {
                Image.barre("ellipsis")
            }
            .teinteBarre()
            .accessibilityLabel(tr("Plus"))
            .accessibilityIdentifier("editeur.plus")
        }
        // Sur le Duo, fermer aussi depuis la colonne, sous le pouce (Patrick, 14/12/2026) : comme
        // « Terminé », le texte enregistré d'abord.
        if appareilPliable && !colonneSerree {
            ToolbarSpacer(.fixed, placement: .primaryAction)
            ToolbarItemGroup(placement: .primaryAction) {
                Button { terminer() } label: { Image.barre("xmark") }
                    .teinteBarre()
                    .accessibilityLabel(tr("Fermer"))
                    .accessibilityIdentifier("editeur.fermer")
            }
        }
    }

    // MARK: Les sous-menus, partagés par le « … » et par la barre des menus du Mac (`MenusMac`)

    /// Le menu Image de la barre de format.
    @ViewBuilder private var contenuImage: some View {
        Button { choixPhotos = true } label: { Label(tr("Photos…"), systemImage: "photo.on.rectangle") }
        Button { choixFichier = true } label: { Label(tr("Fichiers…"), systemImage: "folder") }
        Button { Task { await ouvrirAdresse() } } label: {
            Label(tr("Adresse web…"), systemImage: "globe")
        }
        Button { collerImage() } label: {
            Label(tr("Coller l’image"), systemImage: "doc.on.clipboard")
        }
        Divider()
        Button { illustrer() } label: {
            Label(tr("Illustrer avec Apple Intelligence…"), systemImage: "paintbrush.pointed")
        }
        Button { decrireImage() } label: {
            Label(tr("Décrire l’image…"), systemImage: "text.viewfinder")
        }
    }

    /// Le sous-menu Insérer.
    @ViewBuilder private var contenuInserer: some View {
        Button { galerieMermaid = true } label: {
            Label(tr("Diagramme Mermaid"), systemImage: "flowchart")
        }
        Button { choixLangage = true } label: {
            Label(tr("Bloc de code"), systemImage: "curlybraces")
        }
        // Sur une liste de villes sélectionnée, leur carte ; sans sélection, une carte exemple.
        Button { Task { await carteDesLieux() } } label: {
            Label(tr("Carte"), systemImage: "map")
        }
        // 1.7 : un champ de formulaire (`ChampsFormulaire`), rempli ensuite dans le lecteur.
        Button { champFormulaire = true } label: {
            Label(tr("Champ de formulaire"), systemImage: "character.textbox")
        }
        // 1.7 (Patrick, 13/12/2026) : un lien internet, avec sa vignette et son résumé en option.
        Button { lienWeb = FeuilleLien(pensee: false) } label: {
            Label(tr("Lien internet…"), systemImage: "link.badge.plus")
        }
        // 1.7 (Patrick, 15/12/2026 : « insérer une note dans un document à l'image de ce
        // qu'on fait pour podcast ou autres formats ») : la carte d'une pensée, son
        // post-it en vignette ; la toucher dans le lecteur l'ouvre.
        Button { lienWeb = FeuilleLien(pensee: true) } label: {
            Label(tr("Pensée…"), systemImage: "note.text")
        }
        // 1.7 (Patrick, 13/12/2026 : « il faut ajouter dans le menu : insérer table des
        // matières ») : `[TOC]`, que le lecteur montre en liste des chapitres, cliquables
        // (render.js `poserTableDesMatieres`) ; ailleurs, le marqueur le plus répandu.
        Button { texte.insererMarkdown("[TOC]") } label: {
            Label(tr("Table des matières"), systemImage: "list.bullet.indent")
        }
        // 1.7 (Patrick, 8/12/2026) : les entités du document, au format que md Viewer relit.
        Button {
            Task { if await AchatAnalytic.partage.accesSur() { listeEntites = true } else { optionRequise = true } }
        } label: {
            Label(tr("Liste des entités"), systemImage: "person.text.rectangle")
        }
    }

    /// Le sous-menu Apple Intelligence.
    @ViewBuilder private var contenuIA: some View {
        Menu {
            ForEach(Retouche.menu) { r in
                Button { retoucher(r) } label: { Label(r.libelle, systemImage: r.symbole) }
            }
        } label: {
            Label(tr("Retoucher la sélection"), systemImage: "wand.and.stars")
        }
        // 1.7 (1 ter) : les consignes écrites dans le document, et la relecture.
        Button { executerConsigne() } label: {
            Label(tr("Exécuter la consigne « ia: »"), systemImage: Retouche.consigne.symbole)
        }
        Button { relire() } label: {
            Label(tr("Relire…"), systemImage: "checkmark.bubble")
        }
    }

    /// Le sous-menu Diapositive d'un diaporama.
    @ViewBuilder private var contenuDiapositive: some View {
        Button { presenterDepuisLeCurseur() } label: {
            Label(tr("Présenter depuis cette diapositive"), systemImage: "play.rectangle")
        }
        .disabled(session.etat == .conflit)
        // ⌥⌘P, comme Keynote : sur Mac et sur iPad, le raccourci est ici, dans Insérer › Diapositive.
        .keyboardShortcut(BarreDesMenus.presente ? KeyboardShortcut("p", modifiers: [.command, .option]) : nil)
        Button { modifierDiapositive() } label: {
            Label(tr("Modifier cette diapositive…"), systemImage: "rectangle.and.pencil.and.ellipsis")
        }
        Button { ouvrirTexteSuivi() } label: {
            Label(tr("Texte suivi…"), systemImage: "text.alignleft")
        }
        Button { retoucherDiapositive(.couper) } label: {
            Label(Retouche.couper.libelle, systemImage: Retouche.couper.symbole)
        }
        if InsertionIA.disponible {
            Button { retoucherDiapositive(.notesProposees) } label: {
                Label(Retouche.notesProposees.libelle, systemImage: Retouche.notesProposees.symbole)
            }
            Button { retoucher(.enDiapositive) } label: {
                Label(Retouche.enDiapositive.libelle, systemImage: Retouche.enDiapositive.symbole)
            }
        }
        Menu {
            ForEach(MiseEnPageDiapositive.allCases) { m in
                Button { ajouterDiapositive(m) } label: { Label(m.libelle, systemImage: m.symbole) }
            }
        } label: {
            Label(tr("Nouvelle diapositive"), systemImage: "rectangle.badge.plus")
        }
    }

    /// Le sous-menu Document, sans son Affichage.
    @ViewBuilder private var contenuDocument: some View {
        Button { proprietes = true } label: { Label(tr("Propriétés…"), systemImage: "list.bullet.rectangle") }
        Button { Task { await session.enregistrer() } } label: {
            Label(tr("Enregistrer maintenant"), systemImage: "square.and.arrow.down")
        }
        Button { historique = true } label: {
            Label(tr("Historique des versions…"), systemImage: "clock.arrow.circlepath")
        }
        Button { statistiques = true } label: {
            Label(tr("Statistiques"), systemImage: "chart.bar.doc.horizontal")
        }
        // 1.7 : un document devient un prompt (`type: prompt` dans son en-tête), ou ne l'est plus.
        Toggle(isOn: Binding(get: { estPrompt }, set: { oui in
            session.entete = EnteteYAML.avec(session.entete, cle: "type", valeur: oui ? "prompt" : nil)
        })) {
            Label(tr("Document prompt"), systemImage: "text.bubble")
        }
        Button { annulerDepuisOuverture = true } label: {
            Label(tr("Annuler les modifications depuis l’ouverture…"), systemImage: "arrow.uturn.backward.circle")
        }
        .disabled(!session.modifieDepuisOuverture)
        // 1.7 : les modèles (TACHES-1.7.md point 2) — ce document devient un modèle du coffre.
        // Client d'un Mac (build 266) : le modèle va dans le coffre du Mac.
        if VaultStore.partage.folderName != nil || ModeCoffre.courant == .client {
            Button { avecOption { Task { await enregistrerCommeModele() } } } label: {
                Label(tr("Enregistrer comme modèle"), systemImage: "doc.badge.gearshape")
            }
        }
        // « Affichage » dans « Document » : au Duo plié, le menu n'a que trois ou quatre lignes
        // au-dessus du clavier (Patrick, 13/12/2026 : « agrandir le menu »).
    }

    /// Thèmes, jour ou nuit, tailles : le sous-menu Affichage de Document.
    @ViewBuilder private var contenuAffichage: some View {
        Picker(selection: $themeEditeur) {
            ForEach(ThemeEditeur.allCases) { Text($0.nom).tag($0.rawValue) }
        } label: {
            Label(tr("Thème du texte"), systemImage: "paintpalette")
        }
        .pickerStyle(.menu)
        Picker(selection: $apparence) {
            ForEach(ApparenceEditeur.allCases) { Label($0.nom, systemImage: $0.symbole).tag($0.rawValue) }
        } label: {
            Label(tr("Jour ou nuit du texte"), systemImage: "moon")
        }
        .pickerStyle(.menu)
        // Le thème de lecture de l'app : le changer ici le change aussi dans le lecteur.
        Picker(selection: $readerTheme) {
            ForEach(ReaderTheme.allCases) { Text($0.nom).tag($0.rawValue) }
        } label: {
            Label(tr("Thème de l’aperçu"), systemImage: "eye")
        }
        .pickerStyle(.menu)
        Picker(selection: $apparenceApercu) {
            ForEach(ApparenceEditeur.allCases) { Label($0.nom, systemImage: $0.symbole).tag($0.rawValue) }
        } label: {
            Label(tr("Jour ou nuit de l’aperçu"), systemImage: "moon")
        }
        .pickerStyle(.menu)
        // 1.7 (Patrick, 18/12/2026) : la taille du texte, côté code et côté document.
        // L'aperçu partage la sienne avec le lecteur (son bouton Aa).
        Picker(selection: TailleEditeur.cran($tailleTexte)) {
            ForEach(TailleEditeur.crans, id: \.self) { Text(TailleEditeur.nom($0)).tag($0) }
        } label: {
            Label(tr("Taille du texte"), systemImage: "textformat.size")
        }
        .pickerStyle(.menu)
        Picker(selection: TailleEditeur.cran($fontScale)) {
            ForEach(TailleEditeur.crans, id: \.self) { Text(TailleEditeur.nom($0)).tag($0) }
        } label: {
            Label(tr("Taille de l’aperçu"), systemImage: "textformat.size")
        }
        .pickerStyle(.menu)
        // 1.7 : les couleurs des diagrammes de ce document, gardées dans son en-tête.
        Picker(selection: paletteDiagrammes) {
            ForEach(PaletteDiagrammes.allCases) { Text($0.nom).tag($0) }
        } label: {
            Label(tr("Couleurs des diagrammes"), systemImage: "chart.pie")
        }
        .pickerStyle(.menu)
        if laptopMode {
            Toggle(isOn: $sonClavier) {
                Label(tr("Son du clavier"), systemImage: "speaker.wave.2")
            }
        }
    }

    /// Enregistré, modifié, en cours, ou l'erreur — un toucher réessaie.
    @ViewBuilder private var etatEnregistrement: some View {
        switch session.etat {
        case .aJour:
            Label(tr("Enregistré"), systemImage: "checkmark.circle")
                .labelStyle(.iconOnly).foregroundStyle(.secondary)
                .accessibilityLabel(tr("Enregistré"))
        case .modifie:
            Label(tr("Modifié"), systemImage: "pencil.circle")
                .labelStyle(.iconOnly).foregroundStyle(.secondary)
                .accessibilityLabel(tr("Modifié"))
        case .conflit:
            Button { alerteConflit = true } label: {
                Label(tr("Ce document a changé ailleurs"), systemImage: "exclamationmark.triangle.fill")
                    .labelStyle(.iconOnly).foregroundStyle(.orange)
            }
            .accessibilityLabel(tr("Ce document a changé ailleurs"))
        case .enregistrement:
            ProgressView().controlSize(.small)
        case .erreur(let message):
            Button { Task { await session.enregistrer() } } label: {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .labelStyle(.iconOnly).foregroundStyle(.red)
            }
            .accessibilityLabel(tr("Non enregistré : %@", message))
        }
    }

    /// Les gestes du Markdown, sous le texte — au-dessus du clavier quand il est là.
    private var barreFormat: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                Menu {
                    ForEach(1...4, id: \.self) { n in
                        Button(tr("Titre %d", n)) { texte.appliquer(.titre(n)) }
                    }
                } label: {
                    Image(systemName: "number").frame(width: 36, height: 32)
                }
                .accessibilityLabel(tr("Titre"))
                bouton(.gras, "bold", tr("Gras"), raccourci: "b")
                bouton(.italique, "italic", tr("Italique"), raccourci: "i")
                bouton(.barre, "strikethrough", tr("Barré"))
                bouton(.code, "chevron.left.forwardslash.chevron.right", tr("Code"))
                Divider().frame(height: 22)
                bouton(.liste, "list.bullet", tr("Liste"))
                bouton(.listeNumerotee, "list.number", tr("Liste numérotée"))
                bouton(.tache, "checklist", tr("Liste de tâches"))
                bouton(.citation, "text.quote", tr("Citation"))
                Divider().frame(height: 22)
                bouton(.lien, "link", tr("Lien"), raccourci: "k")
                Menu {
                    contenuImage
                } label: {
                    Image(systemName: "photo").frame(width: 36, height: 32)
                }
                .accessibilityLabel(tr("Image"))
                // La carte et le diagramme aussi dans la barre : au-dessus du clavier, le menu « … »
                // du Duo plié n'a pas la place (Patrick, 8/12/2026 : « Le menu est tronqué »).
                // Sur une liste de villes sélectionnée, leur carte ; sans sélection, une carte exemple.
                Button { Task { await carteDesLieux() } } label: {
                    Image(systemName: "map").frame(width: 36, height: 32)
                }
                .accessibilityLabel(tr("Insérer une carte"))
                .help(tr("Insérer une carte"))
                bouton(.tableau, "tablecells", tr("Tableau"))
                Button { champFormulaire = true } label: {
                    Image(systemName: "character.textbox").frame(width: 36, height: 32)
                }
                .accessibilityLabel(tr("Champ de formulaire"))
                .help(tr("Champ de formulaire"))
                // 1.7 : le curseur dans un bloc de code, le bouton montre son langage et le change.
                Button {
                    if let b = texte.blocCodeCourant { changerLangage(b) } else { choixLangage = true }
                } label: {
                    Group {
                        if let b = texte.blocCodeCourant {
                            BadgeLangage(langage: b.langage, taille: 24)
                        } else {
                            Image(systemName: "curlybraces")
                        }
                    }
                    .frame(width: 36, height: 32)
                }
                .accessibilityLabel(texte.blocCodeCourant.map { tr("Langage du bloc : %@", $0.etiquette.isEmpty ? tr("Sans langage") : $0.langage.nom) } ?? tr("Bloc de code"))
                .help(texte.blocCodeCourant == nil ? tr("Bloc de code") : tr("Langage du bloc"))
                Button { galerieMermaid = true } label: {
                    Image(systemName: "flowchart").frame(width: 36, height: 32)
                }
                .accessibilityLabel(tr("Insérer un diagramme Mermaid"))
                .help(tr("Insérer un diagramme Mermaid"))
                bouton(.separateur, "minus", tr("Séparateur"))
                Divider().frame(height: 22)
                Button { avecOption { ecrireIAVoix = false; ecrireIA = true } } label: {
                    Image(systemName: "apple.intelligence").frame(width: 36, height: 32)
                }
                .accessibilityLabel(tr("Écrire avec Apple Intelligence…"))
                // Une app ne peut pas ouvrir Siri : le micro écoute la demande, sur l'appareil, puis
                // la rédige et l'insère comme « Insère dans md Viewer ».
                Button { avecOption { ecrireIAVoix = true; ecrireIA = true } } label: {
                    Image(systemName: "mic").frame(width: 36, height: 32)
                }
                .accessibilityLabel(tr("Dicter une insertion…"))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private func bouton(_ f: ControleurTexte.Format, _ symbole: String, _ libelle: String,
                        raccourci: KeyEquivalent? = nil) -> some View {
        // Sur Mac et sur iPad, ⌘B, ⌘I et ⌘K sont dans le menu Format (`menusMac`).
        let touche = BarreDesMenus.presente ? nil : raccourci
        let b = Button { texte.appliquer(f) } label: {
            Image(systemName: symbole).frame(width: 36, height: 32)
        }
        .accessibilityLabel(libelle)
        .help(libelle)
        return Group {
            if let touche { b.keyboardShortcut(touche, modifiers: .command) } else { b }
        }
    }

    /// Ce qui distingue l'autre version de la mienne : ses paragraphes à elle, et les miens.
    private func comparer() {
        guard let autre = session.autre else { return }
        let mienne = session.complet
        Task {
            let c = await Task.detached(priority: .userInitiated) {
                VersionsLues.comparer(ancien: mienne, nouveau: autre, depuis: Date())
            }.value
            comparaison = ComparaisonConflit(changements: c)
        }
    }

    // MARK: Les images

    private func chargerPhoto(_ p: PhotosPickerItem) async {
        guard let octets = try? await p.loadTransferable(type: Data.self) else {
            erreurImage = tr("Cette photo n’a pas pu être lue."); return
        }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd-HHmmss"
        imageChoisie = ImageChoisie(octets: octets, type: p.supportedContentTypes.first,
                                    nom: "photo-" + f.string(from: Date()))
    }

    private func chargerFichier(_ u: URL) async {
        let octets: Data? = await Task.detached(priority: .userInitiated) {
            let ouvert = u.startAccessingSecurityScopedResource()
            defer { if ouvert { u.stopAccessingSecurityScopedResource() } }
            var lu: Data?
            NSFileCoordinator().coordinate(readingItemAt: u, options: [], error: nil) { c in lu = try? Data(contentsOf: c) }
            return lu
        }.value
        guard let octets else { erreurImage = tr("Ce fichier n’a pas pu être lu."); return }
        imageChoisie = ImageChoisie(octets: octets, type: UTType(filenameExtension: u.pathExtension.lowercased()),
                                    nom: u.deletingPathExtension().lastPathComponent, fichier: u)
    }

    /// Un lien : le fichier du coffre tel quel, sinon une copie dans `images/` à côté du document.
    private func lier(_ img: ImageChoisie) async {
        let dossier = session.url.deletingLastPathComponent()
        if let f = img.fichier, session.dansLeCoffre(f) {
            texte.insererImage(legende: img.legende, adresse: ImageChoisie.cheminRelatif(de: f, depuis: dossier))
            return
        }
        let document = session.url
        let racine = VaultStore.partage.resolveFolder()
        let resultat: Result<String, Error>? = await Task.detached(priority: .userInitiated) {
            guard let p = img.preparer(integree: false) else { return nil }
            return Result { try ImageChoisie.copier(p.octets, nom: img.nom, ext: p.ext, aCoteDe: document, racine: racine) }
        }.value
        switch resultat {
        case .success(let chemin)?: texte.insererImage(legende: img.legende, adresse: chemin)
        case .failure(let e)?: erreurImage = e.localizedDescription
        case nil: erreurImage = tr("Ce fichier n’est pas une image lisible.")
        }
    }

    /// Intégrée : l'image en `data:` dans le fichier, repliée dans le texte en « ⟦image N⟧ ».
    private func integrer(_ img: ImageChoisie) async {
        let adresse = await Task.detached(priority: .userInitiated) { img.adresseData() }.value
        guard let adresse else { erreurImage = tr("Ce fichier n’est pas une image lisible."); return }
        texte.insererImage(legende: img.legende, adresse: session.ajouterImage(adresse))
    }

    /// 1.7 — Un fichier collé ou déposé : un lien vers lui s'il est dans le coffre, sinon vers sa
    /// copie dans `fichiers/` à côté du document. Un document hors du coffre ne peut pas en recevoir
    /// (son dossier n'est pas à nous).
    private func recevoirFichier(_ f: FichierDepot?) {
        guard let f else { erreurFichier = tr("Ce fichier n’a pas pu être lu."); return }
        let dossier = session.url.deletingLastPathComponent()
        if session.dansLeCoffre, let o = f.original, session.dansLeCoffre(o) {
            f.oublierCopie()
            texte.insererLien(titre: f.nom, adresse: ImageChoisie.cheminRelatif(de: o, depuis: dossier))
            return
        }
        guard session.dansLeCoffre else {
            f.oublierCopie()
            erreurFichier = tr("Ce document est hors du coffre : un fichier ne peut pas y être lié. Déposez-le dans un document du coffre.")
            return
        }
        let document = session.url
        let racine = VaultStore.partage.resolveFolder()
        Task {
            let resultat = await Task.detached(priority: .userInitiated) {
                defer { f.oublierCopie() }
                return Result { try ImageChoisie.copierFichier(f.copie, nom: f.nom, ext: f.ext, aCoteDe: document, racine: racine) }
            }.value
            switch resultat {
            case .success(let chemin): texte.insererLien(titre: f.nom, adresse: chemin)
            case .failure(let e): erreurFichier = e.localizedDescription
            }
        }
    }

    /// Une image collée, déposée ou prise au presse-papiers : le choix « lien ou intégrée » ;
    /// s'il est déjà ouvert, elle attend son tour.
    private func recevoir(_ img: ImageChoisie) {
        if imageChoisie == nil { imageChoisie = img } else { imagesEnAttente.append(img) }
    }

    private func collerImage() {
        let p = UIPasteboard.general.itemProviders.first { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }
        guard let p else { erreurImage = tr("Le presse-papiers ne contient pas d’image."); return }
        ImageRecue.charger(p) { img in MainActor.assumeIsolated { recevoir(img) } }
    }

    /// La sélection, retouchée par le modèle de l'appareil ; la proposition s'affiche avant / après.
    private func retoucher(_ r: Retouche) {
        guard let sel = texte.selection() else {
            erreurRetouche = tr("Sélectionnez d’abord le passage à retoucher.")
            return
        }
        retoucher(r, plage: sel.0, passage: sel.1)
    }

    private func retoucher(_ r: Retouche, plage: NSRange, passage: String, instruction: String? = nil, pcc: Bool = false) {
        guard !passage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            erreurRetouche = tr("Sélectionnez d’abord le passage à retoucher.")
            return
        }
        guard !passage.contains("⟦image") else {
            erreurRetouche = tr("La sélection contient une image : sélectionnez seulement du texte.")
            return
        }
        guard passage.count <= (pcc ? InsertionIA.longueurMaxPCC : InsertionIA.longueurMaxRetouche) else {
            erreurRetouche = InsertionIA.Erreur.tropLong.errorDescription
            return
        }
        let tout = texte.vue?.text ?? ""
        let bloc = r == .enFormule && FormuleIA.estUnParagraphe(plage, dans: tout)
        let niveau = TitreIA.niveau(a: plage.location, dans: tout)
        let bords = DiapositiveIA.bords(plage, dans: tout)
        Task {
            if await AchatAnalytic.partage.accesSur() {
                retouche = DemandeRetouche(plage: plage, texte: passage, genre: r, bloc: bloc, niveauTitre: niveau,
                                           sepAvant: bords.avant, sepApres: bords.apres, instruction: instruction, pcc: pcc)
            } else {
                optionRequise = true
            }
        }
    }

    /// 1.7 (1 quinquies) — Une phrase dite (ou tapée) dans « Écrire avec Apple Intelligence » qui
    /// n'est pas une insertion : une commande sur le passage qu'elle nomme, sinon sur la sélection,
    /// sinon sur le paragraphe du curseur. La proposition s'affiche comme toute retouche.
    private func executerCommande(_ phrase: String) {
        guard let tv = texte.vue else { return }
        let tout = tv.text ?? ""
        let sel = tv.selectedRange
        let nommee = CommandeVocale.cible(phrase)
        func passage(_ c: CommandeVocale.Cible) -> (NSRange, String) {
            let r = CommandeVocale.plage(c, selection: sel, dans: tout)
            return (r, (tout as NSString).substring(with: r))
        }
        Logger(subsystem: "ch.ok-ia.markdownviewer", category: "voix")
            .info("OKIA_VOIX \(String(describing: CommandeVocale.action(phrase, selection: sel.length > 0, diaporama: estDiaporama)), privacy: .public)")
        switch CommandeVocale.action(phrase, selection: sel.length > 0, diaporama: estDiaporama) {
        case .inserer:
            return
        case .deplacer(let debut):
            guard let nouveau = CommandeVocale.deplacer(curseur: sel.location, debut: debut, dans: tout) else {
                erreurRetouche = debut ? tr("Cette diapositive est déjà la première.") : tr("Cette diapositive est déjà la dernière.")
                return
            }
            _ = texte.remplacerTout(attendu: tout, par: nouveau)
        case .nouvelleDiapositive:
            let d = MiseEnPageDiapositive.plageDiapositive(dans: tout, curseur: sel.location)
            let contexte = session.nom + "\n\n" + (tout as NSString).substring(with: d)
            retouche = DemandeRetouche(plage: NSRange(location: NSMaxRange(d), length: 0), texte: "",
                                       genre: .nouvelleDiapositive, instruction: phrase, contexte: contexte)
        case .retouche(let brut):
            guard let r = Retouche(rawValue: brut) else { return }
            if r == .notesProposees || r == .couper { retoucherDiapositive(r); return }
            let (plage, texteVise) = passage(nommee ?? .selection)
            retoucher(r, plage: plage, passage: texteVise)
        case .libre:
            let (plage, texteVise) = passage(nommee ?? .selection)
            retoucher(.libre, plage: plage, passage: texteVise, instruction: phrase)
        }
    }

    /// 1.7 (1 ter) — La diapositive du curseur, retouchée : ses notes proposées, ou coupée en deux
    /// (par le code : pour tous).
    private func retoucherDiapositive(_ r: Retouche) {
        guard let d = texte.diapositiveDuCurseur(), !d.texte.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let demande = DemandeRetouche(plage: d.plage, texte: d.texte, genre: r)
        if r.sansModele { retouche = demande } else { avecOption { retouche = demande } }
    }

    // MARK: Le document prompt

    /// 1.7 — Le menu Prompt : vérifier et copier (pour tous), insérer une balise, un exemple ou une
    /// variable (pour tous), et les retouches propres aux prompts (option Analytic).
    private var menuPrompt: some View {
        Menu {
            Button { promptOuvert = true } label: {
                Label(tr("Vérifier et copier…"), systemImage: "checkmark.seal")
            }
            Button { copierPrompt() } label: {
                Label(tr("Copier le prompt"), systemImage: "doc.on.doc")
            }
            Menu {
                Button { insererDansPrompt(.donnees) } label: {
                    Label(tr("Balise de données"), systemImage: "chevron.left.forwardslash.chevron.right")
                }
                Button { insererDansPrompt(.exemple) } label: {
                    Label(tr("Exemple"), systemImage: "text.badge.star")
                }
                Button { insererDansPrompt(.variable) } label: {
                    Label(tr("Variable"), systemImage: "curlybraces.square")
                }
            } label: {
                Label(tr("Insérer"), systemImage: "plus.rectangle.on.rectangle")
            }
            if InsertionIA.disponible || OptionPCC.disponible {
                Section {
                    ForEach(Retouche.prompt) { r in
                        Button { retoucherPrompt(r) } label: { Label(r.libelle, systemImage: r.symbole) }
                    }
                    // Private Cloud Compute pour ces retouches, l'option du document (la même que
                    // celle d'« Écrire avec Apple Intelligence ») : éteinte par défaut.
                    if OptionPCC.disponible {
                        Toggle(isOn: Binding(get: { pccPrompt },
                                             set: { pccPrompt = $0; OptionPCC.regler($0, pour: session.url) })) {
                            Label(tr("Private Cloud Compute"), systemImage: "cloud")
                        }
                    }
                }
            }
        } label: {
            Label(tr("Prompt"), systemImage: "text.bubble")
        }
    }

    private enum AjoutPrompt { case donnees, exemple, variable }

    private func insererDansPrompt(_ a: AjoutPrompt) {
        switch a {
        case .donnees:
            let b = tr("document")
            texte.insererMarkdown("<\(b)>\n{{\(b)}}\n</\(b)>")
        case .exemple:
            let b = tr("exemple")
            texte.insererMarkdown("<\(b)>\n\n</\(b)>")
        case .variable:
            let nom = tr("nom")
            texte.insererEnLigne("{{\(nom)}}", aSelectionner: nom)
        }
    }

    /// Le prompt copié tel quel ; s'il a des variables, la feuille les demande d'abord.
    private func copierPrompt() {
        let complet = session.complet
        if PromptDocument.variables(complet).isEmpty {
            UIPasteboard.general.string = PromptDocument.texteACopier(complet)
            promptCopie = true
        } else {
            promptOuvert = true
        }
    }

    /// Les retouches du prompt. Sans sélection, « Version mini » prend tout le prompt (s'il tient
    /// dans la fenêtre du modèle de l'appareil) et « Proposer des exemples » le lit en entier, pour
    /// écrire à la fin de la rubrique « Exemples » (sinon au curseur, ou à la fin).
    private func retoucherPrompt(_ r: Retouche) {
        guard let tv = texte.vue else { return }
        let tout = tv.text ?? ""
        if r == .exemples {
            // Sans rubrique « Exemples » : au curseur si l'on écrit, sinon à la fin (le curseur d'un
            // éditeur qui n'a pas encore le clavier est au début, avant le titre).
            let ou = PromptDocument.finDeRubrique("Exemples", dans: tout)
                ?? (tv.isFirstResponder ? tv.selectedRange.location : (tout as NSString).length)
            let contexte = PromptDocument.texteACopier(tout)
            // Le bloc d'exemple vide du modèle est remplacé ; sinon les exemples s'ajoutent.
            let plage = PromptDocument.exempleVide(dans: tout) ?? NSRange(location: ou, length: 0)
            let attendu = (tout as NSString).substring(with: plage)
            avecOption {
                retouche = DemandeRetouche(plage: plage, texte: attendu, genre: .exemples, contexte: contexte, pcc: pccPrompt)
            }
            return
        }
        // La longueur visée par « Version mini » : ce que le passage doit perdre pour que tout le
        // prompt tienne dans sa limite (au plus les deux tiers), sinon la moitié.
        func cible(_ passage: String) -> String {
            let n = passage.count
            guard let limite = PromptDocument.limite(entete: session.entete) else { return String(max(80, n / 2)) }
            let total = PromptDocument.texteACopier(session.complet).count
            let visee = total > limite ? n - (total - limite) : n / 2
            return String(max(n / 3, min(n, visee)))
        }
        if let sel = texte.selection() {
            retoucher(r, plage: sel.0, passage: sel.1, instruction: r == .versionMini ? cible(sel.1) : nil, pcc: pccPrompt)
        } else if r == .versionMini {
            retoucher(r, plage: NSRange(location: 0, length: (tout as NSString).length), passage: tout, instruction: cible(tout), pcc: pccPrompt)
        } else {
            erreurRetouche = tr("Sélectionnez d’abord le passage à retoucher.")
        }
    }

    /// 1.7 (1 ter) — La consigne `<!-- ia: … -->` du curseur (sinon la suivante, sinon la première),
    /// rédigée d'après sa section ; acceptée, le texte prend la place du commentaire.
    private func executerConsigne() {
        guard let tv = texte.vue,
              let c = ConsignesIA.trouver(dans: tv.text, curseur: tv.selectedRange.location) else {
            erreurRetouche = tr("Aucune consigne dans le document. Écrivez par exemple : <!-- ia: résumer la section en trois phrases -->")
            return
        }
        let brut = (tv.text as NSString).substring(with: c.plage)
        avecOption { retouche = DemandeRetouche(plage: c.plage, texte: brut, genre: .consigne, consigne: c) }
    }

    /// 1.7 (1 ter) — La relecture : de la sélection, sinon de tout le document.
    private func relire() {
        guard let tv = texte.vue else { return }
        let sel = texte.selection()
        let t = sel?.1 ?? tv.text ?? ""
        let decalage = sel?.0.location ?? 0
        // Pour le modèle (les incohérences) : la sélection, sinon la section du curseur.
        let pourModele = sel?.1 ?? ConsignesIA.section(de: tv.selectedRange, dans: tv.text)
        avecOption { relecture = DemandeRelecture(texte: t, decalage: decalage, pourModele: pourModele) }
    }

    /// L'image de la ligne du curseur : son contenu, et un libellé proposé.
    private func decrireImage() {
        guard let img = texte.imageSousLeCurseur() else {
            erreurImage = tr("Placez le curseur sur la ligne d’une image, puis recommencez.")
            return
        }
        avecOption { aDecrire = img }
    }

    /// 1.7 — « Illustrer avec Apple Intelligence… » (option Analytic) : le document entier, ou la
    /// sélection s'il y en a une.
    private func illustrer() {
        avecOption {
            guard InsertionIA.disponible || OptionPCC.disponible else {
                erreurRetouche = InsertionIA.Erreur.indisponible.errorDescription
                return
            }
            let sel = texte.selection()
            illustration = DemandeIllustration(texte: session.nom + "\n\n" + texte.texteDuDocument(),
                                               selection: sel?.1 ?? "", plage: sel?.0)
        }
    }

    /// 1.7 : l'écriture par l'IA et les modèles font partie de l'option Analytic (Patrick,
    /// 8/12/2026 : « Écriture par ia et modèle dans option »). Sans elle, l'alerte de l'option.
    private func avecOption(_ action: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            if await AchatAnalytic.partage.accesSur() { action() } else { optionRequise = true }
        }
    }

    /// Les octets d'une image du document, d'où qu'elle vienne : repliée, `data:`, web, fichier.
    private func octets(_ adresse: String) async -> Data? {
        var a = adresse
        if a.hasPrefix("⟦"), let d = session.adresseImage(a) { a = d }
        let bas = a.lowercased()
        if bas.hasPrefix("data:") {
            guard let virgule = a.firstIndex(of: ","), a[..<virgule].lowercased().contains(";base64") else { return nil }
            return Data(base64Encoded: String(a[a.index(after: virgule)...]), options: .ignoreUnknownCharacters)
        }
        if bas.hasPrefix("http://") || bas.hasPrefix("https://") {
            guard let u = URL(string: a) else { return nil }
            return try? await URLSession.shared.data(from: u).0
        }
        let source = session.url
        let racine = VaultStore.partage.resolveFolder()
        return await Task.detached(priority: .userInitiated) { ImagesLocales.octets(a, source: source, racine: racine) }.value
    }

    /// 1.7 — Le lien internet choisi : sans vignette, résumé ni favicon, un lien dans la ligne ; sinon une carte
    /// de lien (`LienWeb.markdown`). Dans un document du coffre, la vignette est copiée à côté du
    /// document (réduite) : la carte garde son image même si le site la retire.
    private func insererLienWeb(_ l: LienWebChoisi) async {
        guard l.vignette != nil || l.resume != nil || l.icone != nil || l.audio != nil else {
            texte.insererLien(titre: l.titre, adresse: LienWeb.adresse(l.adresse.absoluteString))
            return
        }
        var vignette = l.vignette?.absoluteString
        if let v = l.vignette, session.dansLeCoffre, let octets = try? await URLSession.shared.data(from: v).0 {
            let document = session.url
            let racine = VaultStore.partage.resolveFolder()
            // Un document du coffre (1.7) : la vignette porte son titre, pas « coffre ».
            let nom = tr("vignette") + " " + (LienWeb.estLienCoffre(l.adresse) ? l.titre : LienWeb.site(nil, adresse: l.adresse))
            let chemin = await Task.detached(priority: .userInitiated) { () -> String? in
                guard let jpeg = LienWeb.reduire(octets) else { return nil }
                return try? ImageChoisie.copier(jpeg, nom: nom, ext: "jpg", aCoteDe: document, racine: racine)
            }.value
            if let chemin { vignette = chemin }
        } else if let v = l.vignette, v.isFileURL {
            // 1.7 — La vignette d'un document du coffre est un fichier temporaire de cet appareil.
            // Hors du coffre d'ici (un appareil relié au Mac : le document ouvert est une copie ;
            // ou un document hors du coffre), elle entre dans le document, intégrée : sinon la
            // carte pointait vers ce fichier, que les autres appareils ne voient pas et que le
            // système efface (Patrick, 14/12/2026 : « Image introuvable » sur l'iPad).
            let adresse = await Task.detached(priority: .userInitiated) { () -> String? in
                defer { try? FileManager.default.removeItem(at: v) }
                guard let octets = try? Data(contentsOf: v), let jpeg = LienWeb.reduire(octets) else { return nil }
                return "data:image/jpeg;base64," + jpeg.base64EncodedString()
            }.value
            vignette = adresse.map { session.ajouterImage($0) }
        }
        // L'icône du site, seulement si elle se télécharge (un `/favicon.ico` deviné peut manquer) :
        // copiée à côté d'un document du coffre (64 points, en PNG) ; ailleurs, par son adresse.
        var icone: String?
        if let i = l.icone, let (octets, reponse) = try? await URLSession.shared.data(from: i),
           (reponse as? HTTPURLResponse).map({ $0.statusCode < 400 }) ?? true,
           let png = LienWeb.reduire(octets, cote: 64, png: true) {
            icone = i.absoluteString
            if session.dansLeCoffre {
                let document = session.url
                let racine = VaultStore.partage.resolveFolder()
                let nom = "favicon " + LienWeb.site(nil, adresse: l.adresse)
                let chemin = await Task.detached(priority: .userInitiated) {
                    try? ImageChoisie.copier(png, nom: nom, ext: "png", aCoteDe: document, racine: racine)
                }.value
                if let chemin { icone = chemin }
            }
        }
        texte.insererMarkdown(LienWeb.markdown(l, vignette: vignette, icone: icone))
    }

    private func ouvrirAdresse() async {
        adresseImage = "https://"
        demandeAdresse = true
    }

    private var adresseWeb: URL? {
        let t = adresseImage.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let u = URL(string: t), let s = u.scheme?.lowercased(), ["http", "https"].contains(s), u.host != nil else { return nil }
        return u
    }

    private func lierAdresse() {
        guard let u = adresseWeb else { erreurImage = tr("Cette adresse n’est pas une adresse web."); return }
        let nom = u.deletingPathExtension().lastPathComponent
        let img = ImageChoisie(octets: Data(), type: nil, nom: nom.isEmpty || nom == "/" ? tr("image") : nom, adresseWeb: u)
        texte.insererImage(legende: img.legende, adresse: u.absoluteString)
    }

    private func integrerAdresse() async {
        guard let u = adresseWeb else { erreurImage = tr("Cette adresse n’est pas une adresse web."); return }
        do {
            let (octets, reponse) = try await URLSession.shared.data(from: u)
            let type = reponse.mimeType.flatMap { UTType(mimeType: $0) } ?? UTType(filenameExtension: u.pathExtension.lowercased())
            let nom = u.deletingPathExtension().lastPathComponent
            await integrer(ImageChoisie(octets: octets, type: type, nom: nom.isEmpty || nom == "/" ? tr("image") : nom, adresseWeb: u))
        } catch {
            erreurImage = error.localizedDescription
        }
    }

    /// Revenir à une version : le texte actuel va dans l'historique, puis la version prend sa place.
    private func revenir(a texteVersion: String) {
        let corps = session.preparerRetour(texteVersion)
        texte.toutRemplacer(par: corps)
        Task { await session.enregistrer() }
    }

    private func terminer() {
        Task {
            // 1.7 : l'en-tête resté « Sans titre » prend le premier titre `#` du texte.
            if let e = session.entete,
               let nouvel = EditionDocument.enteteAvecTitre(e, corps: session.corps, defaut: tr("Sans titre")) {
                session.entete = nouvel
            }
            await session.enregistrer()
            guard session.etat != .conflit else { alerteConflit = true; return }
            // 1.7 : un « Sans titre » prend le nom de son titre (`EditionDocument.renommerSelonTitre`).
            // La copie d'un document du Mac relié : c'est le Mac qui renomme son fichier.
            var url = session.url
            if ClientMac.idDuCache(url) != nil, session.etat == .aJour {
                let avant = url
                if let nouvelle = await ClientMac.partage.renommerSelonTitre(fichier: avant, texte: session.complet) {
                    url = nouvelle
                    if RecentFilesStore.partage.contient(url: avant) {
                        RecentFilesStore.partage.retirer(url: avant)
                        RecentFilesStore.partage.add(url: nouvelle)
                    }
                }
            } else if session.etat == .aJour {
                let texteComplet = session.complet, avant = url, defaut = tr("Sans titre")
                if let nouvelle = await Task.detached(priority: .userInitiated, operation: {
                    EditionDocument.renommerSelonTitre(avant, texte: texteComplet, defaut: defaut)
                }).value {
                    url = nouvelle
                    // Les récents de l'accueil gardent le nom et l'adresse : le nouveau remplace l'ancien.
                    RecentFilesStore.partage.retirer(url: avant)
                    RecentFilesStore.partage.add(url: nouvelle)
                    VaultStore.partage.refresh()
                }
            }
            var d = MarkdownDocument(filename: url.lastPathComponent, text: session.complet, sourceURL: url)
            d.integrees = document.integrees
            // 1.7 : nommé par ses champs (`filename_from`), le fichier a aussi pris ce nom pour titre :
            // le lecteur relit le fichier renommé.
            if url != session.url, let relu = try? MarkdownLoader.load(from: url) { d = relu }
            onFin(d)
        }
    }
}

// MARK: - Une image depuis le web

/// L'adresse d'une image : tapée, ou reprise du presse-papiers par le bouton « Coller » du système
/// (iOS ne livre pas le presse-papiers sans ce geste), puis « Lier » ou « Intégrer ».
private struct AdresseImageView: View {
    @Binding var adresse: String
    var choisir: (_ integree: Bool) -> Void
    @Environment(\.dismiss) private var fermer

    private var valide: Bool {
        let t = adresse.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return (t.hasPrefix("http://") || t.hasPrefix("https://")) && t.count > 8
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField("https://", text: $adresse)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        PasteButton(payloadType: String.self) { textes in
                            guard let t = textes.first?.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
                            DispatchQueue.main.async { adresse = t }
                        }
                        .labelStyle(.iconOnly)
                        .buttonBorderShape(.capsule)
                    }
                } footer: {
                    Text(tr("« Lier » garde l’adresse : l’image s’affiche tant que le site la publie. « Intégrer » la télécharge dans le document."))
                }
                Section {
                    Button(tr("Lier")) { choisir(false) }.disabled(!valide)
                    Button(tr("Intégrer")) { choisir(true) }.disabled(!valide)
                }
            }
            .navigationTitle(tr("Image depuis le web"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Annuler")) { fermer() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Écrire avec Apple Intelligence

/// Une demande en mots (« la bio de Napoléon », « un tableau de 3 lignes et 4 colonnes », « un
/// diagramme qui représente un magic quadrant ») ; le passage rédigé s'insère au curseur.
private struct EcrireIAView: View {
    let contexte: () -> String
    /// Le document, pour son option Private Cloud Compute (`OptionPCC`).
    let document: URL
    /// Ouverte par le micro : écoute dès l'ouverture, puis rédige et insère sans autre geste.
    var aLaVoix = false
    /// 1.7 (1 quinquies) : un passage est sélectionné ; le document est un diaporama.
    var aSelection = false
    var diaporama = false
    /// Une phrase qui n'est pas une insertion (« raccourcis ce paragraphe ») : l'éditeur l'exécute.
    var commande: (String) -> Void = { _ in }
    /// Le texte rédigé, et s'il l'a été par Private Cloud Compute.
    var inserer: (String, Bool) -> Void
    @Environment(\.dismiss) private var fermer
    @State private var demande = ""
    @State private var enCours = false
    @State private var erreur: String?
    @FocusState private var focus: Bool
    @StateObject private var dictee = DicteeAppareil()
    /// Tenir pour parler (iPhone) : quand le doigt s'est posé, et l'écoute en route.
    @State private var appuiMicro: Date?
    @State private var dejaEnEcoute = false
    @State private var demarrage: Task<Void, Never>?
    @State private var pcc = false
    private let pccDisponible = OptionPCC.disponible

    private var exemples: [String] {
        [tr("La biographie de Napoléon en quelques paragraphes"),
         tr("Un tableau de 3 lignes et 4 colonnes"),
         tr("Un diagramme Mermaid qui représente un magic quadrant"),
         tr("Un diagramme de flux de la commande à la livraison")]
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(alignment: .top) {
                        TextField(tr("Que faut-il insérer ?"), text: $demande, axis: .vertical)
                            .lineLimit(2...6)
                            .focused($focus)
                            .disabled(enCours || dictee.ecoute)
                        if UIDevice.current.userInterfaceIdiom == .phone {
                            // 1.7 (1 quinquies) — Sur iPhone, tenir pour parler : l'écoute commence
                            // quand le doigt se pose et finit quand il se lève. Une touche brève
                            // garde l'ancien geste : l'écoute s'arrête au silence, ou d'une touche.
                            Image(systemName: dictee.ecoute ? "stop.circle.fill" : "mic")
                                .font(.title3)
                                .foregroundStyle(micActif ? Color.accentColor : .secondary)
                                .symbolEffect(.pulse, isActive: dictee.ecoute)
                                .scaleEffect(appuiMicro != nil ? 1.3 : 1)
                                .animation(.snappy, value: appuiMicro != nil)
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                                .gesture(DragGesture(minimumDistance: 0)
                                    .onChanged { _ in
                                        guard micActif, appuiMicro == nil else { return }
                                        appuiMicro = Date()
                                        if !dictee.ecoute { ecouter() } else { dejaEnEcoute = true }
                                    }
                                    .onEnded { _ in
                                        guard let debut = appuiMicro else { return }
                                        appuiMicro = nil
                                        if dejaEnEcoute { dejaEnEcoute = false; Task { await dictee.finir() }; return }
                                        guard Date().timeIntervalSince(debut) > 0.4 else { return }
                                        let demarrage = self.demarrage
                                        Task { await demarrage?.value; await dictee.finir() }
                                    })
                                .accessibilityElement()
                                .accessibilityAddTraits(.isButton)
                                .accessibilityLabel(dictee.ecoute ? tr("Arrêter l’écoute") : tr("Dicter la demande"))
                                .accessibilityHint(tr("Tenir pour parler, lever le doigt pour finir."))
                                .accessibilityAction {
                                    if dictee.ecoute { Task { await dictee.finir() } } else if micActif { ecouter() }
                                }
                        } else {
                            Button {
                                if dictee.ecoute { Task { await dictee.finir() } } else { ecouter() }
                            } label: {
                                Image(systemName: dictee.ecoute ? "stop.circle.fill" : "mic")
                                    .font(.title3)
                                    .symbolEffect(.pulse, isActive: dictee.ecoute)
                            }
                            .buttonStyle(.borderless)
                            .disabled(!micActif)
                            .keyboardShortcut("d", modifiers: [.command, .shift])
                            .accessibilityLabel(dictee.ecoute ? tr("Arrêter l’écoute") : tr("Dicter la demande"))
                        }
                    }
                    if dictee.telechargement {
                        Label(tr("Téléchargement de la reconnaissance vocale…"), systemImage: "arrow.down.circle")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else if dictee.ecoute {
                        Text(tr("Parlez : ce qu’il faut écrire, ou ce qu’il faut faire du passage (« raccourcis ce paragraphe »)."))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if let e = dictee.erreur {
                        Text(e).font(.footnote).foregroundStyle(.red)
                    }
                } footer: {
                    Text(pcc
                         ? tr("Un texte, un tableau, un diagramme (flux, quadrants, chronologie) : rédigé par Apple Intelligence avec Private Cloud Compute, puis inséré au curseur. Relisez-le : le modèle peut se tromper sur les faits.")
                         : tr("Un texte, un tableau, un diagramme (flux, quadrants, chronologie) : rédigé par Apple Intelligence sur l’appareil, puis inséré au curseur. Relisez-le : le modèle peut se tromper sur les faits."))
                }
                // Private Cloud Compute (Patrick, 8/12/2026) : désactivé par défaut, par document.
                if pccDisponible {
                    Section {
                        Toggle(isOn: $pcc) {
                            Label(tr("Private Cloud Compute"), systemImage: "cloud")
                        }
                        .disabled(enCours)
                        .onChange(of: pcc) { _, v in OptionPCC.regler(v, pour: document) }
                        if pcc && OptionPCC.quotaProche {
                            Text(tr("Le quota de Private Cloud Compute est presque atteint : au-delà, la rédaction se fera sur l’appareil."))
                                .font(.footnote).foregroundStyle(.orange)
                        }
                    } footer: {
                        Text(tr("Pour ce document seulement. La demande et le passage autour du curseur sont envoyés aux serveurs Private Cloud Compute d’Apple, qui ne les conservent pas. Plus juste sur les faits et la structure ; il faut le réseau. Sans réseau ou au-delà du quota, la rédaction se fait sur l’appareil."))
                    }
                }
                #if !targetEnvironment(macCatalyst)
                if aLaVoix {
                    // La phrase Siri, pour la prochaine fois (le texte est celui du système ; pas de
                    // SiriTipView sur Mac Catalyst).
                    SiriTipView(intent: InsererDansDocumentIntent())
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                #endif
                if InsertionIA.disponible {
                    Section(tr("Exemples")) {
                        ForEach(exemples, id: \.self) { e in
                            Button(e) { demande = e }.disabled(enCours)
                        }
                    }
                } else {
                    Section { Text(InsertionIA.Erreur.indisponible.localizedDescription).foregroundStyle(.secondary) }
                }
                if let erreur {
                    Section { Text(erreur).foregroundStyle(.red) }
                }
            }
            .navigationTitle(tr("Écrire avec Apple Intelligence"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Annuler")) { fermer() } }
                ToolbarItem(placement: .confirmationAction) {
                    if enCours {
                        ProgressView()
                    } else {
                        Button(tr("Insérer")) { Task { await rediger() } }
                            .disabled(demande.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !InsertionIA.disponible)
                    }
                }
            }
            .onAppear {
                pcc = pccDisponible && OptionPCC.active(pour: document)
                dictee.surFin = { demande = dictee.texte; Task { await rediger() } }
                if aLaVoix && InsertionIA.disponible { ecouter() } else { focus = true }
                #if DEBUG
                // Harnais (captures 1.7) : OKIA_ECRIRE_IA=<demande> ouvre la feuille la demande tapée, sans clavier.
                if let d = ProcessInfo.processInfo.environment["OKIA_ECRIRE_IA"] { demande = d; focus = false }
                #endif
            }
            .onChange(of: dictee.texte) { _, t in if dictee.ecoute { demande = t } }
            .onDisappear { dictee.arreter() }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(enCours)
    }

    private var micActif: Bool { !enCours && !dictee.telechargement && InsertionIA.disponible }

    private func ecouter() {
        focus = false
        demarrage = Task { await dictee.demarrer(langue: LangueIA.code) }
    }

    private func rediger() async {
        guard !enCours, !demande.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        // « raccourcis ce paragraphe », « déplace cette diapositive à la fin » : pas une insertion.
        if CommandeVocale.action(demande, selection: aSelection, diaporama: diaporama) != .inserer {
            commande(demande)
            fermer()
            return
        }
        enCours = true
        erreur = nil
        do {
            let r = try await InsertionIA.generer(demande, contexte: contexte(), pcc: pcc)
            inserer(r.markdown, r.parPCC)
            fermer()
        } catch {
            erreur = error.localizedDescription
        }
        enCours = false
    }
}

// MARK: - La liste des entités

/// La feuille de la liste des entités et l'alerte de l'option, à part : la chaîne du corps de
/// l'éditeur est déjà longue pour le compilateur.
private struct FeuilleEntites: ViewModifier {
    @Binding var ouverte: Bool
    @Binding var optionRequise: Bool
    let texte: () -> String
    var inserer: (String) -> Void
    @State private var aInserer: String?

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $ouverte, onDismiss: {
                if let md = aInserer { aInserer = nil; inserer(md) }
            }) {
                ListeEntitesView(texte: texte()) { aInserer = $0 }
            }
            .alert(tr("Cette action fait partie de l’option Analytic de md Viewer."), isPresented: $optionRequise) {
                Button("OK", role: .cancel) {}
            }
    }
}

/// Une sélection à retoucher : où elle est, son texte au moment de la demande, la retouche.
struct DemandeRetouche: Identifiable {
    let id = UUID()
    let plage: NSRange
    let texte: String
    let genre: Retouche
    /// Une formule seule sur sa ligne : `$$…$$`.
    var bloc = false
    /// Le niveau du titre proposé (un cran sous la section).
    var niveauTitre = 1
    /// Paragraphe en diapositive : un `---` à poser avant, après.
    var sepAvant = false
    var sepApres = false
    /// La consigne `<!-- ia: … -->` à exécuter, et sa section.
    var consigne: ConsignesIA.Consigne?
    /// 1.7 (1 quinquies) : la demande dite, et le contexte d'une diapositive neuve.
    var instruction: String?
    var contexte = ""
    /// 1.7 : une retouche du prompt, par Private Cloud Compute (l'option du document, `OptionPCC`).
    var pcc = false
}

/// La feuille de la retouche ; le remplacement se fait à sa fermeture, l'éditeur au clavier (comme
/// l'insertion : un champ de la feuille resté actif appliquerait ses tirets « intelligents »).
private struct FeuilleRetouche: ViewModifier {
    @Binding var demande: DemandeRetouche?
    @Binding var erreur: String?
    var accepter: (DemandeRetouche, String) -> Void
    @State private var accepte: (DemandeRetouche, String)?

    func body(content: Content) -> some View {
        content
            .sheet(item: $demande, onDismiss: {
                if let a = accepte { accepte = nil; accepter(a.0, a.1) }
            }) { d in
                RetoucheView(demande: d) { accepte = (d, $0) }
            }
            .alert(erreur ?? "", isPresented: Binding(get: { erreur != nil }, set: { if !$0 { erreur = nil } })) {
                Button("OK", role: .cancel) {}
            }
    }
}

/// La proposition du modèle de l'appareil, en différences : ce qui part barré, ce qui arrive
/// souligné. Rien ne change sans « Remplacer » (TACHES-1.7, point 1 ter : l'IA propose, l'auteur
/// décide).
private struct RetoucheView: View {
    let demande: DemandeRetouche
    var accepter: (String) -> Void
    @Environment(\.dismiss) private var fermer
    @State private var proposition: InsertionIA.Proposition?
    @State private var erreur: String?
    @State private var essai = 0
    /// 1.7 (1 quinquies) : « encore plus court » — la proposition retouchée à son tour.
    @State private var reprise: (texte: String, genre: Retouche, instruction: String?, phrase: String)?
    @StateObject private var dictee = DicteeAppareil()

    private var titre: String {
        if let r = reprise { return "« \(r.phrase) »" }
        if let c = demande.consigne { return "« \(c.demande) »" }
        // Version mini : son instruction est une longueur, pas une phrase dite.
        if demande.genre == .versionMini, let i = demande.instruction {
            return tr("%@ · %@ caractères au plus", demande.genre.libelle, i)
        }
        if let i = demande.instruction { return "« \(i) »" }
        return demande.genre.libelle
    }

    /// La réponse dite à une proposition : la garder, l'annuler, ou la retoucher encore.
    private func repondre(_ phrase: String) {
        switch CommandeVocale.reponse(phrase) {
        case .garder:
            if let p = proposition { accepter(p.texte) }
            fermer()
        case .annuler:
            fermer()
        case nil:
            guard let p = proposition else { return }
            let r: Retouche
            if case .retouche(let brut) = CommandeVocale.action(phrase, selection: true, diaporama: false),
               let x = Retouche(rawValue: brut), Retouche.menu.contains(x) {
                r = x
            } else {
                r = .libre
            }
            reprise = (p.texte, r, r == .libre ? phrase : nil, phrase)
            proposition = nil
            essai += 1
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if let p = proposition {
                    // Une consigne n'a rien de commun avec ce qu'elle fait écrire : pas de différences.
                    let (avant, apres) = [.consigne, .nouvelleDiapositive, .exemples].contains(demande.genre)
                        ? (AttributedString(demande.texte), AttributedString(p.texte))
                        : DifferencesMots.marquer(demande.texte, p.texte)
                    Section(tr("Proposition")) {
                        Text(apres).textSelection(.enabled)
                    }
                    if !p.chiffresNouveaux.isEmpty {
                        Section {
                            Label(tr("Ces chiffres ne sont pas dans le passage d’origine : %@",
                                     p.chiffresNouveaux.joined(separator: ", ")),
                                  systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                        }
                    }
                    if !demande.texte.isEmpty {
                        Section(tr("Avant")) {
                            Text(avant)
                        }
                    }
                    Section {
                        if InsertionIA.disponible && !demande.genre.sansModele {
                            Button {
                                if dictee.ecoute { Task { await dictee.finir() } }
                                else { Task { await dictee.demarrer(langue: LangueIA.code) } }
                            } label: {
                                Label(dictee.ecoute ? tr("Arrêter l’écoute") : tr("Répondre à la voix"),
                                      systemImage: dictee.ecoute ? "stop.circle.fill" : "mic")
                                    .symbolEffect(.pulse, isActive: dictee.ecoute)
                            }
                            .disabled(dictee.telechargement)
                            if dictee.ecoute {
                                Text(dictee.texte.isEmpty ? tr("« garde », « annule », « encore plus court »…") : "« \(dictee.texte) »")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                            if let e = dictee.erreur {
                                Text(e).font(.footnote).foregroundStyle(.red)
                            }
                        }
                        if !demande.genre.sansModele {
                            Button { proposition = nil; essai += 1 } label: {
                                Label(tr("Une autre proposition"), systemImage: "arrow.clockwise")
                            }
                        }
                    } footer: {
                        if p.parPCC {
                            Text(tr("Rédigé par Apple Intelligence avec Private Cloud Compute. Relisez : le modèle peut se tromper."))
                        } else if p.replie {
                            Text(tr("Private Cloud Compute n’a pas répondu (réseau ou quota) : rédigé par Apple Intelligence sur l’appareil. Relisez : le modèle peut se tromper."))
                        } else if !demande.genre.sansModele {
                            Text(tr("Rédigé par Apple Intelligence sur l’appareil. Relisez : le modèle peut se tromper."))
                        }
                    }
                } else if let erreur {
                    Text(erreur).foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(tr("Retouche en cours…")).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(titre)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Annuler")) { fermer() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(demande.texte.isEmpty ? tr("Insérer") : tr("Remplacer")) {
                        if let p = proposition { accepter(p.texte) }
                        fermer()
                    }
                    .disabled(proposition == nil)
                }
            }
            .task(id: essai) {
                erreur = nil
                #if DEBUG
                // Harnais : OKIA_RETOUCHE_PROPOSITION=<texte> remplace la réponse du modèle.
                if let f = ProcessInfo.processInfo.environment["OKIA_RETOUCHE_PROPOSITION"] {
                    proposition = .init(texte: f, chiffresNouveaux: InsertionIA.chiffresAbsents(de: f, dans: demande.texte))
                    return
                }
                #endif
                do {
                    if let r = reprise {
                        proposition = try await InsertionIA.retoucher(r.texte, r.genre, instruction: r.instruction,
                                                                      pcc: demande.pcc)
                    } else {
                        proposition = try await InsertionIA.retoucher(demande.texte, demande.genre, bloc: demande.bloc,
                                                                      niveauTitre: demande.niveauTitre,
                                                                      bords: (demande.sepAvant, demande.sepApres),
                                                                      consigne: demande.consigne,
                                                                      instruction: demande.instruction,
                                                                      contexte: demande.contexte, pcc: demande.pcc)
                    }
                }
                catch { erreur = error.localizedDescription }
            }
            .onAppear { dictee.surFin = { repondre(dictee.texte) } }
            #if DEBUG
            // Harnais : OKIA_REPONSE=<phrase> répond une fois à la première proposition.
            .onChange(of: proposition?.texte) { _, t in
                if t != nil, reprise == nil, let r = ProcessInfo.processInfo.environment["OKIA_REPONSE"] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { repondre(r) }
                }
            }
            #endif
            .onDisappear { dictee.arreter() }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Les différences mot à mot entre deux versions d'un passage.
enum DifferencesMots {
    /// Les mots et les blancs, en alternance : rassemblés, ils redonnent le texte.
    static func jetons(_ s: String) -> [String] {
        var r: [String] = [], courant = "", blanc: Bool?
        for c in s {
            let b = c.isWhitespace
            if let blanc, b != blanc { r.append(courant); courant = "" }
            courant.append(c)
            blanc = b
        }
        if !courant.isEmpty { r.append(courant) }
        return r
    }

    /// Avant : les mots retirés, barrés en rouge. Après : les mots ajoutés, soulignés sur fond teinté.
    static func marquer(_ avant: String, _ apres: String) -> (AttributedString, AttributedString) {
        let a = jetons(avant), b = jetons(apres)
        var retires = Set<Int>(), ajoutes = Set<Int>()
        for c in b.difference(from: a) {
            switch c {
            case .remove(let o, _, _): retires.insert(o)
            case .insert(let o, _, _): ajoutes.insert(o)
            }
        }
        func assembler(_ js: [String], _ marques: Set<Int>, _ style: (inout AttributedString) -> Void) -> AttributedString {
            var r = AttributedString()
            for (i, j) in js.enumerated() {
                var x = AttributedString(j)
                if marques.contains(i), !j.allSatisfy(\.isWhitespace) { style(&x) }
                r += x
            }
            return r
        }
        let av = assembler(a, retires) {
            $0.strikethroughStyle = .single
            $0.foregroundColor = .red
        }
        let ap = assembler(b, ajoutes) {
            $0.underlineStyle = .single
            $0.backgroundColor = Color.accentColor.opacity(0.18)
        }
        return (av, ap)
    }
}

/// Les entités du document (personnes, organisations, lieux…), trouvées sur l'appareil comme dans
/// l'analyse du lecteur ; celles qu'on garde s'insèrent en section « Entités » au format de md
/// Viewer (`SectionEntites`), que le lecteur relit ensuite comme les entités du document.
private struct ListeEntitesView: View {
    let texte: String
    var inserer: (String) -> Void
    @Environment(\.dismiss) private var fermer
    @State private var entites: [EntiteDocument] = []
    @State private var ecartees: Set<String> = []
    @State private var enCours = true

    var body: some View {
        NavigationStack {
            Form {
                if enCours {
                    Section {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(tr("Recherche des entités…")).foregroundStyle(.secondary)
                        }
                    }
                } else if entites.isEmpty {
                    Section { Text(tr("Aucune entité trouvée dans ce document.")).foregroundStyle(.secondary) }
                }
                ForEach(SectionEntites.groupes(entites), id: \.titre) { g in
                    Section(g.titre) {
                        ForEach(g.entites) { e in
                            Toggle(e.nom, isOn: Binding(
                                get: { !ecartees.contains(e.id) },
                                set: { garder in if garder { ecartees.remove(e.id) } else { ecartees.insert(e.id) } }))
                        }
                    }
                }
                Section {
                } footer: {
                    Text(tr("Une section « Entités » au format de md Viewer : un titre par genre, puis un lien [[Nom]] par entité, insérée au curseur. Le lecteur la relit comme les entités du document."))
                }
            }
            .navigationTitle(tr("Liste des entités"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Annuler")) { fermer() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Insérer")) {
                        inserer(SectionEntites.markdown(entites.filter { !ecartees.contains($0.id) }))
                        fermer()
                    }
                    .disabled(enCours || entites.allSatisfy { ecartees.contains($0.id) })
                }
            }
            .task {
                entites = await SectionEntites.detecter(texte)
                enCours = false
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Décrire une image

/// Le contenu d'une image du document et un libellé proposé, par le modèle de l'appareil
/// (`AnalyseImage`) ; le libellé se modifie avant de remplacer celui du texte.
private struct DescriptionImageView: View {
    let image: ControleurTexte.ImageDuTexte
    let charger: () async -> Data?
    /// Le libellé retenu, et la description si elle va sous l'image.
    var appliquer: (_ libelle: String, _ description: String?) -> Void
    @Environment(\.dismiss) private var fermer
    @State private var octets: Data?
    @State private var vignette: UIImage?
    @State private var contenu: ContenuImage?
    @State private var libelle = ""
    @State private var ajouterDescription = false
    @State private var erreur: String?
    @State private var enCours = true
    @State private var essai = 0

    private var libellePropre: String {
        libelle.replacingOccurrences(of: "[", with: "(").replacingOccurrences(of: "]", with: ")")
            .replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let vignette {
                    Section {
                        Image(uiImage: vignette).resizable().scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 220)
                            .accessibilityHidden(true)
                    }
                }
                if enCours {
                    Section {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(tr("Analyse de l’image sur l’appareil…")).foregroundStyle(.secondary)
                        }
                    }
                } else if let erreur {
                    Section { Text(erreur).foregroundStyle(.secondary) }
                } else if let contenu {
                    Section {
                        TextField(tr("Libellé"), text: $libelle, axis: .vertical)
                    } header: {
                        Text(tr("Libellé proposé"))
                    } footer: {
                        Text(tr("Le texte entre les crochets de l’image, que lisent VoiceOver et les lecteurs d’écran. Actuel : %@", image.libelle.isEmpty ? "—" : image.libelle))
                    }
                    if !contenu.description.isEmpty {
                        Section(tr("Contenu de l’image")) {
                            Text(contenu.description).textSelection(.enabled)
                            Toggle(tr("Ajouter cette description sous l’image"), isOn: $ajouterDescription)
                        }
                    }
                    if !contenu.texteLu.isEmpty {
                        Section(tr("Texte lu dans l’image")) {
                            Text(contenu.texteLu).font(.callout).textSelection(.enabled)
                        }
                    }
                    Section {
                        Button(tr("Utiliser ce libellé")) {
                            appliquer(libellePropre, ajouterDescription ? contenu.description : nil)
                            fermer()
                        }
                        .disabled(libellePropre.isEmpty)
                        Button(tr("Proposer à nouveau")) { essai += 1 }
                    } footer: {
                        Text(source(contenu.source) + LangueIA.mention)
                    }
                }
            }
            .navigationTitle(tr("Décrire l’image"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Annuler")) { fermer() } }
            }
            .task(id: essai) { await analyser() }
        }
        .presentationDetents([.large])
    }

    private func source(_ s: ContenuImage.Source) -> String {
        switch s {
        case .modeleVoit: tr("Décrit par Apple Intelligence sur l’appareil : l’image n’en sort pas.")
        case .modeleDApresVision: tr("Apple Intelligence ne voit pas les images sur cet appareil : rédigé d’après les objets et le texte qu’il y a reconnus.")
        case .visionSeul: tr("Sans Apple Intelligence : les objets et le texte reconnus par l’appareil.")
        }
    }

    private func analyser() async {
        enCours = true
        erreur = nil
        if octets == nil { octets = await charger() }
        guard let octets else {
            erreur = tr("L’image n’a pas pu être lue.")
            enCours = false
            return
        }
        if vignette == nil, let cg = AnalyseImage.vignette(octets, cote: 700) { vignette = UIImage(cgImage: cg) }
        do {
            let c = try await AnalyseImage.decrire(octets)
            contenu = c
            libelle = c.libelle
        } catch {
            erreur = error.localizedDescription
        }
        enCours = false
    }
}

// MARK: - Comparer, pendant un conflit

/// 1.7 (1 bis) — La diapositive ouverte dans son éditeur : sa place et son texte dans l'éditeur.
private struct DiapositiveAEditer: Identifiable {
    let id = UUID()
    let plage: NSRange
    let texte: String
}

/// 1.7 (1 bis) — Le texte de l'éditeur ouvert dans le texte suivi.
private struct TexteAEditer: Identifiable {
    let id = UUID()
    let texte: String
}

/// 1.7 (1 bis) — Le diaporama ouvert depuis l'éditeur : le document enregistré, et la place du
/// curseur dans le fichier (`presentation.js` en tire la diapositive).
private struct DiaporamaDepuisEditeur: Identifiable {
    let id = UUID()
    let document: MarkdownDocument
    let position: Int
}

private struct ComparaisonConflit: Identifiable {
    let id = UUID()
    let changements: VersionsLues.Changements
}

/// Les paragraphes qui ne sont que dans l'autre version, et ceux qui ne sont que dans la mienne —
/// puis le choix, sans repasser par l'alerte.
private struct ComparaisonConflitView: View {
    enum Choix { case lesDeux, laMienne, lAutre, plusTard }
    let changements: VersionsLues.Changements
    var choisir: (Choix) -> Void
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    var body: some View {
        NavigationStack {
            List {
                if changements.vide {
                    Text(tr("Les deux versions ont les mêmes paragraphes ; seuls des espaces ou l’ordre diffèrent."))
                        .foregroundStyle(.secondary)
                }
                section(tr("Seulement dans l’autre version"), changements.ajoutes, couleur: orange)
                section(tr("Seulement dans la vôtre"), changements.retires, couleur: .blue)
            }
            .navigationTitle(tr("Comparer"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Plus tard")) { choisir(.plusTard) } }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    Button { choisir(.lesDeux) } label: { Text(tr("Garder les deux")).frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent)
                    HStack(spacing: 8) {
                        Button { choisir(.laMienne) } label: { Text(tr("Garder la mienne")).frame(maxWidth: .infinity) }
                        Button(role: .destructive) { choisir(.lAutre) } label: {
                            Text(tr("Prendre l’autre")).frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.large)
                .padding()
                .background(.bar)
            }
        }
    }

    @ViewBuilder private func section(_ titre: String, _ paragraphes: [String], couleur: Color) -> some View {
        if !paragraphes.isEmpty {
            Section(titre + " · \(paragraphes.count)") {
                ForEach(Array(paragraphes.enumerated()), id: \.offset) { _, p in
                    HStack(alignment: .top, spacing: 10) {
                        Rectangle().fill(couleur).frame(width: 3)
                        Text(VersionsLues.texteSimple(p))
                            .font(.callout)
                            .lineLimit(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }
}

// MARK: - Les propriétés (l'en-tête YAML)

/// L'en-tête YAML, à part du texte : il ne se casse pas d'une frappe au milieu du document.
private struct ProprietesView: View {
    @Binding var entete: String?
    @State private var lignes = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $lignes)
                        .font(.body.monospaced())
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .frame(minHeight: 180)
                } footer: {
                    Text(tr("Une propriété par ligne, « nom: valeur » — par exemple « titre: … » ou « date: 2026-12-08 ». Les assistants et l’analyse du coffre les lisent."))
                }
            }
            .navigationTitle(tr("Propriétés"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Annuler")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("OK")) { appliquer(); dismiss() }
                }
            }
        }
        .onAppear { lignes = Self.interieur(entete) }
    }

    /// Les lignes entre les deux `---`.
    private static func interieur(_ entete: String?) -> String {
        guard let entete else { return "" }
        var l = entete.components(separatedBy: "\n")
        if l.last == "" { l.removeLast() }
        guard l.count >= 2 else { return "" }
        return l.dropFirst().dropLast().joined(separator: "\n")
    }

    private func appliquer() {
        let t = lignes.trimmingCharacters(in: .whitespacesAndNewlines)
        let nouveau: String? = t.isEmpty ? nil : "---\n" + t + "\n---\n"
        // Un en-tête ajouté là où il n'y en avait pas : une ligne vide avant le texte.
        if entete == nil, let nouveau { entete = nouveau + "\n" } else if nouveau != entete { entete = nouveau }
    }
}

// MARK: - Le texte

/// Tient la vue de texte : les gestes de la barre, le titre de la section du curseur.
@MainActor
final class ControleurTexte: ObservableObject {
    weak var vue: UITextView?
    /// Le texte de la vue a changé par un geste de la barre.
    var surChangement: (() -> Void)?
    /// L'aperçu, qui suit la section du curseur quand il est en vue. Tenu ici, et non par un rappel
    /// de la vue SwiftUI : un rappel posé dans `onAppear` lisait une autre copie du contrôleur, au
    /// sommaire vide.
    weak var apercu: ReaderWebController?
    var apercuVisible = false
    /// Le texte et l'aperçu défilent ensemble.
    let synchro = SynchroDefilement()
    /// Une image collée ou déposée dans le texte, qui attend le choix « lien ou intégrée ».
    var surImageRecue: ((ImageChoisie) -> Void)?
    /// 1.7 : un autre fichier collé ou déposé (nil : il n'a pas pu être lu).
    var surFichierRecu: ((FichierDepot?) -> Void)?
    /// « Décrire l'image… » choisi dans le menu contextuel du texte.
    var surDecrireImage: (() -> Void)?
    /// Une retouche choisie dans le menu contextuel du texte.
    var surRetoucher: ((Retouche) -> Void)?
    /// « Carte des lieux » choisi dans le menu contextuel d'une sélection.
    var surCarte: (() -> Void)?
    /// 1.7 — « Illustrer… » choisi dans le menu contextuel d'une sélection.
    var surIllustrer: (() -> Void)?
    /// Le son de frappe, en Laptop Mode quand l'option est choisie.
    var sonDeFrappe = false

    /// Le clic d'une frappe, celui du clavier du système : effacer et espace ont le leur. Les sons
    /// du système se taisent quand l'appareil est en silencieux.
    func cliquer(_ texte: String) {
        guard sonDeFrappe else { return }
        let son: SystemSoundID = texte.isEmpty ? 1155 : (texte == " " || texte == "\n") ? 1156 : 1104
        AudioServicesPlaySystemSound(son)
    }
    private(set) var titreCourant: String?

    enum Format: Equatable {
        case titre(Int), gras, italique, barre, code
        case liste, listeNumerotee, tache, citation
        case lien, tableau, blocCode, separateur
    }

    /// Le diagramme Mermaid passe par la galerie (`GalerieMermaidView`, 1.7).
    enum Bloc { case carte }

    // MARK: Les gestes

    func appliquer(_ f: Format) {
        guard let tv = vue else { return }
        switch f {
        case .gras: entourer(tv, "**")
        case .italique: entourer(tv, "*")
        case .barre: entourer(tv, "~~")
        case .code: entourer(tv, "`")
        case .titre(let n): prefixer(tv, titre: n)
        case .liste: prefixer(tv, liste: .puce)
        case .listeNumerotee: prefixer(tv, liste: .numero)
        case .tache: prefixer(tv, liste: .tache)
        case .citation: prefixer(tv, marque: "> ")
        case .lien: lien(tv)
        case .tableau:
            insererBloc(tv, "| \(tr("Colonne")) 1 | \(tr("Colonne")) 2 |\n| --- | --- |\n|  |  |")
        case .blocCode: insererBloc(tv, "```\n\n```", curseur: 4)
        case .separateur: insererBloc(tv, "---")
        }
    }

    func inserer(_ b: Bloc) {
        guard let tv = vue else { return }
        switch b {
        case .carte:
            insererBloc(tv, "```leaflet\nid: carte\nlat: 46.8065\nlong: 7.1620\ndefaultZoom: 13\nmarker: default, 46.8065, 7.1620, Fribourg\n```")
        }
    }

    /// Les lieux de la sélection (`CarteDesLieux.noms`) et la place de la carte : sous la
    /// dernière ligne sélectionnée. Nil : rien de sélectionné.
    func lieuxSelectionnes() -> (noms: [String], position: Int, texte: String)? {
        guard let tv = vue, tv.selectedRange.length > 0 else { return nil }
        let ns = tv.text as NSString
        let r = tv.selectedRange
        let noms = CarteDesLieux.noms(ns.substring(with: r))
        guard !noms.isEmpty else { return nil }
        return (noms, NSMaxRange(r) - 1, tv.text)
    }

    /// La carte sous la liste ; si le texte a changé pendant la recherche, au curseur.
    func insererCarte(_ lieux: [CarteDesLieux.Lieu], position: Int, texte: String) {
        guard let tv = vue, !lieux.isEmpty else { return }
        if tv.text == texte {
            tv.selectedRange = NSRange(location: min(position, (tv.text as NSString).length), length: 0)
        }
        insererBloc(tv, CarteDesLieux.bloc(lieux))
    }

    /// Un passage Markdown (rédigé sur demande) sur ses propres lignes, au curseur.
    func insererMarkdown(_ md: String) {
        guard let tv = vue else { return }
        let t = md.trimmingCharacters(in: .newlines)
        guard !t.isEmpty else { return }
        // Le texte inséré passe par la saisie de qui a le clavier : l'éditeur, sans tirets ni
        // guillemets « intelligents » (Siri, ou un champ resté actif, les appliqueraient).
        if !tv.isFirstResponder { tv.becomeFirstResponder() }
        insererBloc(tv, t)
    }

    /// 1.7 (le document prompt) — Un court texte au curseur, dans la ligne (une variable `{{nom}}`),
    /// à la place de la sélection ; `aSelectionner` est sélectionné ensuite, à remplacer d'abord.
    func insererEnLigne(_ s: String, aSelectionner: String? = nil) {
        guard let tv = vue else { return }
        if !tv.isFirstResponder { tv.becomeFirstResponder() }
        let r = tv.selectedRange
        var sel = NSRange(location: r.location + (s as NSString).length, length: 0)
        if let a = aSelectionner {
            let k = (s as NSString).range(of: a)
            if k.location != NSNotFound { sel = NSRange(location: r.location + k.location, length: k.length) }
        }
        remplacer(tv, r, par: s, selection: sel)
    }

    /// 1.7 (1 bis) — Une mise en page prête, en diapositive neuve après celle du curseur ; son texte
    /// à remplacer d'abord (le titre) est sélectionné. Annulable.
    func insererDiapositive(_ m: MiseEnPageDiapositive) {
        guard let tv = vue else { return }
        let (md, aSelectionner) = m.markdown
        let i = MiseEnPageDiapositive.insertion(md, dans: tv.text, curseur: tv.selectedRange.location)
        var selection = NSRange(location: i.debut + (md as NSString).length, length: 0)
        if let s = aSelectionner {
            let r = (md as NSString).range(of: s)
            if r.location != NSNotFound { selection = NSRange(location: i.debut + r.location, length: r.length) }
        }
        if !tv.isFirstResponder { tv.becomeFirstResponder() }
        remplacer(tv, NSRange(location: i.position, length: 0), par: i.texte, selection: selection)
        tv.scrollRangeToVisible(selection)
    }

    /// 1.7 (1 bis) — La diapositive du curseur : sa plage et son texte.
    func diapositiveDuCurseur() -> (plage: NSRange, texte: String)? {
        guard let tv = vue else { return nil }
        let r = MiseEnPageDiapositive.plageDiapositive(dans: tv.text, curseur: tv.selectedRange.location)
        return (r, (tv.text as NSString).substring(with: r))
    }

    /// 1.7 (1 bis) — Remplace la diapositive `plage` (si elle n'a pas changé entre-temps) par
    /// `nouveau`, d'un seul geste annulable ; le curseur se pose à son début.
    @discardableResult
    func remplacerDiapositive(_ plage: NSRange, attendu: String, par nouveau: String) -> Bool {
        guard let tv = vue else { return false }
        let ns = tv.text as NSString
        guard NSMaxRange(plage) <= ns.length, ns.substring(with: plage) == attendu else { return false }
        if !tv.isFirstResponder { tv.becomeFirstResponder() }
        remplacer(tv, plage, par: nouveau, selection: NSRange(location: plage.location, length: 0))
        tv.scrollRangeToVisible(NSRange(location: plage.location, length: 0))
        return true
    }

    /// 1.7 (1 bis) — Remplace tout le texte (s'il n'a pas changé entre-temps), d'un seul geste
    /// annulable : seules les diapositives changées bougent, le reste du texte est identique.
    @discardableResult
    func remplacerTout(attendu: String, par nouveau: String) -> Bool {
        guard let tv = vue, tv.text == attendu else { return false }
        // Le plus petit passage qui change : la sélection et le défilement restent où ils étaient.
        let a = attendu as NSString, b = nouveau as NSString
        var debut = 0
        while debut < a.length, debut < b.length, a.character(at: debut) == b.character(at: debut) { debut += 1 }
        var fa = a.length, fb = b.length
        while fa > debut, fb > debut, a.character(at: fa - 1) == b.character(at: fb - 1) { fa -= 1; fb -= 1 }
        // Jamais au milieu d'une paire de substitution (un émoji).
        if debut > 0, UTF16.isLeadSurrogate(a.character(at: debut - 1)) { debut -= 1 }
        if fa < a.length, UTF16.isTrailSurrogate(a.character(at: fa)) { fa += 1; fb += 1 }
        let plage = NSRange(location: debut, length: fa - debut)
        if !tv.isFirstResponder { tv.becomeFirstResponder() }
        remplacer(tv, plage, par: b.substring(with: NSRange(location: debut, length: fb - debut)),
                  selection: NSRange(location: debut, length: 0))
        tv.scrollRangeToVisible(NSRange(location: debut, length: 0))
        return true
    }

    /// Le curseur, dans le texte de la vue (unités UTF-16).
    var curseur: Int { vue?.selectedRange.location ?? 0 }

    #if DEBUG
    /// Harnais : sélectionne la première occurrence de `passage`.
    func selectionner(_ passage: String) -> Bool {
        guard let tv = vue else { return false }
        let r = (tv.text as NSString).range(of: passage)
        guard r.location != NSNotFound else { return false }
        tv.becomeFirstResponder()
        tv.selectedRange = r
        return true
    }
    #endif

    /// 1.7 (1 ter) — Sélectionne `plage` (une remarque de la relecture) et la montre.
    func selectionnerPlage(_ plage: NSRange) {
        guard let tv = vue, NSMaxRange(plage) <= (tv.text as NSString).length else { return }
        tv.becomeFirstResponder()
        tv.selectedRange = plage
        tv.scrollRangeToVisible(plage)
    }

    /// La sélection et son texte ; rien si elle est vide.
    func selection() -> (NSRange, String)? {
        guard let tv = vue, tv.selectedRange.length > 0 else { return nil }
        let ns = tv.text as NSString
        guard NSMaxRange(tv.selectedRange) <= ns.length else { return nil }
        let t = ns.substring(with: tv.selectedRange)
        return t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : (tv.selectedRange, t)
    }

    /// Remplace `plage` par `nouveau`, si elle contient toujours `attendu` (annulable). `bloc` : une
    /// liste ou un tableau, posé sur ses propres lignes. Faux si le texte a changé entre-temps.
    func remplacer(_ plage: NSRange, attendu: String, par nouveau: String, bloc: Bool) -> Bool {
        guard let tv = vue else { return false }
        let ns = tv.text as NSString
        guard NSMaxRange(plage) <= ns.length, ns.substring(with: plage) == attendu else { return false }
        // Les blancs autour de la sélection restent : seul le passage change.
        let debutBlanc = attendu.prefix { $0.isWhitespace || $0.isNewline }
        let finBlanc = String(attendu.reversed().prefix { $0.isWhitespace || $0.isNewline }.reversed())
        var t = nouveau.trimmingCharacters(in: .whitespacesAndNewlines)
        if bloc {
            let avant = plage.location > 0 ? ns.substring(with: NSRange(location: plage.location - 1, length: 1)) : "\n"
            let apres = NSMaxRange(plage) < ns.length ? ns.substring(with: NSRange(location: NSMaxRange(plage), length: 1)) : "\n"
            if avant != "\n" && !debutBlanc.contains("\n") { t = "\n\n" + t }
            if apres != "\n" && !finBlanc.contains("\n") { t += "\n\n" }
        }
        t = String(debutBlanc) + t + finBlanc
        if !tv.isFirstResponder { tv.becomeFirstResponder() }
        remplacer(tv, plage, par: t, selection: NSRange(location: plage.location, length: (t as NSString).length))
        return true
    }

    /// La section du curseur (de son titre au suivant), au plus `max` caractères autour du curseur.
    func passageDuCurseur(max: Int = 1500) -> String {
        guard let tv = vue else { return "" }
        let ns = tv.text as NSString
        let curseur = min(tv.selectedRange.location, ns.length)
        var debut = 0, fin = ns.length
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: .byLines) { ligne, r, _, stop in
            guard let ligne, ligne.range(of: #"^#{1,6}\s"#, options: .regularExpression) != nil else { return }
            if r.location <= curseur { debut = r.location } else { fin = r.location; stop.pointee = true }
        }
        var r = NSRange(location: debut, length: fin - debut)
        if r.length > max {
            let d = Swift.max(debut, Swift.min(curseur - max / 2, fin - max))
            r = NSRange(location: d, length: max)
        }
        return ns.substring(with: r).replacingOccurrences(of: #"⟦image \d+⟧"#, with: "", options: .regularExpression)
    }

    /// `![légende](adresse)` sur sa propre ligne.
    func insererImage(legende: String, adresse: String) {
        guard let tv = vue else { return }
        insererBloc(tv, "![\(legende)](\(adresse))")
    }

    /// 1.7 — Le texte du document pour le modèle : sans l'en-tête YAML ni les images repliées.
    func texteDuDocument(max: Int = 8000) -> String {
        guard let tv = vue else { return "" }
        var t = tv.text ?? ""
        if t.hasPrefix("---\n"), let fin = t.range(of: "\n---", range: t.index(t.startIndex, offsetBy: 4)..<t.endIndex) {
            t = String(t[fin.upperBound...])
        }
        t = t.replacingOccurrences(of: #"!\[[^\]\n]*\]\(⟦image \d+⟧\)"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"⟦image \d+⟧"#, with: "", options: .regularExpression)
        return String(t.prefix(max))
    }

    /// 1.7 — L'illustration et sa légende : en haut du document (sous l'en-tête YAML et le titre
    /// qui l'ouvre), avant la première ligne de la sélection, ou après sa dernière ligne.
    func insererIllustration(description: String, adresse: String, legende: String,
                             place: PlaceIllustration, plage: NSRange?) {
        guard let tv = vue else { return }
        let alt = description.replacingOccurrences(of: "[", with: "(").replacingOccurrences(of: "]", with: ")")
            .components(separatedBy: .newlines).joined(separator: " ")
        var bloc = "![\(alt)](\(adresse))"
        let l = legende.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        if !l.isEmpty { bloc += "\n\n*" + l.replacingOccurrences(of: "*", with: "\\*") + "*" }
        let ns = tv.text as NSString
        switch place {
        case .debut:
            var debut = 0
            let t = tv.text ?? ""
            if t.hasPrefix("---\n"), let fin = t.range(of: "\n---", range: t.index(t.startIndex, offsetBy: 4)..<t.endIndex) {
                debut = NSRange(fin.upperBound..<fin.upperBound, in: t).location
            }
            // Le titre qui ouvre le document reste au-dessus.
            var i = debut
            while i < ns.length, let c = UnicodeScalar(ns.character(at: i)), CharacterSet.whitespacesAndNewlines.contains(c) { i += 1 }
            let premiere = ns.lineRange(for: NSRange(location: min(i, ns.length), length: 0))
            if i < ns.length, ns.substring(with: premiere).hasPrefix("# ") {
                tv.selectedRange = NSRange(location: premiere.location, length: 0)
                insererBloc(tv, bloc)
            } else if debut == 0 {
                remplacer(tv, NSRange(location: 0, length: 0), par: bloc + "\n\n",
                          selection: NSRange(location: (bloc as NSString).length + 2, length: 0))
            } else {
                tv.selectedRange = NSRange(location: debut, length: 0)
                insererBloc(tv, bloc)
            }
        case .avant:
            let p = plage.map { min($0.location, ns.length) } ?? tv.selectedRange.location
            let ligne = ns.lineRange(for: NSRange(location: p, length: 0)).location
            let avant = ligne >= 2 && ns.substring(with: NSRange(location: ligne - 2, length: 2)) != "\n\n" ? "\n" : ""
            let t = avant + bloc + "\n\n"
            remplacer(tv, NSRange(location: ligne, length: 0), par: t,
                      selection: NSRange(location: ligne + (t as NSString).length, length: 0))
        case .apres:
            let p = plage.map { min(NSMaxRange($0), ns.length) } ?? NSMaxRange(tv.selectedRange)
            let fin = p > 0 ? p - 1 : 0
            tv.selectedRange = NSRange(location: min(fin, ns.length), length: 0)
            insererBloc(tv, bloc)
        }
    }

    /// `[titre](adresse)` là où est le curseur, dans la phrase : séparé du mot ou du lien d'avant
    /// par une espace (plusieurs fichiers déposés se suivent).
    func insererLien(titre: String, adresse: String) {
        guard let tv = vue, let r = tv.selectedTextRange else { return }
        let ns = tv.text as NSString
        let debut = tv.offset(from: tv.beginningOfDocument, to: r.start)
        let titre = titre.replacingOccurrences(of: "[", with: "\\[").replacingOccurrences(of: "]", with: "\\]")
        var md = "[\(titre)](\(adresse))"
        if debut > 0, let avant = UnicodeScalar(ns.character(at: debut - 1)),
           !CharacterSet.whitespacesAndNewlines.contains(avant) { md = " " + md }
        tv.replace(r, withText: md)
    }

    // MARK: L'image du curseur

    /// Une image du texte : son libellé (entre les crochets) et son adresse.
    struct ImageDuTexte: Identifiable {
        let id = UUID()
        var libelle: String
        var plageLibelle: NSRange
        var adresse: String
    }

    /// `![libellé](adresse)` ou `![libellé][référence]` ; une image repliée « ⟦image N⟧ » a une
    /// espace, d'où sa place dans le motif.
    private static let motifImage = try! NSRegularExpression(
        pattern: #"!\[([^\]\n]*)\](?:\(\s*(<[^>\n]+>|⟦image \d+⟧|[^)\s]+)[^)\n]*\)|\[([^\]\n]*)\])"#)

    /// L'image de la ligne du curseur (celle qu'il touche s'il y en a plusieurs).
    func imageSousLeCurseur() -> ImageDuTexte? {
        guard let tv = vue else { return nil }
        let ns = tv.text as NSString
        let curseur = min(tv.selectedRange.location, ns.length)
        let ligne = ns.lineRange(for: NSRange(location: curseur, length: 0))
        let trouvees = Self.motifImage.matches(in: tv.text, range: ligne)
        guard let m = trouvees.first(where: { NSLocationInRange(curseur, $0.range) || curseur == NSMaxRange($0.range) })
                ?? trouvees.first else { return nil }
        let plage = m.range(at: 1)
        var adresse = ""
        if m.range(at: 2).location != NSNotFound {
            adresse = ns.substring(with: m.range(at: 2))
        } else if m.range(at: 3).location != NSNotFound {
            var ref = ns.substring(with: m.range(at: 3))
            if ref.isEmpty { ref = ns.substring(with: plage) }
            let motif = "^\\s{0,3}\\[" + NSRegularExpression.escapedPattern(for: ref) + "\\]:\\s*(<[^>\\n]+>|⟦image \\d+⟧|\\S+)"
            if let def = try? NSRegularExpression(pattern: motif, options: [.anchorsMatchLines, .caseInsensitive]),
               let d = def.firstMatch(in: tv.text, range: NSRange(location: 0, length: ns.length)) {
                adresse = ns.substring(with: d.range(at: 1))
            }
        }
        if adresse.hasPrefix("<") { adresse = String(adresse.dropFirst().dropLast()) }
        guard !adresse.isEmpty else { return nil }
        return ImageDuTexte(libelle: ns.substring(with: plage), plageLibelle: plage, adresse: adresse)
    }

    /// Le libellé de l'image remplacé, comme une frappe (annulable).
    func remplacerLibelle(_ img: ImageDuTexte, par libelle: String) {
        guard let tv = vue else { return }
        let ns = tv.text as NSString
        guard NSMaxRange(img.plageLibelle) <= ns.length, ns.substring(with: img.plageLibelle) == img.libelle,
              libelle != img.libelle else { return }
        remplacer(tv, img.plageLibelle, par: libelle,
                  selection: NSRange(location: img.plageLibelle.location + (libelle as NSString).length, length: 0))
    }

    /// La description en italique, dans un paragraphe sous l'image.
    func ajouterDescription(_ img: ImageDuTexte, _ description: String) {
        guard let tv = vue else { return }
        let propre = description.replacingOccurrences(of: "*", with: "")
            .replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !propre.isEmpty, img.plageLibelle.location <= (tv.text as NSString).length else { return }
        tv.selectedRange = NSRange(location: img.plageLibelle.location, length: 0)
        insererBloc(tv, "*" + propre + "*")
    }

    // MARK: Toucher l'aperçu

    /// Place le curseur sur le passage touché dans l'aperçu : la section de ce titre, puis le début
    /// du passage, cherché par morceaux (le Markdown a des marques que le rendu n'a plus).
    func placer(titre: String, passage: String) {
        guard let tv = vue else { return }
        let ns = tv.text as NSString
        var debut = 0, fin = ns.length
        let cherche = Self.normaliser(titre)
        if !cherche.isEmpty {
            var trouve = false
            ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: .byLines) { ligne, r, _, stop in
                guard let ligne else { return }
                let estTitre = ligne.range(of: #"^#{1,6}\s+"#, options: .regularExpression)
                if trouve {
                    if estTitre != nil { fin = r.location; stop.pointee = true }
                    return
                }
                if let m = estTitre, Self.normaliser(String(ligne[m.upperBound...])) == cherche {
                    debut = r.location + r.length
                    trouve = true
                }
            }
        }
        var position = debut
        let mots = passage.split(separator: " ").map(String.init)
        if !mots.isEmpty, fin > debut {
            let zone = NSRange(location: debut, length: fin - debut)
            var essais: [String] = []
            for n in [6, 4, 3, 2] where mots.count >= n { essais.append(mots.prefix(n).joined(separator: " ")) }
            if mots.count < 2 { essais.append(mots[0]) }
            essais += mots.filter { $0.count >= 5 }
            for e in essais {
                let r = ns.range(of: e, options: [.caseInsensitive, .diacriticInsensitive], range: zone)
                if r.location != NSNotFound { position = r.location; break }
            }
        }
        // Le titre du curseur est déjà celui-là : l'aperçu ne repart pas vers le haut de la section.
        titreCourant = Self.titre(avant: position, dans: ns)
        if !tv.isFirstResponder { tv.becomeFirstResponder() }
        tv.selectedRange = NSRange(location: position, length: 0)
        tv.scrollRangeToVisible(NSRange(location: position, length: 0))
    }

    /// Remplace `range` par `texte` comme une frappe : annulable, et la session le sait.
    /// 1.7 : tout le texte remplacé (un retour à une version de l'historique) ; « Annuler » le défait,
    /// « Rétablir » le refait. Par le stockage du texte, pas par `replace(_:withText:)` : celui-ci
    /// passe par la saisie, qui changeait les apostrophes droites en ’ dans tout le document.
    func toutRemplacer(par texte: String) {
        guard let tv = vue else { return }
        let ancien = tv.textStorage.string
        guard ancien != texte else { return }
        tv.textStorage.beginEditing()
        tv.textStorage.replaceCharacters(in: NSRange(location: 0, length: tv.textStorage.length), with: texte)
        tv.textStorage.endEditing()
        tv.selectedRange = NSRange(location: 0, length: 0)
        tv.undoManager?.registerUndo(withTarget: self) { c in c.toutRemplacer(par: ancien) }
        tv.undoManager?.setActionName(tr("Revenir à cette version"))
        surChangement?()
        tv.setContentOffset(CGPoint(x: 0, y: -tv.adjustedContentInset.top), animated: false)
    }

    private func remplacer(_ tv: UITextView, _ range: NSRange, par texte: String, selection: NSRange) {
        guard let debut = tv.position(from: tv.beginningOfDocument, offset: range.location),
              let fin = tv.position(from: debut, offset: range.length),
              let plage = tv.textRange(from: debut, to: fin) else { return }
        tv.replace(plage, withText: texte)
        tv.selectedRange = selection
        surChangement?()
    }

    /// `**sélection**` ; sans sélection, les marques et le curseur entre elles ; déjà entourée, on
    /// les retire. Les espaces et retours aux bords de la sélection restent dehors, et plusieurs
    /// lignes s'entourent une à une : Markdown ne lit pas un gras qui passe une fin de ligne
    /// (Patrick, 19/12/2026 : « j'ai mis un chapitre en gras » — un paragraphe sélectionné avec
    /// son retour donnait « **texte\n** », astérisques visibles).
    private func entourer(_ tv: UITextView, _ m: String) {
        let ns = tv.text as NSString
        let r = Self.sansBlancsAuxBords(ns, tv.selectedRange)
        let n = (m as NSString).length
        if r.location >= n, r.location + r.length + n <= ns.length,
           ns.substring(with: NSRange(location: r.location - n, length: n)) == m,
           ns.substring(with: NSRange(location: r.location + r.length, length: n)) == m {
            let dedans = ns.substring(with: r)
            remplacer(tv, NSRange(location: r.location - n, length: r.length + 2 * n), par: dedans,
                      selection: NSRange(location: r.location - n, length: r.length))
            return
        }
        let dedans = ns.substring(with: r)
        if dedans.contains("\n") {
            let nouveau = dedans.components(separatedBy: "\n").map { Self.entourerLigne($0, m) }.joined(separator: "\n")
            remplacer(tv, r, par: nouveau, selection: NSRange(location: r.location, length: (nouveau as NSString).length))
            return
        }
        remplacer(tv, r, par: m + dedans + m, selection: NSRange(location: r.location + n, length: r.length))
    }

    /// La sélection sans les espaces ni les retours de ses bords (une sélection toute blanche reste
    /// telle quelle) : un paragraphe pris d'un triple toucher emporte son retour, et une marque posée
    /// après lui tombait sur la ligne suivante.
    static func sansBlancsAuxBords(_ ns: NSString, _ r: NSRange) -> NSRange {
        func blanc(_ i: Int) -> Bool {
            guard let u = UnicodeScalar(ns.character(at: i)) else { return false }
            return CharacterSet.whitespacesAndNewlines.contains(u)
        }
        var t = r
        while t.length > 0, blanc(t.location) { t.location += 1; t.length -= 1 }
        while t.length > 0, blanc(t.location + t.length - 1) { t.length -= 1 }
        return t.length > 0 ? t : r
    }

    /// Une ligne d'une sélection de plusieurs : sa marque de bloc (liste, case, citation) et ses
    /// blancs restent dehors ; une ligne vide, un titre (déjà en gras, et « **Titre** » devenait le
    /// titre affiché du document), un séparateur ou une clôture de code ne bougent pas.
    static func entourerLigne(_ l: String, _ m: String) -> String {
        if l.range(of: #"^\s*#{1,6}\s"#, options: .regularExpression) != nil { return l }
        let motif = #"^\s*(?:>\s*)*(?:#{1,6}\s+|[-*+]\s+(?:\[[ xX]\]\s+)?|\d+[.)]\s+)?"#
        let tete = l.range(of: motif, options: .regularExpression).map { String(l[$0]) } ?? ""
        var corps = String(l.dropFirst(tete.count))
        let blancs = corps.reversed().prefix { $0 == " " || $0 == "\t" }.count
        let queue = String(corps.suffix(blancs))
        corps = String(corps.dropLast(blancs))
        let nu = corps.trimmingCharacters(in: .whitespaces)
        if nu.isEmpty || nu.hasPrefix("```") || nu.hasPrefix("~~~")
            || nu.range(of: #"^([-*_])(\s*\1){2,}$"#, options: .regularExpression) != nil { return l }
        return tete + m + corps + m + queue
    }

    /// Pose (ou retire) une marque au début de chaque ligne sélectionnée.
    private func prefixer(_ tv: UITextView, marque: String? = nil, titre: Int? = nil,
                          liste: ListesMarkdown.Sorte? = nil) {
        let ns = tv.text as NSString
        // Une ligne vide prise au bord de la sélection ne devient pas un titre vide (« ## »).
        let plage = ns.lineRange(for: Self.sansBlancsAuxBords(ns, tv.selectedRange))
        var bloc = ns.substring(with: plage)
        let finLigne = bloc.hasSuffix("\n")
        if finLigne { bloc.removeLast() }
        var lignes = bloc.components(separatedBy: "\n")
        if let titre {
            let voulu = String(repeating: "#", count: titre) + " "
            lignes = lignes.map { l in
                if l.trimmingCharacters(in: .whitespaces).isEmpty && lignes.count > 1 { return l }
                let sans = l.replacingOccurrences(of: #"^#{1,6}\s+"#, with: "", options: .regularExpression)
                return l.hasPrefix(voulu) ? sans : voulu + sans
            }
        } else if let liste {
            lignes = ListesMarkdown.basculer(lignes, en: liste)
        } else if let marque {
            let motif = marque == "1. " ? #"^\s*\d+[.)]\s+"# : "^" + NSRegularExpression.escapedPattern(for: marque)
            // Une ligne vide seule n'est pas « déjà en liste » : le bouton y pose la marque.
            let toutes = lignes.contains { !$0.isEmpty }
                && lignes.allSatisfy { $0.isEmpty || $0.range(of: motif, options: .regularExpression) != nil }
            var n = 0
            lignes = lignes.map { l in
                if toutes { return l.replacingOccurrences(of: motif, with: "", options: .regularExpression) }
                if l.isEmpty && lignes.count > 1 { return l }
                n += 1
                return (marque == "1. " ? "\(n). " : marque) + l
            }
        }
        let nouveau = lignes.joined(separator: "\n") + (finLigne ? "\n" : "")
        let longueur = (nouveau as NSString).length - (finLigne ? 1 : 0)
        let selection = tv.selectedRange.length == 0
            ? NSRange(location: plage.location + longueur, length: 0)
            : NSRange(location: plage.location, length: longueur)
        remplacer(tv, plage, par: nouveau, selection: selection)
    }

    /// `[sélection](https://)`, l'adresse sélectionnée pour la taper.
    private func lien(_ tv: UITextView) {
        let ns = tv.text as NSString
        // « [texte\n](https://) » n'est pas un lien : le retour de la sélection reste dehors.
        let r = Self.sansBlancsAuxBords(ns, tv.selectedRange)
        let mots = ns.substring(with: r)
        let adresse = "https://"
        if mots.hasPrefix("http://") || mots.hasPrefix("https://") {
            remplacer(tv, r, par: "[](\(mots))", selection: NSRange(location: r.location + 1, length: 0))
        } else {
            let t = "[\(mots)](\(adresse))"
            let debutAdresse = r.location + 1 + (mots as NSString).length + 2
            remplacer(tv, r, par: t, selection: NSRange(location: debutAdresse, length: (adresse as NSString).length))
        }
    }

    /// Un bloc sur ses propres lignes, entouré de lignes vides.
    /// 1.7 — Un bloc de code du langage choisi (`ChoixLangageView`) : autour de la sélection, ou
    /// vide, le curseur dedans.
    // MARK: 1.7 — Le langage des blocs de code

    /// Le bloc de code du curseur : le bouton « { } » de la barre montre son badge.
    @Published private(set) var blocCodeCourant: BlocCodeSource?
    /// Un badge touché, dans le texte.
    var surBadgeLangage: ((BlocCodeSource) -> Void)?
    private var badgesSource: [UIButton] = []
    private var imagesBadges: [String: UIImage] = [:]
    private var attenteBadges: DispatchWorkItem?

    func suivreBlocCode() {
        guard let tv = vue else { return }
        let b = BlocCodeSource.autour(tv.selectedRange.location, dans: tv.text as NSString).flatMap { $0.special ? nil : $0 }
        if b != blocCodeCourant { blocCodeCourant = b }
    }

    /// Le bloc du texte qui correspond à un bloc touché dans l'aperçu : même langage, même code.
    func blocDuRendu(etiquette: String, code: String) -> BlocCodeSource? {
        guard let tv = vue else { return nil }
        let blocs = BlocCodeSource.dans(tv.text as NSString).filter { !$0.special && $0.etiquette.lowercased() == etiquette.lowercased() }
        let net = { (t: String) in t.trimmingCharacters(in: .whitespacesAndNewlines) }
        return blocs.first { net($0.contenu) == net(code) } ?? (blocs.count == 1 ? blocs[0] : nil)
    }

    /// Le mot du langage remplacé sur la ligne d'ouverture : « Annuler » le rétablit.
    func changerLangage(_ ancien: BlocCodeSource, en etiquette: String) {
        guard let tv = vue else { return }
        let ns = tv.text as NSString
        // Le texte a pu bouger pendant le choix : le bloc se retrouve par sa place, sinon par son code.
        let blocs = BlocCodeSource.dans(ns)
        guard let b = blocs.first(where: { $0.ouverture.location == ancien.ouverture.location && $0.etiquette == ancien.etiquette })
                ?? blocs.first(where: { $0.etiquette == ancien.etiquette && $0.contenu == ancien.contenu }) else { return }
        var mot = etiquette
        // « ```swift » collé aux accents graves ; un mot ajouté là où il n'y en avait pas aussi.
        if b.plageEtiquette.length == 0, mot.isEmpty { return }
        if b.plageEtiquette.length > 0, mot.isEmpty {
            mot = ""
        }
        let selection = tv.selectedRange
        let delta = (mot as NSString).length - b.plageEtiquette.length
        let nouvelle = selection.location > b.plageEtiquette.location
            ? NSRange(location: max(0, selection.location + delta), length: selection.length) : selection
        remplacer(tv, b.plageEtiquette, par: mot, selection: nouvelle)
        suivreBlocCode()
        poserBadgesSource()
    }

    /// Un badge à droite de chaque ligne ```langage du texte, qui ouvre le choix du langage.
    func planifierBadges() {
        attenteBadges?.cancel()
        let travail = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.poserBadgesSource() } }
        attenteBadges = travail
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: travail)
    }

    func poserBadgesSource() {
        guard let tv = vue else { return }
        let blocs = BlocCodeSource.dans(tv.text as NSString, limite: 80).filter { !$0.special }
        while badgesSource.count > blocs.count { badgesSource.removeLast().removeFromSuperview() }
        let cote: CGFloat = 22
        for (i, b) in blocs.enumerated() {
            let fin = b.ouverture.location + b.ouverture.length
            guard let position = tv.position(from: tv.beginningOfDocument, offset: fin) else { continue }
            let caret = tv.caretRect(for: position)
            guard caret.origin.x.isFinite, caret.origin.y.isFinite else { continue }
            let bouton: UIButton
            if i < badgesSource.count { bouton = badgesSource[i] } else {
                bouton = UIButton(type: .custom)
                bouton.imageView?.contentMode = .scaleAspectFit
                tv.addSubview(bouton)
                badgesSource.append(bouton)
            }
            bouton.setImage(imageBadge(b.langage), for: .normal)
            bouton.frame = CGRect(x: min(caret.maxX + 8, tv.bounds.width - cote - 6), y: caret.midY - cote / 2, width: cote, height: cote)
            bouton.accessibilityLabel = tr("Langage du bloc : %@", b.etiquette.isEmpty ? tr("Sans langage") : b.langage.nom)
            bouton.removeTarget(nil, action: nil, for: .allEvents)
            let debut = b.ouverture.location
            bouton.addAction(UIAction { [weak self] _ in
                guard let self, let tv = self.vue else { return }
                if let actuel = BlocCodeSource.dans(tv.text as NSString).first(where: { $0.ouverture.location == debut }) {
                    self.surBadgeLangage?(actuel)
                }
            }, for: .touchUpInside)
        }
    }

    private func imageBadge(_ l: LangageCode) -> UIImage? {
        if let i = imagesBadges[l.rawValue] { return i }
        let r = ImageRenderer(content: BadgeLangage(langage: l, taille: 22).padding(3))
        r.scale = vue?.traitCollection.displayScale ?? 3
        let i = r.uiImage
        imagesBadges[l.rawValue] = i
        return i
    }

    /// Le texte sélectionné, pour les statistiques ; nil sans sélection.
    func texteSelectionne() -> String? {
        guard let tv = vue, tv.selectedRange.length > 0 else { return nil }
        return (tv.text as NSString).substring(with: tv.selectedRange)
    }

    func insererBlocCode(_ etiquette: String) {
        guard let tv = vue else { return }
        let r = tv.selectedRange
        let ouverture = "```" + etiquette
        if r.length > 0 {
            let choisi = (tv.text as NSString).substring(with: r).trimmingCharacters(in: .newlines)
            insererBloc(tv, ouverture + "\n" + choisi + "\n```")
        } else {
            insererBloc(tv, ouverture + "\n\n```", curseur: (ouverture as NSString).length + 1)
        }
    }

    private func insererBloc(_ tv: UITextView, _ bloc: String, curseur: Int? = nil) {
        let ns = tv.text as NSString
        var r = tv.selectedRange
        // Le curseur au milieu d'une ligne écrite : le bloc va après elle, sans la couper (une image
        // posée dans « - Williams » cassait la liste).
        let ligne = ns.lineRange(for: NSRange(location: r.location, length: 0))
        let contenu = ns.substring(with: ligne).trimmingCharacters(in: .whitespacesAndNewlines)
        if r.length == 0, !contenu.isEmpty {
            var fin = ligne.location + ligne.length
            if fin > ligne.location, ns.character(at: fin - 1) == 10 /* \n */ { fin -= 1 }
            r = NSRange(location: fin, length: 0)
        }
        var avant = ""
        if r.location > 0 {
            let precedent = r.location >= 2 ? ns.substring(with: NSRange(location: r.location - 2, length: 2)) : ns.substring(to: r.location)
            avant = precedent.hasSuffix("\n\n") || precedent == "\n" && r.location == 1 ? "" : (precedent.hasSuffix("\n") ? "\n" : "\n\n")
        }
        // Les lignes vides qui suivent déjà le curseur comptent : pas de troisième ligne vide.
        let suite = ns.substring(with: NSRange(location: NSMaxRange(r), length: min(2, ns.length - NSMaxRange(r))))
        let apres = suite.hasPrefix("\n\n") ? "" : (suite.hasPrefix("\n") ? "\n" : "\n\n")
        let texte = avant + bloc + apres
        let position = r.location + (avant as NSString).length + (curseur ?? (bloc as NSString).length)
        remplacer(tv, r, par: texte, selection: NSRange(location: position, length: 0))
    }

    // MARK: La section du curseur

    func curseurBouge() {
        guard let tv = vue else { return }
        suivreBlocCode()
        let t = Self.titre(avant: tv.selectedRange.location, dans: tv.text as NSString)

        guard t != titreCourant else { return }
        titreCourant = t
        suivre()
    }

    /// L'aperçu montre le passage du texte en vue (`SynchroDefilement`) — avant, il sautait au
    /// titre de la section du curseur, et ne suivait pas le texte qu'on faisait défiler.
    func suivre() {
        guard apercuVisible else { return }
        synchro.alignerApercuSurTexte()
    }

    /// Le dernier titre `#` avant `position`.
    static func titre(avant position: Int, dans ns: NSString) -> String? {
        var fin = min(position, ns.length)
        while fin > 0 {
            let r = ns.range(of: "\n#", options: .backwards, range: NSRange(location: 0, length: fin))
            let debut: Int
            if r.location == NSNotFound {
                guard ns.length > 0, ns.character(at: 0) == 35 /* # */ else { return nil }
                debut = 0
            } else {
                debut = r.location + 1
            }
            let ligne = ns.substring(with: ns.lineRange(for: NSRange(location: debut, length: 0)))
            if let m = ligne.range(of: #"^#{1,6}\s+"#, options: .regularExpression) {
                return String(ligne[m.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if debut == 0 { return nil }
            fin = debut - 1
        }
        return nil
    }

    /// Un titre comparable à celui du sommaire rendu : sans Markdown, sans les # de fin, en minuscules.
    static func normaliser(_ t: String) -> String {
        var s = t.replacingOccurrences(of: #"\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: #"[*_`~]"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\s+#+\s*$"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

/// La vue TextKit 2 du texte Markdown, colorée.
struct EditeurTexte: UIViewRepresentable {
    @ObservedObject var session: SessionEdition
    var controleur: ControleurTexte
    var theme: ThemeEditeur
    var echelle: Double = 1

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        Surligneur.palette = theme.palette
        Surligneur.echelle = CGFloat(echelle)
        context.coordinator.echelle = echelle
        Surligneur.prompt = PromptDocument.estUnPrompt(entete: session.entete)
        context.coordinator.prompt = Surligneur.prompt
        context.coordinator.theme = theme
        let tv = VueTexteMarkdown(usingTextLayoutManager: true)
        tv.delegate = context.coordinator
        tv.backgroundColor = theme.palette.fond
        tv.font = Surligneur.police
        tv.textColor = theme.palette.texte
        tv.allowsEditingTextAttributes = false
        // Les images collées (une capture d'écran) ou glissées depuis une autre app : elles passent
        // par le choix « lien ou intégrée », pas dans le texte.
        let accepte = tv.pasteConfiguration ?? UIPasteConfiguration(forAccepting: NSString.self)
        accepte.addTypeIdentifiers(forAccepting: UIImage.self)
        // 1.7 : et les fichiers (un PDF, un document Word, un autre .md), qui deviennent des liens.
        accepte.addAcceptableTypeIdentifiers([UTType.data.identifier, UTType.fileURL.identifier])
        tv.pasteConfiguration = accepte
        tv.pasteDelegate = context.coordinator
        tv.textDropDelegate = context.coordinator
        tv.surMajTab = { [weak tv, weak coordinateur = context.coordinator] in
            if let tv { coordinateur?.reculerNiveau(tv) }
        }
        tv.surRemplacement = { [weak tv, weak coordinateur = context.coordinator] r, t in
            guard let tv else { return }
            let nouveau = (tv.text as NSString).replacingCharacters(in: r, with: t)
            coordinateur?.appliquer(tv, ListesMarkdown.Edition(texte: nouveau, curseur: r.location + (t as NSString).length))
        }
        tv.surCollerImage = { [weak controleur = controleur] p in
            ImageRecue.charger(p) { img in MainActor.assumeIsolated { controleur?.surImageRecue?(img) } }
        }
        // Le Markdown se tape tel quel : pas de « — » à la place de « --- », pas de guillemets
        // retournés dans un bloc de code.
        tv.smartDashesType = .no
        tv.smartQuotesType = .no
        tv.smartInsertDeleteType = .no
        // Pas d'outils d'écriture du système (TACHES-1.7, point 1 ter) : ils peuvent passer par
        // Private Cloud Compute ou par l'extension ChatGPT, réglée dans le système, hors de la vue de
        // l'app. « Retoucher la sélection » les remplace, sur l'appareil.
        tv.writingToolsBehavior = .none
        tv.autocapitalizationType = .sentences
        tv.keyboardDismissMode = .interactive
        tv.alwaysBounceVertical = true
        tv.textContainerInset = UIEdgeInsets(top: 18, left: 14, bottom: 80, right: 14)
        tv.text = session.corps
        Surligneur.colorer(tv.textStorage, dans: NSRange(location: 0, length: tv.textStorage.length))
        tv.typingAttributes = Surligneur.base
        controleur.vue = tv
        controleur.synchro.texte = tv
        controleur.planifierBadges()
        tv.surMiseEnPage = { [weak controleur] in controleur?.planifierBadges() }
        session.vueTexte = tv
        controleur.surChangement = { [weak tv, weak coordinator = context.coordinator] in
            guard let tv else { return }
            coordinator?.apresChangement(tv)
        }
        context.coordinator.revision = session.revision
        // Le curseur en tête, le haut du document en vue. Le clavier ne vient de lui-même que pour un
        // document presque vide (« Nouveau document ») : ailleurs, on relit avant d'écrire.
        tv.selectedRange = NSRange(location: 0, length: 0)
        DispatchQueue.main.async {
            tv.setContentOffset(CGPoint(x: 0, y: -tv.adjustedContentInset.top), animated: false)
            if (tv.text as NSString).length < 400 {
                tv.selectedRange = NSRange(location: (tv.text as NSString).length, length: 0)
                tv.becomeFirstResponder()
            }
        }
        return tv
    }

    func updateUIView(_ tv: UITextView, context: Context) {
        // 1.7 : le document devient un prompt, ou cesse de l'être (menu Document) : recoloré.
        let estPrompt = PromptDocument.estUnPrompt(entete: session.entete)
        Surligneur.prompt = estPrompt
        if context.coordinator.prompt != estPrompt {
            context.coordinator.prompt = estPrompt
            let selection = tv.selectedRange
            Surligneur.colorer(tv.textStorage, dans: NSRange(location: 0, length: tv.textStorage.length))
            tv.selectedRange = selection
            tv.typingAttributes = Surligneur.base
        }
        // Un autre thème, une autre taille : tout le texte est recoloré.
        if context.coordinator.theme != theme || context.coordinator.echelle != echelle {
            context.coordinator.theme = theme
            context.coordinator.echelle = echelle
            Surligneur.palette = theme.palette
            Surligneur.echelle = CGFloat(echelle)
            tv.font = Surligneur.police
            tv.backgroundColor = theme.palette.fond
            let selection = tv.selectedRange
            Surligneur.colorer(tv.textStorage, dans: NSRange(location: 0, length: tv.textStorage.length))
            tv.selectedRange = selection
            tv.typingAttributes = Surligneur.base
        }
        // Le texte vient d'ailleurs (« Prendre l'autre ») : on le relit.
        if context.coordinator.revision != session.revision {
            context.coordinator.revision = session.revision
            let selection = tv.selectedRange, defilement = tv.contentOffset
            let ancienTexte = (tv.text ?? "") as NSString
            let avant = ancienTexte.length
            // 1.7 (Atelier) : le passage d'avant une écriture d'assistant, pour que ⌘Z la défasse.
            var annulation: (plage: NSRange, avant: String, ecrit: String)?
            if let e = session.ecritureAssistant, e.revision == session.revision {
                let ancien = tv.text as NSString, nouveau = session.corps as NSString
                let ancienne = NSRange(location: e.plage.location, length: e.plage.length - (nouveau.length - ancien.length))
                if ancienne.length >= 0, NSMaxRange(ancienne) <= ancien.length, NSMaxRange(e.plage) <= nouveau.length {
                    annulation = (e.plage, ancien.substring(with: ancienne), nouveau.substring(with: e.plage))
                }
            }
            tv.text = session.corps
            if let annulation {
                let coordinateur = context.coordinator
                tv.undoManager?.registerUndo(withTarget: tv) { cible in
                    let ns = cible.text as NSString
                    guard NSMaxRange(annulation.plage) <= ns.length, ns.substring(with: annulation.plage) == annulation.ecrit,
                          let debut = cible.position(from: cible.beginningOfDocument, offset: annulation.plage.location),
                          let fin = cible.position(from: debut, offset: annulation.plage.length),
                          let r = cible.textRange(from: debut, to: fin) else { return }
                    cible.replace(r, withText: annulation.avant)
                    MainActor.assumeIsolated { coordinateur.apresChangement(cible) }
                }
                tv.undoManager?.setActionName(tr("Écriture de l’assistant"))
            }
            Surligneur.colorer(tv.textStorage, dans: NSRange(location: 0, length: tv.textStorage.length))
            tv.typingAttributes = Surligneur.base
            controleur.planifierBadges()
            // Le curseur reste où l'utilisateur l'avait, décalé si le texte a changé avant lui ; dans
            // le passage que l'assistant vient de réécrire, il va à la fin du nouveau texte.
            let n = (tv.text as NSString).length
            var place = selection.location
            if let e = session.ecritureAssistant, e.revision == session.revision, place >= e.plage.location {
                let ancienneFin = NSMaxRange(e.plage) - (n - avant)
                place = place >= ancienneFin ? place + n - avant : NSMaxRange(e.plage)
            } else if place > 0 {
                // 1.7 — Un texte fusionné avec celui d'un autre appareil (ou repris) : le curseur reste
                // dans son paragraphe, décalé par ce qui a changé avant lui.
                place = FusionTextes.deplacer(place, de: ancienTexte as String, vers: tv.text ?? "")
            }
            tv.selectedRange = NSRange(location: min(max(0, place), n), length: 0)
            // 1.7 (Atelier) : l'assistant vient d'écrire — le passage touché en vue, éclairé un
            // instant ; sinon, on reste où l'on était.
            if let e = session.ecritureAssistant, e.revision == session.revision {
                Self.montrer(e.plage, dans: tv)
            } else {
                tv.setContentOffset(defilement, animated: false)
            }
        }
    }

    /// Fait défiler jusqu'au passage écrit par l'assistant et l'éclaire en orange, puis l'éclairage
    /// s'efface ; le curseur de l'utilisateur ne bouge pas. Un passage vide (un retrait) : sa place
    /// seulement.
    static func montrer(_ plage: NSRange, dans tv: UITextView) {
        let n = tv.textStorage.length
        let p = NSRange(location: min(plage.location, n), length: min(plage.length, n - min(plage.location, n)))
        DispatchQueue.main.async { tv.scrollRangeToVisible(p) }
        guard p.length > 0 else { return }
        let orange = UIColor(red: 0xE8 / 255, green: 0x97 / 255, blue: 0x2E / 255, alpha: 0.3)
        tv.textStorage.addAttribute(.backgroundColor, value: orange, range: p)
        let texte = tv.text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak tv] in
            guard let tv, tv.text == texte else { return }
            // Recoloré, pas seulement effacé : les blocs de code gardent leur fond. Tout le texte,
            // comme après une frappe (13/12/2026, Patrick : formats et couleurs faux après une
            // écriture d'assistant, justes à la réouverture) — un bloc de code ou un commentaire
            // qui commence avant le passage perdait sa couleur.
            let selection = tv.selectedRange
            Surligneur.colorer(tv.textStorage, dans: Self.plageARecolorer(tv, autour: p))
            tv.selectedRange = selection
            tv.typingAttributes = Surligneur.base
        }
    }

    /// Ce qu'on recolore après un changement : tout le texte jusqu'à 120 000 caractères (un bloc de
    /// code, un commentaire ou un prompt peut s'ouvrir loin avant) ; au-delà, 2 000 caractères de
    /// part et d'autre.
    static func plageARecolorer(_ tv: UITextView, autour t: NSRange) -> NSRange {
        let longueur = tv.textStorage.length
        guard longueur >= 120_000 else { return NSRange(location: 0, length: longueur) }
        let ns = tv.textStorage.string as NSString
        let debut = max(0, min(t.location, longueur) - 2_000)
        let fin = min(longueur, t.location + t.length + 2_000)
        return ns.paragraphRange(for: NSRange(location: debut, length: fin - debut))
    }

    final class Coordinator: NSObject, UITextViewDelegate, UITextPasteDelegate, UITextDropDelegate {
        let parent: EditeurTexte
        var revision = 0
        var theme: ThemeEditeur = .document
        var echelle: Double = 1
        /// Le document était un prompt au dernier coloriage.
        var prompt = false
        /// Ce que la dernière frappe a touché, pour ne recolorer que ses paragraphes.
        private var touche: NSRange?
        private var minuterieCurseur: DispatchWorkItem?

        init(_ parent: EditeurTexte) { self.parent = parent }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            touche = NSRange(location: range.location, length: (text as NSString).length)
            parent.controleur.cliquer(text)
            // Les listes et les citations, comme dans les éditeurs Markdown de référence
            // (ListesMarkdown) : Retour reprend la marque, Effacer juste après la retire, Tab change
            // le niveau.
            guard textView.markedTextRange == nil, textView.selectedRange.length == 0 else { return true }
            let ed: ListesMarkdown.Edition?
            switch text {
            case "\n" where range.length == 0:
                ed = ListesMarkdown.retour(textView.text, a: range.location)
            case "" where range.length == 1 && NSMaxRange(range) == textView.selectedRange.location:
                ed = ListesMarkdown.effacer(textView.text, a: NSMaxRange(range))
            case "\t" where range.length == 0:
                ed = ListesMarkdown.niveau(textView.text, a: range.location, sens: 1)
            default:
                ed = nil
            }
            guard let ed else { return true }
            appliquer(textView, ed)
            return false
        }

        /// Maj-Tab, depuis la vue de texte.
        func reculerNiveau(_ tv: UITextView) {
            guard tv.markedTextRange == nil, tv.selectedRange.length == 0,
                  let ed = ListesMarkdown.niveau(tv.text, a: tv.selectedRange.location, sens: -1) else { return }
            appliquer(tv, ed)
        }

        /// Ne remplace que la partie qui change : un seul geste à annuler.
        func appliquer(_ tv: UITextView, _ ed: ListesMarkdown.Edition) {
            let ancien = Array((tv.text ?? "").utf16), nouveau = Array(ed.texte.utf16)
            var debut = 0
            while debut < ancien.count, debut < nouveau.count, ancien[debut] == nouveau[debut] { debut += 1 }
            var fa = ancien.count, fn = nouveau.count
            while fa > debut, fn > debut, ancien[fa - 1] == nouveau[fn - 1] { fa -= 1; fn -= 1 }
            let insere = (ed.texte as NSString).substring(with: NSRange(location: debut, length: fn - debut))
            guard let d = tv.position(from: tv.beginningOfDocument, offset: debut),
                  let f = tv.position(from: d, offset: fa - debut),
                  let plage = tv.textRange(from: d, to: f) else { return }
            touche = NSRange(location: debut, length: fn - debut)
            tv.replace(plage, withText: insere)
            tv.selectedRange = NSRange(location: min(ed.curseur, (tv.text as NSString).length), length: 0)
            apresChangement(tv)
        }

        func textViewDidChange(_ textView: UITextView) { apresChangement(textView) }

        func apresChangement(_ tv: UITextView) {
            // Une saisie en cours (japonais, chinois…) : on ne touche à rien avant qu'elle soit choisie.
            guard tv.markedTextRange == nil else { return }
            parent.controleur.planifierBadges()
            let plage = EditeurTexte.plageARecolorer(tv, autour: touche ?? tv.selectedRange)
            touche = nil
            let selection = tv.selectedRange
            Surligneur.colorer(tv.textStorage, dans: plage)
            tv.selectedRange = selection
            tv.typingAttributes = Surligneur.base
            parent.session.texteChange(tv.text)
            parent.controleur.synchro.texteChange()
            textViewDidChangeSelection(tv)
        }

        /// Le texte défile : l'aperçu le suit.
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            parent.controleur.synchro.texteDefile()
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            minuterieCurseur?.cancel()
            let travail = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated { self?.parent.controleur.curseurBouge() }
            }
            minuterieCurseur = travail
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: travail)
        }

        /// « Décrire l'image… » dans le menu contextuel, quand le curseur est sur une image.
        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange,
                      suggestedActions: [UIMenuElement]) -> UIMenu? {
            let controleur = parent.controleur
            var ajouts: [UIMenuElement] = []
            if controleur.imageSousLeCurseur() != nil {
                ajouts.append(UIAction(title: tr("Décrire l’image…"), image: UIImage(systemName: "text.viewfinder")) { _ in
                    controleur.surDecrireImage?()
                })
            }
            if range.length > 0 {
                ajouts.append(UIAction(title: tr("Carte des lieux"), image: UIImage(systemName: "map")) { _ in
                    controleur.surCarte?()
                })
            }
            if range.length > 0, InsertionIA.disponible || OptionPCC.disponible {
                ajouts.append(UIAction(title: tr("Illustrer…"), image: UIImage(systemName: "paintbrush.pointed")) { _ in
                    controleur.surIllustrer?()
                })
            }
            if range.length > 0, InsertionIA.disponible {
                ajouts.append(UIMenu(title: tr("Retoucher"), image: UIImage(systemName: "wand.and.stars"),
                                     children: Retouche.menu.map { r in
                    UIAction(title: r.libelle, image: UIImage(systemName: r.symbole)) { _ in controleur.surRetoucher?(r) }
                }))
            }
            guard !ajouts.isEmpty else { return nil }
            return UIMenu(children: suggestedActions + ajouts)
        }

        // MARK: Coller ou déposer une image

        /// Vrai pendant un dépôt venu d'une autre app : un lien web y devient un lien Markdown
        /// (coller une adresse, ou la déplacer dans le texte, la laisse telle quelle).
        private var depotExterieur = false

        func textPasteConfigurationSupporting(_ textPasteConfigurationSupporting: any UITextPasteConfigurationSupporting,
                                              transform item: UITextPasteItem) {
            let p = item.itemProvider
            if FichierDepose.estFichier(p) {
                item.setNoResult()
                let controleur = parent.controleur
                FichierDepose.charger(p) { f in
                    DispatchQueue.main.async { MainActor.assumeIsolated { controleur.surFichierRecu?(f) } }
                }
                return
            }
            guard ImageRecue.estImage(p) else {
                if depotExterieur, LienDepose.estLienWeb(p) {
                    LienDepose.markdown(p) { md in
                        if let md { item.setResult(string: md) } else { item.setDefaultResult() }
                    }
                } else {
                    item.setDefaultResult()
                }
                return
            }
            item.setNoResult()
            let controleur = parent.controleur
            ImageRecue.charger(item.itemProvider) { img in
                MainActor.assumeIsolated { controleur.surImageRecue?(img) }
            }
        }

        func textDroppableView(_ textDroppableView: any UIView & UITextDroppable,
                               proposalForDrop drop: any UITextDropRequest) -> UITextDropProposal {
            guard drop.dropSession.hasItemsConforming(toTypeIdentifiers: [UTType.image.identifier])
                    || Self.porteDesFichiers(drop.dropSession) else {
                return drop.suggestedProposal
            }
            let p = UITextDropProposal(operation: .copy)
            p.dropAction = .insert
            return p
        }

        /// L'image déposée se place là où le doigt l'a lâchée.
        func textDroppableView(_ textDroppableView: any UIView & UITextDroppable,
                               willPerformDrop drop: any UITextDropRequest) {
            depotExterieur = drop.dropSession.localDragSession == nil
            guard let tv = textDroppableView as? UITextView,
                  drop.dropSession.hasItemsConforming(toTypeIdentifiers: [UTType.image.identifier])
                    || Self.porteDesFichiers(drop.dropSession),
                  let r = tv.textRange(from: drop.dropPosition, to: drop.dropPosition) else { return }
            tv.selectedTextRange = r
        }

        /// Un dépôt venu d'ailleurs qui porte au moins un fichier (pas une image).
        private static func porteDesFichiers(_ session: any UIDropSession) -> Bool {
            session.localDragSession == nil && session.items.contains { FichierDepose.estFichier($0.itemProvider) }
        }

        func textDroppableView(_ textDroppableView: any UIView & UITextDroppable,
                               dropSessionDidEnd session: any UIDropSession) {
            depotExterieur = false
        }
    }
}

/// La vue de texte, qui propose « Coller » aussi quand le presse-papiers ne tient qu'une image (une
/// capture d'écran) : UITextView ne le fait pas quand il n'accepte pas d'attributs.
final class VueTexteMarkdown: UITextView {
    var surCollerImage: ((NSItemProvider) -> Void)?
    /// 1.7 : la largeur a changé (rotation, pliage du Duo) : les badges des blocs de code se replacent.
    var surMiseEnPage: (() -> Void)?
    private var largeurPosee: CGFloat = 0
    override func layoutSubviews() {
        super.layoutSubviews()
        if abs(bounds.width - largeurPosee) > 0.5 { largeurPosee = bounds.width; surMiseEnPage?() }
    }

    private var imageSeule: Bool {
        let pb = UIPasteboard.general
        return pb.hasImages && !pb.hasStrings && !pb.hasURLs
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(paste(_:)), isEditable, imageSeule { return true }
        return super.canPerformAction(action, withSender: sender)
    }

    /// Maj-Tab sur un clavier physique : l'élément de liste remonte d'un niveau.
    var surMajTab: (() -> Void)?
    /// Un remplacement fait par la vue elle-même (une adresse collée sur une sélection).
    var surRemplacement: ((NSRange, String) -> Void)?

    override var keyCommands: [UIKeyCommand]? {
        let majTab = UIKeyCommand(input: "\t", modifierFlags: .shift, action: #selector(reculerNiveau))
        majTab.wantsPriorityOverSystemBehavior = true
        return (super.keyCommands ?? []) + [majTab]
    }

    @objc private func reculerNiveau() { surMajTab?() }

    override func paste(_ sender: Any?) {
        // Une adresse collée sur une sélection devient un lien, comme dans les commentaires de GitHub.
        let r = selectedRange
        if r.length > 0, UIPasteboard.general.hasStrings, let c = UIPasteboard.general.string,
           let lien = ListesMarkdown.lienColle(selection: (text as NSString).substring(with: r), colle: c) {
            surRemplacement?(r, lien)
            return
        }
        // 1.7 : des lignes `id:` / `marker:` copiées sans leurs accents graves (le bouton Copier
        // d'un bloc de code chez Siri) se collent en carte (`CarteDesLieux.entourerCartesNues`).
        if UIPasteboard.general.hasStrings, let c = UIPasteboard.general.string,
           let carte = CarteDesLieux.entourerCartesNues(c) {
            let ns = text as NSString
            var t = carte
            if r.location > 0, ns.character(at: r.location - 1) != 10 { t = "\n" + t }
            let apres = NSMaxRange(r)
            if apres < ns.length, ns.character(at: apres) != 10 { t += "\n" }
            surRemplacement?(r, t)
            return
        }
        if imageSeule, let p = UIPasteboard.general.itemProviders.first(where: {
            $0.hasItemConformingToTypeIdentifier(UTType.image.identifier)
        }) {
            surCollerImage?(p)
            return
        }
        super.paste(sender)
    }
}

/// Une image venue du presse-papiers ou d'un glisser-déposer.
enum ImageRecue {
    /// Une image, et non du texte riche qui en contient (une sélection de Notes ou d'une page se
    /// colle en texte). L'adresse qui accompagne une image glissée depuis Safari ne compte pas.
    nonisolated static func estImage(_ p: NSItemProvider) -> Bool {
        p.hasItemConformingToTypeIdentifier(UTType.image.identifier)
            && !p.hasItemConformingToTypeIdentifier(UTType.rtf.identifier)
            && !p.hasItemConformingToTypeIdentifier(UTType.flatRTFD.identifier)
            && !p.hasItemConformingToTypeIdentifier(UTType.rtfd.identifier)
            && !p.hasItemConformingToTypeIdentifier(UTType.html.identifier)
    }

    /// Lit les octets de l'image ; `fin` est appelé sur le fil principal, seulement si c'est lu.
    nonisolated static func charger(_ p: NSItemProvider, fin: @escaping @Sendable (ImageChoisie) -> Void) {
        let types = p.registeredTypeIdentifiers.filter { UTType($0)?.conforms(to: .image) == true }
        guard let id = types.first else { return }
        let suggere = p.suggestedName.map { ($0 as NSString).deletingPathExtension }
        let nom: String
        if let suggere, nomLisible(suggere) {
            nom = suggere
        } else {
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd-HHmmss"
            nom = "image-" + f.string(from: Date())
        }
        // L'adresse web de l'image (glissée depuis Safari) : « Lien » peut la garder telle quelle.
        let finAvecAdresse: @Sendable (ImageChoisie) -> Void = { img in
            guard p.canLoadObject(ofClass: URL.self) else { DispatchQueue.main.async { fin(img) }; return }
            _ = p.loadObject(ofClass: URL.self) { u, _ in
                var img = img
                if let u, ["http", "https"].contains(u.scheme?.lowercased() ?? "") { img.adresseWeb = u }
                DispatchQueue.main.async { fin(img) }
            }
        }
        let lireOctets: @Sendable () -> Void = {
            p.loadDataRepresentation(forTypeIdentifier: id) { data, _ in
                guard let data, !data.isEmpty else { return }
                finAvecAdresse(ImageChoisie(octets: data, type: UTType(id), nom: nom))
            }
        }
        // Un fichier glissé depuis Fichiers ou le Finder : lu à sa place, pour qu'une image déjà
        // dans le coffre soit liée sans copie.
        guard p.hasRepresentationConforming(toTypeIdentifier: id, fileOptions: .openInPlace) else {
            lireOctets(); return
        }
        p.loadInPlaceFileRepresentation(forTypeIdentifier: id) { u, enPlace, _ in
            guard let u, enPlace else { lireOctets(); return }
            let ouvert = u.startAccessingSecurityScopedResource()
            defer { if ouvert { u.stopAccessingSecurityScopedResource() } }
            var lu: Data?
            NSFileCoordinator().coordinate(readingItemAt: u, options: [], error: nil) { c in lu = try? Data(contentsOf: c) }
            guard let lu, !lu.isEmpty else { lireOctets(); return }
            let img = ImageChoisie(octets: lu, type: UTType(id), nom: u.deletingPathExtension().lastPathComponent, fichier: u)
            DispatchQueue.main.async { fin(img) }
        }
    }
}

extension ImageRecue {
    /// Un nom qu'on peut donner au fichier : pas la fin d'une image `data:` glissée depuis une page
    /// (« 2Q== »), ni une suite sans lettre.
    nonisolated static func nomLisible(_ n: String) -> Bool {
        let n = n.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, n.count <= 80, !n.contains("="), !n.contains("/"), !n.contains("+") else { return false }
        return n.contains { $0.isLetter }
    }
}

/// Un lien web glissé depuis Safari ou une autre app : il devient `[titre](adresse)`.
enum LienDepose {
    nonisolated static func estLienWeb(_ p: NSItemProvider) -> Bool {
        p.hasItemConformingToTypeIdentifier(UTType.url.identifier)
            && !p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
    }

    /// `fin` reçoit le lien Markdown, ou nil si ce n'est pas une adresse web.
    nonisolated static func markdown(_ p: NSItemProvider, fin: @escaping @Sendable (String?) -> Void) {
        let titre = p.suggestedName
        _ = p.loadObject(ofClass: URL.self) { u, _ in
            guard let u, ["http", "https"].contains(u.scheme?.lowercased() ?? "") else { fin(nil); return }
            var t = (titre ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if t.isEmpty || t == u.absoluteString { t = u.host() ?? u.absoluteString }
            t = t.replacingOccurrences(of: "[", with: "\\[").replacingOccurrences(of: "]", with: "\\]")
            fin("[\(t)](\(u.absoluteString))")
        }
    }
}

// MARK: - Les couleurs du Markdown

/// Colore le Markdown sans le changer : titres, gras, italique, listes, liens, code, citations,
/// tableaux, commentaires (les notes de l'orateur, en gris) et images repliées.
enum Surligneur {
    /// Le thème du texte (`ThemesEditeur.swift`), posé par la vue avant de colorer.
    nonisolated(unsafe) static var palette = ThemeEditeur.courant.palette
    /// La taille choisie dans Affichage (`TailleEditeur`), posée par la vue avant de colorer.
    nonisolated(unsafe) static var echelle: CGFloat = 1
    static var taille: CGFloat { UIFont.preferredFont(forTextStyle: .body).pointSize * echelle }
    static var police: UIFont { fonte(.regular) }
    static var mono: UIFont {
        UIFont.monospacedSystemFont(ofSize: taille * 0.92, weight: .regular)
    }
    static let accent = UIColor(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255, alpha: 1)

    /// La police du thème : proportionnelle, ou en chasse fixe pour les thèmes « code ».
    static func fonte(_ poids: UIFont.Weight, echelle: CGFloat = 1) -> UIFont {
        palette.mono ? UIFont.monospacedSystemFont(ofSize: taille * 0.92 * echelle, weight: poids)
                     : UIFont.systemFont(ofSize: taille * echelle, weight: poids)
    }

    static var base: [NSAttributedString.Key: Any] {
        let p = NSMutableParagraphStyle()
        p.lineSpacing = 3
        return [.font: police, .foregroundColor: palette.texte, .paragraphStyle: p]
    }

    private static func re(_ motif: String, _ options: NSRegularExpression.Options = [.anchorsMatchLines]) -> NSRegularExpression {
        try! NSRegularExpression(pattern: motif, options: options)
    }

    private static let titre = re(#"^(#{1,6})[ \t]+.*$"#)
    private static let separateur = re(#"^[ \t]*([-*_])([ \t]*\1){2,}[ \t]*$"#)
    private static let marqueListe = re(#"^[ \t]*(?:[-*+]|\d+[.)])[ \t]+(?:\[[ xX]\][ \t]+)?"#)
    private static let citation = re(#"^[ \t]*>.*$"#)
    private static let gras = re(#"(\*\*|__)(?=\S)(.+?)(?<=\S)\1"#)
    private static let italique = re(#"(?<![*_\w])([*_])(?=[^\s*_])(.+?)(?<=[^\s*_])\1(?![*_\w])"#)
    private static let barre = re(#"~~(?=\S)(.+?)(?<=\S)~~"#)
    private static let codeEnLigne = re(#"(`+)[^`\n]+?\1"#)
    private static let lien = re(#"!?\[[^\]\n]*\]\([^)\n]*\)"#)
    private static let adresse = re(#"\]\(([^)\n]*)\)"#)
    private static let wiki = re(#"\[\[[^\]\n]+\]\]"#)
    private static let reference = re(#"^[ \t]*\[[^\]\n]+\]:.*$"#)
    private static let tableau = re(#"^[ \t]*\|.*\|[ \t]*$"#)
    /// Une clôture de quatre accents graves (````prompt) garde ses blocs intérieurs à trois.
    private static let blocCode = re(#"^[ \t]*(`{3,}|~{3,})[^\n]*\n[\s\S]*?(?:^[ \t]*\1[ \t]*$|\z)"#)
    private static let commentaire = re(#"<!--[\s\S]*?(?:-->|\z)"#, [])
    private static let image = re(#"⟦image \d+⟧"#, [])

    // MARK: Le prompt, coloré comme un langage

    /// 1.7 — Le document est un prompt (`type: prompt` dans l'en-tête) : posé par la vue, comme la
    /// palette. Patrick, 13/12/2026 : « une colorisation adaptée au prompt, du style langage de code ».
    /// Les mêmes couleurs que le bloc ```prompt du lecteur (`coloration.js`).
    nonisolated(unsafe) static var prompt = false
    private static let promptBalise = UIColor.dyn(0x1D6A9E, 0x7DC4E4)
    private static let promptRole = UIColor.dyn(0x9C3F86, 0xF4A6D7)
    private static let promptCri = UIColor.dyn(0xC2281F, 0xFF7B72)
    private static let promptVariable = UIColor.dyn(0xB4500F, 0xF5B565)
    private static let pBalise = re(#"</?[A-Za-z][\w.-]*(?:\s[^<>\n]*)?/?>"#, [])
    private static let pVariable = re(#"\{\{\s*[^{}\n]{1,60}?\s*\}\}"#, [])
    private static let pRole = re(#"^[ \t]*(?:System|User|Assistant|Human|Developer|AI|Système|Utilisateur|Développeur|Rôle|Role|Rolle|Benutzer|Sistema|Usuario|Utente)[ \t]*:"#)
    private static let pCri = re("(?<![\\p{L}\\p{N}])(?:" + PromptDocument.motsQuiCrient.sorted { $0.count > $1.count }
        .map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|") + ")(?![\\p{L}\\p{N}])", [])
    private static let pTitre = re(#"^[ \t]*#{1,6}[ \t].*$"#)
    /// Un bloc ```prompt dans n'importe quel document.
    private static let blocPrompt = re(#"^[ \t]*(`{3,}|~{3,})[ \t]*(?:prompt|prompts|llm|system-prompt)[ \t]*\n[\s\S]*?(?:^[ \t]*\1[ \t]*$|\z)"#,
                                       [.anchorsMatchLines, .caseInsensitive])

    /// Les balises, les `{{variables}}`, les rôles (« System: ») et les mots qui crient ; dans un
    /// bloc de code, aussi les rubriques, que le Markdown n'y colore pas.
    private static func colorerPrompt(_ s: NSTextStorage, _ texte: String, dans plage: NSRange, bloc: Bool) {
        guard plage.length > 0 else { return }
        let fort = bloc ? UIFont.monospacedSystemFont(ofSize: taille * 0.92, weight: .semibold) : fonte(.semibold)
        func chaque(_ r: NSRegularExpression, _ faire: (NSRange) -> Void) {
            r.enumerateMatches(in: texte, range: plage) { m, _, _ in if let m { faire(m.range) } }
        }
        if bloc {
            chaque(pTitre) { s.addAttributes([.foregroundColor: palette.titre, .font: fort], range: $0) }
        }
        chaque(pBalise) { s.addAttribute(.foregroundColor, value: promptBalise, range: $0) }
        chaque(pRole) { s.addAttributes([.foregroundColor: promptRole, .font: fort], range: $0) }
        chaque(pVariable) {
            s.addAttributes([.foregroundColor: promptVariable, .font: fort,
                             .backgroundColor: accent.withAlphaComponent(0.16)], range: $0)
        }
        chaque(pCri) { s.addAttributes([.foregroundColor: promptCri, .font: fort], range: $0) }
    }

    static func colorer(_ s: NSTextStorage, dans plage: NSRange) {
        guard plage.length > 0 || s.length == 0 else { return }
        let texte = s.string
        let pal = palette
        let police = Self.police
        s.beginEditing()
        s.setAttributes(base, range: plage)
        func chaque(_ r: NSRegularExpression, _ faire: (NSTextCheckingResult) -> Void) {
            r.enumerateMatches(in: texte, range: plage) { m, _, _ in if let m { faire(m) } }
        }
        chaque(titre) { m in
            let niveau = m.range(at: 1).length
            let echelle: CGFloat = pal.titresGrands ? [1.45, 1.3, 1.17, 1.08, 1.0, 1.0][niveau - 1] : 1
            s.addAttributes([.font: fonte(.bold, echelle: echelle), .foregroundColor: pal.titre], range: m.range)
            s.addAttribute(.foregroundColor, value: pal.marque, range: m.range(at: 1))
        }
        chaque(separateur) { s.addAttribute(.foregroundColor, value: pal.adresse, range: $0.range) }
        chaque(marqueListe) { s.addAttribute(.foregroundColor, value: pal.marque, range: $0.range) }
        chaque(citation) { s.addAttribute(.foregroundColor, value: pal.citation, range: $0.range) }
        chaque(gras) { m in
            s.addAttribute(.font, value: fonte(.bold), range: m.range)
            if let c = pal.gras { s.addAttribute(.foregroundColor, value: c, range: m.range) }
        }
        chaque(italique) { m in
            if let d = police.fontDescriptor.withSymbolicTraits(.traitItalic) {
                s.addAttribute(.font, value: UIFont(descriptor: d, size: police.pointSize), range: m.range)
            }
            if let c = pal.italique { s.addAttribute(.foregroundColor, value: c, range: m.range) }
        }
        chaque(barre) { s.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: $0.range) }
        chaque(lien) { m in
            s.addAttribute(.foregroundColor, value: pal.lien, range: m.range)
        }
        chaque(adresse) { m in
            s.addAttribute(.foregroundColor, value: pal.adresse, range: m.range(at: 1))
        }
        chaque(wiki) { s.addAttribute(.foregroundColor, value: pal.lien, range: $0.range) }
        chaque(reference) { s.addAttribute(.foregroundColor, value: pal.adresse, range: $0.range) }
        chaque(tableau) { s.addAttribute(.font, value: mono, range: $0.range) }
        // Un document prompt : ses balises, variables, rôles et cris, sauf dans le code (recoloré après).
        if prompt { colorerPrompt(s, texte, dans: plage, bloc: false) }
        chaque(codeEnLigne) { m in
            s.addAttributes([.font: mono, .foregroundColor: pal.code, .backgroundColor: pal.codeFond], range: m.range)
        }
        chaque(blocCode) { m in
            s.addAttributes([.font: mono, .foregroundColor: pal.code, .backgroundColor: pal.codeFond],
                            range: m.range)
        }
        // Un bloc ```prompt, dans tout document : coloré comme un langage, sur le fond du code.
        chaque(blocPrompt) { m in
            colorerPrompt(s, texte, dans: NSIntersectionRange(m.range, plage), bloc: true)
            s.addAttribute(.backgroundColor, value: pal.codeFond, range: NSIntersectionRange(m.range, plage))
        }
        // Les commentaires : les notes de l'orateur et les marques de l'app, en gris.
        chaque(commentaire) { m in
            s.addAttributes([.foregroundColor: pal.commentaire, .font: police, .backgroundColor: UIColor.clear],
                            range: m.range)
        }
        chaque(image) { m in
            s.addAttributes([.foregroundColor: pal.adresse, .backgroundColor: pal.codeFond,
                             .font: fonte(.medium, echelle: 0.9)], range: m.range)
        }
        s.endEditing()
    }
}

/// 1.7 — La pliure du Duo, lue dans les régions de division du système (comme le livre du
/// lecteur) ; nil ailleurs.
private struct LecturePliure: ViewModifier {
    @Binding var region: CGRect?

    func body(content: Content) -> some View {
        #if DUO_SDK && !targetEnvironment(macCatalyst)
        if #available(iOS 27.1, *) {
            content.onGeometryChange(for: CGRect?.self) { proxy in
                let regions = proxy.reservedRegions(kind: .division, options: .includeInactive)
                return (regions.first(where: \.isActive) ?? regions.first)?.frame
            } action: { region = $0 }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

/// Le jour ou la nuit d'une partie de l'éditeur. Toujours le même modificateur (sans `if`) : passer
/// de « Comme l'appareil » à « Nuit » ne doit pas recréer le texte ni la page (curseur, position).
private struct JourOuNuit: ViewModifier {
    let schema: ColorScheme?
    @Environment(\.colorScheme) private var autour

    func body(content: Content) -> some View {
        content.environment(\.colorScheme, schema ?? autour)
    }
}


/// 1.7 (1 sexies) — « Montrer, puis appliquer » : la modification qu'un assistant propose, ce qui
/// part barré en rouge, ce qui arrive en vert ; rien ne s'écrit avant « Accepter ».
struct CartePropositionAssistant: View {
    let proposition: SessionEdition.PropositionAssistant
    let decider: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(proposition.auteur.map { tr("%@ propose une modification", SessionEdition.nomCourt($0)) }
                  ?? tr("Un assistant propose une modification"), systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
            if let r = proposition.raison, !r.isEmpty {
                Text(r).font(.footnote).foregroundStyle(.secondary)
            }
            // Court, la carte reste petite ; long, il défile.
            ViewThatFits(in: .vertical) {
                differences
                ScrollView { differences }
            }
            .frame(maxHeight: 220)
            HStack {
                Button(role: .destructive) { decider(false) } label: { Text(tr("Refuser")).frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered)
                Button { decider(true) } label: { Text(tr("Accepter")).frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 0xE8 / 255, green: 0x97 / 255, blue: 0x2E / 255))
            }
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color(red: 0xE8 / 255, green: 0x97 / 255, blue: 0x2E / 255), lineWidth: 1))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
    }

    private var differences: some View {
                VStack(alignment: .leading, spacing: 6) {
                    if !proposition.retire.isEmpty {
                        Text(proposition.retire)
                            .strikethrough()
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(6)
                            .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                    }
                    if !proposition.ajoute.isEmpty {
                        Text(proposition.ajoute)
                            .foregroundStyle(.green)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(6)
                            .background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                    }
                }
                .font(.system(.footnote, design: .monospaced))
                .textSelection(.enabled)
    }
}

/// 1.7 : la feuille « Lien internet… », ou « Pensée… » qui commence par le choix d'une pensée —
/// présentée par élément, pour qu'elle voie le bon mode.
struct FeuilleLien: Identifiable {
    let id = UUID()
    let pensee: Bool
}

/// 1.7 — La taille du texte de l'éditeur et de son aperçu (Patrick, 18/12/2026 : « où peut-on
/// choisir la taille […] des polices pour le code »). De 70 % à 200 %, comme le bouton Aa du lecteur,
/// dont l'aperçu partage la taille (`okia.fontScale`). Gardée sur l'appareil.
enum TailleEditeur {
    static let cle = "okia.editeur.taille"
    /// Neuf crans : quatorze débordaient sous le clavier de l'iPad.
    static let crans: [Double] = [0.7, 0.8, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2]
    static func nom(_ t: Double) -> String { "\(Int((t * 100).rounded()))%" }
    /// Une taille d'ailleurs (le lecteur, une ancienne valeur) montre le cran le plus proche.
    static func cran(_ t: Binding<Double>) -> Binding<Double> {
        Binding(get: { crans.min { abs($0 - t.wrappedValue) < abs($1 - t.wrappedValue) } ?? 1 },
                set: { t.wrappedValue = $0 })
    }
}

// MARK: La barre des menus du Mac et de l'iPad (`MenusMac`)
extension EditeurDocumentView {
    /// Ce qui change les menus : ils sont confiés de nouveau au lecteur quand cela change.
    fileprivate var cleMenusMac: String {
        "\(estDiaporama)|\(estPrompt)|\(session.modifieDepuisOuverture)|\(affichage.rawValue)|\(assezLarge)|" +
        "\(InsertionIA.disponible)|\(themeEditeur)|\(apparence)|\(readerTheme)|\(apparenceApercu)|" +
        "\(tailleTexte)|\(fontScale)|\(pccPrompt)|\(session.etat == .conflit)"
    }

    fileprivate var menusMac: MenusEcran {
        // Pas de menu Édition à lui : « Annuler les modifications depuis l’ouverture… » est dans
        // Document, et un même titre dans deux menus fait tomber l'un d'eux (`MenusMac`).
        MenusEcran(fichier: AnyView(menuMacFichier),
                   presentation: AnyView(menuMacPresentation), inserer: AnyView(menuMacInserer),
                   format: AnyView(menuMacFormat), document: AnyView(menuMacDocument))
    }

    @ViewBuilder private var menuMacFichier: some View {
        Button(tr("Enregistrer")) { Task { await session.enregistrer() } }
            .keyboardShortcut("s", modifiers: .command)
        Button(tr("Terminé")) { terminer() }
    }

    @ViewBuilder private var menuMacPresentation: some View {
        ForEach(Mode.allCases) { m in
            Toggle(m.libelle, isOn: Binding(get: { affichage == m }, set: { _ in texte.synchro.retenir(); mode = m }))
                .disabled(m == .lesDeux && !assezLarge)
        }
        Menu(tr("Affichage")) { contenuAffichage }
    }

    @ViewBuilder private var menuMacInserer: some View {
        contenuInserer
        Divider()
        Menu(tr("Image")) { contenuImage }
        Button(tr("Tableau")) { texte.appliquer(.tableau) }
        Button(tr("Séparateur")) { texte.appliquer(.separateur) }
        if estDiaporama {
            Divider()
            Menu(tr("Diapositive")) { contenuDiapositive }
        }
    }

    @ViewBuilder private var menuMacFormat: some View {
        Menu(tr("Titre")) {
            ForEach(1...4, id: \.self) { n in
                Button(tr("Titre %d", n)) { texte.appliquer(.titre(n)) }
            }
        }
        Button(tr("Gras")) { texte.appliquer(.gras) }.keyboardShortcut("b", modifiers: .command)
        Button(tr("Italique")) { texte.appliquer(.italique) }.keyboardShortcut("i", modifiers: .command)
        Button(tr("Barré")) { texte.appliquer(.barre) }
        // ⛔ Un titre déjà pris ailleurs dans la barre (« Code », un thème du texte, dans Présentation)
        // fait tomber le menu entier : UIKit nomme chaque commande par son titre (19/12/2026).
        Button(tr("Code en ligne")) { texte.appliquer(.code) }
        Divider()
        Button(tr("Liste")) { texte.appliquer(.liste) }
        Button(tr("Liste numérotée")) { texte.appliquer(.listeNumerotee) }
        Button(tr("Liste de tâches")) { texte.appliquer(.tache) }
        // « Citation » est aussi une mise en page de diapositive (Insérer › Diapositive).
        Button(tr("Bloc de citation")) { texte.appliquer(.citation) }
        Divider()
        Button(tr("Lien")) { texte.appliquer(.lien) }.keyboardShortcut("k", modifiers: .command)
    }

    @ViewBuilder private var menuMacDocument: some View {
        Section("Apple Intelligence") {
            Button(tr("Écrire avec Apple Intelligence…")) { avecOption { ecrireIAVoix = false; ecrireIA = true } }
            Button(tr("Dicter une insertion…")) { avecOption { ecrireIAVoix = true; ecrireIA = true } }
            if InsertionIA.disponible { contenuIA }
        }
        if estPrompt {
            Divider()
            menuPrompt
        }
        Divider()
        contenuDocument
    }
}
