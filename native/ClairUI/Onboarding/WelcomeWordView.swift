// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import SwiftUI

/// The welcome word (add-onboarding design D9): each word of the round for 2
/// seconds, crossfading over 0.4 seconds into the next, each drawn in its
/// own language's letterforms. With Reduce Motion, the first word stays.
/// VoiceOver reads the first word, once: the view is one static text whose
/// label never changes.
struct WelcomeWordView: View {
  let words: [WelcomeWords.Word]
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var index = 0

  static let shownFor: Duration = .seconds(2)
  static let fade: Double = 0.4

  var body: some View {
    let word = words.isEmpty ? WelcomeWords.Word(language: WelcomeWords.developmentLanguage, text: WelcomeWords.key) : words[index % words.count]
    ZStack {
      Text(verbatim: word.text)
        .font(.system(size: 44, weight: .semibold))
        .environment(\.locale, Locale(identifier: word.language))
        .typesettingLanguage(Locale.Language(identifier: word.language))
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .id(index)
        .transition(.opacity)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: words.first?.text ?? WelcomeWords.key))
    .accessibilityAddTraits(.isStaticText)
    .accessibilityIdentifier("clair.onboarding.welcome")
    .task(id: reduceMotion) {
      index = 0
      guard !reduceMotion, words.count > 1 else { return }
      while !Task.isCancelled {
        try? await Task.sleep(for: Self.shownFor)
        guard !Task.isCancelled else { return }
        withAnimation(.easeInOut(duration: Self.fade)) {
          index = (index + 1) % words.count
        }
      }
    }
  }
}
