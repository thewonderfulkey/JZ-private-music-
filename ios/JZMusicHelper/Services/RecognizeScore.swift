import Foundation





struct RecognizeCandidate: Hashable {
    let title: String
    let artist: String
    let album: String

    let durationSec: Int

    let source: String

    let rank: Int

    let isOriginal: Int
}




















enum RecognizeScore {

    static let sourceKugou = "kugou"
    static let sourceNetease = "netease"


    static func ordered(kugou: [RecognizeCandidate],
                        netease: [RecognizeCandidate]) -> [RecognizeCandidate] {
        let primary = kugou.filter { !isBlank($0.title) }
        if !primary.isEmpty { return primary }
        return netease.filter { !isBlank($0.title) }
    }

    private static func isBlank(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
