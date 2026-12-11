import Foundation
import NaturalLanguage
#if canImport(FoundationModels)
import FoundationModels
#endif

// Option Analytic (1.4) — les entités d'un document. Ce fichier ne touche ni au réseau ni à
// l'interface : il lit ce que le document donne (un rapport fornews en donne presque tout), puis
// détecte le reste avec l'algorithme de fornews (`NLTagger` et `FiltreEntitesNER`, copiés dans
// `Fornews/`). La résolution Wikidata, proposée et jamais imposée, vit dans `AnalyseEntites`.

/// Une entité du document, telle que l'option la montre.
struct EntiteDocument: Identifiable, Hashable, Codable, Sendable {
    /// Le nom plié (casse et accents ôtés) : deux mentions du même nom ne font qu'une entité.
    var id: String { EntiteDocument.cle(nom) }
    var nom: String
    var type: TypeEntite
    /// Le titre de genre que le rapport fornews lui donne (« Personnalités »), quand il y en a un.
    var genre: String?
    var origine: Origine
    /// Combien de fois le nom revient dans le texte : l'ordre de la liste, et de la résolution.
    var mentions: Int = 0
    var latitude: Double?
    var longitude: Double?
    /// Ce que Wikidata a appris, quand l'utilisateur l'a accepté.
    var qid: String?
    var description: String?
    var image: String?

    enum Origine: String, Codable, Sendable {
        /// Lue dans la section `## Entités` ou sur la carte d'un rapport fornews.
        case rapport
        /// Trouvée dans le texte par `NLTagger`.
        case detection
    }

    /// Un journal, un site, une agence que le document CITE comme source (« — La Liberté,
    /// 6 octobre 2026 », un lien vers laliberte.ch) : montré à part, jamais envoyé à Wikidata.
    var source = false

    var aDesCoordonnees: Bool { latitude != nil && longitude != nil }

    /// Un article devant le nom (« la CIA », « l'ONU ») fait échouer la recherche Wikidata, qui
    /// connaît « CIA », et sépare deux noms d'une même chose : un rapport fornews rangeait « l'ONU »
    /// parmi les organisations et « Onu » parmi les lieux. Le nom affiché reste celui du document.
    static func sansArticle(_ nom: String) -> String {
        // Un article EN MINUSCULES suivi d'une espace, ou l'élision « l' » : sans l'espace exigée,
        // « Le » de « Leroy Merlin » passait pour un article (essai du 25/10/2026) ; avec la
        // majuscule, « Le Monde » serait devenu « Monde ». Un titre porte son article en capitale.
        let motif = #"^(?:(?:la|le|les|the|der|die|das|el|los|las|il|lo|gli)\s+|l['’]\s*)(?=\p{Lu})"#
        let r = nom.replacingOccurrences(of: motif, with: "", options: .regularExpression)
        return r.isEmpty ? nom : r
    }

    /// La clé d'un nom (sans article, casse, accents) : l'identifiant d'une entité. Gardée une fois
    /// calculée : appelée des millions de fois sur un grand coffre (chaque `id`), elle compilait une
    /// expression régulière et repliait le nom à chaque appel — l'interface collait par à-coups
    /// (Patrick, 30/11/2026 : « Les écrans collent un peu partout », 1 152 entités).
    static func cle(_ nom: String) -> String {
        CacheCles.partage.verrou.lock()
        if let c = CacheCles.partage.cles[nom] { CacheCles.partage.verrou.unlock(); return c }
        CacheCles.partage.verrou.unlock()
        let c = sansArticle(nom).folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "’", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        CacheCles.partage.verrou.lock()
        if CacheCles.partage.cles.count > 50_000 { CacheCles.partage.cles.removeAll() }
        CacheCles.partage.cles[nom] = c
        CacheCles.partage.verrou.unlock()
        return c
    }
}

/// Les clés déjà calculées, partagées entre les fils.
private final class CacheCles: @unchecked Sendable {
    static let partage = CacheCles()
    let verrou = NSLock()
    var cles: [String: String] = [:]
}

// MARK: - Rapport fornews

/// Ce qu'un rapport fornews donne de lui-même : sa section `## Entités` (un `### genre` puis des
/// `- [[Nom]]`) et les marqueurs de ses cartes `leaflet` (`marker: icône,lat,long,[[Nom]]`). On ne
/// demande jamais à Wikidata ce que le document donne déjà.
extension EntiteDocument {
    /// 1.6 : un nom qui porte des chiffres n'est jamais une personne — « Autumn-27 », un groupe de
    /// pirates, était rangé parmi les personnes, sans fiche pour le corriger (recette MCP du
    /// 1/12/2026). Son genre devient « autre » ; Wikidata ou l'utilisateur le précisent.
    static func genreVraisemblable(_ type: TypeEntite, nom: String) -> TypeEntite {
        type == .person && nom.contains(where: \.isNumber) ? .autre : type
    }
}

/// 1.7 — La liste des entités que l'éditeur insère (« Insérer la liste des entités… ») : la section
/// d'un rapport fornews, que `LecteurRapportFornews` relit et que render.js met en forme — un titre
/// « Entités », un sous-titre par genre, un `- [[Nom]]` par entité. Titres et genres dans la langue
/// de l'app, parmi ceux que le lecteur reconnaît.
enum SectionEntites {
    /// Le titre de la section, tel que `estTitreEntites` et render.js le reconnaissent. Pas `tr` :
    /// la traduction hindi de l'interface (« एंटिटी ») n'est pas celle des rapports (« इकाइयाँ »).
    static let titres: [String: String] = [
        "fr": "Entités", "en": "Entities", "de": "Entitäten", "es": "Entidades", "it": "Entità",
        "pt-BR": "Entidades", "nl": "Entiteiten", "ja": "エンティティ", "ko": "개체", "zh-Hans": "实体",
        "ru": "Сущности", "uk": "Сутності", "tr": "Varlıklar", "vi": "Thực thể", "hi": "इकाइयाँ"]

    static func genre(_ t: TypeEntite) -> String {
        switch t {
        case .person: tr("Personnalités")
        case .org: tr("Organisations")
        case .gpe, .loc: tr("Lieux")
        case .product: tr("Produits")
        case .event: tr("Événements")
        case .work: tr("Œuvres")
        case .maladie: tr("Santé")
        default: tr("Autres")
        }
    }

    private static let ordre: [TypeEntite] = [.person, .org, .gpe, .product, .event, .work, .maladie, .autre]

    /// Les entités par genre, dans l'ordre de la liste ; les lieux (`gpe`, `loc`) ensemble.
    static func groupes(_ entites: [EntiteDocument]) -> [(titre: String, entites: [EntiteDocument])] {
        ordre.compactMap { t in
            let l = entites.filter { ($0.type == .loc ? .gpe : $0.type) == t }
            return l.isEmpty ? nil : (genre(t), l)
        }
    }

