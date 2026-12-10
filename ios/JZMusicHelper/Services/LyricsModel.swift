import Foundation








struct LyricWord: Hashable, Sendable {
    let text: String
    let startMs: Int
    let durMs: Int
}


struct LyricLine: Hashable, Sendable {
    let timeMs: Int
    let text: String
    let words: [LyricWord]

    init(timeMs: Int, text: String, words: [LyricWord] = []) {
        self.timeMs = timeMs
        self.text = text
        self.words = words
    }


    var hasWordTiming: Bool { !words.isEmpty }
}


struct LyricsResult: Sendable {
    let lines: [LyricLine]

    var source: String

    var matchNote: String = ""

    var elapsedMs: Int = 0

    var isEmpty: Bool { lines.isEmpty }


    var hasWordTiming: Bool { lines.contains { $0.hasWordTiming } }
}


enum LyricsError: Error, Equatable {
    case noCandidate
    case tooFewLines
    case broken
    case network(String)
    case decryptFailed
}
