import Foundation
@preconcurrency import AVFoundation

/// **Le débit de la voix, mesuré voix par voix** — repris de fornews (`FornewsServices/Medias/
/// CalibrationVoix.swift`, 17/11/2026) pour l'écoute d'un document (1.6, Patrick, 30/11/2026 : « Tu peux
/// reprendre le lecteur de fornews qui est très performant »). Seules la clé des réglages et les phrases
/// témoins des langues de md Viewer changent.
///
/// `AVSpeechUtterance.rate` ne dit pas un débit : chaque voix y répond à sa façon. Mesuré le 17/11 : la voix compacte
/// « Thomas » (Mac, simulateur), sur la phrase témoin française : 0,24 → 11,5 lettres/s (143 mots/min), 0,5 → 15
/// (185), 0,55 → 19,4 (239), par paliers ; sur l'iPhone, la meilleure voix installée traînait à 0,24 (Patrick : « sur iPhone la voix 1.0 est trop lente », après « cela me semblait rapide »
/// dans le simulateur). Un réglage fixe ne peut pas tenir les deux.
///
/// La première fois qu'une voix sert, on lui fait donc lire HORS ÉCRAN une phrase témoin de sa langue à quelques
/// réglages (`AVSpeechSynthesizer.write` : rendu audio sans haut-parleur, plus rapide que le temps réel, quelques
/// secondes de calcul une seule fois), on compte les lettres par seconde, et on garde la courbe sur l'appareil.
/// « 1× » vise alors le même débit réel quelle que soit la voix ; en attendant la mesure, la table de la voix compacte.
/// Rien n'est synchronisé : la courbe dépend des voix installées sur CET appareil.
final class CalibrationVoix: @unchecked Sendable {
    public static let partage = CalibrationVoix()

    /// Lettres par seconde visées à « 1× » : ~168 mots/min sur la phrase témoin française, entre le 0,5 de la voix
    /// compacte (15 lettres/s, « rapide ») et le 0,24 de l'iPhone (« trop lente »). Les autres vitesses en proportion.
    public static let lettresParSeconde1x: Double = 13.5
    /// Les réglages essayés pour tracer la courbe.
    public static let reglages: [Float] = [0.1, 0.2, 0.3, 0.4, 0.45, 0.5, 0.55, 0.6, 0.65]
    static let cle = "okia.voix.debit.v1"

    private let verrou = NSLock()
    private var courbes: [String: [Double]]
    private var enCours: Set<String> = []

    init(defauts: UserDefaults = .standard) {
        courbes = (defauts.dictionary(forKey: Self.cle) as? [String: [Double]]) ?? [:]
    }

    /// Le réglage `rate` qui donne `vitesse` × le débit de « 1× » avec cette voix.
    public func debit(vitesse: Double, voix: AVSpeechSynthesisVoice?) -> Float {
        guard let voix else { return Self.debitParDefaut(vitesse) }
        let id = Self.identifiant(voix)
        verrou.lock()
        let courbe = courbes[id]
        verrou.unlock()
        guard let courbe, courbe.count == Self.reglages.count else {
            mesurer(voix)
            return Self.debitParDefaut(vitesse)
        }
        return Self.interpoler(cible: Self.lettresParSeconde1x * vitesse, reglages: Self.reglages, debits: courbe)
    }

    /// Avant toute mesure : la table relevée sur la voix compacte pour la même cible (0,8× → 0,2 ; 1× → 0,4 ; 2× → 0,63).
    public static func debitParDefaut(_ vitesse: Double) -> Float {
        let table: [(Double, Float)] = [(0.8, 0.2), (1, 0.4), (1.25, 0.52), (1.5, 0.56), (2, 0.63)]
        if vitesse <= table[0].0 { return table[0].1 }
        for (a, b) in zip(table, table.dropFirst()) where vitesse <= b.0 {
            return a.1 + (b.1 - a.1) * Float((vitesse - a.0) / (b.0 - a.0))
        }
        return table[table.count - 1].1
    }

    /// Le réglage dont le débit mesuré atteint `cible`, par interpolation sur la courbe (croissante après lissage :
    /// une voix à paliers rend le même débit à plusieurs réglages — on garde alors le plus bas qui l'atteint).
    public static func interpoler(cible: Double, reglages: [Float], debits: [Double]) -> Float {
        var d = debits
        for i in d.indices.dropFirst() { d[i] = max(d[i], d[i - 1]) }
        if cible <= d[0] { return reglages[0] }
        for i in d.indices.dropFirst() where cible <= d[i] {
            let ecart = d[i] - d[i - 1]
            guard ecart > 0 else { return reglages[i] }
            let t = Float((cible - d[i - 1]) / ecart)
            return reglages[i - 1] + (reglages[i] - reglages[i - 1]) * t
        }
        return reglages[reglages.count - 1]
    }