    static func markdown(_ entites: [EntiteDocument]) -> String {
        let titre = titres[Localization.shared.code] ?? titres["en"]!
        var lignes = ["## \(titre)"]
        for g in groupes(entites) {
            lignes += ["", "### \(g.titre)", ""]
            for e in g.entites {
                let nom = e.nom.replacingOccurrences(of: "[", with: "(").replacingOccurrences(of: "]", with: ")")
                    .replacingOccurrences(of: "|", with: "/")
                lignes.append("- [[\(nom)]]")
            }
        }
        return lignes.joined(separator: "\n") + "\n"
    }

    /// Les entités du texte, sur l'appareil, comme l'analyse du lecteur : la section « Entités »
    /// déjà là, puis la détection ; ni dates, ni montants, ni sources citées ; les plus citées
    /// d'abord.
    static func detecter(_ texte: String) async -> [EntiteDocument] {
        let langue = TexteAnalysable.langue(texte) ?? Localization.shared.code
        let declarees = LecteurRapportFornews.lire(texte)
        let (trouvees, _) = await DetecteurEntites.detecter(texte, langue: langue, replis: declarees.isEmpty)
        var vues = Set<String>()
        return (declarees + trouvees.sorted { $0.mentions > $1.mentions })
            .filter { !$0.source && AnalyseEntites.typesMontres.contains($0.type) && vues.insert($0.id).inserted }
    }
}

enum LecteurRapportFornews {

    /// Les entités que le document déclare, avec les coordonnées de ses cartes. Un document qui n'est
    /// pas un rapport fornews rend une liste vide.
    static func lire(_ markdown: String) -> [EntiteDocument] {
        var entites: [EntiteDocument] = []
        var coordonnees: [String: (Double, Double)] = [:]
        var dansSection = false, genre: String?
        var niveauSection = 0
        var cloture: String?          // la clôture du bloc de code ouvert (``` ou ~~~)
        var dansCarte = false

        for brute in markdown.components(separatedBy: .newlines) {
            let ligne = brute.trimmingCharacters(in: .whitespaces)
            if let c = cloture {
                if ligne.hasPrefix(c) { cloture = nil; dansCarte = false; continue }
                if dansCarte, let (nom, lat, lon) = marqueur(ligne) { coordonnees[EntiteDocument.cle(nom)] = (lat, lon) }
                continue
            }
            if ligne.hasPrefix("```") || ligne.hasPrefix("~~~") {
                cloture = String(ligne.prefix(3))
                dansCarte = ligne.dropFirst(3).trimmingCharacters(in: .whitespaces).lowercased() == "leaflet"
                continue
            }
            // La section « Entités » à tout niveau de titre, ses genres au niveau suivant : un rapport
            // fornews l'écrit en `##` / `###`, une fiche « personnalité du jour » en `###` / `####`
            // (Patrick, 11/11/2026 — la section était ignorée, il ne restait que la carte).
            if let (niveau, titre) = titre(ligne) {
                if estTitreEntites(titre) {
                    dansSection = true; niveauSection = niveau; genre = nil
                } else if dansSection && niveau > niveauSection {
                    genre = titre
                } else {
                    dansSection = false; genre = nil
                }
                continue
            }
            guard dansSection, let g = genre, !estGenreDeThemes(g) else { continue }
            // Une entité par ligne (« - [[Nom]] »), ou toutes sur une ligne : « [[Microsoft]] (1674) ·
            // [[OpenAI]] (1060) · … ».
            for nom in liensWiki(ligne) {
                entites.append(EntiteDocument(nom: nom, type: EntiteDocument.genreVraisemblable(typeDuGenre(g), nom: nom), genre: g, origine: .rapport))
            }
        }

        // Seul le contrôle de validité de fornews (`estValide`) : il écarte « 7 », un titre seul, un
        // terme générique. ⛔ Pas `filtrer` : il rectifie un extrait de texte brut, et coupait la
        // fin en minuscules d'un nom déjà propre — « Union européenne » devenait « Union », que
        // Wikidata rattachait ensuite à une ville de Caroline du Sud (essai du 25/10/2026).
        var resultat = entites.filter { DetecteurEntites.valide(EntiteDetectee(valeur: $0.nom, type: $0.type)) }
        // Un lieu de la carte absent de la section reste un lieu du document.
        let nomsCarte = nomsDesMarqueurs(markdown)
        for (cle, _) in coordonnees where !resultat.contains(where: { $0.id == cle }) {
            if let nom = nomsCarte[cle] {
                resultat.append(EntiteDocument(nom: nom, type: .gpe, origine: .rapport))
            }
        }
        for i in resultat.indices {
            if let (lat, lon) = coordonnees[resultat[i].id] {
                resultat[i].latitude = lat
                resultat[i].longitude = lon
            }
        }
        return dedoublonner(resultat)
    }

    /// `### Titre` → (3, « Titre ») ; nil si la ligne n'est pas un titre.
    static func titre(_ ligne: String) -> (Int, String)? {
        guard ligne.hasPrefix("#") else { return nil }
        let niveau = ligne.prefix(while: { $0 == "#" }).count
        guard (1...6).contains(niveau), ligne.dropFirst(niveau).first == " " else { return nil }
        return (niveau, ligne.dropFirst(niveau).trimmingCharacters(in: .whitespaces))
    }

    /// Les thèmes d'une fiche (« Pouvoir », « Sécurité ») ne sont pas des entités.
    static func estGenreDeThemes(_ genre: String) -> Bool {
        let g = plier(genre)
        return ["theme", "thema", "tema", "テーマ", "主题", "주제", "тем", "konu", "chủ đề", "विषय"].contains { g.hasPrefix(plier($0)) }
    }

    /// Le titre de la section d'entités, dans les cinq langues d'export de fornews — la même liste
    /// fermée que `isEntityHeading` dans render.js : « Sources » ou « Entités clés » ne comptent pas.
    static func estTitreEntites(_ titre: String) -> Bool {
        let a = plier(titre)
        if titresEntitesAutres.contains(a) { return true }
        return a.range(of: #"^(?:entit(?:es?|y|ies|a|at(?:en)?|aet(?:en)?)|entidad(?:es)?)$"#,
                       options: .regularExpression) != nil
    }

    /// Les titres des dix autres langues de fornews (`RapportObsidian.labels`), comme
    /// `ENTITY_HEADINGS_LANG` dans render.js ; pliés comme le titre qu'on leur compare.
    static let titresEntitesAutres: Set<String> = Set(["エンティティ", "개체", "实体", "Сущности", "Сутності",
                                                        "इकाइयाँ", "Thực thể", "Varlıklar", "Entiteiten"].map(plier))

