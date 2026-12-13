import Foundation

// 1.7 (Patrick, 13/12/2026 : « On devrait aussi gérer les liens YouTube ou les podcasts ») — un lien
// vers une vidéo ou un épisode de podcast. La page d'une vidéo YouTube se lit mal (bandeau des
// cookies, image en 4:3 à bandes noires) : md Viewer demande plutôt au service lui-même, par oEmbed
// (YouTube, Vimeo, Spotify) ou par la recherche d'Apple (Apple Podcasts), le titre, la chaîne ou
// l'émission, une image nette, la durée et, pour un épisode, son fichier audio. Ces requêtes ne
// portent que l'adresse collée.

/// Ce qu'un service de vidéo ou de podcast dit d'un lien.
struct MediaLien: Equatable {
    enum Genre: Equatable { case video, podcast, publication, musique }
    var genre: Genre
    /// « YouTube », « Vimeo », « Apple Podcasts », « Spotify », « X », « Bluesky », « Mastodon »,
    /// sinon le site.
    var service: String
    var titre: String?
    /// La chaîne (vidéo), l'émission (épisode) ou le compte (« @nom », publication).
    var auteur: String?
    var image: URL?
    /// Le fichier audio d'un épisode : le lecteur en fait un lecteur dans la carte.
    var audio: URL?
    var duree: Int?
    var description: String?
    /// Le jour d'une publication.
    var date: Date? = nil
    /// L'icône du réseau, quand son site n'a pas de `/favicon.ico` (Bluesky, un serveur Mastodon).
    var icone: URL? = nil
    /// Un album ou un titre : l'année de sortie et le nombre de titres.
    var annee: Int? = nil
    var titres: Int? = nil
    /// L'album d'un titre.
    var album: String? = nil
    /// Le son est un extrait (30 secondes d'un titre), pas l'épisode entier.
    var extrait = false

