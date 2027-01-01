import SwiftUI

/// Speaking onto the page: the words appear as they are said, can be corrected, and go onto the page as a text box.
struct DictationSheet: View {
    @Bindable var dictation: Dictation
    let place: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false
    @FocusState private var editing: Bool

    private var isEmpty: Bool { dictation.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationStack {
            VStack(spacing: Space.x3) {
                words
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .well(in: RoundedRectangle.plate, focused: editing)
                if let failure = dictation.failure { trouble(failure) }
                foot
            }
            .padding(Space.x5)
            .background(Color.surface)
            .navigationTitle("Speak to Write")
            .navigationBarTitleDisplayMode(.inline)
            .barGround(.surface)
            .toolbar {
                CancelToolbarItem { dismiss() }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Place on Page", action: finish)
                        .buttonStyle(.owlLuna(.primary, inBar: true))
                        .disabled(isEmpty)
                        .accessibilityIdentifier("speak.place")
                }
                .boardBackground()
            }
        }
        .task { dictation.start() }
        .onDisappear { dictation.cancel() }
        .onChange(of: dictation.text) { copied = false }
    }

    private func finish() {
        dictation.cancel()
        place(dictation.text.trimmingCharacters(in: .whitespacesAndNewlines))
        dismiss()
    }

    // MARK: The words

    @ViewBuilder
    private var words: some View {
        if dictation.phase == .idle, !isEmpty || editing {
            TextEditor(text: $dictation.text)
                .font(.title3)
                .foregroundStyle(Color.ink)
                .tint(Color.accentColor)
                .scrollContentBackground(.hidden)
                .focused($editing)
                .padding(Space.x2)
                .accessibilityLabel(Text("What was said"))
                .accessibilityIdentifier("speak.text")
        } else {
            ScrollView {
                Text(isEmpty ? String(localized: "Start speaking. Your words appear here as you say them.") : dictation.text)
                    .font(.title3)
                    .foregroundStyle(isEmpty ? Color.textSecondary : Color.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Space.x3)
                    .padding(.vertical, Space.x4)
                    .accessibilityIdentifier("speak.text")
            }
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
        }
    }

    private func trouble(_ failure: Dictation.Failure) -> some View {
        HStack(spacing: Space.x3) {
            Image(systemName: "exclamationmark.circle").foregroundStyle(Color.tomato).accessibilityHidden(true)
            Text(Self.words(for: failure)).foregroundStyle(Color.ink).frame(maxWidth: .infinity, alignment: .leading)
            if failure == .microphone || failure == .recognition, let url = URL(string: UIApplication.openSettingsURLString) {
                Button("Open Settings") { UIApplication.shared.open(url) }.buttonStyle(.owlLuna(.secondary, compact: true))
            }
        }
        .font(.footnote)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("speak.trouble")
    }

    static func words(for failure: Dictation.Failure) -> String {
        switch failure {
        case .microphone: String(localized: "Microphone access is off. Turn it on in Settings › Privacy & Security › Microphone.")
        case .recognition: String(localized: "Speech recognition is off for OwlLuna. Turn it on in Settings › Privacy & Security › Speech Recognition.")
        case .language(let name): String(localized: "\(name) can't be turned into text right now. Check the internet connection, or choose another language.")
        case .busy: String(localized: "A notebook is recording. Stop that recording first, then speak.")
        case .service: String(localized: "Apple's speech service didn't answer. Check the internet connection and try again.")
        case .other(let reason): reason
        }
    }

    // MARK: The foot

    private var foot: some View {
        VStack(spacing: Space.x1) {
            HStack(spacing: Space.x2) {
                languageMenu.frame(maxWidth: .infinity, alignment: .leading)
                MicrophoneButton(dictation: dictation)
                HStack(spacing: Space.x2) {
                    Button(action: copy) { Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") }
                        .accessibilityIdentifier("speak.copy")
                    Button { dictation.clear() } label: { Label("Clear", systemImage: "trash") }
                        .disabled(dictation.phase != .idle)
                        .accessibilityIdentifier("speak.clear")
                }
                .buttonStyle(.plateIcon)
                .disabled(isEmpty)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            Text(hint).foregroundStyle(Color.ink)
            Text(dictation.isOnDevice ? "The words are found on this device; the sound isn't sent anywhere."
                                      : "Apple's speech service finds the words, so the sound is sent to it and the internet is needed.")
                .foregroundStyle(Color.textSecondary)
        }
        .font(.footnote)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var hint: LocalizedStringKey {
        switch dictation.phase {
        case .starting: "One moment…"
        case .listening: "Listening. Say “new line” to start a new line."
        case .finishing: "Writing down the last words…"
        case .idle: isEmpty ? "Tap the microphone and speak." : "Tap the microphone to go on, or tap the text to correct it."
        }
    }

    private var languageMenu: some View {
        OwlLunaMenu(Text("Language")) {
            ForEach(dictation.languages, id: \.identifier) { language in
                Button(Transcription.name(of: language)) { dictation.speak(language) }.menuChosen(language == dictation.locale)
            }
        } label: {
            Label(Self.shortName(of: dictation.locale), systemImage: "globe").lineLimit(1)
        }
        .buttonStyle(.owlLuna(.secondary, compact: true))
        .disabled(dictation.phase == .finishing)
        .accessibilityLabel(Text("Language"))
        .accessibilityValue(Text(Transcription.name(of: dictation.locale)))
        .accessibilityIdentifier("speak.language")
    }

    /// The language without its country, which is all there is room for beside the button.
    private static func shortName(of locale: Locale) -> String {
        locale.language.languageCode.flatMap { Locale.current.localizedString(forLanguageCode: $0.identifier) } ?? Transcription.name(of: locale)
    }

    private func copy() {
        UIPasteboard.general.string = dictation.text
        copied = true
        AccessibilityNotification.Announcement(String(localized: "Copied")).post()
    }
}

/// Starts and ends listening. A ring around it grows with the voice, so it is plain to see that it hears.
private struct MicrophoneButton: View {
    let dictation: Dictation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let listening = dictation.phase == .listening
        Button { if dictation.isListening { dictation.stop() } else { dictation.start() } } label: {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.2))
                    .scaleEffect(listening ? 1.12 + 0.3 * dictation.level : 0.9)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: dictation.level)
                Circle().fill(Color.primaryCloth)
                if dictation.phase == .starting || dictation.phase == .finishing {
                    ProgressView().tint(Color.onPrimaryCloth)
                } else {
                    Image(systemName: listening ? "stop.fill" : "mic.fill").font(.title2.weight(.semibold)).foregroundStyle(Color.onPrimaryCloth)
                }
            }
            .frame(width: 64, height: 64)
            .padding(Space.x3)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .contentShape(.hoverEffect, Circle())
        .hoverEffect(.lift)
        .disabled(dictation.phase == .finishing)
        .accessibilityLabel(dictation.isListening ? Text("Stop Listening") : Text("Start Listening"))
        .accessibilityIdentifier("speak.mic")
    }
}