    /// Le type d'un genre de la section, d'après les libellés de fornews (`LibellesAnalyste`), dans
    /// ses cinq langues, et ceux des dix autres langues de l'app (fornews écrit encore ses genres en
    /// français pour celles-ci ; un rapport écrit ou traduit à la main les a dans sa langue). Un
    /// genre inconnu range ses entités en « Autres ».
    static func typeDuGenre(_ genre: String) -> TypeEntite {
        let g = plier(genre)
        func commence(_ prefixes: [String]) -> Bool { prefixes.contains { g.hasPrefix(plier($0)) } }
        if commence(["personnalit", "personne", "people", "person", "personalidad", "pessoa", "人物", "인물",
                     "персон", "люди", "особ", "kişi", "nhân vật", "người", "व्यक्ति"]) { return .person }
        if commence(["organi", "組織", "组织", "机构", "조직", "организ", "організ", "kuruluş", "tổ chức", "संगठन"]) { return .org }
        if commence(["lieu", "place", "orte", "ort ", "lugar", "luogh", "luogo", "pays", "countr", "ville", "cit",
                     "plaats", "local", "場所", "地名", "地点", "장소", "мест", "місц", "yer", "địa điểm", "स्थान"]) { return .gpe }
        // 1.7 : « Œuvres » et « Prodotti » de la liste insérée par l'éditeur (`SectionEntites`),
        // dans les quinze langues de l'app.
        if commence(["produ", "prodott", "oeuvre", "work", "werk", "obra", "opere", "modele", "model", "modell", "modelo",
                     "modello", "製品", "产品", "제품", "作品", "작품", "продукт", "произвед", "твор", "ürün", "eser",
                     "sản phẩm", "tác phẩm", "उत्पाद", "कृति"]) { return .product }
        if commence(["evenement", "event", "ereignis", "acontecimiento", "evento", "gebeurtenis", "出来事", "イベント",
                     "事件", "사건", "이벤트", "событи", "поді", "olay", "sự kiện", "घटना"]) { return .event }
        if commence(["sante", "health", "gesundheit", "salud", "salute", "maladie", "disease", "gezondheid", "saúde",
                     "健康", "건강", "здоров", "sağlık", "sức khỏe", "स्वास्थ्य"]) { return .maladie }
        return .autre
    }

    /// Tous les liens d'une ligne, dans l'ordre : « [[A]] (3) · [[B|b]] » → [« A », « B »].
    static func liensWiki(_ ligne: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: #"\[\[([^\]|]+)(?:\|[^\]]+)?\]\]"#) else { return [] }
        let ns = ligne as NSString
        return re.matches(in: ligne, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            let nom = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)
            return nom.isEmpty ? nil : nom
        }
    }

    /// `- [[Nom]]` ou `- [[Nom|libellé]]` → « Nom ».
    static func lienWiki(_ ligne: String) -> String? {
        guard let r = ligne.range(of: #"\[\[([^\]|]+)(?:\|[^\]]+)?\]\]"#, options: .regularExpression) else { return nil }
        let interieur = ligne[r].dropFirst(2).dropLast(2)
        let nom = interieur.split(separator: "|", maxSplits: 1).first.map(String.init) ?? ""
        let propre = nom.trimmingCharacters(in: .whitespaces)
        return propre.isEmpty ? nil : propre
    }

    /// `marker: default,48.59472,38.00083,[[Bakhmut]]` → (« Bakhmut », 48.59, 38.00).
    static func marqueur(_ ligne: String) -> (String, Double, Double)? {
        guard ligne.lowercased().hasPrefix("marker:") else { return nil }
        let champs = ligne.dropFirst(7).split(separator: ",", maxSplits: 3).map { $0.trimmingCharacters(in: .whitespaces) }
        // Deux formes, comme le lecteur (`parseMarkerLine`) : celle du plugin Obsidian que fornews
        // écrit, « type, lat, lon, étiquette », et la courte, « lat, lon, étiquette », des cartes
        // écrites à la main.
        let lat: Double, lon: Double, etiquette: String
        if champs.count == 4, let a = Double(champs[1]), let b = Double(champs[2]) {
            lat = a; lon = b; etiquette = champs[3]
        } else if champs.count >= 3, let a = Double(champs[0]), let b = Double(champs[1]) {
            lat = a; lon = b; etiquette = champs[2...].joined(separator: ", ")
        } else {
            return nil
        }
        guard CoordonneeTerrestre.estValide(latitude: lat, longitude: lon),
              // Le lien d'une épingle porte parfois sa légende : « [[Santa Clara · siège de Nvidia]] ».
              let nom = nomDuLieu(lienWiki(etiquette) ?? etiquette)
        else { return nil }
        return (nom, lat, lon)
    }

    /// Le lieu dans l'étiquette d'un marqueur. Une carte écrite à la main ou par une IA légende
    /// souvent ses épingles — « Berlin · sommet Invest in Germany du 19 octobre » — : le lieu est
    /// avant le premier séparateur. L'étiquette entière devenait une « entité géopolitique », et
    /// « Santa Clara » comptait deux fois sous deux légendes (Patrick, 11/11/2026).
    static func nomDuLieu(_ etiquette: String) -> String? {
        var nom = etiquette
        for separateur in [" · ", " — ", " – ", " | ", " - "] {
            if let r = nom.range(of: separateur) { nom = String(nom[..<r.lowerBound]) }
        }
        nom = nom.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "__", with: "")
            .trimmingCharacters(in: CharacterSet.whitespaces.union(.punctuationCharacters).subtracting(CharacterSet(charactersIn: ".")))
        return nom.isEmpty ? nil : nom
    }

    /// Le document a-t-il une section « Entités » (un rapport fornews) ? Une carte seule ne fait
    /// pas un rapport : ses lieux s'ajoutent à la détection, qui ne doit pas être sautée — sans
    /// quoi un document à carte n'avait que des lieux, ni personne ni organisation.
    static func aUneSectionEntites(_ markdown: String) -> Bool {
        var cloture: String?
        for brute in markdown.components(separatedBy: .newlines) {
            let ligne = brute.trimmingCharacters(in: .whitespaces)
            if let c = cloture { if ligne.hasPrefix(c) { cloture = nil }; continue }
            if ligne.hasPrefix("```") || ligne.hasPrefix("~~~") { cloture = String(ligne.prefix(3)); continue }
            if let (_, t) = titre(ligne), estTitreEntites(t) { return true }
        }
        return false
    }

    private static func nomsDesMarqueurs(_ markdown: String) -> [String: String] {
        var noms: [String: String] = [:]
        for ligne in markdown.components(separatedBy: .newlines) {
            if let (nom, _, _) = marqueur(ligne.trimmingCharacters(in: .whitespaces)) { noms[EntiteDocument.cle(nom)] = nom }
        }
        return noms
    }

    static func plier(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespaces)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "œ", with: "oe")
    }

    static func dedoublonner(_ entites: [EntiteDocument]) -> [EntiteDocument] {
        var vues = Set<String>()
        return entites.filter { vues.insert($0.id).inserted }
    }
}

