import AVFoundation
import Speech
import SwiftUI

/// The words heard while speaking onto a page: those the recogniser has settled on, and its running guess at the rest.
struct HeardWords: Equatable, Sendable {
    /// What stood there before this request: what earlier requests came to, and anything typed or corrected since.
    private let before: String
    private var settled: [Transcript.Word] = []
    private var guess = ""

    init(_ before: String = "") { self.before = before }

    var text: String {
        let heard = [settled.map(\.text).joined(separator: " "), guess].filter { !$0.isEmpty }.joined(separator: " ")
        guard !heard.isEmpty else { return before }
        let joint = before.isEmpty || before.last?.isWhitespace == true ? "" : " "
        return before + Self.broken(joint + heard)
    }

    /// A running guess. Some recognisers send everything said in the request again, some only what came after the last settled stretch.
    mutating func hear(_ words: String) {
        guess = Self.rest(of: words, after: settled.map(\.text).joined(separator: " "))
    }

    /// Words that won't change any more, with when they were said. Those said before the first of them stay as they were.
    mutating func settle(_ words: [Transcript.Word]) {
        var kept = Transcript(locale: "", words: settled)
        kept.merge(words)
        settled = kept.words
        guess = ""
    }

    /// The request is over: what it came to stays, and the next one goes on after it.
    mutating func close() { self = HeardWords(text) }

    /// What comes after the settled words, if these begin with them. A word or two may have been heard differently since.
    static func rest(of words: String, after settled: String) -> String {
        let said = words.split(separator: " "), known = settled.split(separator: " ")
        guard !known.isEmpty, said.count >= known.count else { return words }
        let same = zip(said, known).filter { plain($0) == plain($1) }.count
        return same * 10 >= known.count * 7 ? said.dropFirst(known.count).joined(separator: " ") : words
    }

    private static func plain(_ word: Substring) -> String { word.lowercased().filter { $0.isLetter || $0.isNumber } }

    /// "New line" is not written down; it starts one. A full stop before it stays.
    private static func broken(_ text: String) -> String {
        text.replacingOccurrences(of: #"[ ,]*\b(yeni satır|new line)\b[ ,.]*"#, with: "\n", options: [.regularExpression, .caseInsensitive])
    }
}

/// What the microphone and the recogniser have to say while they listen.
enum SpeechEvent: Equatable, Sendable {
    case guess(String)
    case settled([Transcript.Word])
    /// How loud it is, 0 to 1.
    case level(Double)
    /// A request came to its end: after a long silence, or after the minute Apple's service gives one. The next has begun.
    case ended
    /// Nothing comes back any more, and why.
    case failed(String)
}

protocol SpeechListening: AnyObject, Sendable {
    /// What is heard, until `stop` and the last words after it.
    func listen() throws -> AsyncStream<SpeechEvent>
    func stop()
    func cancel()
}

/// Turns what is said into text while it is said.
@MainActor
@Observable
final class Dictation: AudioSessionUser, Identifiable {
    enum Phase: Equatable { case idle, starting, listening, finishing }
    enum Failure: Equatable { case microphone, recognition, language(String), busy, service, other(String) }

    private(set) var phase = Phase.idle
    /// How loud the speaker is, 0 to 1, for the ring around the button.
    private(set) var level: Double = 0
    private(set) var failure: Failure?
    /// Whether the words are found on the iPad; otherwise Apple's service finds them, over the internet.
    private(set) var isOnDevice = true
    private var heard = HeardWords()
    @ObservationIgnored private var listener: (any SpeechListening)?
    @ObservationIgnored private var run: Task<Void, Never>?
    #if DEBUG
    /// Stands in for the microphone in tests.
    @ObservationIgnored var script: (any SpeechListening)? = LaunchOptions.arguments.contains("-fakeDictation") ? ScriptedListener() : nil
    #endif

    let languages: [Locale]
    private(set) var locale: Locale

    init(languages: [Locale] = Transcription.languages) {
        self.languages = languages
        let last = UserDefaults.standard.string(forKey: SettingsKey.dictationLanguage)
        locale = languages.first { $0.identifier(.bcp47) == last } ?? languages[0]
        isOnDevice = Self.findsWordsOnDevice(locale)
    }

    var isListening: Bool { phase == .starting || phase == .listening }

    /// What has been said so far. It can be corrected while nobody is listening, and the next words go after it.
    var text: String {
        get { heard.text }
        set { if phase == .idle { heard = HeardWords(newValue) } }
    }

    func start() {
        guard phase == .idle else { return }
        phase = .starting
        failure = nil
        run = Task { await listen() }
    }

    /// Ends after the last words have been written down.
    func stop() {
        switch phase {
        case .starting: cancel()
        case .listening:
            phase = .finishing
            listener?.stop()
        case .idle, .finishing: break
        }
    }

    func cancel() {
        run?.cancel()
        listener?.cancel()
        rest()
    }

    func clear() {
        if phase == .idle { heard = HeardWords() }
    }

