import XCTest
@testable import OwlLuna

/// Speaking onto a page: how the words are put together, and what the sheet knows while somebody speaks.
final class HeardWordsTests: XCTestCase {
    private func word(_ text: String, _ start: TimeInterval) -> Transcript.Word { Transcript.Word(text: text, start: start, duration: 0.3) }

    func testARunningGuessReplacesTheOneBeforeIt() {
        var heard = HeardWords()
        heard.hear("sin a")
        heard.hear("sinüs alfa artı")
        XCTAssertEqual(heard.text, "sinüs alfa artı")
    }

    func testSettledWordsStayWhileTheGuessGoesOn() {
        var heard = HeardWords()
        heard.settle([word("türev", 0), word("eğimdir", 0.5)])
        heard.hear("Türev eğimdir, yani")
        XCTAssertEqual(heard.text, "türev eğimdir yani", "a recogniser that sends everything again")
        heard.hear("yani değişim")
        XCTAssertEqual(heard.text, "türev eğimdir yani değişim", "and one that sends only what is new")
        heard.settle([word("yani", 1.2), word("değişim", 1.6)])
        XCTAssertEqual(heard.text, "türev eğimdir yani değişim")
    }

    func testWordsSettledAgainReplaceTheirOwnStretchOnly() {
        var heard = HeardWords()
        heard.settle([word("iki", 0), word("artı", 0.5)])
        heard.settle([word("artı", 0.5), word("üç", 1)])
        XCTAssertEqual(heard.text, "iki artı üç")
    }

    func testTheNextRequestGoesOnAfterTheLast() {
        var heard = HeardWords("Kural:")
        heard.hear("taban çarpı yükseklik")
        heard.close()
        heard.hear("bölü iki")
        XCTAssertEqual(heard.text, "Kural: taban çarpı yükseklik bölü iki")
    }

    func testNewLineStartsALineAndIsNotWrittenDown() {
        var heard = HeardWords()
        heard.hear("Birinci kural. Yeni satır ikinci kural, yeni satır, üçüncü")
        XCTAssertEqual(heard.text, "Birinci kural.\nikinci kural\nüçüncü")
        heard = HeardWords("first new line")
        heard.hear("new line second")
        XCTAssertEqual(heard.text, "first new line\nsecond", "what was typed is left as it is")
    }
}

/// Says what a test has it say.
private final class Speaker: SpeechListening, @unchecked Sendable {
    private let lock = NSLock()
    private var events: AsyncStream<SpeechEvent>.Continuation?
    private let last: [Transcript.Word]
    private let isBroken: Bool

    init(last: [Transcript.Word] = [], isBroken: Bool = false) {
        self.last = last
        self.isBroken = isBroken
    }

    func listen() throws -> AsyncStream<SpeechEvent> {
        if isBroken { throw CocoaError(.featureUnsupported) }
        let (stream, continuation) = AsyncStream.makeStream(of: SpeechEvent.self)
        lock.withLock { events = continuation }
        return stream
    }

    func say(_ event: SpeechEvent) { lock.withLock { events }?.yield(event) }

    func stop() {
        if !last.isEmpty { say(.settled(last)) }
        cancel()
    }

    func cancel() { lock.withLock { events }?.finish() }
}

@MainActor
final class DictationTests: XCTestCase {
    private let turkish = Locale(identifier: "tr-TR"), english = Locale(identifier: "en-US")

    override func setUp() async throws {
        let defaults = UserDefaults.standard, saved = defaults.object(forKey: SettingsKey.dictationLanguage)
        defaults.removeObject(forKey: SettingsKey.dictationLanguage)
        addTeardownBlock { UserDefaults.standard.set(saved, forKey: SettingsKey.dictationLanguage) }
    }

    private func dictation(_ speaker: Speaker) -> Dictation {
        let dictation = Dictation(languages: [turkish, english])
        dictation.script = speaker
        return dictation
    }

    private func listening(_ dictation: Dictation) async {
        dictation.start()
        await waitUntil(10) { dictation.phase == .listening }
        XCTAssertEqual(dictation.phase, .listening)
    }

    func testTheLastWordsAreWaitedFor() async {
        let words = ["bir", "iki", "üç"].enumerated().map { Transcript.Word(text: $0.element, start: Double($0.offset), duration: 0.5) }
        let speaker = Speaker(last: words), dictation = dictation(speaker)
        await listening(dictation)
        speaker.say(.guess("bir iki"))
        await waitUntil(10) { dictation.text == "bir iki" }
        XCTAssertEqual(dictation.text, "bir iki")
        dictation.stop()
        await waitUntil(10) { dictation.phase == .idle }
        XCTAssertEqual(dictation.phase, .idle)
        XCTAssertEqual(dictation.text, "bir iki üç")
        XCTAssertNil(dictation.failure)
    }

    func testWhatWasCorrectedIsGoneOnFrom() async {
        let speaker = Speaker(), dictation = dictation(speaker)
        await listening(dictation)
        speaker.say(.guess("sinus"))
        await waitUntil(10) { !dictation.text.isEmpty }
        dictation.text = "typed over"
        XCTAssertEqual(dictation.text, "sinus", "nothing is typed while somebody speaks")
        dictation.stop()
        await waitUntil(10) { dictation.phase == .idle }
        dictation.text = "sinüs"
        await listening(dictation)
        speaker.say(.guess("alfa"))
        await waitUntil(10) { dictation.text == "sinüs alfa" }
        XCTAssertEqual(dictation.text, "sinüs alfa")
        dictation.cancel()
        XCTAssertEqual(dictation.phase, .idle)
        XCTAssertEqual(dictation.text, "sinüs alfa", "what was said is kept")
        dictation.clear()
        XCTAssertEqual(dictation.text, "")
    }

    func testANotebookThatRecordsTakesTheMicrophone() async {
        let speaker = Speaker(), dictation = dictation(speaker)
        await listening(dictation)
        speaker.say(.guess("yarım kalan"))
        await waitUntil(10) { !dictation.text.isEmpty }
        dictation.giveWayToRecording()
        XCTAssertEqual(dictation.phase, .idle)
        XCTAssertEqual(dictation.text, "yarım kalan")
    }

    func testAMicrophoneThatCannotStartSaysWhy() async {
        let dictation = dictation(Speaker(isBroken: true))
        dictation.start()
        await waitUntil(10) { dictation.phase == .idle }
        guard case .other(let reason) = dictation.failure else { return XCTFail("\(String(describing: dictation.failure))") }
        XCTAssertFalse(reason.isEmpty)
        XCTAssertEqual(DictationSheet.words(for: .other(reason)), reason)
    }

    func testTheLanguageIsRemembered() {
        let dictation = dictation(Speaker())
        XCTAssertEqual(dictation.locale, turkish)
        dictation.speak(english)
        XCTAssertEqual(dictation.locale, english)
        XCTAssertEqual(Dictation(languages: [turkish, english]).locale, english)
    }
}