// MARK: - Détection dans le texte

/// La détection de fornews (`NERNaturalLanguage`) appliquée au texte d'un document : `NLTagger`
/// pour les personnes, lieux et organisations, puis `FiltreEntitesNER`. Ni Apple Intelligence ni
/// réseau : elle marche sur tout appareil, hors ligne.
enum DetecteurEntites {

    /// fornews borne chaque passe de `NLTagger` à 20 000 caractères : l'appel est synchrone et ne
    /// s'interrompt pas. Un document plus long est lu par morceaux de cette taille.
    static let tailleMorceau = 20_000

    /// Le moyen qui a servi, pour le diagnostic des builds de test.
    enum Methode: String, Sendable {
        case nlTagger = "NLTagger"
        case appleIntelligence = "Apple Intelligence"
        case majuscules = "repli majuscules"
    }

    /// Trois étages, du meilleur au plus sûr.
    /// ⚠️ **Sur iOS, le modèle de noms de `NLTagger` peut manquer** : il ne propose alors que la
    /// langue, l'écriture et le découpage, ne trouve AUCUN nom, et ne le dit pas. Signalé par
    /// Patrick le 25/10/2026 (« Donald Trump, Elon Musk ne sont pas détectés ») ; le simulateur le
    /// montre (`availableTagSchemes` sans `NameType`), alors que le Mac l'a toujours.
    /// 1. `NLTagger`, après avoir demandé son modèle au système — huit secondes au plus : au
    ///    simulateur, la demande ne revient jamais.
    /// 2. À défaut, Apple Intelligence, avec l'extraction de fornews (`NERFoundationModels`).
    /// 3. En dernier recours, les suites de mots à majuscule, passées au même filtre ; Wikidata,
    ///    s'il est accepté, leur donne ensuite leur genre.
    /// `replis` : faute de noms par NLTagger, redemander le modèle puis essayer Apple Intelligence —
    /// des secondes, parfois des dizaines. Pas pour un rapport qui nomme déjà ses entités : la
    /// détection n'y ajoute que ce qu'il ne nommait pas (Patrick, B125 : « l'affichage des entités
    /// d'un document est trop lent »).
    /// `partiel` : appelé après chaque morceau lu, avec les entités retenues jusque-là et le nombre
    /// de morceaux faits sur le total — la liste s'affiche au fur et à mesure (Patrick, 29/10/2026).
    static func detecter(_ markdown: String, langue: String?, replis: Bool = true,
                         partiel: Partiel? = nil) async -> (entites: [EntiteDocument], methode: Methode) {
        let texte = TexteAnalysable.depuis(markdown)
        guard !texte.isEmpty else { return ([], .nlTagger) }
        let total = morceaux(texte).count
        // `NLTagger` d'abord, même quand il ne déclare pas son modèle de noms : au simulateur
        // (iOS 26.5 et 27.1), `availableTagSchemes` ne le liste pas, et pourtant il trouve les noms
        // (29/10/2026). Sans ce premier essai, on passait au repli par majuscules, dont l'allemand
        // fait des personnes de « Juni » ou « Sie ».
        var brutes = await parNLTagger(texte, langue: langue) { cumul, fait in
            await partiel?(retenues(cumul, texte: nil), fait, total)
        }
        var methode = Methode.nlTagger
        if brutes.isEmpty, replis {
            // Rien trouvé : le modèle de noms est redemandé — même déclaré, il peut manquer sur
            // l'appareil (Duo, B122 : « Aucune entité », NLTagger, langue fr) —, puis réessayé ;
            // ensuite Apple Intelligence. Les majuscules seulement sans modèle déclaré : avec un
            // modèle qui ne trouve rien, mieux vaut aucune entité que des mots courants.
            let declare = NLTagger.availableTagSchemes(for: .word, language: NLLanguage(langue ?? "en")).contains(.nameType)
            if await modeleDeNomsPret(langue, redemander: true) {
                brutes = await parNLTagger(texte, langue: langue) { cumul, fait in
                    await partiel?(retenues(cumul, texte: nil), fait, total)
                }
            }
            let totalIA = min(morceaux(texte, taille: 6_000).count, 6)
            if brutes.isEmpty, let parIA = await parAppleIntelligence(texte, langue: langue, apresMorceau: { cumul, fait in
                await partiel?(retenues(cumul, texte: nil), fait, totalIA)
            }) {
                brutes = parIA
                methode = .appleIntelligence
            } else if brutes.isEmpty, !declare {
                brutes = parMajuscules(texte)
                methode = .majuscules
            }
        }
        return (retenues(brutes, texte: texte), methode)
    }

    /// Ce que la détection rend à la liste, morceau par morceau.
    typealias Partiel = @Sendable (_ entites: [EntiteDocument], _ fait: Int, _ total: Int) async -> Void

    /// Les noms détectés qui passent les filtres, en entités du document. `texte` : l'ancrage dans
    /// le texte et les sigles d'organisations, qui relisent tout le document — pas pour une liste
    /// partielle, où ils coûtaient plus que la détection elle-même.
    static func retenues(_ brutes: [EntiteDetectee], texte: String?) -> [EntiteDocument] {
        // « IA », « AI » : l'intelligence artificielle, un nom commun — que le repli par majuscules
        // comptait quatorze fois dans un briefing, et que Wikidata prenait pour Internet Archive.
        // Les noms d'une écriture sans casse passent à côté du filtre de fornews (voir `valide`).
        let sansCasse = brutes.filter { Self.ecritureSansCasse($0.valeur) && Self.valide($0) }
        let filtrees = (FiltreEntitesNER.filtrer(brutes.filter { !Self.ecritureSansCasse($0.valeur) }, texteSource: texte) + sansCasse)
            .filter { !Self.nomsCommunsEnSigle.contains($0.valeur) }
        return filtrees.map { EntiteDocument(nom: $0.valeur,
                                             type: EntiteDocument.genreVraisemblable(($0.type == .person || $0.type == .org) && lieuNomme($0.valeur) ? .loc : $0.type, nom: $0.valeur),
                                             origine: .detection) }
    }


