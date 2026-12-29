import Foundation
import JZCore

/// 本地旁车歌词适配器：和网络词源共用 `LyricsEngine` 的身份闸、内容质量闸、时长闸与选词。
///
/// 身份来自下载记录里的 TrackID（不是搜歌结果），等同于「按平台 id 精确取」的官方口径，
/// 所以 `claimedIdentity == nil`；但本地旧文件里可能有逐字展开的坏词（KB-0039），
/// 内容质量闸在 `LyricsPolicy.decide` 一视同仁，坏词被拒后回退网络词源，不显示错词。
public struct LocalLyricsAdapter: LyricsAdapting {
    public let source: LyricsSourceID = .local
    public let role: LyricsSourceRole = .official
    private let provider: any LocalLyricsProviding

    public init(provider: any LocalLyricsProviding) {
        self.provider = provider
    }

    public func candidates(for song: DisplayedTrack,
                           before deadline: Deadline) async -> LyricsFetchResult {
        guard let text = await provider.lyricsText(for: song.id),
              let document = LyricsParsing.lrc(text, source: .local) else {
            return .candidates([])
        }
        return .candidates([LyricsCandidate(document: document, role: role,
                                            claimedIdentity: nil)])
    }
}

/// 旁车歌词的唯一读取实现：TrackID → 下载记录里的文件名 → 共享 `Lyrics/<基名>.lrc`。
public struct SidecarLocalLyricsProvider: LocalLyricsProviding {
    private let downloads: any DownloadServing
    private let files: any FileStore
    private let diagnostics: (any DiagnosticsPort)?

    public init(downloads: any DownloadServing, files: any FileStore,
                diagnostics: (any DiagnosticsPort)? = nil) {
        self.downloads = downloads
        self.files = files
        self.diagnostics = diagnostics
    }

    public func lyricsText(for track: TrackID) async -> String? {
        guard let file = await downloads.downloadedFile(for: track) else { return nil }
        let path = LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: file.fileName)
        do {
            let data = try await files.read(at: path)
            return String(data: data, encoding: .utf8)
        } catch let failure as AppFailure {
            if failure != .fileMissing {
                diagnostics?.record(
                    "lyrics.local-sidecar-read-failed \(track.key) \(failure.importLogCode)",
                    level: .info)
            }
            return nil
        } catch {
            diagnostics?.record("lyrics.local-sidecar-read-failed \(track.key)", level: .info)
            return nil
        }
    }
}
