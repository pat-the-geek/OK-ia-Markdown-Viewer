import SwiftUI

/// Option Analytic (1.7) — le point de la semaine, dans l'analyse du coffre (`PointSemaine`).
struct PointSemaineView: View {
    @ObservedObject var analyse: AnalyseCoffre
    /// La dernière visite, lue à l'ouverture de l'analyse.
    let derniereVisite: Date
    var ouvrir: (String) -> Void

    enum Periode: String, CaseIterable, Identifiable {
        case visite, semaine, mois
        var id: String { rawValue }
        var libelle: String {
            switch self {
            case .visite:  return tr("Depuis votre dernière visite")
            case .semaine: return tr("Les 7 derniers jours")
            case .mois:    return tr("Les 30 derniers jours")
            }
        }
    }

    @State private var periode: Periode = .visite
    @State private var resume: String?
    @State private var enRedaction = false
    @State private var montres = 20
    @ObservedObject private var loc = Localization.shared
    /// 1.6 : les noms suivis (`NomsSuivis`).
    @ObservedObject private var suivis = NomsSuivis.partage
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    private var depuis: Date {
        switch periode {
        case .visite:  return derniereVisite
        case .semaine: return Date().addingTimeInterval(-7 * 86_400)
        case .mois:    return Date().addingTimeInterval(-30 * 86_400)
        }
    }