    /// Les mots qui font d'un nom un lieu, quoi qu'en dise le modèle de noms : « Schloss Chillon »,
    /// « Chillon Castle » étaient des personnes sur Mac (captures du 31/10/2026). Sans les mots qui
    /// sont aussi des noms de famille courants (Berg, Monte, See…).
    static let motsQuiFontUnLieu: Set<String> = ["castle", "chateau", "schloss", "castello", "castillo", "kasteel",
                                                 "lake", "lac", "lago", "loch", "mount", "mountain", "glacier",
                                                 "gletscher", "ghiacciaio", "river", "fleuve", "island", "peninsula"]

    /// Un nom de plusieurs mots dont un mot désigne un lieu.
    static func lieuNomme(_ nom: String) -> Bool {
        let mots = KeywordMatcher.normalize(nom).split { !$0.isLetter }.map(String.init)
        return mots.count >= 2 && mots.contains(where: motsQuiFontUnLieu.contains)
    }

    static let nomsCommunsEnSigle: Set<String> = ["IA", "AI", "KI"]

    /// Un nom écrit sans majuscule possible : japonais, chinois, coréen, devanagari… Le filtre de
    /// fornews exige une majuscule dans le nom d'une personne, d'une organisation ou d'un lieu : dans
    /// ces écritures, il les rejetait tous — « Aucune entité » pour tout document japonais (29/10/2026,
    /// captures des quinze langues). Signalé à fornews ; ici, ces noms gardent les seuls contrôles
    /// qui valent pour toutes les écritures.
    static func ecritureSansCasse(_ nom: String) -> Bool {
        nom.contains(where: \.isLetter) && !nom.contains(where: { $0.isUppercase || $0.isLowercase })
    }

    /// Le contrôle de validité de fornews, sauf pour une écriture sans casse : au moins deux
    /// caractères, au moins une lettre, pas un nombre.
    static func valide(_ e: EntiteDetectee) -> Bool {
        guard ecritureSansCasse(e.valeur) else { return FiltreEntitesNER.estValide(e) }
        let v = e.valeur.trimmingCharacters(in: .whitespacesAndNewlines)
        return v.count >= 2 && v.contains(where: \.isLetter)
    }

    /// Le modèle de noms de `NLTagger` est-il là, pour cette langue ? Sinon, on le demande.
    /// `redemander` : même déclaré, le modèle est demandé à nouveau (il peut manquer quand même).
    static func modeleDeNomsPret(_ langue: String?, redemander: Bool = false) async -> Bool {
        let l = NLLanguage(langue ?? "en")
        func present() -> Bool { NLTagger.availableTagSchemes(for: .word, language: l).contains(.nameType) }
        if present(), !redemander { return true }
        // Une demande par langue et par lancement : sans réponse, la suivante attendrait encore huit
        // secondes pour rien.
        guard await DemandesDeModele.partage.premiere(l) else { return false }
        // Une vraie course : la demande ignore l'annulation (au simulateur, elle ne revient jamais),
        // attendre sa fin bloquait l'analyse — « Lecture du document… » sans fin. Le premier qui
        // répond, du téléchargement ou du délai, reprend ; l'autre est abandonné.
        await withCheckedContinuation { (suite: CheckedContinuation<Void, Never>) in
            let reprise = UneSeuleFois(suite)
            Task.detached { _ = try? await NLTagger.requestAssets(for: l, tagScheme: .nameType); reprise.reprendre() }
            Task.detached { try? await Task.sleep(for: .seconds(8)); reprise.reprendre() }
        }
        return present()
    }

    /// Reprend une attente une seule fois, quel que soit le nombre de concurrents qui finissent.
    final class UneSeuleFois: @unchecked Sendable {
        private var suite: CheckedContinuation<Void, Never>?
        private let verrou = NSLock()
        init(_ suite: CheckedContinuation<Void, Never>) { self.suite = suite }
        func reprendre() {
            verrou.lock(); let s = suite; suite = nil; verrou.unlock()
            s?.resume()
        }
    }

    /// Les langues dont le modèle de noms a déjà été demandé depuis le lancement.
    actor DemandesDeModele {
        static let partage = DemandesDeModele()
        private var faites = Set<String>()
        func premiere(_ l: NLLanguage) -> Bool { faites.insert(l.rawValue).inserted }
    }

    /// `apresMorceau` : les noms trouvés jusque-là, et le nombre de morceaux faits.
    static func parNLTagger(_ texte: String, langue: String?,
                            apresMorceau: (@Sendable ([EntiteDetectee], Int) async -> Void)? = nil) async -> [EntiteDetectee] {
        await Task.detached(priority: .utility) {
            var vues = Set<String>()
            var resultat: [EntiteDetectee] = []
            for (i, morceau) in morceaux(texte).enumerated() {
                if Task.isCancelled { break }
                let tagger = NLTagger(tagSchemes: [.nameType])
                tagger.string = morceau
                if let langue { tagger.setLanguage(NLLanguage(langue), range: morceau.startIndex..<morceau.endIndex) }
                tagger.enumerateTags(in: morceau.startIndex..<morceau.endIndex, unit: .word, scheme: .nameType,
                                     options: [.omitPunctuation, .omitWhitespace, .joinNames]) { tag, range in
                    guard let tag, let type = type(de: tag) else { return true }
                    let valeur = String(morceau[range]).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !valeur.isEmpty else { return true }
                    if vues.insert("\(type.rawValue):\(valeur.lowercased())").inserted {
                        resultat.append(EntiteDetectee(valeur: valeur, type: type))
                    }
                    return true
                }
                await apresMorceau?(resultat, i + 1)
            }
            return resultat
        }.value
    }

    /// Apple Intelligence lit le document par morceaux (sa fenêtre est petite) : six au plus, soit
    /// les ~36 000 premiers caractères — au-delà, l'attente ne vaut plus ce qu'elle rapporte. nil
    /// quand le modèle de l'appareil n'est pas disponible.
    static func parAppleIntelligence(_ texte: String, langue: String?,
                                     apresMorceau: (@Sendable ([EntiteDetectee], Int) async -> Void)? = nil) async -> [EntiteDetectee]? {
        #if canImport(FoundationModels)
        guard case .available = SystemLanguageModel.default.availability else { return nil }
        var resultat: [EntiteDetectee] = []
        for (i, morceau) in morceaux(texte, taille: 6_000).prefix(6).enumerated() {
            if Task.isCancelled { break }
            if let trouvees = try? await NERConstant.detecter(morceau) { resultat += trouvees }
            await apresMorceau?(resultat, i + 1)
        }
        // Rien de rendu (refus, délai, fenêtre dépassée) : l'étage suivant prend la main, plutôt
        // qu'une liste vide — c'est ce qu'on voyait au simulateur, qui emprunte le modèle du Mac.
        return resultat.isEmpty ? nil : resultat
        #else
        return nil
        #endif
    }

