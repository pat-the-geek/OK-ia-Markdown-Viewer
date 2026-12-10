import Foundation

/// Où en est la recherche des fiches Wikidata des entités du coffre.
struct ProgresFiches: Equatable {
    var fait: Int
    var total: Int
    /// Wikidata ne répond pas (hors ligne, quota) : la recherche s'est arrêtée.
    var muet = false
}

/// Le progrès des fiches, à part : publié par `AnalyseCoffre`, il faisait recalculer toute la galerie
/// (filtre, regroupement, tri des centaines d'entités) à chaque réponse de Wikidata ; l'affichage se
/// figeait pendant le chargement (Patrick, 30/11/2026, sur l'iPhone). Seul le bandeau l'observe.
@MainActor
final class ProgresFichesCoffre: ObservableObject {
    static let partage = ProgresFichesCoffre()
    @Published var valeur: ProgresFiches?
}

/// 1.6 — Les fiches Wikidata des entités du coffre (Patrick, 29/11/2026 : « les images des entités
/// détectées ne s'affichent pas dans la galerie »). L'analyse du coffre ne prenait que ce que les
/// caches savaient déjà — celui de md Viewer, rempli en ouvrant les documents, et celui de fornews :
/// sur un appareil où ni l'un ni l'autre ne connaissait ces noms, la galerie restait sans photo.
///
/// Comme l'analyse d'un document (`AnalyseEntites.completerParWikidata`) : seulement si
/// l'utilisateur a accepté Wikidata ; seuls les noms partent ; trois à la fois ; les plus présents
/// d'abord ; chaque réponse, même « aucune fiche », est gardée trente jours dans le cache partagé
/// entre ses appareils ; arrêt net si Wikidata ne répond pas.
extension AnalyseCoffre {

    static var wikidataAcceptee: Bool {
        UserDefaults.standard.string(forKey: ConsentementWikidata.cle) == ConsentementWikidata.accepte.rawValue
    }

    /// Les entités sans fiche ni réponse en cache, les plus présentes d'abord, avec leur langue et
    /// les documents qui les citent le plus (trois au plus : leur texte départage les homonymes).
    private var fichesAChercher: [(EntiteDocument, String, [String])] {
        gardees + douteusesSansReponse.values.filter { d in
            let c = CorrectionsEntites.partage.correction(d.0.nom)
            return c?.sansFiche != true && c?.fiche == nil
                && CacheEntites.partage.resolution(d.0.nom, type: d.0.type, langue: d.1) == nil
        }.sorted { $0.2.count > $1.2.count }
    }

    private var gardees: [(EntiteDocument, String, [String])] {
        entites.compactMap { ec -> (EntiteDocument, String, [String])? in
            let e = ec.entite
            let c = CorrectionsEntites.partage.correction(e.nom)
            guard e.qid == nil, !e.source, EntiteDocument.sansArticle(e.nom).count > 2,
                  c?.sansFiche != true, c?.fiche == nil else { return nil }
            let langue = ec.presences.lazy.compactMap { self.indexLangue($0.document) }.first ?? "fr"
            guard CacheEntites.partage.resolution(e.nom, type: e.type, langue: langue) == nil else { return nil }
            // L'identifiant de la base locale est celui de la recherche (`coffre:…`), pas celui de l'index.
            let documents = ec.presences.sorted { $0.mentions > $1.mentions }.prefix(3).map { AnalyseCoffre.idTrouve($0.document) }
            return (e, langue, Array(documents))
        }
    }

    /// Cherche les fiches qui manquent ; la galerie se complète au fil des réponses.
    func completerFiches() {
        guard Self.wikidataAcceptee, AchatAnalytic.partage.acces, fichesTache == nil else { return }
        let liste = Array(fichesAChercher.prefix(400))
        guard !liste.isEmpty else { return }
        let corrections = Dictionary(liste.map { ($0.0.id, CorrectionsEntites.partage.correction($0.0.nom)) },
                                     uniquingKeysWith: { a, _ in a })
        let resolveur = ResolveurWikidata()
        fiches = ProgresFiches(fait: 0, total: liste.count)
        fichesTache = Task { [weak self] in
            await withTaskGroup(of: (EntiteDocument, String, Result<ResolutionEntite, Error>).self) { groupe in
                var suivant = 0
                func lancer() {
                    guard suivant < liste.count else { return }
                    let (e, langue, documents) = liste[suivant]; suivant += 1
                    groupe.addTask {
                        do {
                            let c = corrections[e.id] ?? nil
                            // 1.6 : le texte des documents qui le citent, lu dans la base locale,
                            // départage les homonymes ; il ne quitte pas l'appareil.
                            let contexte = ContexteWikidata(textes: BaseCoffre.partage.textes(documents).map(\.texte))
                            let r = try await resolveur.resoudre(e.nom, type: e.type,
                                                                 typeFiable: e.origine == .rapport || c?.type != nil,
                                                                 refuses: Set(c?.qidsRefuses ?? []), langue: langue,
                                                                 contexte: contexte)
                            return (e, langue, .success(r))
                        } catch { return (e, langue, .failure(error)) }
                    }
                }
                for _ in 0..<3 { lancer() }
                var fait = 0, echecs = 0
                var rassembleLe = Date()
                while let (e, langue, issue) = await groupe.next() {
                    guard let self, !Task.isCancelled else { groupe.cancelAll(); return }
                    fait += 1
                    switch issue {
                    case .success(let r): CacheEntites.partage.retenir(r, nom: e.nom, type: e.type, langue: langue)
                    case .failure: echecs += 1
                    }
                    if echecs >= 5, echecs == fait {
                        groupe.cancelAll()
                        self.fiches = ProgresFiches(fait: fait, total: liste.count, muet: true)
                        self.fichesTache = nil
                        return
                    }
                    self.fiches = ProgresFiches(fait: fait, total: liste.count)
                    // La galerie se complète par paquets, sans tout recalculer à chaque nom : toutes
                    // les cinq secondes au plus (toutes les douze réponses, c'était trop souvent).
                    if Date().timeIntervalSince(rassembleLe) >= 5 {
                        self.rassembler()
                        rassembleLe = Date()
                    }
                    lancer()
                }
            }
            guard let self else { return }
            self.rassembler()
            self.fiches = nil
            self.fichesTache = nil
        }
    }
}