    static func identifiant(_ voix: AVSpeechSynthesisVoice) -> String {
        "\(voix.identifier)|\(ProcessInfo.processInfo.operatingSystemVersionString)"
    }

    // MARK: Mesure

    /// Phrase témoin par langue (une nouvelle banale, sans chiffres ni sigles : ils se lisent à des débits à part).
    public static func phraseTemoin(_ langue: String) -> String? {
        switch langue.prefix(2).lowercased() {
        case "fr": return "Le conseil municipal a adopté hier soir le budget de l'année prochaine, après un long débat sur les transports publics et le logement. Les travaux de la nouvelle ligne de tram commenceront au printemps."
        case "en": return "The city council approved next year's budget last night, after a long debate on public transport and housing. Work on the new tram line will begin in the spring."
        case "de": return "Der Stadtrat hat gestern Abend nach einer langen Debatte über den öffentlichen Verkehr und den Wohnungsbau das Budget für das nächste Jahr verabschiedet. Die Arbeiten an der neuen Tramlinie beginnen im Frühling."
        case "es": return "El ayuntamiento aprobó anoche el presupuesto del próximo año, tras un largo debate sobre el transporte público y la vivienda. Las obras de la nueva línea de tranvía comenzarán en primavera."
        case "it": return "Il consiglio comunale ha approvato ieri sera il bilancio del prossimo anno, dopo un lungo dibattito sui trasporti pubblici e sugli alloggi. I lavori della nuova linea del tram inizieranno in primavera."
        case "pt": return "A câmara municipal aprovou ontem à noite o orçamento do próximo ano, depois de um longo debate sobre os transportes públicos e a habitação. As obras da nova linha de bonde começarão na primavera."
        case "nl": return "De gemeenteraad heeft gisteravond de begroting voor volgend jaar goedgekeurd, na een lang debat over het openbaar vervoer en de woningbouw. De werken aan de nieuwe tramlijn beginnen in de lente."
        default: return nil
        }
    }

    private func mesurer(_ voix: AVSpeechSynthesisVoice) {
        guard let texte = Self.phraseTemoin(voix.language) else { return }
        let id = Self.identifiant(voix)
        verrou.lock()
        let deja = enCours.contains(id)
        enCours.insert(id)
        verrou.unlock()
        guard !deja else { return }
        Task.detached(priority: .utility) { [self] in
            let courbe = await Self.courbe(voix: voix, texte: texte)
            garder(courbe, id: id)
        }
    }

    private func garder(_ courbe: [Double]?, id: String) {
        let copie: [String: [Double]] = verrou.withLock {
            enCours.remove(id)
            if let courbe { courbes[id] = courbe }
            return courbes
        }
        if courbe != nil { UserDefaults.standard.set(copie, forKey: Self.cle) }
    }

    /// Lettres par seconde de `texte` dit par `voix` à chaque réglage ; `nil` si une mesure échoue.
    public static func courbe(voix: AVSpeechSynthesisVoice, texte: String) async -> [Double]? {
        let lettres = Double(texte.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count)
        var debits: [Double] = []
        for r in reglages {
            guard let s = await duree(texte: texte, voix: voix, reglage: r), s > 0.5 else { return nil }
            debits.append(lettres / s)
        }
        return debits
    }

    /// Durée du son rendu, en secondes (sans le jouer). Abandon au bout de 20 s.
    static func duree(texte: String, voix: AVSpeechSynthesisVoice, reglage: Float) async -> Double? {
        final class Etat: @unchecked Sendable {
            let verrou = NSLock()
            var images = 0.0, frequence = 0.0, fini = false
            var suite: CheckedContinuation<Double?, Never>?
            func finir(_ v: Double?) {
                verrou.lock(); defer { verrou.unlock() }
                guard !fini else { return }
                fini = true
                suite?.resume(returning: v)
            }
        }
        let etat = Etat()
        let synthese = AVSpeechSynthesizer()
        let u = AVSpeechUtterance(string: texte)
        u.voice = voix
        u.rate = reglage
        return await withCheckedContinuation { (c: CheckedContinuation<Double?, Never>) in
            etat.suite = c
            synthese.write(u) { tampon in
                guard let pcm = tampon as? AVAudioPCMBuffer else { return }
                if pcm.frameLength == 0 {
                    etat.finir(etat.frequence > 0 ? etat.images / etat.frequence : nil)
                } else {
                    etat.verrou.lock()
                    etat.images += Double(pcm.frameLength)
                    etat.frequence = pcm.format.sampleRate
                    etat.verrou.unlock()
                }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 20) { [synthese] in
                _ = synthese
                etat.finir(nil)
            }
        }
    }
}
