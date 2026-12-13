import XCTest
import JZCore
@testable import JZDomain

// MARK: - 假件

actor FakeQualityStream: QualityStreamServing {
    private let audio: ResolvedAudio?
    private let failure: AppFailure?
    private(set) var askedQualities: [QualityTier] = []

    init(audio: ResolvedAudio) {
        self.audio = audio
        self.failure = nil
    }

    init(failure: AppFailure) {
        self.audio = nil
        self.failure = failure
    }

    func resolve(_ target: PlaybackTarget, intent: UserIntentKind,
                 before deadline: Deadline) async -> StreamResolution {
        guard let audio else { return .failed(failure ?? .noSource) }
        return .resolved(audio)
    }

    func resolve(_ target: PlaybackTarget, quality: QualityTier,
                 before deadline: Deadline) async -> StreamResolution {
        askedQualities.append(quality)
        guard let audio else { return .failed(failure ?? .noSource) }
        return .resolved(audio)
    }
}

actor FakeDownloadFiles: DownloadFilePort {
    private var saved: [String: Data] = [:]
    private let root = URL(fileURLWithPath: "/tmp/jz-download-tests")

    func write(_ data: Data, fileName: String) async throws(AppFailure) -> URL {
        saved[fileName] = data
        return root.appendingPathComponent(fileName)
    }

    func exists(at path: String) async -> Bool {
        saved[(path as NSString).lastPathComponent] != nil
    }

    func remove(at path: String) async {
        saved.removeValue(forKey: (path as NSString).lastPathComponent)
    }

    func data(named name: String) -> Data? { saved[name] }
}

actor FakeDownloadTransport: HTTPTransport {
    private var body: Data
    private var status: Int
    private(set) var requests = 0

    init(body: Data, status: Int = 200) {
        self.body = body
        self.status = status
    }

    func send(_ request: HTTPRequest, before deadline: Deadline) async throws(AppFailure) -> HTTPResponse {
        requests += 1
        return HTTPResponse(status: status, headers: ["Content-Type": "audio/mpeg"], body: body)
    }
}

