import Foundation

private func expect(_ condition: Bool, _ message: String) {
    guard condition else { fatalError("FAIL: \(message)") }
}

private func line(_ text: String, _ start: Int, background: Bool = false) -> KaraokeLineDto {
    KaraokeLineDto(
        syllables: text.split(separator: " ").map {
            KaraokeSyllableDto(text: String($0), startMs: start, endMs: start, isPartOfWord: false)
        },
        startMs: start, endMs: start + 1000, isBackground: background
    )
}

private func song(_ lines: [KaraokeLineDto]) -> KaraokeLyricsDto { KaraokeLyricsDto(lines: lines, songWriters: []) }
private func texts(_ lyrics: KaraokeLyricsDto) -> [String?] { lyrics.lines.map(\.translation) }

// The source counts its instrumental mark as a line, the view shows none, and backing vocals are not in the source.
let source = [LyricsLineDto(content: "hola mundo", offsetMs: 0), LyricsLineDto(content: "♪", offsetMs: 1000),
              LyricsLineDto(content: "Oh oh", offsetMs: 2000), LyricsLineDto(content: "adiós", offsetMs: 3000)]
let english = LyricsTranslationDto(languageCode: "en", lines: ["hello world", "♪", "oh oh ", "goodbye"])
let view = song([line("hola mundo", 0), line("eco", 500, background: true), line("Oh oh", 2000), line("adiós", 3000)])
let translated = view.attaching(english, of: source)
expect(texts(translated) == ["hello world", nil, nil, "goodbye"], "wrong lines: \(texts(translated))")
expect(translated.translationLanguage == "en", "language lost")
expect(translated.providedTranslations == [0: "hello world", 3: "goodbye"], "by line: \(translated.providedTranslations)")

// The view goes by time, the source may not.
let shuffled = view.attaching(LyricsTranslationDto(languageCode: "en", lines: ["goodbye", "hello world", "♪", "oh oh"]),
                              of: [source[3], source[0], source[1], source[2]])
expect(texts(shuffled) == texts(translated), "order of the source: \(texts(shuffled))")

// Nothing certain, no translation.
let missing = view.attaching(LyricsTranslationDto(languageCode: "en", lines: ["hello world"]), of: source)
expect(texts(missing) == [nil, nil, nil, nil] && missing.translationLanguage == nil, "fewer translated lines than lines")
let other = song([line("hola mundo", 0), line("adiós", 3000)]).attaching(english, of: source)
expect(texts(other) == [nil, nil] && other.translationLanguage == nil, "the view has other lines than the source")
expect(view.attaching(nil, of: source).translationLanguage == nil, "no translation")
let echo = view.attaching(LyricsTranslationDto(languageCode: "en", lines: source.map(\.content)), of: source)
expect(echo.translationLanguage == nil, "the lyrics again are not a translation")

// Downloads: the translation is saved, and files saved before it existed still open.
let saved = try JSONDecoder().decode(KaraokeLyricsDto.self, from: JSONEncoder().encode(translated))
expect(texts(saved) == texts(translated) && saved.translationLanguage == "en", "lost in a download")
let old = #"{"lines":[{"syllables":[],"startMs":1,"endMs":2}],"songWriters":[]}"#
let opened = try JSONDecoder().decode(KaraokeLyricsDto.self, from: Data(old.utf8))
expect(opened.lines.count == 1 && opened.translationLanguage == nil, "an older download")

expect(KaraokeTranslation.sameLanguage("es-ES", "es") && KaraokeTranslation.sameLanguage("en_US", "en-GB"), "regions")
expect(!KaraokeTranslation.sameLanguage("es", "en") && !KaraokeTranslation.sameLanguage("", ""), "other languages")
expect(KaraokeTranslation.sameLanguage("zh-Hant-TW", "zh-HK") && KaraokeTranslation.sameLanguage("zh", "zh-Hans-HK"), "Chinese")
expect(!KaraokeTranslation.sameLanguage("zh-Hans", "zh-Hant"), "the two ways to write Chinese")

private func choose(_ song: String?, _ provided: String?, _ target: String, _ onDevice: Bool) -> KaraokeTranslationSource {
    .choose(song: song, provided: provided, target: target, onDevice: onDevice)
}
expect(choose("es", "en", "es-ES", true) == .none, "a song in the user's language needs none")
expect(choose("ko", "es", "es-ES", true) == .provided, "the source has the user's language")
expect(choose("ko", "en", "es-ES", true) == .onDevice, "the source has another language")
expect(choose("ko", "en", "es-ES", false) == .provided, "another language is better than nothing")
expect(choose("en", nil, "es-ES", true) == .onDevice, "nothing from the source")
expect(choose("en", nil, "es-ES", false) == .none && choose(nil, nil, "es", true) == .none, "nothing to offer")

expect(song([line("I was walking down the street last night", 0), line("and nobody knew where I came from", 1)])
    .dominantLanguage == "en", "English")
expect(song([line("♪", 0), line("123", 1)]).dominantLanguage == nil, "no language in marks")

let korean = song([line("오늘 밤 너를 만나러 가", 0), line("dance with me", 1), line("♪", 2), line("사랑해 너만을", 3)])
expect(korean.linesToTranslate.map(\.index) == [0, 3], "one language at a time")
let french = song([line("un cafe\u{301}", 0), line("♪", 1), line("Tiếng Việt", 2), line("дом", 3)])
expect(french.linesToTranslate.map(\.index) == [0, 2, 3], "accents are Latin letters: \(french.linesToTranslate.map(\.index))")
print("KaraokeTranslation tests passed")
