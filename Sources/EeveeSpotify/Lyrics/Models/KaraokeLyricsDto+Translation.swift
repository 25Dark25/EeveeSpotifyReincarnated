import Foundation
import NaturalLanguage

/// Where the custom lyrics view gets the translation of a song from.
enum KaraokeTranslationSource {
    case none
    /// The lyrics source sent one.
    case provided
    /// The translator of the device.
    case onDevice

    static func choose(song: String?, provided: String?, target: String, onDevice: Bool) -> KaraokeTranslationSource {
        if let song, KaraokeTranslation.sameLanguage(song, target) { return .none }
        if let provided, KaraokeTranslation.sameLanguage(provided, target) { return .provided }
        if onDevice, song != nil { return .onDevice }
        return provided == nil ? .none : .provided
    }
}

/// Lines for the translator of the device. A new one gets a new id, also for the same song.
struct KaraokeTranslationRequest: Equatable {
    struct Line {
        let index: Int
        let text: String
    }

    let id: Int
    let source: String
    let target: String
    let lines: [Line]

    static func == (lhs: KaraokeTranslationRequest, rhs: KaraokeTranslationRequest) -> Bool { lhs.id == rhs.id }
}

enum KaraokeTranslation {
    /// Same language for a reader: regions do not matter, the two ways to write Chinese do.
    static func sameLanguage(_ first: String, _ second: String) -> Bool {
        func parts(_ code: String) -> [String] {
            code.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).map(String.init)
        }
        let first = parts(first), second = parts(second)
        guard let language = first.first, language == second.first else { return false }
        guard language == "zh" else { return true }
        func isTraditional(_ parts: [String]) -> Bool {
            if parts.contains("hans") { return false }
            return !Set(parts).isDisjoint(with: ["hant", "tw", "hk", "mo"])
        }
        return isTraditional(first) == isTraditional(second)
    }

    /// A translation worth a second row: not empty and not the line itself again.
    static func shown(_ translation: String, of original: String) -> String? {
        let translation = translation.trimmingCharacters(in: .whitespacesAndNewlines)
        let original = original.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !translation.isEmpty, translation.caseInsensitiveCompare(original) != .orderedSame else { return nil }
        return translation
    }

    /// Instrumental marks are not text.
    static func isText(_ line: String) -> Bool {
        line.unicodeScalars.contains { CharacterSet.letters.contains($0) }
    }

    static func isLatin(_ text: String) -> Bool {
        text.unicodeScalars.allSatisfy {
            // Up to the combining accents, then Vietnamese and the like.
            !CharacterSet.letters.contains($0) || $0.value < 0x0370 || (0x1E00...0x1EFF).contains($0.value)
        }
    }
}

extension KaraokeLyricsDto {
    /// The translation the source sent, by line.
    var providedTranslations: [Int: String] {
        var result: [Int: String] = [:]
        for (index, line) in lines.enumerated() { result[index] = line.translation }
        return result
    }

    /// The language most of the song is in; nil when it is not clear, as with romanized text.
    var dominantLanguage: String? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(lines.map(\.plainText).joined(separator: "\n"))
        guard let best = recognizer.languageHypotheses(withMaximum: 1).first, best.value >= 0.5 else { return nil }
        return best.key.rawValue
    }

    /// What the translator of the device gets. It takes one language at a time, so a song in another script
    /// leaves its lines in Latin letters out.
    var linesToTranslate: [KaraokeTranslationRequest.Line] {
        let all = lines.enumerated().compactMap { index, line -> KaraokeTranslationRequest.Line? in
            let text = line.plainText
            return KaraokeTranslation.isText(text) ? .init(index: index, text: text) : nil
        }
        let others = all.filter { !KaraokeTranslation.isLatin($0.text) }
        return others.count * 2 >= all.count ? others : all
    }

    /// Gives each line its part of the source's translation, which goes by the source's own lines. Without the
    /// same number of sung lines on both sides nothing is certain, so there is no translation.
    func attaching(_ translation: LyricsTranslationDto?, of source: [LyricsLineDto]) -> KaraokeLyricsDto {
        guard let translation, translation.lines.count == source.count else { return self }
        let sung = zip(source, translation.lines).enumerated()
            .filter { KaraokeTranslation.isText($0.element.0.content) }
            .sorted { ($0.element.0.offsetMs ?? 0, $0.offset) < ($1.element.0.offsetMs ?? 0, $1.offset) }
            .map(\.element)
        let leads = lines.indices.filter { !lines[$0].isBackground && KaraokeTranslation.isText(lines[$0].plainText) }
        guard !sung.isEmpty, sung.count == leads.count else { return self }

        var result = self
        for (index, pair) in zip(leads, sung) {
            result.lines[index].translation = KaraokeTranslation.shown(pair.1, of: pair.0.content)
        }
        guard result.lines.contains(where: { $0.translation != nil }) else { return self }
        result.translationLanguage = translation.languageCode
        return result
    }
}
