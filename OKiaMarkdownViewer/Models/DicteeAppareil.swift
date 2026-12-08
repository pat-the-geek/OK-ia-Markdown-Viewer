import AVFoundation
import Foundation
import os
import Speech

// 1.7 — Dicter une insertion dans l'éditeur (Patrick, 8/12/2026 : « un bouton insérer avec Siri dans
// la toolbar »). Une app ne peut pas ouvrir Siri : le bouton écoute la demande lui-même, puis la
// rédige et l'insère comme le ferait « Insère dans md Viewer ».
//
// ⛔ Sur l'appareil seulement : `SpeechAnalyzer` et `DictationTranscriber` (iOS / macOS 26), qui ne
// connaissent pas de serveur. Pas `SFSpeechRecognizer` : même avec `requiresOnDeviceRecognition`,
// il fait afficher par le système « Les données vocales… seront envoyées à Apple », ce qui contredit
// la promesse de l'app. Seule la permission du micro est demandée. La première fois, le modèle de
// la langue peut devoir être téléchargé (un fichier d'Apple ; rien de l'utilisateur ne part).

@MainActor
final class DicteeAppareil: ObservableObject {
    @Published private(set) var texte = ""
    @Published private(set) var ecoute = false
    @Published private(set) var telechargement = false
    @Published private(set) var erreur: String?
    /// Appelé quand la demande est finie : un silence après des mots, ou le bouton d'arrêt.
    var surFin: (() -> Void)?

    private let moteur = AVAudioEngine()
    private var analyseur: SpeechAnalyzer?
    private var suite: AsyncStream<AnalyzerInput>.Continuation?
    private var lecture: Task<Void, Never>?
    private var silence: Task<Void, Never>?
    private var garde: Task<Void, Never>?
    private var acquis = ""
    private var provisoire = ""

    func demarrer(langue: String) async {
        guard !ecoute, !telechargement else { return }
        erreur = nil
        texte = ""; acquis = ""; provisoire = ""
        guard await AVAudioApplication.requestRecordPermission() else {
            erreur = tr("md Viewer n’a pas accès au micro. Autorisez-le dans Réglages.")
            return
        }
        guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: Locale(identifier: langue)) else {
            erreur = tr("La reconnaissance vocale sur l’appareil n’est pas disponible dans cette langue. Utilisez la dictée du clavier.")
            return
        }
        let transcripteur = DictationTranscriber(locale: locale, preset: .progressiveShortDictation)
        do {
            if let installation = try await AssetInventory.assetInstallationRequest(supporting: [transcripteur]) {
                telechargement = true
                defer { telechargement = false }
                try await installation.downloadAndInstall()
            }
            guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcripteur]) else {
                throw CocoaError(.featureUnsupported)
            }
            #if !os(macOS)
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            #endif
            let (flux, suite) = AsyncStream.makeStream(of: AnalyzerInput.self)
            self.suite = suite
            let analyseur = SpeechAnalyzer(modules: [transcripteur])
            self.analyseur = analyseur
            lecture = Task { [weak self] in
                do {
                    for try await r in transcripteur.results {
                        self?.recu(String(r.text.characters), fini: r.isFinal)
                    }
                } catch {}
            }
            try await analyseur.start(inputSequence: flux)
            Self.brancher(moteur.inputNode, vers: format, suite)
            moteur.prepare()
            try moteur.start()
            ecoute = true
            // Une minute au plus : un micro oublié ne reste pas ouvert.
            garde = Task { [weak self] in
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled else { return }
                await self?.finir()
            }
        } catch {
            Logger(subsystem: "ch.ok-ia.markdownviewer", category: "dictee")
                .error("OKIA_DICTEE \(String(describing: error), privacy: .public)")
            erreur = tr("Le micro n’a pas pu démarrer.")
            arreter()
        }
    }

    /// Coupe l'écoute sans rien déclencher (la feuille se ferme).
    func arreter() {
        silence?.cancel(); silence = nil
        garde?.cancel(); garde = nil
        couperMicro()
        lecture?.cancel(); lecture = nil
        if let a = analyseur { Task { await a.cancelAndFinishNow() } }
        analyseur = nil
        ecoute = false
    }

    /// Coupe l'écoute, attend les derniers mots, puis rend la demande.
    func finir() async {
        guard ecoute else { return }
        ecoute = false
        silence?.cancel(); silence = nil
        garde?.cancel(); garde = nil
        couperMicro()
        try? await analyseur?.finalizeAndFinishThroughEndOfInput()
        await lecture?.value
        lecture = nil; analyseur = nil
        texte = (acquis + provisoire).trimmingCharacters(in: .whitespacesAndNewlines)
        if !texte.isEmpty { surFin?() }
    }

    private func couperMicro() {
        if moteur.isRunning { moteur.stop() }
        moteur.inputNode.removeTap(onBus: 0)
        suite?.finish(); suite = nil
        #if !os(macOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    private func recu(_ t: String, fini: Bool) {
        if fini { acquis += t; provisoire = "" } else { provisoire = t }
        texte = (acquis + provisoire).trimmingCharacters(in: .whitespacesAndNewlines)
        guard ecoute, !texte.isEmpty else { return }
        // Un silence d'une seconde et demie après des mots : la demande est finie.
        silence?.cancel()
        silence = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            await self?.finir()
        }
    }

    /// Le micro, converti au format du modèle. Hors de l'acteur principal : il rappelle sur son fil.
    nonisolated private static func brancher(_ entree: AVAudioInputNode, vers format: AVAudioFormat,
                                             _ suite: AsyncStream<AnalyzerInput>.Continuation) {
        let source = entree.outputFormat(forBus: 0)
        let convertisseur = source == format ? nil : AVAudioConverter(from: source, to: format)
        entree.removeTap(onBus: 0)
        entree.installTap(onBus: 0, bufferSize: 4096, format: source) { tampon, _ in
            guard let convertisseur else { suite.yield(AnalyzerInput(buffer: tampon)); return }
            let capacite = AVAudioFrameCount(Double(tampon.frameLength) * format.sampleRate / source.sampleRate + 32)
            guard let sortie = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacite) else { return }
            var fourni = false
            var echec: NSError?
            convertisseur.convert(to: sortie, error: &echec) { _, statut in
                if fourni { statut.pointee = .noDataNow; return nil }
                fourni = true
                statut.pointee = .haveData
                return tampon
            }
            if echec == nil, sortie.frameLength > 0 { suite.yield(AnalyzerInput(buffer: sortie)) }
        }
    }
}