    /// Le dernier recours : les noms qui REVIENNENT. Dans chaque ligne, les suites de mots à
    /// majuscule (« Donald Trump », « Banque centrale européenne ») ; on en compte les groupes de
    /// un à trois mots. Restent les groupes de deux ou trois mots vus au moins deux fois, et les mots
    /// seuls vus trois fois hors du début d'une phrase, où tout mot prend la majuscule ; une forme
    /// qui n'apparaît que dans une forme plus longue est retirée. Les titres anglais, où chaque mot
    /// a sa majuscule (« Musk Says SpaceXAI Will Rebrand »), ne reviennent pas : ils tombent.
    /// Genre inconnu (`autre`) : Wikidata, s'il est accepté, le donne ensuite.
    static func parMajuscules(_ texte: String) -> [EntiteDetectee] {
        let liens: Set<String> = ["de", "du", "des", "la", "le", "d’", "d'", "von", "van", "der", "di", "da", "del", "of", "the"]
        func majuscule(_ m: Substring) -> Bool { m.first.map { $0.isUppercase } ?? false }
        var comptes: [String: Int] = [:], ordre: [String] = []
        func compter(_ g: String) { if comptes[g] == nil { ordre.append(g) }; comptes[g, default: 0] += 1 }
        for ligne in texte.split(whereSeparator: \.isNewline) {
            // Des mots, sans la ponctuation qui les colle ; une fin de phrase coupe la suite.
            let mots = ligne.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\u{00A0}" })
            var suite: [Substring] = [], debutPhrase = true
            func fermer() {
                // Les mots de liaison ne commencent ni ne terminent un groupe.
                while let d = suite.last, liens.contains(d.lowercased()) { suite.removeLast() }
                let n = suite.count
                for i in 0..<n {
                    for l in 1...3 where i + l <= n {
                        let groupe = suite[i..<i + l]
                        guard majuscule(groupe.first!), majuscule(groupe.last!) else { continue }
                        if l == 1 && i == 0 && debutPhraseSuite { continue }
                        compter(groupe.joined(separator: " "))
                    }
                }
                suite = []
            }
            var debutPhraseSuite = false
            for brut in mots {
                let fin = brut.last.map { ".!?:;".contains($0) } ?? false
                var mot = brut.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?()[]«»\"“”*_"))[...]
                // Le possessif anglais : « Elon Musk's » est Elon Musk.
                if mot.hasSuffix("'s") || mot.hasSuffix("’s") { mot = mot.dropLast(2) }
                if !mot.isEmpty, majuscule(mot) || (!suite.isEmpty && liens.contains(mot.lowercased())) {
                    if suite.isEmpty { debutPhraseSuite = debutPhrase }
                    suite.append(mot)
                } else {
                    fermer()
                }
                if fin || brut.hasSuffix(",") { fermer() }
                debutPhrase = fin
            }
            fermer()
        }
        let gardes = ordre.filter { g in
            let n = comptes[g] ?? 0
            return g.contains(" ") ? n >= 2 : n >= 3
        }
        // Une forme qui n'apparaît que dans une plus longue (« Donald » dans « Donald Trump ») part.
        let utiles = gardes.filter { g in
            !gardes.contains { l in l != g && l.count > g.count && " \(l) ".contains(" \(g) ") && comptes[l] == comptes[g] }
        }
        return utiles.map { EntiteDetectee(valeur: $0, type: .autre) }
    }

    /// La correspondance de `NERNaturalLanguage.map` dans fornews : `NLTagger` ne distingue pas un
    /// pays d'une ville, tout lieu devient `gpe`.
    static func type(de tag: NLTag) -> TypeEntite? {
        switch tag {
        case .personalName:     return .person
        case .placeName:        return .gpe
        case .organizationName: return .org
        default:                return nil
        }
    }

    /// Des morceaux d'au plus `taille` caractères, coupés entre deux paragraphes.
    static func morceaux(_ texte: String, taille tailleMorceau: Int = tailleMorceau) -> [String] {
        guard texte.count > tailleMorceau else { return [texte] }
        var resultat: [String] = [], courant = ""
        for paragraphe in texte.components(separatedBy: "\n\n") {
            if courant.count + paragraphe.count > tailleMorceau, !courant.isEmpty {
                resultat.append(courant); courant = ""
            }
            courant += (courant.isEmpty ? "" : "\n\n") + String(paragraphe.prefix(tailleMorceau))
        }
        if !courant.isEmpty { resultat.append(courant) }
        return resultat
    }

    /// Un mot seul que la détection donne pour une personne ou une organisation, et que le texte ne
    /// montre JAMAIS hors d'un nom plus long, quel qu'en soit le genre : « Moritz » de « St. Moritz »,
    /// « Lake » de « Lake Geneva », « Chillon » de « Schloss Chillon » (captures Mac, 31/10/2026).
    /// Il suffit qu'il paraisse une fois seul pour rester : « Trump » cité à part de « la Maison
    /// Blanche de Donald Trump » garde sa place (voir `absorberFormesCourtes`).
    static func retirerMotsDeNomsPlusLongs(_ entites: [EntiteDocument]) -> [EntiteDocument] {
        entites.filter { e in
            guard e.origine == .detection, e.type == .person || e.type == .org,
                  !e.id.contains(" "), e.mentions > 0 else { return true }
            let dedans = entites.filter { f in
                f.id != e.id && f.id.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(Substring(e.id))
            }.reduce(0) { $0 + $1.mentions }
            return e.mentions > dedans
        }
    }

    /// Une entité détectée qui n'est qu'une partie, en mots entiers, d'un nom plus long du même genre
    /// (« Union » d'« Union européenne »), ou la fin du nom complet d'une personne (« Poutine » de
    /// « Vladimir Poutine », même typé organisation par `NLTagger`, comme « Musk »), n'est pas une
    /// entité de plus : le nom complet la reprend, avec ses mentions.
    /// ⛔ Jamais une personne dans un nom d'un autre genre : `NLTagger` repère parfois « Maison
    /// Blanche de Donald Trump » comme organisation, et Donald Trump disparaissait de la liste
    /// (signalé par Patrick, 25/10/2026, avec Elon Musk).
    static func absorberFormesCourtes(_ entites: [EntiteDocument]) -> [EntiteDocument] {
        var resultat = entites
        var retirees = Set<String>()
        // Un genre inconnu (le repli par majuscules) ne dit pas qui contient qui : « Trump » se
        // fondait dans « After Trump Pushes », titre répété d'un briefing anglais.
        for courte in entites where courte.origine == .detection && courte.type != .autre {
            let mots = courte.id.split(separator: " ")
            let longue = entites.firstIndex { l in
                guard l.id != courte.id, l.id.count > courte.id.count, !retirees.contains(l.id), l.type != .autre else { return false }
                let motsLongs = l.id.split(separator: " ")
                if l.type == courte.type, contientMots(motsLongs, mots) { return true }
                // La fin du nom d'une personne : son patronyme, quel que soit le genre donné à la forme courte.
                return l.type == .person && motsLongs.count > mots.count && Array(motsLongs.suffix(mots.count)) == mots
            }
            guard let i = longue else { continue }
            retirees.insert(courte.id)
            if let j = resultat.firstIndex(where: { $0.id == entites[i].id }) {
                resultat[j].mentions = max(resultat[j].mentions, courte.mentions)
            }
        }
        // Une personne détectée dont le nom FINIT par celui d'une autre personne n'est que ce nom
        // précédé d'un titre : « Le président ukrainien Volodymyr Zelensky » est Volodymyr Zelensky.
        for longue in entites where longue.origine == .detection && longue.type == .person && !retirees.contains(longue.id) {
            let mots = longue.id.split(separator: " ")
            guard let j = resultat.firstIndex(where: { p in
                p.type == .person && p.id != longue.id && !retirees.contains(p.id)
                    && p.id.split(separator: " ").count >= 2
                    && mots.count > p.id.split(separator: " ").count
                    && Array(mots.suffix(p.id.split(separator: " ").count)) == p.id.split(separator: " ")
            }) else { continue }
            retirees.insert(longue.id)
            resultat[j].mentions = max(resultat[j].mentions, longue.mentions)
        }
        // Genre inconnu : un mot seul (« Trump », « Donald ») rejoint le nom de deux ou trois mots
        // qui finit ou commence par lui et revient le plus souvent (« Donald Trump », pas
        // « President Donald Trump »).
        for courte in entites where courte.origine == .detection && courte.type == .autre && !courte.id.contains(" ") {
            let candidats = resultat.filter { l in
                l.type == .autre && !retirees.contains(l.id) && l.id != courte.id
                    && (2...3).contains(l.id.split(separator: " ").count)
                    && [l.id.split(separator: " ").last, l.id.split(separator: " ").first]
                        .contains { $0.map(String.init) == courte.id }
            }
            guard let meilleur = candidats.max(by: { $0.mentions < $1.mentions }),
                  let j = resultat.firstIndex(where: { $0.id == meilleur.id }) else { continue }
            retirees.insert(courte.id)
            resultat[j].mentions = max(resultat[j].mentions, courte.mentions)
        }
        return resultat.filter { !retirees.contains($0.id) }
    }

    /// La distance d'édition entre deux noms pliés (« ryad », « riyad » : 1).
    static func distance(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        if x.isEmpty { return y.count }
        var prec = Array(0...y.count)
        for i in 1...x.count {
            var cour = [i] + Array(repeating: 0, count: y.count)
            for j in 1...max(1, y.count) where !y.isEmpty {
                cour[j] = min(prec[j] + 1, cour[j - 1] + 1, prec[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1))
            }
            prec = cour
        }
        return prec[y.count]
    }

    private static func contientMots(_ long: [Substring], _ court: [Substring]) -> Bool {
        guard !court.isEmpty, court.count < long.count else { return false }
        return (0...(long.count - court.count)).contains { Array(long[$0..<$0 + court.count]) == court }
    }

    /// Le nombre de mentions de chaque entité dans le texte, en mots entiers, sans casse ni accents.
    static func compterMentions(_ entites: inout [EntiteDocument], dans markdown: String) {
        let texte = EntiteDocument.cle(TexteAnalysable.depuis(markdown))
        for i in entites.indices {
            let motif = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: entites[i].id) + "(?![\\p{L}\\p{N}])"
            guard let re = try? NSRegularExpression(pattern: motif) else { continue }
            entites[i].mentions = re.numberOfMatches(in: texte, range: NSRange(texte.startIndex..., in: texte))
        }
    }
}