private actor MemoryDownloadFileStore: FileStore {
    private var files: [String: Data] = [:]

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

// MARK: - 样本

private func mp3Body(bytes: Int) -> Data {
    var data = Data("ID3".utf8)
    data.append(Data(repeating: 0, count: max(0, bytes - 3)))
    return data
}

private func downloadSong(duration: TimeInterval = 60) -> DisplayedTrack {
    DisplayedTrack(id: TrackID(platform: "qq", raw: "song-1"), title: "晴天",
                   artists: ["周杰伦"], album: "叶惠美", duration: duration,
                   coverURL: nil, platform: .qq)
}

private func resolvedAudio(headers: [String: String] = ["Referer": "https://y.qq.com/"]) -> ResolvedAudio {
    ResolvedAudio(url: URL(string: "https://cdn.example.com/a.mp3")!,
                  backend: "qq-official",
                  facts: AudioFacts(container: .mp3, totalBytes: 300_000, measuredKbps: 40,
                                    measuredDuration: 60, method: .rangeSniff),
                  identity: .same(.exactTitle), origin: .network, headers: headers)
}

// MARK: - 用例

final class DownloadEngineTests: XCTestCase {
    private func engine(stream: FakeQualityStream, transport: FakeDownloadTransport,
                        files: FakeDownloadFiles,
                        store: MemoryDownloadFileStore = MemoryDownloadFileStore()) -> DownloadEngine {
        DownloadEngine(streams: stream, transport: transport, files: files,
                       recordsFiles: store, diagnostics: FakeLyricsDiagnostics())
    }

    func testPrepareReportsActualQualityAndAsksUserWhenLower() async {
        let stream = FakeQualityStream(audio: ResolvedAudio(
            url: URL(string: "https://cdn.example.com/a.mp3")!,
            backend: "qq-official",
            facts: AudioFacts(container: .m4a, totalBytes: 3_000_000, measuredKbps: 96,
                              measuredDuration: 269, method: .rangeSniff),
            identity: .same(.exactTitle), origin: .network))
        let engine = self.engine(stream: stream, transport: FakeDownloadTransport(body: Data()),
                                 files: FakeDownloadFiles())
        let result = await engine.prepare(downloadSong(), quality: .lossless)
        guard case .ready(let preparation) = result else {
            return XCTFail("应能解析，实际 \(result)")
        }
        XCTAssertEqual(preparation.actualQuality, .standard,
                       "96kbps 的 m4a 只到标准档（高品门槛 296k）")
        XCTAssertTrue(preparation.needsConfirmation, "选了无损只拿到标准，必须先问")
        let asked = await stream.askedQualities
        XCTAssertEqual(asked, [.lossless], "下载只解用户选的那一档（FR-DL-003）")
    }

    func testPrepareFailureIsReported() async {
        let engine = self.engine(stream: FakeQualityStream(failure: .noSource),
                                 transport: FakeDownloadTransport(body: Data()),
                                 files: FakeDownloadFiles())
        let result = await engine.prepare(downloadSong(), quality: .high)
        XCTAssertEqual(result, .failed(.noSource))
    }

    func testCommitWritesFileAndRecord() async {
        let files = FakeDownloadFiles()
        let stream = FakeQualityStream(audio: resolvedAudio())
        let transport = FakeDownloadTransport(body: mp3Body(bytes: 300_000))
        let engine = self.engine(stream: stream, transport: transport, files: files)
        let preparation = await engine.prepare(downloadSong(), quality: .high)
        guard case .ready(let ready) = preparation else {
            return XCTFail("应能解析")
        }
        let outcome = await engine.commit(ready)
        guard case .saved(let saved) = outcome else {
            return XCTFail("应落盘，实际 \(outcome)")
        }
        XCTAssertEqual(saved.fileName, "周杰伦 - 晴天.mp3")
        let written = await files.data(named: saved.fileName)
        XCTAssertEqual(written?.count, 300_000, "写进文件的字节必须和下载到的一致")

        let found = await engine.downloadedFile(for: downloadSong().id)
        XCTAssertEqual(found?.fileName, saved.fileName, "记录要能被重新读出来")
    }

    func testCommitRejectsHTMLBody() async {
        let stream = FakeQualityStream(audio: resolvedAudio())
        let transport = FakeDownloadTransport(body: Data("<html>404</html>".utf8))
        let engine = self.engine(stream: stream, transport: transport, files: FakeDownloadFiles())
        guard case .ready(let ready) = await engine.prepare(downloadSong(), quality: .high) else {
            return XCTFail("应能解析")
        }
        let outcome = await engine.commit(ready)
        XCTAssertEqual(outcome, .failed(.fakeHTTP200))
    }

    func testCommitRejectsPlaceholderSize() async {
        let stream = FakeQualityStream(audio: resolvedAudio())
        let transport = FakeDownloadTransport(body: mp3Body(bytes: Int(StreamPolicies.placeholderBytes)))
        let engine = self.engine(stream: stream, transport: transport, files: FakeDownloadFiles())
        guard case .ready(let ready) = await engine.prepare(downloadSong(duration: 269),
                                                             quality: .high) else {
            return XCTFail("应能解析")
        }
        let outcome = await engine.commit(ready)
        XCTAssertEqual(outcome, .failed(.placeholderRejected), "181521B 的提示音不许当歌存")
    }

    func testCommitRejectsImplausibleBitrate() async {
        let stream = FakeQualityStream(audio: resolvedAudio())
        let transport = FakeDownloadTransport(body: mp3Body(bytes: 20_000))
        let engine = self.engine(stream: stream, transport: transport, files: FakeDownloadFiles())
        guard case .ready(let ready) = await engine.prepare(downloadSong(duration: 269),
                                                             quality: .high) else {
            return XCTFail("应能解析")
        }
        let outcome = await engine.commit(ready)
        XCTAssertEqual(outcome, .failed(.verifyFailed), "269s 只有 20KB ≈ 0.6kbps，不是歌")
    }

    func testLocalAssetIsAdoptedWithoutSecondNetworkCall() async {
        let local = ResolvedAudio(url: URL(fileURLWithPath: "/tmp/jz-download-tests/晴天.mp3"),
                                  backend: "localFile",
                                  facts: AudioFacts(container: .mp3, totalBytes: 300_000,
                                                    measuredKbps: 40, measuredDuration: 60,
                                                    method: .localFile),
                                  identity: .same(.exactTitle), origin: .localFile)
        let transport = FakeDownloadTransport(body: Data())
        let files = FakeDownloadFiles()
        let engine = self.engine(stream: FakeQualityStream(audio: local),
                                 transport: transport, files: files)
        guard case .ready(let ready) = await engine.prepare(downloadSong(), quality: .high) else {
            return XCTFail("应能解析")
        }
        let outcome = await engine.commit(ready)
        guard case .saved = outcome else { return XCTFail("本地文件应直接登记，实际 \(outcome)") }
        let requests = await transport.requests
        XCTAssertEqual(requests, 0, "已经是本地文件，不许再下一遍")
    }

    func testHTTPFailureIsReportedWithStatus() async {
        let stream = FakeQualityStream(audio: resolvedAudio())
        let transport = FakeDownloadTransport(body: Data(), status: 503)
        let engine = self.engine(stream: stream, transport: transport, files: FakeDownloadFiles())
        guard case .ready(let ready) = await engine.prepare(downloadSong(), quality: .high) else {
            return XCTFail("应能解析")
        }
        let outcome = await engine.commit(ready)
        XCTAssertEqual(outcome, .failed(.httpStatus(503)))
    }

    func testFileNameStripsForbiddenCharacters() {
        let track = DisplayedTrack(id: TrackID(platform: "qq", raw: "1"),
                                   title: "晴天/特别版", artists: ["周杰伦"],
                                   album: "", duration: 60, coverURL: nil, platform: .qq)
        let name = DownloadEngine.fileName(for: track, container: .mp3)
        XCTAssertFalse(name.contains("/"), "文件名不许出现路径分隔符：\(name)")
        XCTAssertTrue(name.hasSuffix(".mp3"))
    }
}