    /// Le site sous le titre de la carte : « Chaîne · YouTube · 12 min ».
    var mention: String {
        var m: [String] = []
        if let a = auteur?.trimmingCharacters(in: .whitespacesAndNewlines), !a.isEmpty { m.append(a) }
        if let a = album?.trimmingCharacters(in: .whitespacesAndNewlines), !a.isEmpty, a != titre { m.append(a) }
        if !m.contains(service) { m.append(service) }
        if let a = annee { m.append(String(a)) }
        if let t = titres, t > 1 { m.append(tr("%@ titres", String(t))) }
        if let d = duree, d > 0 { m.append(Self.duree(d)) }
        if let d = date {
            m.append(d.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted)
                .locale(Locale(identifier: Localization.shared.code))))
        }
        return m.joined(separator: " · ")
    }

    static func duree(_ secondes: Int) -> String {
        let minutes = Int((Double(secondes) / 60).rounded())
        if minutes < 1 { return "\(secondes) s" }
        if minutes < 60 { return "\(minutes) min" }
        return String(format: "%d h %02d", minutes / 60, minutes % 60)
    }

    // MARK: - Reconnaître le lien

    private static func hote(_ u: URL) -> String {
        let h = (u.host ?? "").lowercased()
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : (h.hasPrefix("m.") ? String(h.dropFirst(2)) : h)
    }

    /// L'identifiant d'une vidéo YouTube : watch?v=, youtu.be/, shorts/, embed/, live/.
    static func idYouTube(_ u: URL) -> String? {
        let h = hote(u)
        let morceaux = u.path.split(separator: "/").map(String.init)
        var id: String?
        if h == "youtu.be" {
            id = morceaux.first
        } else if h == "youtube.com" || h == "music.youtube.com" || h == "youtube-nocookie.com" {
            if let v = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "v" })?.value {
                id = v
            } else if morceaux.count >= 2, ["shorts", "embed", "live", "v"].contains(morceaux[0]) {
                id = morceaux[1]
            }
        }
        guard let i = id, i.range(of: "^[A-Za-z0-9_-]{6,20}$", options: .regularExpression) != nil else { return nil }
        return i
    }

    static func estVimeo(_ u: URL) -> Bool {
        hote(u) == "vimeo.com" && u.path.split(separator: "/").contains { $0.allSatisfy(\.isNumber) }
    }

    static func estSpotify(_ u: URL) -> Bool {
        hote(u) == "open.spotify.com" && ["episode", "show"].contains(where: { u.path.contains("/" + $0 + "/") })
    }

    // MARK: Musique (1.7, 13/12/2026 : « Tu as oublié les albums de musique »)

    /// Le genre et l'identifiant d'un lien de musique : `album`, `track`, `playlist`, `artist`.
    /// La langue dans l'adresse (`/intl-fr/`, `/fr/`) et le pays d'Apple Music sont sautés.
    static func idsMusique(_ u: URL) -> (service: String, genre: String, id: String)? {
        let h = hote(u)
        let m = u.path.split(separator: "/").map(String.init)
        func suivant(_ genres: [String]) -> (String, String)? {
            for (i, g) in m.enumerated() where genres.contains(g) && i + 1 < m.count { return (g, m[i + 1]) }
            return nil
        }
        switch h {
        case "music.apple.com":
            // music.apple.com/ch/album/ok-computer/1097861387?i=… ; /song/<titre>/<id>
            guard let g = suivant(["album", "song", "playlist", "artist"]), let id = m.last else { return nil }
            return ("Apple Music", g.0, id)
        case "open.spotify.com":
            guard let g = suivant(["album", "track", "playlist", "artist"]) else { return nil }
            return ("Spotify", g.0, g.1)
        case "deezer.com":
            guard let g = suivant(["album", "track", "playlist", "artist"]), g.1.allSatisfy(\.isNumber) else { return nil }
            return ("Deezer", g.0, g.1)
        case "tidal.com", "listen.tidal.com":
            guard let g = suivant(["album", "track", "playlist", "artist"]) else { return nil }
            return ("TIDAL", g.0, g.1)
        case "open.qobuz.com", "qobuz.com", "play.qobuz.com":
            guard let g = suivant(["album", "track", "playlist", "artist", "interpreter"]), let id = m.last else { return nil }
            return ("Qobuz", g.0, id)
        default:
            if h.hasSuffix(".bandcamp.com"), let g = suivant(["album", "track"]) { return ("Bandcamp", g.0, g.1) }
            return nil
        }
    }

    /// Apple Podcasts : l'émission (`id123`) et, pour un épisode, `?i=`.
    static func idsApplePodcasts(_ u: URL) -> (emission: String, episode: String?)? {
        guard hote(u) == "podcasts.apple.com",
              let r = u.path.range(of: "id[0-9]+", options: .regularExpression) else { return nil }
        let emission = String(u.path[r].dropFirst(2))
        let i = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "i" })?.value
        return (emission, i)
    }

    /// Un fichier audio donné tel quel (un épisode en .mp3, .m4a…).
    static func estFichierAudio(_ u: URL) -> Bool {
        ["mp3", "m4a", "aac", "ogg", "oga", "opus", "wav"].contains(u.pathExtension.lowercased())
    }

    /// Une publication sur X : `x.com/<compte>/status/<n>`.
    static func estX(_ u: URL) -> Bool {
        ["x.com", "twitter.com", "mobile.twitter.com"].contains(hote(u))
            && u.path.range(of: "^/[A-Za-z0-9_]+/status/[0-9]+", options: .regularExpression) != nil
    }

    /// Une publication sur Bluesky : `bsky.app/profile/<compte>/post/<clé>`.
    static func idsBluesky(_ u: URL) -> (compte: String, cle: String)? {
        let m = u.path.split(separator: "/").map(String.init)
        guard hote(u) == "bsky.app", m.count >= 4, m[0] == "profile", m[2] == "post" else { return nil }
        return (m[1], m[3])
    }

    /// Une publication sur Mastodon (ou un serveur qui parle comme lui) : `<serveur>/@<compte>/<n>`.
    /// Rien ne distingue son adresse d'une autre : c'est le serveur qui confirme en répondant.
    static func idMastodon(_ u: URL) -> String? {
        guard let r = u.path.range(of: "^/@[A-Za-z0-9_.]+(@[A-Za-z0-9.-]+)?/([0-9]{6,})/?$", options: .regularExpression)
        else { return nil }
        return u.path[r].split(separator: "/").last.map(String.init)
    }

    /// Ce lien demande-t-il un service plutôt que la page ? (La feuille ne lit alors pas la page.)
    static func reconnu(_ u: URL) -> Bool {
        idYouTube(u) != nil || estVimeo(u) || estSpotify(u) || idsApplePodcasts(u) != nil || estFichierAudio(u)
            || idsMusique(u) != nil
            || estX(u) || idsBluesky(u) != nil || idMastodon(u) != nil
    }

    // MARK: - Lire

    static func lire(_ u: URL) async -> MediaLien? {
        if let m = idsMusique(u), let lu = await musique(u, m) { return lu }
        if let id = idYouTube(u) {
            var v = await youtube(u, id: id)
            if hote(u) == "music.youtube.com" { v?.service = "YouTube Music"; v?.genre = .musique }
            return v
        }
        if estVimeo(u) { return await oembed("https://vimeo.com/api/oembed.json?url=", u, genre: .video, service: "Vimeo") }
        if estSpotify(u) { return await oembed("https://open.spotify.com/oembed?url=", u, genre: .podcast, service: "Spotify") }
        if let ids = idsApplePodcasts(u) { return await applePodcasts(ids.emission, episode: ids.episode) }
        if estX(u) { return await x(u) }
        if let ids = idsBluesky(u) { return await bluesky(ids.compte, cle: ids.cle) }
        if let id = idMastodon(u), let m = await mastodon(u, id: id) { return m }
        if estFichierAudio(u) {
            let nom = (u.deletingPathExtension().lastPathComponent.removingPercentEncoding ?? u.lastPathComponent)
                .replacingOccurrences(of: "[-_]+", with: " ", options: .regularExpression)
            return MediaLien(genre: .podcast, service: hote(u), titre: nom, audio: u)
        }
        return nil
    }

    /// Un épisode que sa page déclare (`og:audio`) : le lecteur audio dans la carte.
    static func depuisPage(_ page: PageWeb, adresse: URL) -> MediaLien? {
        guard let a = page.audio, let audio = URL(string: a, relativeTo: adresse)?.absoluteURL,
              ["http", "https"].contains(audio.scheme?.lowercased() ?? "") else { return nil }
        return MediaLien(genre: .podcast, service: LienWeb.site(page, adresse: adresse), titre: page.titre,
                         image: page.image.flatMap { URL(string: $0) }, audio: audio, description: page.description)
    }

    private static func json(_ adresse: String) async -> [String: Any]? {
        guard let u = URL(string: adresse) else { return nil }
        var r = URLRequest(url: u, timeoutInterval: 12)
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (d, rep) = try? await URLSession.shared.data(for: r),
              (rep as? HTTPURLResponse)?.statusCode ?? 200 < 400 else { return nil }
        return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
    }

    private static func encode(_ u: URL) -> String {
        u.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? u.absoluteString
    }

    private static func oembed(_ base: String, _ u: URL, genre: Genre, service: String) async -> MediaLien? {
        guard let o = await json(base + encode(u)) else { return nil }
        return MediaLien(genre: genre, service: service, titre: o["title"] as? String,
                         auteur: o["author_name"] as? String,
                         image: (o["thumbnail_url"] as? String).flatMap { URL(string: $0) },
                         duree: o["duration"] as? Int, description: o["description"] as? String)
    }

    /// YouTube : oEmbed pour le titre et la chaîne ; l'image en 16:9 sans bandes noires (maxres,
    /// sinon la moyenne, qui existe toujours).
    private static func youtube(_ u: URL, id: String) async -> MediaLien? {
        let o = await json("https://www.youtube.com/oembed?format=json&url=" + encode(u))
        var image = URL(string: "https://i.ytimg.com/vi/\(id)/maxresdefault.jpg")!
        var tete = URLRequest(url: image, timeoutInterval: 8)
        tete.httpMethod = "HEAD"
        if ((try? await URLSession.shared.data(for: tete))?.1 as? HTTPURLResponse)?.statusCode != 200 {
            image = URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg")!
        }
        return MediaLien(genre: .video, service: "YouTube", titre: o?["title"] as? String,
                         auteur: o?["author_name"] as? String, image: image)
    }

    /// Apple Podcasts : la recherche d'Apple donne l'émission et ses épisodes (fichier, pochette,
    /// durée, description). Sans `?i=`, l'émission seule.
    private static func applePodcasts(_ emission: String, episode: String?) async -> MediaLien? {
        let pays = Locale.current.region?.identifier.lowercased() ?? "us"
        let adresse = "https://itunes.apple.com/lookup?id=\(emission)&entity=podcastEpisode&limit=300&country=\(pays)"
        guard let r = await json(adresse)?["results"] as? [[String: Any]], let show = r.first else { return nil }
        let pochette = { (d: [String: Any]) in
            ((d["artworkUrl600"] ?? d["artworkUrl160"] ?? d["artworkUrl100"]) as? String).flatMap { URL(string: $0) }
        }
        if let episode, let e = r.first(where: { "\($0["trackId"] ?? "")" == episode }) {
            return MediaLien(genre: .podcast, service: "Apple Podcasts", titre: e["trackName"] as? String,
                             auteur: (e["collectionName"] ?? show["collectionName"]) as? String,
                             image: pochette(e) ?? pochette(show),
                             audio: (e["episodeUrl"] as? String).flatMap { URL(string: $0) },
                             duree: (e["trackTimeMillis"] as? Int).map { $0 / 1000 },
                             description: (e["shortDescription"] ?? e["description"]) as? String)
        }
        // Un épisode trop ancien pour la liste d'Apple (ses 300 derniers) : la page le dira mieux.
        if episode != nil { return nil }
        return MediaLien(genre: .podcast, service: "Apple Podcasts", titre: show["collectionName"] as? String,
                         auteur: show["artistName"] as? String, image: pochette(show))
    }

    // MARK: - Réseaux sociaux (1.7, 13/12/2026)

    /// Le texte d'un fragment HTML : paragraphes et retours gardés, balises ôtées, entités lues.
    static func texte(deHTML h: String) -> String {
        var t = h.replacingOccurrences(of: "<br ?/?>", with: "\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "</p>\\s*<p[^>]*>", with: "\n\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (e, c) in [("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"), ("&lt;", "<"), ("&gt;", ">"),
                       ("&mdash;", "—"), ("&nbsp;", " "), ("&hellip;", "…"), ("&amp;", "&")] {
            t = t.replacingOccurrences(of: e, with: c)
        }
        t = t.replacingOccurrences(of: "&#([0-9]+);", with: "", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func dateISO(_ s: Any?) -> Date? {
        guard let s = s as? String else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }

    /// X : son oEmbed donne le texte et l'auteur, sans image (X n'en donne plus sans compte).
    private static func x(_ u: URL) async -> MediaLien? {
        guard let o = await json("https://publish.twitter.com/oembed?omit_script=1&dnt=true&url=" + encode(u)),
              let html = o["html"] as? String else { return nil }
        var corps = html
        if let r = html.range(of: "<p[^>]*>[\\s\\S]*</p>", options: .regularExpression) { corps = String(html[r]) }
        // Les liens « pic.twitter.com/… » sont les images de la publication : pas du texte.
        corps = corps.replacingOccurrences(of: "<a[^>]*>pic\\.twitter\\.com[^<]*</a>", with: "", options: .regularExpression)
        let compte = (o["author_url"] as? String).flatMap { URL(string: $0)?.lastPathComponent }.map { "@" + $0 }
        // Le jour : le dernier lien du fragment, en anglais (« September 3, 2014 »).
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMMM d, yyyy"
        let jour = html.components(separatedBy: "<a ").last.flatMap { a in
            a.range(of: ">([^<]+)</a>", options: .regularExpression).map { String(a[$0].dropFirst().dropLast(4)) }
        }.flatMap { f.date(from: $0) }
        return MediaLien(genre: .publication, service: "X", titre: o["author_name"] as? String,
                         auteur: compte, description: texte(deHTML: corps), date: jour)
    }

    /// Bluesky : son API publique, sans compte — le texte, l'auteur, la première image (sinon
    /// l'avatar), le jour.
    private static func bluesky(_ compte: String, cle: String) async -> MediaLien? {
        var did = compte
        if !compte.hasPrefix("did:") {
            guard let r = await json("https://public.api.bsky.app/xrpc/com.atproto.identity.resolveHandle?handle=" + compte),
                  let d = r["did"] as? String else { return nil }
            did = d
        }
        let uri = "at://\(did)/app.bsky.feed.post/\(cle)"
        guard let r = await json("https://public.api.bsky.app/xrpc/app.bsky.feed.getPosts?uris="
                                 + (uri.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? uri)),
              let post = (r["posts"] as? [[String: Any]])?.first else { return nil }
        let auteur = post["author"] as? [String: Any] ?? [:]
        let record = post["record"] as? [String: Any] ?? [:]
        let embed = post["embed"] as? [String: Any] ?? [:]
        let media = embed["media"] as? [String: Any] ?? embed
        let image = ((media["images"] as? [[String: Any]])?.first?["thumb"] as? String)
            ?? ((media["external"] as? [String: Any])?["thumb"] as? String)
            ?? (media["thumbnail"] as? String)
            ?? (auteur["avatar"] as? String)
        let nom = (auteur["displayName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let pseudo = (auteur["handle"] as? String).map { "@" + $0 }
        return MediaLien(genre: .publication, service: "Bluesky", titre: nom ?? pseudo, auteur: pseudo,
                         image: image.flatMap { URL(string: $0) }, description: record["text"] as? String,
                         date: dateISO(record["createdAt"]),
                         icone: URL(string: "https://bsky.app/static/apple-touch-icon.png"))
    }

    /// Mastodon : l'API du serveur, publique pour une publication publique.
    private static func mastodon(_ u: URL, id: String) async -> MediaLien? {
        guard let hote = u.host,
              let s = await json("https://\(hote)/api/v1/statuses/\(id)"),
              let compte = s["account"] as? [String: Any], let contenu = s["content"] as? String else { return nil }
        let acct = (compte["acct"] as? String).map { $0.contains("@") ? $0 : $0 + "@" + hote }
        let image = ((s["media_attachments"] as? [[String: Any]])?.first?["preview_url"] as? String)
            ?? ((s["card"] as? [String: Any])?["image"] as? String)
            ?? (compte["avatar"] as? String)
        let nom = (compte["display_name"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let avertissement = (s["spoiler_text"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        // L'icône du serveur (Mastodon 4.3 et après), la plus petite d'au moins 64 points.
        let icones = (await json("https://\(hote)/api/v2/instance"))?["icon"] as? [[String: Any]] ?? []
        let icone = icones.first { (Int(($0["size"] as? String)?.split(separator: "x").first ?? "") ?? 0) >= 64 }
            ?? icones.last
        return MediaLien(genre: .publication, service: "Mastodon", titre: nom ?? acct.map { "@" + $0 },
                         auteur: acct.map { "@" + $0 }, image: image.flatMap { URL(string: $0) },
                         description: avertissement ?? texte(deHTML: contenu), date: dateISO(s["created_at"]),
                         icone: (icone?["src"] as? String).flatMap { URL(string: $0) })
    }

    // MARK: - Musique

    /// Les balises `og:` d'une page lue sans navigateur (TIDAL, Qobuz, Bandcamp, Spotify).
    private static func og(_ u: URL) async -> [String: String] {
        var r = URLRequest(url: u, timeoutInterval: 12)
        // Un agent court : Spotify ne donne ses balises qu'à un lecteur de liens, pas à un navigateur.
        r.setValue("Mozilla/5.0 (Macintosh)", forHTTPHeaderField: "User-Agent")
        r.setValue(Localization.shared.code + ",en;q=0.5", forHTTPHeaderField: "Accept-Language")
        guard let (d, _) = try? await URLSession.shared.data(for: r),
              let html = String(data: d.prefix(400_000), encoding: .utf8) else { return [:] }
        var meta: [String: String] = [:]
        let motif = try? NSRegularExpression(pattern: "<meta[^>]+(?:property|name)=[\"']((?:og|music|twitter):[a-z_:]+)[\"'][^>]+content=[\"']([^\"']*)[\"']",
                                            options: .caseInsensitive)
        for t in motif?.matches(in: html, range: NSRange(html.startIndex..., in: html)) ?? [] {
            guard let k = Range(t.range(at: 1), in: html), let v = Range(t.range(at: 2), in: html) else { continue }
            let cle = html[k].lowercased()
            if meta[cle] == nil { meta[cle] = texte(deHTML: String(html[v])) }
        }
        return meta
    }

    private static func annee(_ s: Any?) -> Int? {
        guard let s = s as? String, s.count >= 4 else { return nil }
        return Int(s.prefix(4))
    }

    private static func musique(_ u: URL, _ m: (service: String, genre: String, id: String)) async -> MediaLien? {
        switch m.service {
        case "Apple Music": return await appleMusic(u, m.genre, id: m.id)
        case "Deezer": return await deezer(m.genre, id: m.id)
        case "Spotify":
            guard let o = await json("https://open.spotify.com/oembed?url=" + encode(u)) else { return nil }
            // « Radiohead · Album · 1997 · 12 songs » : l'artiste et l'année (le reste dépend de la langue).
            let parts = (await og(u))["og:description"]?.components(separatedBy: " · ") ?? []
            let artiste = m.genre == "artist" || m.genre == "playlist" ? nil : parts.first
            return MediaLien(genre: .musique, service: "Spotify", titre: o["title"] as? String, auteur: artiste,
                             image: (o["thumbnail_url"] as? String).flatMap { URL(string: $0) },
                             annee: parts.compactMap { $0.count == 4 ? Int($0) : nil }.first)
        default:
            // TIDAL (« Artiste - Album »), Qobuz, Bandcamp (« Album, by Artiste ») : leur page.
            let o = await og(u)
            guard var titre = o["og:title"], !titre.lowercased().contains("not found") else { return nil }
            var artiste: String?
            if m.service == "TIDAL", let r = titre.range(of: " - ") {
                artiste = String(titre[..<r.lowerBound]); titre = String(titre[r.upperBound...])
            } else if m.service == "Bandcamp", let r = titre.range(of: ", by ", options: .backwards) {
                artiste = String(titre[r.upperBound...]); titre = String(titre[..<r.lowerBound])
            }
            return MediaLien(genre: .musique, service: m.service, titre: titre, auteur: artiste,
                             image: o["og:image"].flatMap { URL(string: $0) })
        }
    }

    /// Apple Music : la recherche d'Apple (pochette, artiste, année, titres, durée) ; un titre
    /// (`?i=` ou `/song/`) porte en plus son extrait de 30 secondes.
    private static func appleMusic(_ u: URL, _ genre: String, id: String) async -> MediaLien? {
        let i = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "i" }?.value
        let pays = u.path.split(separator: "/").first.map(String.init).flatMap { $0.count == 2 ? $0 : nil }
            ?? Locale.current.region?.identifier.lowercased() ?? "us"
        let cible = genre == "song" ? id : (i ?? id)
        guard ["album", "song"].contains(genre),
              let r = await json("https://itunes.apple.com/lookup?id=\(cible)&country=\(pays)&entity=song&limit=200")?["results"] as? [[String: Any]],
              let premier = r.first else { return nil }
        let pochette = ((premier["artworkUrl100"] as? String)?.replacingOccurrences(of: "100x100bb", with: "600x600bb"))
            .flatMap { URL(string: $0) }
        if premier["wrapperType"] as? String == "track" {
            return MediaLien(genre: .musique, service: "Apple Music", titre: premier["trackName"] as? String,
                             auteur: premier["artistName"] as? String, image: pochette,
                             audio: (premier["previewUrl"] as? String).flatMap { URL(string: $0) },
                             duree: (premier["trackTimeMillis"] as? Int).map { $0 / 1000 },
                             annee: annee(premier["releaseDate"]), album: premier["collectionName"] as? String,
                             extrait: true)
        }
        let pistes = r.dropFirst().filter { $0["wrapperType"] as? String == "track" }
        let total = pistes.compactMap { $0["trackTimeMillis"] as? Int }.reduce(0, +) / 1000
        return MediaLien(genre: .musique, service: "Apple Music", titre: premier["collectionName"] as? String,
                         auteur: premier["artistName"] as? String, image: pochette, duree: total > 0 ? total : nil,
                         annee: annee(premier["releaseDate"]), titres: premier["trackCount"] as? Int)
    }

    /// Deezer : son API publique. (Ses extraits expirent au bout de quelques heures : pas de lecteur.)
    private static func deezer(_ genre: String, id: String) async -> MediaLien? {
        guard ["album", "track", "playlist"].contains(genre),
              let d = await json("https://api.deezer.com/\(genre)/\(id)"), d["error"] == nil else { return nil }
        let album = d["album"] as? [String: Any]
        let image = (d["cover_xl"] ?? d["picture_xl"] ?? album?["cover_xl"]) as? String
        let auteur = ((d["artist"] as? [String: Any])?["name"] ?? (d["creator"] as? [String: Any])?["name"]) as? String
        return MediaLien(genre: .musique, service: "Deezer", titre: d["title"] as? String, auteur: auteur,
                         image: image.flatMap { URL(string: $0) }, duree: d["duration"] as? Int,
                         annee: annee(d["release_date"]), titres: d["nb_tracks"] as? Int,
                         album: album?["title"] as? String)
    }
}