// MARK: - Les sources du document

/// Les sources qu'un document cite, pour les tenir à l'écart des entités de son texte (Patrick,
/// B90 : « La Liberté est un journal, il doit être dans les sources ») : les sites des liens
/// (`laliberte.ch` → « laliberte ») et les attributions des légendes (« — La Liberté, 6 octobre »,
/// « … · France 24 »).
enum SourcesDocument {
    struct Sources {
        var noms = Set<String>()
        var domaines = Set<String>()

        /// L'entité est-elle une de ces sources ?
        func contient(_ e: EntiteDocument) -> Bool {
            if noms.contains(e.id) { return true }
            let serre = e.id.filter { $0.isLetter || $0.isNumber }
            return serre.count >= 4 && domaines.contains(serre)
        }
    }

    static func lire(_ markdown: String) -> Sources {
        var r = Sources()
        let ns = markdown as NSString
        let tout = NSRange(location: 0, length: ns.length)
        if let re = try? NSRegularExpression(pattern: #"https?://(?:www\.|m\.|fr\.|de\.|en\.)?([a-z0-9\-]+)\.[a-z]{2,}"#,
                                             options: [.caseInsensitive]) {
            for m in re.matches(in: markdown, range: tout) {
                r.domaines.insert(ns.substring(with: m.range(at: 1)).lowercased().replacingOccurrences(of: "-", with: ""))
            }
        }
        // Les attributions, sur le texte débarrassé de ses balises.
        let texte = markdown.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
        let tns = texte as NSString
        // « — La Liberté, 6 octobre 2026 » : un nom suivi d'une VRAIE date, jour et mois — « — États-
        // Unis, 2 articles » passait pour une source.
        let mois = "janv|févr|fevr|mars|avr|mai|juin|juil|août|aout|sept|oct|nov|déc|dec|jan|feb|mar|apr|may|jun|jul|aug|sep"
            + "|märz|maerz|okt|dez|ene|abr|ago|dic|genn|febb|magg|giug|lugl|sett|ott"
        let attribution = #"[—–]\s+(\p{Lu}[\p{L}\p{N}’'&.\- ]{1,40}?),\s+\d{1,2}\.?\s+(?:"# + mois + ")"
        if let re = try? NSRegularExpression(pattern: attribution, options: [.anchorsMatchLines, .caseInsensitive]) {
            for m in re.matches(in: texte, range: NSRange(location: 0, length: tns.length)) {
                r.noms.insert(EntiteDocument.cle(tns.substring(with: m.range(at: 1))))
            }
        }
        // « … · France 24 » en fin de ligne : seulement si le nom est aussi le site d'un lien.
        if let re = try? NSRegularExpression(pattern: #"·\s+(\p{Lu}[\p{L}\p{N}’'&.\- ]{1,40}?)\s*$"#, options: [.anchorsMatchLines]) {
            for m in re.matches(in: texte, range: NSRange(location: 0, length: tns.length)) {
                let nom = EntiteDocument.cle(tns.substring(with: m.range(at: 1)))
                if r.domaines.contains(nom.filter { $0.isLetter || $0.isNumber }) { r.noms.insert(nom) }
            }
        }
        return r
    }
}

