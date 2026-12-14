import Foundation
import JZCore

/// 记录侧 / 文件侧的歌手展示行口径（`DisplayedTrack.artists` 的 `RecordingRef.artistLine` 同格式）。
///
/// 对齐、手填编辑、以文件为准三处共用这一份转换；条目的空歌手保持空串，
/// 不能借用 `DisplayedTrack.artistLine`（那个在空列表时返回「未知歌手」，会让对齐永远不一致）。
enum LocalArtistLine {
    static func joined(_ artists: [String]) -> String {
        artists.joined(separator: "/")
    }

    static func split(_ line: String) -> [String] {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return trimmed.split(separator: "/")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

/// 对齐检查（FR-LIB-004）：记录侧（列表展示值）与文件侧（`LocalFileFacts`）逐字段比较。
///
/// 只判状态、不改数据。文件读不了（facts 为 nil 或 `unreadable`）时全部行 `.missing`
/// 并置 `fileUnreadable`——不拿记录值假装一致。
public enum AlignmentChecker {
    /// 逐字段报告；行顺序 = `LocalLibraryPolicies.Alignment.fields`。
    public static func report(track: DisplayedTrack, facts: LocalFileFacts?,
                              hasCoverSidecar: Bool) -> AlignmentReport {
        let readable = facts.map { !$0.unreadable } ?? false
        let rows = LocalLibraryPolicies.Alignment.fields.map { field -> AlignmentRow in
            let recordValue = recordValue(for: field, track: track, hasCoverSidecar: hasCoverSidecar)
            let fileValue = readable ? facts?.value(for: field) : nil
            let state = readable
                ? LocalLibraryPolicies.Alignment.judge(record: recordValue, file: fileValue)
                : .missing
            return AlignmentRow(field: field, state: state,
                                recordValue: recordValue, fileValue: fileValue)
        }
        return AlignmentReport(trackID: track.id, rows: rows, fileUnreadable: !readable)
    }

    /// 「以文件为准」：文件有值的 title / artist / album 覆盖记录侧；空字段保持记录侧（列表不倒退）。
    ///
    /// 文件读不了时没有真值可依，原样返回。
    public static func trackAdoptingFileTruth(_ track: DisplayedTrack,
                                              facts: LocalFileFacts) -> DisplayedTrack {
        guard !facts.unreadable else { return track }
        let title = adopted(facts.title, current: track.title)
        let artistLine = adopted(facts.artist, current: LocalArtistLine.joined(track.artists))
        let album = adopted(facts.album, current: track.album)
        return DisplayedTrack(id: track.id,
                              title: title,
                              artists: LocalArtistLine.split(artistLine),
                              album: album,
                              duration: track.duration,
                              coverURL: track.coverURL,
                              platform: track.platform)
    }

    // MARK: - 单字段取值

    private static func recordValue(for field: MetadataField, track: DisplayedTrack,
                                    hasCoverSidecar: Bool) -> String? {
        switch field {
        case .title:
            return track.title
        case .artist:
            return LocalArtistLine.joined(track.artists)
        case .album:
            return track.album
        case .cover:
            return (track.coverURL != nil || hasCoverSidecar) ? "has" : nil
        case .lyrics:
            return nil
        case .duration:
            return track.duration > 0 ? String(Int(track.duration)) : nil
        }
    }

    private static func adopted(_ fileValue: String?, current: String) -> String {
        let trimmed = fileValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? current : trimmed
    }
}
