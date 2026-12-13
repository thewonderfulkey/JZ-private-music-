import Foundation
import JZCore

enum LyricsSourceJSON {
    static func object(_ data: Data) -> [String: Any]? {
        switch SearchJSON.object(data) {
        case .success(let root): return root
        case .failure: return nil
        }
    }

    static func array(_ data: Data) -> [[String: Any]]? {
        let parsed: Any
        do {
            parsed = try JSONSerialization.jsonObject(with: data)
        } catch {
            return nil
        }
        return parsed as? [[String: Any]]
    }

    static func nestedString(_ root: [String: Any], _ path: String...) -> String? {
        string(SearchJSON.nested(root, path))
    }

    static func string(_ raw: Any?) -> String? {
        if let text = raw as? String {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let number = raw as? NSNumber { return number.stringValue }
        return nil
    }

    static func int(_ raw: Any?) -> Int? {
        if let number = raw as? NSNumber { return number.intValue }
        if let text = raw as? String { return Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    static func double(_ raw: Any?) -> Double? {
        if let number = raw as? NSNumber { return number.doubleValue }
        if let text = raw as? String, let value = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return value
        }
        return nil
    }
}

enum LyricsSourceDocument {
    static func make(_ lines: [LyricLine], source: LyricsSourceID,
                     declaredDuration: TimeInterval?) -> LyricsDocument? {
        guard !lines.isEmpty else { return nil }
        let document = LyricsCleaning.sanitize(
            LyricsDocument(lines: lines, source: source, declaredDuration: declaredDuration))
        return document.isEmpty ? nil : document
    }

    static func result(_ document: LyricsDocument, role: LyricsSourceRole,
                       claimedIdentity: RecordingRef?) -> LyricsFetchResult {
        .candidates([LyricsCandidate(document: document, role: role,
                                     claimedIdentity: claimedIdentity)])
    }

    static func empty() -> LyricsFetchResult {
        .candidates([])
    }
}

enum LyricsSourceIdentity {
    static func admits(_ claimed: RecordingRef, role: LyricsSourceRole,
                       song: DisplayedTrack) -> Bool {
        let probe = LyricsCandidate(document: LyricsDocument(lines: [], source: "probe"),
                                    role: role, claimedIdentity: claimed)
        return LyricsPolicy.admit(probe, song: song.recordingRef)
    }

    static func reference(title: String, artists: [String], album: String = "",
                          duration: TimeInterval?) -> RecordingRef {
        RecordingRef(title: title, artists: artists, album: album, duration: duration)
    }
}