    var body: some View {
        let point = analyse.pointDeLaSemaine(depuis: depuis)
        List {
            Section {
                Picker(tr("Période"), selection: $periode) {
                    ForEach(Periode.allCases) { Text($0.libelle).tag($0) }
                }
                .pickerStyle(.menu)
                .tint(orange)
                VStack(alignment: .leading, spacing: 8) {
                    Text(resume ?? point.phrase)
                    if enRedaction {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(tr("Résumé sur l’appareil…"))
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Text(tr("Calculé sur l’appareil, d’après l’index du coffre : rien ne quitte l’appareil."))
            }
            if !point.documents.isEmpty {
                Section(tr("Nouveaux documents") + " · \(point.documents.count)") {
                    ForEach(point.documents.prefix(montres)) { d in
                        Button { ouvrir(AnalyseCoffre.idTrouve(d.id)) } label: {
                            // 1.6 : la vignette du document, comme sur l'accueil (Patrick, 1/12/2026 :
                            // « il faut afficher la vignette du document dans la liste »).
                            HStack(spacing: 12) {
                                VignetteDocumentLigne(id: d.id, nom: d.nom)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(d.nom).lineLimit(2)
                                    Text(d.arrivee.dateCourte).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .tint(.primary)
                    }
                    // Une longue semaine : les vingt plus récents, puis tous sur demande.
                    if point.documents.count > montres {
                        Button(tr("Voir les %d autres", point.documents.count - montres)) { montres = .max }
                            .tint(orange)
                    }
                }
            }
            // 1.6 : les noms suivis, et ce qui les cite depuis.
            if !suivis.suivis.isEmpty {
                Section {
                    ForEach(suivis.suivis) { s in
                        let arrivees = s.arrivees.filter { $0.le >= depuis }
                        let e = analyse.entites.first { $0.id == s.id } ?? analyse.entite(nommee: s.nom)
                        if let e {
                            NavigationLink(value: e) {
                                ligne(e, detail: arrivees.isEmpty ? tr("Rien de nouveau")
                                      : (arrivees.count == 1 ? tr("Un nouveau document") : tr("%d nouveaux documents", arrivees.count)))
                            }
                        }
                        ForEach(arrivees.prefix(3)) { a in
                            Button { ouvrir(AnalyseCoffre.idTrouve(a.document)) } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(a.titre).lineLimit(1)
                                    if let p = a.phrase {
                                        Text(p).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                    }
                                }
                                .padding(.leading, 46)
                            }
                            .tint(.primary)
                        }
                    }
                } header: {
                    Text(tr("Vos noms suivis") + " · \(suivis.suivis.count)")
                }
            }
            if !point.nouvelles.isEmpty {
                Section(tr("Nouveaux noms") + " · \(point.nouvelles.count)") {
                    ForEach(point.nouvelles) { e in
                        NavigationLink(value: e) { ligne(e, detail: tr("%d documents", e.presences.count)) }
                    }
                }
            }
            if !point.hausses.isEmpty {
                Section(tr("Plus souvent qu’avant") + " · \(point.hausses.count)") {
                    ForEach(point.hausses) { h in
                        NavigationLink(value: h.entite) {
                            ligne(h.entite, detail: tr("%d documents, contre %d avant", h.maintenant, h.avant))
                        }
                    }
                }
            }
        }
        .task(id: cle(point)) { await rediger(point) }
    }

    private func ligne(_ e: AnalyseCoffre.EntiteCoffre, detail: String) -> some View {
        HStack(spacing: 12) {
            VignetteEntite(entite: e.entite, taille: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(e.entite.nom).font(.body.weight(.medium)).lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    /// Le résumé se refait quand la période ou les documents changent.
    private func cle(_ p: PointSemaine) -> String {
        periode.rawValue + "|" + p.documents.map(\.id).joined(separator: ",") + "|" + loc.code
            + "|" + (analyse.etat == .fini ? "fini" : "lecture")
    }

    /// Le modèle de l'appareil, quand Apple Intelligence est là : un paragraphe sur les titres et les
    /// noms. Sinon, ou sur échec, la phrase composée ici.
    private func rediger(_ p: PointSemaine) async {
        resume = nil
        // Une fois le coffre lu : le résumé ne se refait pas à chaque lot de documents.
        guard !p.vide, analyse.etat == .fini, MoteurRedaction.disponible else { return }
        enRedaction = true
        defer { enRedaction = false }
        let langue = ConsignesAnalyste.nomLangue(LangueIA.code)
        let consigne = """
        Tu écris, en \(langue), le point de la semaine d'un lecteur : ce qui est entré dans son coffre \
        de documents. Trois à cinq phrases, un seul paragraphe, sans titre ni liste. Dis de quoi parlent \
        les documents arrivés et quels noms ressortent. N'emploie que les titres et les noms fournis ; \
        n'invente ni fait, ni chiffre, ni date.
        """
        if let texte = await MoteurRedaction.rediger(consigne: consigne, matiere: p.matiere, motsAttendus: 120),
           !Task.isCancelled {
            resume = texte
        }
    }
}

/// 1.6 — La vignette d'un document au début d'une ligne : celle des cartes de l'accueil
/// (`ApercusDocuments`), en petit. `id` : celui de l'index de l'analyse (`sous-dossier/nom` d'un
/// document du coffre, `analyse:chemin` d'un document analysé).
struct VignetteDocumentLigne: View {
    let id: String
    let nom: String
    var largeur: CGFloat = 54
    /// Le papier des cartes de l'accueil (titre et premières lignes) même en petit : le document
    /// rendu par un agent sur une pensée (Patrick, 15/12/2026, capture des Récents à l'appui).
    var papier = false

    @State private var apercu: ApercuDocument?
    @State private var cle = ""
    /// 1.7 : une pensée a pour vignette son post-it, de sa couleur (Patrick, 15/12/2026 : « Il faut
    /// la vignette de la note avec la bonne couleur »).
    @ObservedObject private var pensees = PenseesStore.partage
    @Environment(\.colorScheme) private var scheme
    private let orange = Color(red: 0xE8/255, green: 0x97/255, blue: 0x2E/255)

    /// La pensée que désigne `id`, si c'en est une (le chemin comparé en forme composée).
    private var pensee: Pensee? {
        guard FichiersPensees.estPensee(id, noms: pensees.noms) else { return nil }
        var c = id.precomposedStringWithCanonicalMapping
        if c.hasPrefix("coffre:") { c.removeFirst("coffre:".count) }
        return pensees.pensees.first { $0.chemin.precomposedStringWithCanonicalMapping == c }
    }

    var body: some View {
        ZStack {
            if let p = pensee {
                // Le papier de la pensée, et ses premiers mots à son encre.
                let sombre = scheme == .dark
                Papier(couleur: p.couleur, sombre: sombre)
                Text(FichiersPensees.titre(p.texte))
                    .font(.system(size: max(7, largeur / 9), weight: .medium))
                    .foregroundStyle(PalettePensees.encre(p.couleur, sombre: sombre))
                    .lineLimit(4)
                    .padding(largeur / 14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            // 1.7 : grande (liste des fichiers agrandie), elle montre le texte du document.
            } else if largeur >= 110 || papier {
                VignetteContenu(apercu: apercu, nom: nom, cle: cle, police: papier ? largeur / 12 : largeur / 16,
                                // En carte : assez large, l'illustration en haut et le titre dessous,
                                // comme à l'accueil ; petite, l'illustration la remplit.
                                lisible: !papier || largeur >= 120 || apercu?.image == nil, retraitBadge: false)
            } else if let image = apercu?.image {
                Color.clear.overlay(ImageRecadree(image: image, cle: cle))
            } else {
                // Sans image : le papier des cartes, et l'icône du document.
                LinearGradient(colors: [orange.opacity(0.18), Color(uiColor: .secondarySystemGroupedBackground)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: apercu?.origine?.symbole ?? "doc.text")
                    .font(.system(size: largeur * 0.32))
                    .foregroundStyle(orange)
            }
        }
        .frame(width: largeur, height: largeur * 3 / 4)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.primary.opacity(0.08)))
        .accessibilityHidden(true)
        .task(id: id) { await charger() }
        // Un aperçu arrivé après coup (le Mac relié qui finit le sien, un document réécrit) : la
        // vignette le reprend, sans attendre le lancement suivant.
        .onReceive(NotificationCenter.default.publisher(for: .okiaApercuRenouvele)) { n in
            guard !cle.isEmpty, let cles = n.userInfo?["cles"] as? [String], cles.contains(cle),
                  let a = ApercusDocuments.partage.enMemoire(cle) else { return }
            apercu = a
        }
    }

    private func charger() async {
        // Une pensée : son post-it, dès que les pensées sont lues (une liste ouverte avant le mur).
        if FichiersPensees.estPensee(id, noms: pensees.noms) {
            if !pensees.chargee { await pensees.charger() }
            return
        }
        let apercus = ApercusDocuments.partage
        // Un appareil client : l'aperçu reçu du Mac — la première image du document, comme dans la
        // liste des fichiers —, rangé sous l'identifiant `coffre:…` (celui de l'index de l'analyse
        // n'a pas le préfixe : aucune image ne se trouvait, Patrick, 2/12/2026).
        if ModeCoffre.courant == .client {
            let cleBase = AnalyseCoffre.idTrouve(id)
            cle = "id:" + cleBase
            apercu = await apercus.apercu(id: cleBase, nom: nom)
            return
        }
        if id.hasPrefix("analyse:") {
            guard let url = await Task.detached(operation: { RechercheCoffre.urlAnalyse(id) }).value else { return }
            cle = url.path
            apercu = await apercus.apercu(url, portee: nil)
            return
        }
        let vault = VaultStore.partage
        guard let r = vault.reports.first(where: { $0.id == id }),
              let racine = await vault.racinePourVignettes() else { return }
        let url = r.url(dans: racine)
        cle = url.path
        apercu = await apercus.apercu(url, portee: racine)
    }
}