    func speak(_ language: Locale) {
        guard language != locale else { return }
        let goesOn = isListening
        cancel()
        locale = language
        isOnDevice = Self.findsWordsOnDevice(language)
        UserDefaults.standard.set(language.identifier(.bcp47), forKey: SettingsKey.dictationLanguage)
        if goesOn { start() }
    }

    /// A notebook began recording, and has the microphone now.
    func giveWayToRecording() { cancel() }

    private func rest() {
        heard.close()
        listener = nil
        run = nil
        level = 0
        phase = .idle
        AudioSessionOwner.shared.releaseRecording(by: self)
    }

    private func fail(_ failure: Failure) {
        self.failure = failure
        rest()
    }

    private func listen() async {
        do {
            guard let listener = try await makeListener(), !Task.isCancelled else { return }
            // Starting the microphone can take a moment, so it is done off the main thread.
            let events = try await Task.detached(priority: .userInitiated) { try listener.listen() }.value
            guard !Task.isCancelled else { return listener.cancel() }
            self.listener = listener
            phase = .listening
            for await event in events {
                guard !Task.isCancelled else { return }
                take(event)
            }
            guard !Task.isCancelled else { return }
            rest()
        } catch {
            guard !Task.isCancelled else { return }
            fail(.other(error.localizedDescription))
        }
    }

    private func take(_ event: SpeechEvent) {
        switch event {
        case .guess(let words): heard.hear(words)
        case .settled(let words): heard.settle(words)
        case .level(let loud): level = phase == .listening ? loud : 0
        case .ended: heard.close()
        case .failed(let reason): failure = isOnDevice ? .other(reason) : .service
        }
    }

    /// Asks for what it needs, in turn. Nil once it has failed and said so.
    private func makeListener() async throws -> (any SpeechListening)? {
        #if DEBUG
        if let script { return script }
        #endif
        guard await AVAudioApplication.requestRecordPermission() else {
            fail(.microphone)
            return nil
        }
        guard await Self.mayRecognise() else {
            fail(.recognition)
            return nil
        }
        guard !Task.isCancelled else { return nil }
        guard let recogniser = SFSpeechRecognizer(locale: locale), recogniser.isAvailable else {
            fail(.language(Transcription.name(of: locale)))
            return nil
        }
        guard try await AudioSessionOwner.shared.claimRecording(for: self) else {
            fail(.busy)
            return nil
        }
        return MicrophoneListener(recogniser: recogniser, isTurkish: locale.language.languageCode == .turkish)
    }

    /// Not on the main actor: the answer comes on a queue of the system's own.
    private nonisolated static func mayRecognise() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
    }

    private static func findsWordsOnDevice(_ locale: Locale) -> Bool { SFSpeechRecognizer(locale: locale)?.supportsOnDeviceRecognition == true }
}

/// Listens at the microphone and has the system's recogniser write down what is said: on the iPad where it can, otherwise
/// through Apple's service. The microphone and the recogniser each call back on a queue of their own, so what they share is behind a lock.
final class MicrophoneListener: SpeechListening, @unchecked Sendable {
    private let recogniser: SFSpeechRecognizer
    private let isTurkish: Bool
    private let engine = AVAudioEngine()
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    /// Which request it is, so a word from one that is over isn't taken for one of the next.
    private var number = 0
    private var task: SFSpeechRecognitionTask?
    private var events: AsyncStream<SpeechEvent>.Continuation?
    private var isStopping = false
    /// Requests that ended without a word, one after another. Silence does it, and so does a service that doesn't answer.
    private var empty = 0
    private var watchers: [any NSObjectProtocol] = []

    /// Words the recogniser would otherwise take for more common ones.
    private static let lessons = [
        "türev", "integral", "limit", "diskriminant", "parabol", "logaritma", "permütasyon", "kombinasyon", "sinüs", "kosinüs",
        "tanjant", "kotanjant", "hipotenüs", "açıortay", "kenarortay", "ikizkenar", "yöndeş", "iç ters", "dış ters", "çarpanlara ayırma",
        "ivme", "momentum", "itme", "tork", "özkütle", "Arşimet", "direnç", "sığaç", "indüksiyon", "mol", "izotop", "elektronegatiflik",
        "kovalent", "iyonik", "hidroliz", "mitokondri", "ribozom", "kloroplast", "mitoz", "mayoz", "alel", "fotosentez",
        "ünsüz benzeşmesi", "ünlü düşmesi", "fiilimsi", "zarf", "edat", "bağlaç"
    ]

    init(recogniser: SFSpeechRecognizer, isTurkish: Bool) {
        self.recogniser = recogniser
        self.isTurkish = isTurkish
        recogniser.defaultTaskHint = .dictation
    }

    enum Trouble: LocalizedError {
        case noMicrophone
        var errorDescription: String? { String(localized: "No microphone was found.") }
    }

