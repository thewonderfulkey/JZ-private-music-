import Foundation
import JZCore
import JZDomain

/// 补全执行者（`MetadataMatching` 唯一实现）：用现有搜索 + 现有身份引擎判「是不是同一首」，
/// 只补记录侧展示字段，绝不改文件真值（文件真值只由读标/写回决定）。
public struct MetadataMatchingLive: MetadataMatching {
    private let search: any SearchServing
    private let diagnostics: any DiagnosticsPort

    public init(search: any SearchServing, diagnostics: any DiagnosticsPort) {
        self.search = search
        self.diagnostics = diagnostics
    }

    public func match(for facts: LocalFileFacts) async -> DisplayedTrack? {
        let title = (facts.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        let artists = LocalLibraryPolicies.Import.splitArtists(facts.artist)
        let query = artists.isEmpty ? title : "\(artists.joined(separator: " ")) \(title)"
        // 自动补全不是用户搜索：不写用户搜索历史（S2 E7 结构修：全部自动搜索 recordHistory=false）。
        let request = SearchRequest(text: query, scope: .all, page: 1,
                                    limit: LocalLibraryPolicies.Completion.matchCandidateLimit,
                                    recordHistory: false)
        let outcome = await search.search(request)
        let source = RecordingRef(title: title, artists: artists, album: facts.album ?? "",
                                  duration: facts.duration)
        for song in outcome.songs where IdentityEngine.verdict(source, song.recordingRef).isSame {
            return song
        }
        diagnostics.record("metadata-completion-no-match", level: .info)
        return nil
    }
}
