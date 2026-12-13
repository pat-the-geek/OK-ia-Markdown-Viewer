import Foundation

// 1.7 (Patrick, 13/12/2026 : « On devrait aussi gérer les liens YouTube ou les podcasts ») — un lien
// vers une vidéo ou un épisode de podcast. La page d'une vidéo YouTube se lit mal (bandeau des
// cookies, image en 4:3 à bandes noires) : md Viewer demande plutôt au service lui-même, par oEmbed
// (YouTube, Vimeo, Spotify) ou par la recherche d'Apple (Apple Podcasts), le titre, la chaîne ou
// l'émission, une image nette, la durée et, pour un épisode, son fichier audio. Ces requêtes ne
// portent que l'adresse collée.

/// Ce qu'un service de vidéo ou de podcast dit d'un lien.
struct MediaLien: Equatable {
    enum Genre: Equatable { case video, podcast }
    var genre: Genre
    /// « YouTube », « Vimeo », « Apple Podcasts », « Spotify », sinon le site.
    var service: String
    var titre: String?
    /// La chaîne (vidéo) ou l'émission (épisode).
    var auteur: String?
    var image: URL?
    /// Le fichier audio d'un épisode : le lecteur en fait un lecteur dans la carte.
    var audio: URL?
    var duree: Int?
    var description: String?

    /// Le site sous le titre de la carte : « Chaîne · YouTube · 12 min ».
    var mention: String {
        var m: [String] = []
        if let a = auteur?.trimmingCharacters(in: .whitespacesAndNewlines), !a.isEmpty { m.append(a) }
        if !m.contains(service) { m.append(service) }
        if let d = duree, d > 0 { m.append(Self.duree(d)) }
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

    /// Ce lien demande-t-il un service plutôt que la page ? (La feuille ne lit alors pas la page.)
    static func reconnu(_ u: URL) -> Bool {
        idYouTube(u) != nil || estVimeo(u) || estSpotify(u) || idsApplePodcasts(u) != nil || estFichierAudio(u)
    }

    // MARK: - Lire

    static func lire(_ u: URL) async -> MediaLien? {
        if let id = idYouTube(u) { return await youtube(u, id: id) }
        if estVimeo(u) { return await oembed("https://vimeo.com/api/oembed.json?url=", u, genre: .video, service: "Vimeo") }
        if estSpotify(u) { return await oembed("https://open.spotify.com/oembed?url=", u, genre: .podcast, service: "Spotify") }
        if let ids = idsApplePodcasts(u) { return await applePodcasts(ids.emission, episode: ids.episode) }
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
}