    func listen() throws -> AsyncStream<SpeechEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: SpeechEvent.self)
        lock.withLock { events = continuation }
        let input = engine.inputNode, format = input.outputFormat(forBus: 0)
        // A tap on a microphone that isn't there is an exception, not an error.
        guard format.sampleRate > 0, format.channelCount > 0 else { throw Trouble.noMicrophone }
        ask()
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in self?.take(buffer) }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            cancel()
            throw error
        }
        // A call, or headphones put in: the microphone is gone, and what was said is kept.
        watchers = [AVAudioSession.interruptionNotification, .AVAudioEngineConfigurationChange].map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                DispatchQueue.global().async { [weak self] in self?.stopIfSilenced() }
            }
        }
        return stream
    }

    private func stopIfSilenced() {
        if !engine.isRunning { stop() }
    }

    func stop() {
        let request = lock.withLock { () -> SFSpeechAudioBufferRecognitionRequest? in
            guard !isStopping else { return nil }
            isStopping = true
            return self.request
        }
        guard let request else { return }
        quiet()
        request.endAudio()
        // The last words take a moment, and sometimes never come.
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) { [weak self] in self?.finish() }
    }

    func cancel() {
        lock.withLock { isStopping = true }
        quiet()
        finish()
    }

    private func quiet() {
        watchers.forEach(NotificationCenter.default.removeObserver)
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }

    private func finish() {
        let (task, events) = lock.withLock { () -> (SFSpeechRecognitionTask?, AsyncStream<SpeechEvent>.Continuation?) in
            defer { self.task = nil; self.request = nil; self.events = nil }
            return (self.task, self.events)
        }
        task?.cancel()
        events?.finish()
    }

    /// Starts a request, and another when it ends, for as long as the microphone is listened to.
    private func ask() {
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.taskHint = .dictation
        request.requiresOnDeviceRecognition = recogniser.supportsOnDeviceRecognition
        if isTurkish { request.contextualStrings = Self.lessons }
        let number = lock.withLock { () -> Int in
            self.request = request
            self.number += 1
            return self.number
        }
        let task = recogniser.recognitionTask(with: request) { [weak self] result, error in
            self?.hear(result, error: error, forRequest: number)
        }
        lock.withLock { self.task = task }
    }

    private func hear(_ result: SFSpeechRecognitionResult?, error: (any Error)?, forRequest number: Int) {
        guard let events = lock.withLock({ self.number == number ? self.events : nil }) else { return }
        if let result {
            let heard = result.bestTranscription
            // Only a settled stretch carries its times; what comes before is a running guess.
            let words = heard.segments.map { Transcript.Word(text: $0.substring, start: $0.timestamp, duration: $0.duration) }
            let timed = words.contains { $0.start > 0 || $0.duration > 0 }
            if (result.isFinal || result.speechRecognitionMetadata != nil), timed {
                events.yield(.settled(words))
            } else if !heard.formattedString.isEmpty {
                events.yield(.guess(heard.formattedString))
            }
            if !words.isEmpty { lock.withLock { self.empty = 0 } }
            guard result.isFinal else { return }
        } else if error == nil {
            return
        }
        events.yield(.ended)
        let (isStopping, empty) = lock.withLock { () -> (Bool, Int) in
            if result == nil { self.empty += 1 }
            return (self.isStopping, self.empty)
        }
        if isStopping { return finish() }
        guard empty >= 5, let error else { return ask() }
        // Nobody has spoken for a while, which needs no words; anything else does.
        if (error as NSError).code != Self.nothingSaid { events.yield(.failed(error.localizedDescription)) }
        cancel()
    }

    private static let nothingSaid = 1110

    private func take(_ buffer: AVAudioPCMBuffer) {
        let (request, events) = lock.withLock { (self.request, self.events) }
        request?.append(buffer)
        events?.yield(.level(Self.loudness(of: buffer)))
    }

    /// How loud a stretch of sound is: 0 for a quiet room, 1 for somebody speaking up close.
    private static func loudness(of buffer: AVAudioPCMBuffer) -> Double {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for index in 0..<Int(buffer.frameLength) { sum += samples[index] * samples[index] }
        let level = 20 * log10(max(Double((sum / Float(buffer.frameLength)).squareRoot()), 1e-6))
        return min(max((level + 50) / 38, 0), 1)
    }
}

#if DEBUG
/// `-fakeDictation` stands this in for the microphone, which a simulator doesn't have: a sentence, a word at a time.
final class ScriptedListener: SpeechListening, @unchecked Sendable {
    static let script = "İki açının sinüsü toplamı yeni satır sin a çarpı cos b artı cos a çarpı sin b."
    private let lock = NSLock()
    private var events: AsyncStream<SpeechEvent>.Continuation?

    func listen() -> AsyncStream<SpeechEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: SpeechEvent.self)
        lock.withLock { events = continuation }
        Task.detached {
            let words = Self.script.split(separator: " ")
            for count in 1...words.count {
                try? await Task.sleep(for: .milliseconds(60))
                continuation.yield(.level(Double(count % 5) / 5))
                continuation.yield(.guess(words.prefix(count).joined(separator: " ")))
            }
        }
        return stream
    }

    func stop() { cancel() }
    func cancel() { lock.withLock { events }?.finish() }
}
#endif
