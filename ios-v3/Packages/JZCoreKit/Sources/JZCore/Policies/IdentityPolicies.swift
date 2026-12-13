import Foundation

public enum IdentityPolicies {
    public static let similarityFloor = 0.75
    public static let similarityWithoutDuration = 0.9
    public static let containmentMinLength = 4
    public static let containmentMinExtra = 3
    public static let albumContainmentMinLength = 3
    public static let dedupeScoreDecimals = 1
}

public enum SearchDedupePolicy {
    public static func key(title: String, artists: [String], versionClass: VersionClass) -> String {
        let foldedTitle = TextFold.toSimplified(title)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .filter { !$0.isWhitespace }
        let foldedArtists = artists
            .map { TextFold.toSimplified($0).lowercased().filter { !$0.isWhitespace } }
            .sorted()
            .joined(separator: "&")
        return "\(foldedTitle)|\(foldedArtists)|\(versionClass.rawValue)"
    }
}

public enum MetadataMatchPolicy {
    public static func score(candidate: RecordingRef, against expected: RecordingRef) -> Double {
        let title = IdentityEngine.titleSimilarity(candidate.title, expected.title)
        let singer = singerScore(candidate.artists, expected.artists)
        let duration = durationScore(candidate.duration, expected.duration)
        let total = title * IdentityWeights.title + singer * IdentityWeights.singer + duration * IdentityWeights.duration
        return (total * 1000).rounded() / 1000
    }

    private enum IdentityWeights {
        static let title = 0.6
        static let singer = 0.3
        static let duration = 0.1
    }

    private static func singerScore(_ a: [String], _ b: [String]) -> Double {
        let ta = IdentityEngine.singerTokens(a)
        let tb = IdentityEngine.singerTokens(b)
        if ta.isEmpty || tb.isEmpty { return 0 }
        return ta == tb ? 1 : (ta.isDisjoint(with: tb) ? 0 : 0.6)
    }

    private static func durationScore(_ a: TimeInterval?, _ b: TimeInterval?) -> Double {
        guard let a, let b, a > 0, b > 0 else { return 0 }
        let diff = abs(a - b)
        if diff <= DurationTolerance.albumEvidence { return 1 }
        if diff <= DurationTolerance.sameRecording { return 0.5 }
        return 0
    }
}

public enum RecognizeGroupingPolicy {
    public static func recordingKey(_ ref: RecordingRef) -> String {
        let title = IdentityEngine.identityKey(ref)
        let singers = IdentityEngine.singerTokens(ref.artists).sorted().joined(separator: "&")
        return "\(title)|\(singers)"
    }
}

public enum LyricsCandidateScore {
    public static func score(claimed: RecordingRef?, expected: RecordingRef,
                             wordLevel: Bool, lineCount: Int) -> Int {
        guard let claimed else { return 0 }
        var score = 0
        if IdentityEngine.verdict(expected, claimed,
                                  tolerance: DurationTolerance.sameRecording).isSame {
            score += 100
        }
        if case .exactTitle = IdentityEngine.titleEvidence(expected, claimed) { score += 30 }
        if wordLevel { score += 20 }
        score += min(lineCount, 100)
        return score
    }
}

public enum DiscoverMergePolicy {
    public static func key(_ ref: RecordingRef) -> String {
        IdentityEngine.identityKey(ref) + "|" + IdentityEngine.singerTokens(ref.artists).sorted().joined(separator: "&")
    }
}