// MARK: - Le texte à lire

/// La prose d'un document Markdown, sans ce qui n'en est pas : frontmatter, blocs de code et de
/// carte, balises HTML, adresses des liens, et la section `## Entités` elle-même (une liste de
/// noms, déjà lue par `LecteurRapportFornews`).
enum TexteAnalysable {
    static func depuis(_ markdown: String) -> String {
        var lignes: [String] = []
        var cloture: String?, dansEntites = false, niveauEntites = 0
        var texte = markdown
        if let r = texte.range(of: "^---\\r?\\n[\\s\\S]*?\\r?\\n---\\r?\\n?", options: .regularExpression),
           r.lowerBound == texte.startIndex {
            texte.removeSubrange(r)
        }
        for brute in texte.components(separatedBy: .newlines) {
            let ligne = brute.trimmingCharacters(in: .whitespaces)
            if let c = cloture { if ligne.hasPrefix(c) { cloture = nil }; continue }
            if ligne.hasPrefix("```") || ligne.hasPrefix("~~~") { cloture = String(ligne.prefix(3)); continue }
            if let (niveau, t) = LecteurRapportFornews.titre(ligne) {
                if LecteurRapportFornews.estTitreEntites(t) { dansEntites = true; niveauEntites = niveau }
                else if !dansEntites || niveau <= niveauEntites { dansEntites = false }
            }
            if dansEntites { continue }
            lignes.append(brute)
        }
        var prose = lignes.joined(separator: "\n")
        let remplacements: [(String, String)] = [
            // Les définitions de référence, `[img1]: data:image/jpeg;base64,…` : les images d'un
            // document importé (Word, PDF), des mégaoctets que NLTagger lisait comme du texte —
            // la détection prenait des secondes pour rien (Patrick, 29/10/2026 : « très lente »).
            (#"(?m)^[ \t]{0,3}\[(?!\^)[^\]]+\]:[ \t]*\S+.*$"#, " "),   // pas les notes [^1]:
            (#"data:[a-z]+/[a-z0-9.+-]+;base64,[A-Za-z0-9+/=]+"#, " "),
            (#"<!--[\s\S]*?-->"#, " "),
            (#"<[^>]+>"#, " "),
            (#"!\[[^\]]*\]\([^)]*\)"#, " "),                // images
            (#"\[([^\]]*)\]\([^)]*\)"#, "$1"),              // liens : le texte, pas l'adresse
            (#"\[\[([^\]|]+)\|([^\]]+)\]\]"#, "$2"),        // [[cible|libellé]]
            // [[nom-de-fichier]] sans libellé : un renvoi entre documents, pas de la prose. Gardé,
            // il passait tel quel dans les extraits de la recherche (« le 25 hebdo-en-correze-une-
            // condamnation… », recette du 29/11/2026) et dans ce que lit la détection des noms.
            // [[Angela Merkel]] reste : un nom n'a pas cette forme.
            (#"\[\[[a-z0-9]+(?:-[a-z0-9]+)+(?:\.md)?\]\]"#, " "),
            (#"\[\[([^\]]+)\]\]"#, "$1"),
            (#"\[\^[^\]]+\]"#, ""),                         // appels de note
            (#"https?://\S+"#, " "),
            (#"[*_`|>#]+"#, " "),
            (#"&nbsp;|&[a-z]+;"#, " "),
        ]
        for (motif, par) in remplacements {
            prose = prose.replacingOccurrences(of: motif, with: par, options: .regularExpression)
        }
        return prose.replacingOccurrences(of: #"[ \t]{2,}"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// La langue dominante de la prose (« fr », « en »…), si `NLLanguageRecognizer` en est sûr.
    static func langue(_ markdown: String) -> String? {
        let r = NLLanguageRecognizer()
        r.processString(String(depuis(markdown).prefix(4000)))
        guard let l = r.dominantLanguage, l != .undetermined else { return nil }
        return l.rawValue.split(separator: "-").first.map(String.init)
    }
}

#if canImport(FoundationModels)
/// 1.7 — Le repli d'Apple Intelligence, mais CONSTANT : le même texte donne les mêmes noms à chaque
/// analyse. `NERFoundationModels` (fornews) tire ses réponses au hasard ; analysé deux fois, un
/// document gagnait ou perdait une personne (Henri Dunant, une fois sur deux dans l'aller-retour
/// des tests MCP du 11/12/2026, où le simulateur n'a pas le modèle de noms de `NLTagger`). Mêmes
/// consignes, même schéma, même ancrage que fornews, avec un tirage glouton. ⏭ fornews 2.0 :
/// l'option `sampling: .greedy` dans `NERFoundationModels`, et ce double disparaît.
enum NERConstant {
    static let consignes = """
        Tu extrais uniquement les VRAIS NOMS PROPRES importants : personnes, organisations, \
        lieux, produits, événements, œuvres précis — ainsi que les MALADIES et agents \
        pathogènes nommés (Ebola, Covid-19, grippe aviaire), qui sont des sujets d'actualité \
        à part entière même quand ils s'écrivent sans majuscule. Donne le nom propre seul, sans article \
        ni adjectif de nationalité. \
        N'extrais jamais : les noms communs, les titres ou fonctions seuls \
        (« président », « ministre », « M. », « Dr »), les gentilés/nationalités \
        (« Grecs », « Français »), ni les termes génériques (« organisateurs », « habitants »). \
        En cas d'orthographes multiples d'un même nom, n'en donne qu'une, la plus complète.
        """

    static func detecter(_ texte: String) async throws -> [EntiteDetectee] {
        let session = LanguageModelSession(instructions: consignes)
        let extrait = String(texte.prefix(max(2_000, BudgetContexteLLM.budgetEntree(motsReponseAttendus: 120, instructions: consignes))))
        let contenu: ResultatNER
        do {
            contenu = try await avecDelaiMaxFond(90) {
                try await session.respond(to: "Extrais les entités nommées de ce texte :\n\n\(extrait)",
                                          generating: ResultatNER.self,
                                          options: GenerationOptions(sampling: .greedy)).content
            }
            SurveillanceInferenceFM.succes()
        } catch is DelaiDepasseErreur {
            SurveillanceInferenceFM.timeout()
            throw DelaiDepasseErreur()
        }
        let candidates = contenu.entites.compactMap { gen -> EntiteDetectee? in
            let valeur = gen.valeur.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !valeur.isEmpty else { return nil }
            return EntiteDetectee(valeur: valeur, type: TypeEntite(rawValue: gen.type.lowercased()) ?? .autre)
        }
        return FiltreEntitesNER.filtrer(candidates, texteSource: extrait)
    }
}
#endif
