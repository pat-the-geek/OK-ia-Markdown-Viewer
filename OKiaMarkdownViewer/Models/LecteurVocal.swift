import AVFoundation
import MediaPlayer
import NaturalLanguage

/// 1.6 — L'écoute d'un document (TACHES-1.6.md, « Dix fonctions de plus », point 6 ; pour tous).
///
/// La voix de l'appareil (`AVSpeechSynthesizer`), dans la langue du document — la meilleure qu'il ait
/// pour elle —, lit le document phrase par phrase ; la phrase lue est surlignée dans la page et la
/// suit. Les blocs de code et les tableaux s'annoncent en une phrase, les images, formules et
/// diagrammes sont sautés. La position est gardée par document : on reprend où l'on s'était arrêté.
/// La lecture continue écran verrouillé, avec les commandes de l'écran verrouillé et du centre de
/// contrôle (lecture, pause, paragraphe suivant ou précédent). Rien ne quitte l'appareil.
///
/// Les règles du lecteur de fornews (`LecteurAudio`, 17/11/2026), reprises (Patrick, 30/11/2026 : « Tu
/// peux reprendre le lecteur de fornews qui est très performant ») : le débit mesuré voix par voix
/// (`CalibrationVoix`), pour que « 1× » sonne pareil sur toutes ; après un arrêt, la phrase suivante part
/// au tour de boucle suivant (enchaînés, `stop` puis `speak` laissent parfois tomber la phrase) ; la
/// session audio activée une seule fois (`setActive` bloque le fil principal) ; une voix qui « finit »
/// trois phrases de suite en moins d'un dixième de seconde met en pause au lieu de tout dérouler ; un
/// appel ou une autre app qui prend le son met en pause.
@MainActor
final class LecteurVocal: NSObject, ObservableObject {

    /// Un bloc de la page, tel que `render.js` le donne (`blocsLecture`).
    struct Bloc: Decodable {
        let i: Int
        let t: String
        /// « titre », « texte », « code », « tableau ».
        let g: String
        /// Les lignes d'un tableau.
        let n: Int?
    }

    /// Une phrase à dire, et où elle est dans son bloc (en unités UTF-16, comme le JavaScript).
    struct Phrase {
        let bloc: Int
        let debut: Int
        let fin: Int
        let texte: String
    }

    enum Etat { case arret, lecture, pause }

    @Published private(set) var etat: Etat = .arret
    @Published private(set) var index = 0
    @Published private(set) var phrases: [Phrase] = []
    /// 0,8 · 1 · 1,25 · 1,5 · 2, comme fornews ; gardée sur l'appareil.
    @Published var vitesse: Double = UserDefaults.standard.object(forKey: "okia.ecoute.vitesse") as? Double ?? 1 {
        didSet {
            UserDefaults.standard.set(vitesse, forKey: "okia.ecoute.vitesse")
            // La nouvelle vitesse dès la phrase en cours.
            if etat == .lecture { dire(index) }
        }
    }
    static let vitesses: [Double] = [0.8, 1, 1.25, 1.5, 2]

    /// La phrase lue : la page la surligne.
    var surPhrase: ((Phrase) -> Void)?
    /// La lecture s'arrête : la page efface la marque.
    var surArret: (() -> Void)?

    private var synthe = AVSpeechSynthesizer()
    private var voix: AVSpeechSynthesisVoice?
    private var cle = ""
    private var titre = ""
    /// Change à chaque phrase lancée : la fin d'une phrase interrompue ne fait pas avancer la lecture.
    private var generation = 0
    /// La génération de la phrase confiée au synthétiseur, lue par son rappel de fin (comme fornews) :
    /// une fin qui arrive juste après un saut ne fait pas avancer la phrase d'après.
    nonisolated(unsafe) private var generationAttendue = 0
    private var debutPhrase = Date.distantPast
    private var finsTropRapides = 0
    private var sessionActive = false
    private var commandes: [Any] = []
    private var observateurInterruption: NSObjectProtocol?

    override init() {
        super.init()
        synthe.delegate = self
        #if !targetEnvironment(macCatalyst)
        // Un appel, une autre app qui prend le son : pause ; la session se réactive à la reprise.
        observateurInterruption = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            let debut = (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue
            MainActor.assumeIsolated {
                guard let self, debut, self.etat == .lecture else { return }
                self.sessionActive = false
                self.basculer()
            }
        }
        #endif
    }

    // MARK: - Préparer

