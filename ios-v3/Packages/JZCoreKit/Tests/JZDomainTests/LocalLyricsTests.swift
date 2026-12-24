import Foundation
import XCTest
import JZCore
@testable import JZDomain

// MARK: - 假件

private actor LocalLyricsFakeDownloads: DownloadServing {
    private let stored: DownloadedFile?

    init(file: DownloadedFile?) { stored = file }

    func start() async {}
    func enqueue(_ track: DisplayedTrack, quality: QualityTier) async -> DownloadEnqueueResult {
        .rejected(.unknown("fake"))
    }
    func confirm(_ id: DownloadID) async {}
    func decline(_ id: DownloadID) async {}
    func cancel(_ id: DownloadID) async {}
    func delete(_ id: DownloadID) async {}
    func retry(_ id: DownloadID) async -> DownloadEnqueueResult {
        .rejected(.unknown("fake"))
    }
    func items() async -> [DownloadItem] { [] }
    func changes() async -> AsyncStream<[DownloadItem]> { AsyncStream { _ in } }
    func downloadedFile(for id: TrackID) async -> DownloadedFile? {
        guard let stored, stored.trackID == id else { return nil }
        return stored
    }
    func refreshFilePresence() async {}
    func unresolved() async -> [DownloadItem] { [] }
    func unresolvedText() async -> String { "" }
    func saveLocation() async -> DownloadSaveLocation {
        DownloadSaveLocation(displayName: "默认", path: "Download/Music", isDefault: true)
    }
    func setSaveLocation(url: URL) async throws(AppFailure) -> DownloadSaveLocation {
        DownloadSaveLocation(displayName: url.lastPathComponent, path: url.path, isDefault: false)
    }
    func resetSaveLocation() async {}
}

private actor LocalLyricsFakeFiles: FileStore {
    private var files: [String: Data]

    init(_ files: [String: Data] = [:]) { self.files = files }

    func read(at path: String) async throws(AppFailure) -> Data {
        guard let data = files[path] else { throw AppFailure.fileMissing }
        return data
    }

    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        files[path] = data
    }

    func remove(at path: String) async throws(AppFailure) {
        files[path] = nil
    }
}

private actor LocalLyricsFakeProvider: LocalLyricsProviding {
    private let text: String?

    init(text: String?) { self.text = text }

    func lyricsText(for track: TrackID) async -> String? { text }
}

// MARK: - 样本

private let localLyricsSample = """
[ti:晴天]
[ar:周杰伦]
[00:01.00]故事的小黄花
[00:05.00]从出生那年就飘着
[00:09.00]童年的荡秋千
"""

private func localLyricsSong(fileName: String = "周杰伦 - 晴天.flac") -> DisplayedTrack {
    DisplayedTrack(id: TrackID(platform: MusicPlatform.local.rawValue, raw: fileName),
                   title: "晴天", artists: ["周杰伦"], album: "叶惠美", duration: 269,
                   coverURL: nil, platform: .local)
}

private func localLyricsFile(for song: DisplayedTrack, fileName: String) -> DownloadedFile {
    DownloadedFile(trackID: song.id,
                   url: URL(fileURLWithPath: "/tmp/\(fileName)"),
                   fileName: fileName, bytes: 1024, quality: .standard,
                   backend: nil, container: .flac)
}

// MARK: - 本地旁车歌词源

final class LocalLyricsTests: XCTestCase {
    func testSidecarProviderReadsLyricsByRecordFileName() async {
        let song = localLyricsSong()
        let fileName = "周杰伦 - 晴天.flac"
        let path = LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: fileName)
        let files = LocalLyricsFakeFiles([path: Data(localLyricsSample.utf8)])
        let provider = SidecarLocalLyricsProvider(
            downloads: LocalLyricsFakeDownloads(file: localLyricsFile(for: song, fileName: fileName)),
            files: files)

        let text = await provider.lyricsText(for: song.id)
        XCTAssertEqual(text, localLyricsSample, "必须按下载记录的 TrackID 找到 `Lyrics/<基名>.lrc`")
    }

    func testSidecarProviderReturnsNilWhenTrackHasNoLocalFile() async {
        let provider = SidecarLocalLyricsProvider(
            downloads: LocalLyricsFakeDownloads(file: nil),
            files: LocalLyricsFakeFiles())

        let text = await provider.lyricsText(for: localLyricsSong().id)
        XCTAssertNil(text, "没有本地文件时不能借用别的歌的旁车")
    }

    func testLocalLyricsAdapterParsesTimedSidecar() async {
        let adapter = LocalLyricsAdapter(provider: LocalLyricsFakeProvider(text: localLyricsSample))
        let result = await adapter.candidates(for: localLyricsSong(),
                                              before: Deadline.after(.seconds(1)))
        guard case .candidates(let candidates) = result, let candidate = candidates.first else {
            return XCTFail("本地旁车应产出一条候选，实际 \(result)")
        }
        XCTAssertEqual(candidate.source, .local)
        XCTAssertEqual(candidate.role, .official)
        XCTAssertNil(candidate.claimedIdentity, "本地源按 TrackID 精确读，身份来自记录里的 id")
        XCTAssertEqual(candidate.lineCount, 3)
        XCTAssertEqual(candidate.document.lines.first?.text, "故事的小黄花")
    }

    func testEngineLoadsLocalLyricsWithoutWritingCache() async {
        let song = localLyricsSong()
        let cache = FakeLyricsCache()
        let engine = LyricsEngine(
            adapters: [LocalLyricsAdapter(provider: LocalLyricsFakeProvider(text: localLyricsSample))],
            cache: cache, diagnostics: FakeLyricsDiagnostics())

        let outcome = await engine.lyrics(for: song, audioDuration: 269)
        guard case .loaded(let document) = outcome else {
            return XCTFail("本地导入歌曲应拿到旁车歌词，实际 \(outcome)")
        }
        XCTAssertEqual(document.source, .local)
        XCTAssertEqual(document.lines.count, 3)
        let stored = await cache.storedCount
        XCTAssertEqual(stored, 0, "本地旁车随文件变化，不写联网词缓存")
    }

    func testLocalTrackBypassesFreshNetworkCache() async {
        let song = localLyricsSong()
        let cache = FakeLyricsCache()
        let stale = lyricsCandidate(lines: 8, source: .qq, claimed: song.recordingRef)
        await cache.seed(LyricsCacheEntry(identity: song.recordingRef,
                                          document: stale.document, savedAt: Date()),
                         for: song.id)
        let engine = LyricsEngine(
            adapters: [LocalLyricsAdapter(provider: LocalLyricsFakeProvider(text: localLyricsSample))],
            cache: cache, diagnostics: FakeLyricsDiagnostics())

        let outcome = await engine.lyrics(for: song, audioDuration: 269)
        guard case .loaded(let document) = outcome else {
            return XCTFail("本地曲目不应被旧网络缓存挡住，实际 \(outcome)")
        }
        XCTAssertEqual(document.source, .local, "本地曲目优先读本地旁车")
        XCTAssertEqual(document.lines.count, 3)
    }
}
