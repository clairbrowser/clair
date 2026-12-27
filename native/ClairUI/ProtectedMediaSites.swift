// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// The streaming services Clair knows need protected media, which it can't
/// play (protected-media spec), and which of them a page belongs to.
struct ProtectedMediaSites {
  /// A host whose pages are a service's, or one path on it.
  struct Entry: Hashable {
    /// The service: pages of one, wherever they are, are one visit.
    let service: String
    /// The host, which its subdomains match too.
    let host: String
    /// The path the page's has to be, or continue after a "/".
    var path: String?
    /// The site its setting is kept under: the host's registrable domain,
    /// which `ClairUI` has no list to work out.
    let site: String

    init(_ service: String, _ host: String, path: String? = nil, site: String? = nil) {
      self.service = service
      self.host = host
      self.path = path
      self.site = site ?? host
    }

    func matches(host pageHost: String, path pagePath: String) -> Bool {
      guard ProtectedMediaSites.isHost(pageHost, in: host) else { return false }
      guard let path else { return true }
      return pagePath == path || pagePath.hasPrefix(path + "/")
    }
  }

  /// Names more entries, separated by commas, each a host or a host and a
  /// path: a runtime test can't serve the listed domains from its own server.
  static let testVariable = "CLAIR_TEST_PROTECTED_MEDIA_SITES"

  static let amazonStores = [
    "amazon.com", "amazon.co.uk", "amazon.de", "amazon.fr", "amazon.it", "amazon.es", "amazon.ca", "amazon.co.jp",
    "amazon.com.au", "amazon.in", "amazon.com.mx", "amazon.com.br",
  ]

  /// The whole of a video service, so that the user learns before signing
  /// in, but only a music service's player, where it has a host of its own.
  static let known: [Entry] =
    [
      Entry("Netflix", "netflix.com"),
      Entry("Disney+", "disneyplus.com"),
      Entry("HBO Max", "max.com"),
      Entry("HBO Max", "hbomax.com"),
      Entry("Prime Video", "primevideo.com"),
      Entry("Hulu", "hulu.com"),
      Entry("Apple TV", "tv.apple.com", site: "apple.com"),
      Entry("Peacock", "peacocktv.com"),
      Entry("Paramount+", "paramountplus.com"),
      Entry("Crunchyroll", "crunchyroll.com"),
      Entry("JioHotstar", "hotstar.com"),
      Entry("JioHotstar", "jiohotstar.com"),
      Entry("Tencent Video", "v.qq.com", site: "qq.com"),
      Entry("YouTube TV", "tv.youtube.com", site: "youtube.com"),
      Entry("Spotify", "open.spotify.com", site: "spotify.com"),
      Entry("Apple Music", "music.apple.com", site: "apple.com"),
      Entry("Tidal", "tidal.com"),
      Entry("Deezer", "www.deezer.com", site: "deezer.com"),
    ]
    + amazonStores.map { Entry("Amazon Music", "music." + $0, site: $0) }
    + amazonStores.map { Entry("Prime Video", $0, path: "/gp/video", site: $0) }

  let entries: [Entry]

  init(environment: [String: String] = [:]) {
    let tested = (environment[Self.testVariable] ?? "").split(separator: ",").map { text in
      let parts = text.split(separator: "/", maxSplits: 1).map(String.init)
      return Entry(parts[0], parts[0], path: parts.count > 1 ? "/" + parts[1] : nil)
    }
    entries = Self.known + tested
  }

  /// The entry `url`'s page belongs to, if it's a known service's.
  func entry(for url: URL?) -> Entry? {
    guard let url, let host = Self.webHost(of: url) else { return nil }
    let path = url.path(percentEncoded: false)
    return entries.first { $0.matches(host: host, path: path) }
  }

  /// The host of an `http` or `https` page.
  static func webHost(of url: URL?) -> String? {
    guard let url, ["http", "https"].contains(url.scheme?.lowercased()) else { return nil }
    return url.host(percentEncoded: false)?.lowercased()
  }

  /// Whether `host` is `domain` or one of its subdomains.
  static func isHost(_ host: String, in domain: String) -> Bool {
    host == domain || host.hasSuffix("." + domain)
  }
}