    /// Les phrases des blocs de la page, et la voix de leur langue.
    func preparer(_ blocs: [Bloc], cle: String, titre: String) {
        arreter()
        self.cle = cle
        self.titre = titre
        voix = Self.voix(pour: blocs.lazy.filter { $0.g != "code" }.map(\.t).joined(separator: "\n").prefix(3000))
        // Les annonces sont dans la langue de l'app : dites par la voix d'une autre langue, elles
        // seraient incompréhensibles. Le code et les tableaux sont alors sautés sans un mot.
        let annoncer = voix.map { $0.language.hasPrefix(String(Localization.shared.code.prefix(2))) } ?? false
        var liste: [Phrase] = []
        let decoupe = NLTokenizer(unit: .sentence)
        for b in blocs {
            switch b.g {
            case "code":
                if annoncer { liste.append(Phrase(bloc: b.i, debut: 0, fin: 0, texte: tr("Un bloc de code, passé."))) }
            case "tableau":
                let n = b.n ?? 0
                if annoncer {
                    liste.append(Phrase(bloc: b.i, debut: 0, fin: 0,
                                        texte: n > 1 ? tr("Un tableau de %d lignes, passé.", n) : tr("Un tableau, passé.")))
                }
            default:
                let ns = b.t as NSString
                decoupe.string = b.t
                decoupe.enumerateTokens(in: b.t.startIndex..<b.t.endIndex) { r, _ in
                    let s = b.t[r].trimmingCharacters(in: .whitespacesAndNewlines)
                    guard s.rangeOfCharacter(from: .letters.union(.decimalDigits)) != nil else { return true }
                    let nr = NSRange(r, in: b.t)
                    // Sans les blancs du bord : la marque tient à la phrase.
                    let tete = ns.substring(with: nr).prefix(while: { $0.isWhitespace || $0.isNewline })
                    let debutBlanc = (String(tete) as NSString).length
                    liste.append(Phrase(bloc: b.i, debut: nr.location + debutBlanc,
                                        fin: nr.location + debutBlanc + (s as NSString).length, texte: s))
                    return true
                }
            }
        }
        phrases = liste
    }

