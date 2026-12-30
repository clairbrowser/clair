// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

/// The Chrome Web Store extensions that block ads, which an import leaves out
/// unless the user insists (browser-import "Ad blocking extensions").
nonisolated enum AdBlockingExtensions {
  /// Dia's list, read from its app in December 2026. The first four are also
  /// Brave's (`kPopularAdBlockExtensions`). The store no longer has the
  /// unnamed ones, which an old browser may still hold.
  static let ids: Set<String> = [
    "bgnkhhnnamicmpeenaelnjfhikgbkllg",  // AdGuard AdBlocker
    "cjpalhdlnbpafiamejdnhcphjbkeiagm",  // uBlock Origin
    "mlomiejdfkolichcflejclcbmpeaniij",  // Ghostery
    "ohahllgiabjaoigichmmfljhkcfikeof",  // AdBlocker Ultimate
    "aemffjkmgcepimloclpkecifcnipnodh",  // AdLock
    "bkkbcggnhapdmkeljlodobbkopceiche",  // Poper Blocker
    "cfhdojbkjhnklbpkdaibdccddilifddb",  // Adblock Plus
    "ddkjiahejlhfcafbddmgiahcphecmpfh",  // uBlock Origin Lite
    "gekdekpbfehejjiecgonmgmepbdnaggp",  // Total Adblock
    "ggdpplfehdighdpleoegjefnpefgpgfh",  // AdBlock Max
    "gighmmpiobklfepjocnamgkkbiglidom",  // AdBlock
    "lgblnfidahcdcjddiepkckcfdhpknnjh",  // Stands AdBlocker
    "ojjjflcdgjegkdcojbahlbgeiinpbfgf",  // Ad Remover
    "pkehgijcmpdhfbdbbnkijodmdjhbjlgp",  // Privacy Badger
    "amgmhmoikcefmalfmbpkpnnpebhmhfnd",
    "gekoepiplklhniacchbbgbhilidiojmb",
    "jhkhlgaomejplkanglolfpcmfknnomle",
    "onomjaelhagjjojbkcafidnepbfkpnee",
    "pmekfefnodgilnnjcfkkdjlebokonhpm",
  ]
}
