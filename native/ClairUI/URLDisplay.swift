// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation

/// What the sidebar's URL field shows for a tab (sidebar spec, "URL field"):
/// the host of a web page, the full URL of a page without one (chrome://
/// pages, files), and the placeholder on the new tab page.
enum URLDisplay {
  static let placeholder = String(
    localized: "Search or Enter URL…", bundle: #bundle,
    comment: """
      Placeholder of the command bar's field and of the URL field when it's empty. Type a search or a web address \
      there.
      """)

  /// Whether the URL field shows the not-secure icon. Chromium decides;
  /// ClairUI has no rules of its own.
  static func showsNotSecure(for tab: (any ClairTab)?) -> Bool {
    tab?.isNotSecure == true
  }

  /// The text to show, or nil for the placeholder.
  static func text(for tab: (any ClairTab)?) -> String? {
    guard let tab, !tab.isNewTabPage else {
      return nil
    }
    return text(url: tab.url, urlText: tab.urlText, displayHost: tab.displayHost)
  }

  static func text(url: URL?, urlText: String, displayHost: String?) -> String? {
    guard let url else {
      return urlText.isEmpty ? nil : urlText
    }
    switch url.scheme?.lowercased() {
    case "http", "https":
      if let host = displayHost, !host.isEmpty {
        return withoutWWW(host)
      }
      return urlText
    default:
      return urlText.isEmpty ? url.absoluteString : urlText
    }
  }

  /// What the toolbar shows for a tab: a URL's host, or with `full` a web
  /// page's whole URL around it. `lead` and `tail` are dimmed, and `tail` is
  /// cut short before anything beside it gives way.
  struct Address: Equatable {
    var lead = ""
    var host: String
    var tail = ""

    var text: String { lead + host + tail }
  }

  /// The toolbar's text, or nil for the placeholder.
  static func address(for tab: (any ClairTab)?, full: Bool) -> Address? {
    guard let text = text(for: tab) else { return nil }
    guard full, let tab, ["http", "https"].contains(tab.url?.scheme?.lowercased()) else { return Address(host: text) }
    return fullAddress(urlText: tab.urlText, host: text)
  }

  /// `urlText` in its three parts, `host` as `text(for:)` gives it. The user
  /// name and password are left out: they're private, and
  /// "https://bank.example@evil.example/" reads as the bank's.
  static func fullAddress(urlText: String, host: String) -> Address {
    guard let scheme = urlText.range(of: "://") else { return Address(host: host) }
    let rest = urlText[scheme.upperBound...]
    var authority = rest.prefix { !"/?#".contains($0) }
    let tail = rest[authority.endIndex...]
    if let at = authority.lastIndex(of: "@") { authority = authority[authority.index(after: at)...] }
    let lead = String(urlText[..<scheme.upperBound])
    guard !host.isEmpty, let site = authority.range(of: host) else {
      return Address(lead: lead, host: String(authority), tail: String(tail))
    }
    return Address(
      lead: lead + authority[..<site.lowerBound], host: host, tail: String(authority[site.upperBound...] + tail))
  }

  /// The host of the page at `url` with its port, if the address has one, for
  /// a developer mode tab's row: `displayHost` where Chromium gave one.
  static func hostAndPort(url: URL?, displayHost: String?) -> String? {
    guard let url, let host = displayHost.flatMap({ $0.isEmpty ? nil : $0 }) ?? url.host(percentEncoded: false)
    else { return nil }
    return withoutWWW(host) + (url.port.map { ":\($0)" } ?? "")
  }

  /// The host without a leading "www.", as Arc shows it, unless nothing
  /// would be left but a public suffix's worth ("www.com").
  static func withoutWWW(_ host: String) -> String {
    let prefix = "www."
    guard host.lowercased().hasPrefix(prefix) else { return host }
    let rest = host.dropFirst(prefix.count)
    return rest.contains(".") ? String(rest) : host
  }

  /// What the command bar holds when Cmd+L opens it: the full URL, or empty
  /// on the new tab page.
  static func editingText(for tab: (any ClairTab)?) -> String {
    guard let tab, !tab.isNewTabPage else {
      return ""
    }
    return tab.urlText.isEmpty ? (tab.url?.absoluteString ?? "") : tab.urlText
  }
}