    /// La meilleure voix de l'appareil pour la langue du texte : premium, puis améliorée, puis la
    /// voix de base ; la région de l'appareil d'abord (fr-CH avant fr-FR, en Suisse).
    static func voix<S: StringProtocol>(pour texte: S) -> AVSpeechSynthesisVoice? {
        let r = NLLanguageRecognizer()
        r.processString(String(texte))
        let langue = r.dominantLanguage?.rawValue ?? Localization.shared.code
        let base = String(langue.prefix(2))
        let region = Locale.current.region?.identifier
        // Comme fornews : les voix améliorées et premium d'abord ; à défaut, celles de base.
        let toutes = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(base) }
        let bonnes = toutes.filter { $0.quality == .enhanced || $0.quality == .premium }
        let candidates = bonnes.isEmpty ? toutes : bonnes
        func rang(_ v: AVSpeechSynthesisVoice) -> Int {
            let q: Int = switch v.quality { case .premium: 3; case .enhanced: 2; default: 1 }
            return q * 10 + (region.map { v.language.hasSuffix("-" + $0) } == true ? 1 : 0)
        }
        return candidates.max { rang($0) < rang($1) } ?? AVSpeechSynthesisVoice(language: langue)
    }

    // MARK: - Lire

    /// La position gardée pour ce document (0 : le début, ou la fin atteinte).
    var positionGardee: Int {
        let i = (UserDefaults.standard.dictionary(forKey: "okia.ecoute.positions")?[cle] as? Int) ?? 0
        return i < phrases.count ? i : 0
    }

    func lire(depuis i: Int) {
        guard !phrases.isEmpty else { return }
        activerSession()
        brancherCommandes()
        etat = .lecture
        dire(max(0, min(i, phrases.count - 1)))
    }

    /// Une fois par lecture (et à la reprise), pas à chaque phrase : `setActive` bloque le fil principal.
    /// Sans option de mélange : une session « mixable » n'apparaît pas dans « À l'écoute » et ne reçoit
    /// pas les commandes des écouteurs (fornews).
    private func activerSession() {
        guard !sessionActive else { return }
        sessionActive = true
        #if !targetEnvironment(macCatalyst)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
    }

    private func dire(_ i: Int) {
        index = i
        generation += 1
        let g = generation
        let p = phrases[i]
        let u = AVSpeechUtterance(string: p.texte)
        u.voice = voix
        u.rate = CalibrationVoix.partage.debit(vitesse: vitesse, voix: voix)
        u.pitchMultiplier = 1
        u.postUtteranceDelay = 0.12
        let interrompue = synthe.isSpeaking || synthe.isPaused
        generationAttendue = g
        if interrompue {
            // Un saut, une vitesse changée : un synthétiseur neuf. Arrêté puis relancé, l'ancien laissait
            // tomber la phrase, ou « finissait » les suivantes en quelques millisecondes (vu au simulateur,
            // comme fornews le 17/11) ; débranché, il ne rappelle plus.
            let ancien = synthe
            ancien.delegate = nil
            ancien.stopSpeaking(at: .immediate)
            synthe = AVSpeechSynthesizer()
            synthe.delegate = self
            // Au tour de boucle suivant, comme fornews.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == g else { return }
                self.debutPhrase = Date()
                self.synthe.speak(u)
            }
        } else {
            debutPhrase = Date()
            synthe.speak(u)
        }
        surPhrase?(p)
        garder()
        infoLecture()
    }

    /// La phrase `g` est dite : la suivante, sauf si elle a été interrompue ou si la voix échoue.
    fileprivate func phraseTerminee(generation g: Int) {
        guard g == generation, etat == .lecture else { return }
        if Date().timeIntervalSince(debutPhrase) < 0.1, phrases[index].texte.count > 8 {
            finsTropRapides += 1
            if finsTropRapides >= 3 { finsTropRapides = 0; etat = .pause; infoLecture(); return }
        } else {
            finsTropRapides = 0
        }
        if index + 1 < phrases.count { dire(index + 1) } else { fini() }
    }

    func basculer() {
        switch etat {
        case .lecture:
            synthe.pauseSpeaking(at: .word)
            etat = .pause
        case .pause:
            activerSession()
            etat = .lecture
            if synthe.isPaused { synthe.continueSpeaking() } else { dire(index) }
        case .arret:
            lire(depuis: positionGardee)
        }
        infoLecture()
    }

    /// Au début du bloc suivant (un paragraphe, un titre).
    func suivant() {
        guard !phrases.isEmpty else { return }
        let bloc = phrases[index].bloc
        guard let j = phrases.indices.first(where: { $0 > index && phrases[$0].bloc != bloc }) else { return }
        etat = .lecture
        dire(j)
    }

    /// Au début du bloc en cours, ou du précédent si l'on y est déjà.
    func precedent() {
        guard !phrases.isEmpty else { return }
        let bloc = phrases[index].bloc
        let debut = phrases.indices.first { phrases[$0].bloc == bloc } ?? 0
        let cible: Int
        if index > debut { cible = debut } else {
            let avant = phrases.indices.last { $0 < debut } ?? 0
            let b = phrases[avant].bloc
            cible = phrases.indices.first { phrases[$0].bloc == b } ?? 0
        }
        etat = .lecture
        dire(cible)
    }

    func arreter() {
        guard etat != .arret || synthe.isSpeaking else { return }
        generation += 1
        synthe.stopSpeaking(at: .immediate)
        etat = .arret
        garder()
        surArret?()
        debrancherCommandes()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        #if !targetEnvironment(macCatalyst)
        if sessionActive { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        #endif
        sessionActive = false
    }

    private func fini() {
        index = 0
        garder()
        arreter()
    }

    private func garder() {
        guard !cle.isEmpty else { return }
        var d = UserDefaults.standard.dictionary(forKey: "okia.ecoute.positions") ?? [:]
        d[cle] = index
        // Les cent derniers documents écoutés suffisent.
        if d.count > 100, let k = d.keys.first(where: { $0 != cle }) { d[k] = nil }
        UserDefaults.standard.set(d, forKey: "okia.ecoute.positions")
    }

    // MARK: - L'écran verrouillé

    private func infoLecture() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: titre,
            MPMediaItemPropertyArtist: "md Viewer",
            MPNowPlayingInfoPropertyPlaybackRate: etat == .lecture ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyPlaybackProgress: phrases.isEmpty ? 0 : Double(index) / Double(phrases.count),
        ]
    }

    private func brancherCommandes() {
        guard commandes.isEmpty else { return }
        let c = MPRemoteCommandCenter.shared()
        commandes = [
            c.playCommand.addTarget { [weak self] _ in self?.depuisCommande { if $0.etat != .lecture { $0.basculer() } }; return .success },
            c.pauseCommand.addTarget { [weak self] _ in self?.depuisCommande { if $0.etat == .lecture { $0.basculer() } }; return .success },
            c.togglePlayPauseCommand.addTarget { [weak self] _ in self?.depuisCommande { $0.basculer() }; return .success },
            c.nextTrackCommand.addTarget { [weak self] _ in self?.depuisCommande { $0.suivant() }; return .success },
            c.previousTrackCommand.addTarget { [weak self] _ in self?.depuisCommande { $0.precedent() }; return .success },
        ]
    }

    nonisolated private func depuisCommande(_ action: @escaping @MainActor (LecteurVocal) -> Void) {
        Task { @MainActor [weak self] in if let self { action(self) } }
    }

    private func debrancherCommandes() {
        let c = MPRemoteCommandCenter.shared()
        for cible in commandes {
            c.playCommand.removeTarget(cible)
            c.pauseCommand.removeTarget(cible)
            c.togglePlayPauseCommand.removeTarget(cible)
            c.nextTrackCommand.removeTarget(cible)
            c.previousTrackCommand.removeTarget(cible)
        }
        commandes = []
    }
}

extension LecteurVocal: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let g = generationAttendue
        let source = ObjectIdentifier(synthesizer)
        Task { @MainActor in
            // Seul le synthétiseur en service fait avancer la lecture.
            guard source == ObjectIdentifier(self.synthe) else { return }
            self.phraseTerminee(generation: g)
        }
    }
}
