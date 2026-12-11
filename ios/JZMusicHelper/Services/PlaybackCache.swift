import AVFoundation
import CryptoKit
import Foundation




















private func trace(_ stage: String, _ note: String) {
    Task { @MainActor in PlaybackTrace.shared.log(stage, note) }
}

final class PlaybackCache: @unchecked Sendable {

    static let shared = PlaybackCache()

    struct Entry: Codable {
        let songID: String
        let fileName: String
        let totalBytes: Int64
        let container: String
        let contentType: String
        var completed: Bool

        let savedAt: Date

        var lastPlayedAt: Date




        var matchedName: String? = nil
        var matchedSinger: String? = nil
        var matchedPlatformID: String? = nil
        var matchedDurationSec: Double? = nil

        var measuredDurationSec: Double? = nil
    }

    private let queue = DispatchQueue(label: "jz.playback.cache", qos: .utility)
    private var entries: [String: Entry] = [:]

    private var sessions: [String: CacheSession] = [:]

    let directory: URL

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        directory = base.appendingPathComponent("PlaybackCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var dir = directory
        try? dir.setResourceValues(values)
        load()
        enforceLimit(keeping: "")
    }




    struct CachedFile {
        let url: URL
        let totalBytes: Int64
        let matchedName: String?
        let matchedSinger: String?
        let matchedPlatformID: String?
        let matchedDurationSec: Double?
        let measuredDurationSec: Double?
    }






    func cachedFile(for song: Song) -> CachedFile? {
        var out: CachedFile?
        queue.sync {
            guard let e = entries[song.id], e.completed else { return }
            let url = directory.appendingPathComponent(e.fileName)
            guard FileManager.default.fileExists(atPath: url.path) else {
                entries[song.id] = nil
                removeOtherFiles(songID: song.id, keeping: "")
                save()
                Task { @MainActor in
                    PlaybackTrace.shared.log("缓存作废", "\(song.name)：文件已经不在了，条目已删")
                }
                return
            }
            guard NameMatch.cacheIdentityOK(displayed: song,
                                            matchedName: e.matchedName,
                                            matchedSinger: e.matchedSinger,
                                            matchedDurationSec: e.matchedDurationSec,
                                            measuredDurationSec: e.measuredDurationSec) else {
                entries[song.id] = nil
                try? FileManager.default.removeItem(at: url)
                self.removeOtherFiles(songID: song.id, keeping: "")
                save()
                Task { @MainActor in
                    PlaybackTrace.shared.log("缓存作废",
                                             "\(song.name)：条目里的候选不是这首歌，已删并重解析")
                }
                return
            }
            out = CachedFile(url: url, totalBytes: e.totalBytes,
                             matchedName: e.matchedName, matchedSinger: e.matchedSinger,
                             matchedPlatformID: e.matchedPlatformID,
                             matchedDurationSec: e.matchedDurationSec,
                             measuredDurationSec: e.measuredDurationSec)
        }
        if out != nil { touch(song.id) }
        return out
    }


    func completeFile(for songID: String) -> URL? {
        var out: URL?
        queue.sync {
            guard let e = entries[songID], e.completed else { return }
            let url = directory.appendingPathComponent(e.fileName)
            if FileManager.default.fileExists(atPath: url.path) { out = url }
        }
        if out != nil { touch(songID) }
        return out
    }

    func isComplete(_ songID: String) -> Bool { completeFile(for: songID) != nil }




    func hasComplete(_ song: Song) -> Bool {
        cachedFile(for: song) != nil
    }







    struct Probe {
        let gate: PlaybackCacheRules.DurationGate
        let headHash: String?
        let totalBytes: Int64



        let durationSec: Double?
    }

    func probe(song: Song, source: StreamSource) async -> Probe {
        let empty = Probe(gate: .unverified, headHash: nil, totalBytes: source.totalBytes,
                          durationSec: nil)
        guard PlaybackCacheRules.enabled, let url = URL(string: source.url) else { return empty }
        var req = URLRequest(url: url)
        req.timeoutInterval = NetTimeouts.standard
        req.setValue("bytes=0-131071", forHTTPHeaderField: "Range")
        req.setValue(APIClient.mobileUA, forHTTPHeaderField: "User-Agent")
        req.setValue(StreamVerifier.referer(forHost: url.host), forHTTPHeaderField: "Referer")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, http.statusCode < 400, !data.isEmpty else {
            return empty
        }
        var total = source.totalBytes
        if total <= 0, let range = http.value(forHTTPHeaderField: "Content-Range"),
           let slash = range.lastIndex(of: "/"), let n = Int64(range[range.index(after: slash)...]) {
            total = n
        }
        let headHash = SHA256.hash(data: data.prefix(4096))
            .map { String(format: "%02x", Int($0)) }.joined()
        let sniffed = StreamVerifier.sniffHead([UInt8](data.prefix(16)))
        let container = sniffed == "unknown" ? source.format.lowercased() : sniffed
        let sec = MediaIndexRules.duration(head: data, container: container, totalBytes: total)
        let gate = PlaybackCacheRules.gate(candidate: sec, expected: song.duration)
        trace("索引闸门",
              "\(song.name) \(container) 文件 \(sec.map { "\(Int($0))s" } ?? "解不出")"
              + " / 曲目 \(Int(song.duration))s → \(gate)")
        return Probe(gate: gate, headHash: headHash, totalBytes: total, durationSec: sec)
    }

    func touch(_ songID: String) {
        queue.async {
            guard var e = self.entries[songID] else { return }
            e.lastPlayedAt = Date()
            self.entries[songID] = e
            self.save()
        }
    }


    func usage() -> (count: Int, bytes: Int64) {
        var count = 0
        var bytes: Int64 = 0
        queue.sync {
            for e in entries.values where e.completed {
                count += 1
                bytes += e.totalBytes
            }
        }
        return (count, bytes)
    }

    func clear() {
        queue.sync {
            for s in sessions.values { s.cancel() }
            sessions.removeAll()
            entries.removeAll()
            if let files = try? FileManager.default.contentsOfDirectory(at: directory,
                                                                       includingPropertiesForKeys: nil) {
                for f in files { try? FileManager.default.removeItem(at: f) }
            }
            save()
        }
    }


    func setLimit(_ limit: Int) {
        queue.async { self.enforceLimit(keeping: "") }
    }






    func playbackItem(song: Song, source: StreamSource, container: String, headHash: String?,
                      resolver: @escaping (Set<String>) async -> StreamSource?)
        -> (item: AVPlayerItem, session: CacheSession)? {
        guard PlaybackCacheRules.enabled, SettingsStore.shared.playbackCacheLimit > 0,
              source.totalBytes > 0 else { return nil }
        var made: (item: AVPlayerItem, session: CacheSession)?
        queue.sync {


            sessions[song.id]?.cancel()
            let session = CacheSession(song: song, source: source, container: container,
                                       expectedHeadHash: headHash,
                                       resolver: resolver, store: self)
            sessions[song.id] = session
            guard let url = URL(string: "jzcache://song/\(session.token)") else { return }
            let asset = AVURLAsset(url: url)
            asset.resourceLoader.setDelegate(session, queue: session.queue)
            let item = AVPlayerItem(asset: asset)
            made = (item: item, session: session)
            session.start()
        }
        return made
    }


    func prefetch(song: Song, source: StreamSource) {
        guard PlaybackCacheRules.enabled, SettingsStore.shared.playbackCacheLimit > 0,
              source.totalBytes > 0 else { return }
        queue.async {
            if let existing = self.sessions[song.id], !existing.finished { return }
            if self.entries[song.id]?.completed == true { return }

            let name = PlaybackCacheRules.fileBase(songID: song.id)
            for suffix in [".part", ".part.json"] {
                try? FileManager.default.removeItem(
                    at: self.directory.appendingPathComponent(name + suffix))
            }
            let session = CacheSession(song: song, source: source, container: source.format,
                                       expectedHeadHash: nil,
                                       resolver: { _ in nil }, store: self)
            self.sessions[song.id] = session
            session.start()
        }
    }

    func cancel(songID: String) {
        queue.async {
            self.sessions[songID]?.cancel()
            self.sessions[songID] = nil
        }
    }



    fileprivate func finished(song: Song, source: StreamSource, container: String,
                              file: URL, bytes: Int64) {
        queue.async {
            let name = file.lastPathComponent


            self.removeOtherFiles(songID: song.id, keeping: name)
            let measured = Self.measure(file: file, fallbackContainer: container, totalBytes: bytes)
            let entry = Entry(songID: song.id, fileName: name, totalBytes: bytes,
                              container: container,
                              contentType: PlaybackCacheRules.contentType(container: container,
                                                                          format: source.format),
                              completed: true, savedAt: Date(), lastPlayedAt: Date(),
                              matchedName: source.matchedName,
                              matchedSinger: source.matchedSinger,
                              matchedPlatformID: source.matchedPlatformID,
                              matchedDurationSec: source.matchedDurationSec,
                              measuredDurationSec: measured)
            self.entries[song.id] = entry
            self.sessions[song.id]?.finished = true
            self.save()
            self.enforceLimit(keeping: song.id)
            Task { @MainActor in
                PlaybackTrace.shared.log("缓存完成",
                                         "\(song.name) ← \(source.matchedName ?? "?") "
                                         + "文件 \(measured.map { "\(Int($0))s" } ?? "长度解不出")")
            }
        }
    }


    private static func measure(file: URL, fallbackContainer: String, totalBytes: Int64) -> Double? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        let head = (try? handle.read(upToCount: 262_144)) ?? Data()
        guard !head.isEmpty else { return nil }
        let sniffed = StreamVerifier.sniffHead([UInt8](head.prefix(16)))
        let container = sniffed == "unknown" ? fallbackContainer : sniffed
        return MediaIndexRules.duration(head: head, container: container, totalBytes: totalBytes)
    }





    func discard(songID: String) {
        queue.sync {
            self.sessions[songID]?.cancel()
            self.sessions[songID] = nil
            if let e = self.entries.removeValue(forKey: songID) {
                try? FileManager.default.removeItem(
                    at: self.directory.appendingPathComponent(e.fileName))
            }
            self.removeOtherFiles(songID: songID, keeping: "")
            self.save()
        }
    }


    private func removeOtherFiles(songID: String, keeping: String) {
        let base = PlaybackCacheRules.fileBase(songID: songID)
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil) else { return }
        for f in files {
            let n = f.lastPathComponent
            guard n.hasPrefix(base + "."), n != keeping else { continue }
            try? FileManager.default.removeItem(at: f)
        }
    }

    private func enforceLimit(keeping: String) {
        let limit = PlaybackCacheRules.clampLimit(SettingsStore.shared.playbackCacheLimit)
        guard limit > 0 else { return }

        let ordered = entries.values
            .filter { $0.completed }
            .sorted { $0.savedAt < $1.savedAt }
            .map { (id: $0.songID, cachedAt: $0.savedAt) }
        let victims = PlaybackCacheRules.victims(orderedByCachedAt: ordered,
                                                 limit: limit, keeping: keeping)
        for id in victims {
            guard let e = entries.removeValue(forKey: id) else { continue }
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(e.fileName))
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(e.fileName + ".json"))
        }
        if !victims.isEmpty { save() }
    }



    private var indexURL: URL { directory.appendingPathComponent("index.json") }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let list = try? JSONDecoder().decode([Entry].self, from: data) else { return }







        var kept: [String: Entry] = [:]
        var dropped: [Entry] = []
        for e in list {
            let playable = PlaybackCacheRules.isPlayableExtension((e.fileName as NSString).pathExtension)
            let identified = !((e.matchedName ?? "").isEmpty)
            if playable && identified {
                kept[e.songID] = e
            } else {
                dropped.append(e)
            }
        }
        for e in dropped {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(e.fileName))
            try? FileManager.default.removeItem(
                at: directory.appendingPathComponent(e.fileName + ".json"))
        }
        entries = kept
        if !dropped.isEmpty { save() }
    }

    private func save() {
        let list = Array(entries.values)
        guard let data = try? JSONEncoder().encode(list) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }
}



final class CacheSession: NSObject, AVAssetResourceLoaderDelegate, URLSessionDataDelegate,
                          @unchecked Sendable {

    let queue = DispatchQueue(label: "jz.playback.cache.session", qos: .userInitiated)
    let token = UUID().uuidString

    private let song: Song
    private var source: StreamSource
    private let container: String

    private let expectedHeadHash: String?
    private let resolver: (Set<String>) async -> StreamSource?
    private unowned let store: PlaybackCache

    private var urlSession: URLSession!
    private var task: URLSessionDataTask?
    private var handle: FileHandle?


    private var frontier: Int64 = 0
    private var totalBytes: Int64 = 0

    private var skip: Int64 = 0
    private var attempts = 0
    private var triedURLs: Set<String> = []
    private var headHash: String?
    private var pending: [Pending] = []
    private var completed = false
    var finished = false



    private var starvingSince: Date?
    private var starvingOffset: Int64 = 0

    private var partURL: URL
    private var finalURL: URL

    private struct Pending {
        let request: AVAssetResourceLoadingRequest
        let offset: Int64
        var sent: Int64
        var length: Int64
        var toEndOfResource: Bool
    }

    var contentType: String
    var contentLength: Int64 { totalBytes }

    init(song: Song, source: StreamSource, container: String, expectedHeadHash: String?,
         resolver: @escaping (Set<String>) async -> StreamSource?, store: PlaybackCache) {
        self.song = song
        self.source = source
        self.container = container
        self.expectedHeadHash = expectedHeadHash
        self.resolver = resolver
        self.store = store
        self.contentType = PlaybackCacheRules.contentType(container: container,
                                                          format: source.format)
        let base = PlaybackCacheRules.fileBase(songID: song.id)


        let ext = PlaybackCacheRules.fileExtension(container: container, format: source.format)
        self.partURL = store.directory.appendingPathComponent(base + ".part")
        self.finalURL = store.directory.appendingPathComponent(base + "." + ext)
        self.totalBytes = source.totalBytes
        super.init()
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = NetTimeouts.api
        config.timeoutIntervalForResource = 600
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        urlSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }



    func start() {
        queue.async {
            guard !self.completed else { return }
            self.openFile()
            self.request(path: self.source.url)
        }
    }

    func cancel() {
        queue.async {
            self.task?.cancel()
            self.task = nil
            self.finishStarvation()
            self.savePartMeta()
            try? self.handle?.close()
            self.handle = nil
            self.finished = true
            self.fillError("已取消")
        }
    }


    private struct PartMeta: Codable {
        let headHash: String
        let bytes: Int64
    }

    private var sidecarURL: URL { URL(fileURLWithPath: partURL.path + ".json") }

    private func openFile() {
        let attrs = try? FileManager.default.attributesOfItem(atPath: partURL.path)
        let existing = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        let stored = (try? Data(contentsOf: sidecarURL))
            .flatMap { try? JSONDecoder().decode(PartMeta.self, from: $0) }
        let resume = PlaybackCacheRules.canResume(partBytes: existing,
                                                  partHash: stored?.headHash,
                                                  newHash: expectedHeadHash,
                                                  newBytes: totalBytes)
        if existing > 0, !resume {

            trace("缓存丢弃", "\(song.name)：旧半截 \(existing)B 不是这份，从 0 重下")
            try? FileManager.default.removeItem(at: partURL)
            try? FileManager.default.removeItem(at: sidecarURL)
        }
        if !FileManager.default.fileExists(atPath: partURL.path) {
            FileManager.default.createFile(atPath: partURL.path, contents: nil)
        }
        handle = try? FileHandle(forWritingTo: partURL)
        let size = (try? FileManager.default.attributesOfItem(atPath: partURL.path))
            .flatMap { $0[.size] as? NSNumber }?.int64Value ?? 0
        frontier = resume ? size : 0
        _ = try? handle?.seekToEnd()
    }

    private func savePartMeta() {
        guard let h = headHash, frontier > 0 else { return }
        let meta = PartMeta(headHash: h, bytes: frontier)
        guard let data = try? JSONEncoder().encode(meta) else { return }
        try? data.write(to: sidecarURL, options: .atomic)
    }

    private func request(path: String) {
        if totalBytes > 0, frontier >= totalBytes {
            finishFile()
            return
        }
        guard let url = URL(string: path) else { fail(); return }
        var req = URLRequest(url: url)
        req.timeoutInterval = NetTimeouts.api
        req.setValue("bytes=\(frontier)-", forHTTPHeaderField: "Range")
        req.setValue(APIClient.mobileUA, forHTTPHeaderField: "User-Agent")
        req.setValue(StreamVerifier.referer(forHost: url.host), forHTTPHeaderField: "Referer")
        triedURLs.insert(path)
        skip = 0
        task = urlSession.dataTask(with: req)
        task?.resume()
    }



    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        queue.async {
            guard let http = response as? HTTPURLResponse else {
                completionHandler(.cancel); return
            }
            if http.statusCode == 403 || http.statusCode == 404 || http.statusCode >= 500 {
                completionHandler(.cancel)
                self.retryOrFail("HTTP \(http.statusCode)")
                return
            }
            if http.statusCode == 200, self.frontier > 0 {

                self.skip = self.frontier
            }
            if self.totalBytes <= 0 {
                if let range = http.value(forHTTPHeaderField: "Content-Range"),
                   let slash = range.lastIndex(of: "/"),
                   let n = Int64(range[range.index(after: slash)...]) {
                    self.totalBytes = n
                } else if let len = http.value(forHTTPHeaderField: "Content-Length"),
                          let n = Int64(len) {
                    self.totalBytes = n
                }
            }
            completionHandler(.allow)
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        queue.async {
            var chunk = data
            if self.skip > 0 {
                let drop = Int(min(self.skip, Int64(chunk.count)))
                chunk = chunk.subdata(in: drop..<chunk.count)
                self.skip -= Int64(drop)
                if chunk.isEmpty { return }
            }
            guard let handle = self.handle else { return }
            try? handle.write(contentsOf: chunk)
            self.frontier += Int64(chunk.count)
            if self.headHash == nil, self.frontier >= 4096 {
                self.headHash = self.hashOfHead()
                self.savePartMeta()
            }
            self.pump()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        queue.async {
            if let error {
                self.retryOrFail(error.localizedDescription)
                return
            }
            if self.totalBytes > 0, self.frontier < self.totalBytes {
                self.retryOrFail("提前结束")
                return
            }
            self.finishFile()
        }
    }



    private func hashOfHead() -> String? {
        guard let handle = try? FileHandle(forReadingFrom: partURL) else { return nil }
        defer { try? handle.close() }
        let head = (try? handle.read(upToCount: 4096)) ?? Data()
        guard !head.isEmpty else { return nil }
        return SHA256.hash(data: head).map { String(format: "%02x", Int($0)) }.joined()
    }

    private func finishFile() {
        guard !completed else { return }
        completed = true
        finished = true
        try? handle?.close()
        handle = nil
        try? FileManager.default.removeItem(at: finalURL)
        try? FileManager.default.moveItem(at: partURL, to: finalURL)
        try? FileManager.default.removeItem(at: sidecarURL)
        store.finished(song: song, source: source, container: container,
                       file: finalURL, bytes: max(frontier, totalBytes))
        pump()

        if pending.isEmpty { finishAllRequests() }
    }

    private func retryOrFail(_ reason: String) {
        trace("缓存断流", "\(song.name)：\(reason)（已下 \(frontier)/\(totalBytes)）")
        guard attempts < 3 else {
            fail()
            return
        }
        attempts += 1
        let tried = triedURLs
        Task { [weak self] in
            guard let self else { return }
            guard let next = await self.resolver(tried) else {
                self.queue.async { self.fail() }
                return
            }
            let same = await self.sameFile(as: next)
            self.queue.async {
                if same {
                    trace("缓存续拉", "\(self.song.name) ← \(next.backendName)")
                    self.source = next
                    self.request(path: next.url)
                } else {
                    trace("缓存换版本", "\(self.song.name)：不是同一份，换下一条")
                    self.retryOrFail("不是同一份文件")
                }
            }
        }
    }


    private func sameFile(as next: StreamSource) async -> Bool {
        let oldBytes = totalBytes
        let oldHash = headHash
        var newBytes = next.totalBytes
        var newHash: String?
        if let url = URL(string: next.url) {
            var req = URLRequest(url: url)
            req.timeoutInterval = NetTimeouts.standard
            req.setValue("bytes=0-4095", forHTTPHeaderField: "Range")
            req.setValue(APIClient.mobileUA, forHTTPHeaderField: "User-Agent")
            req.setValue(StreamVerifier.referer(forHost: url.host), forHTTPHeaderField: "Referer")
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               ((resp as? HTTPURLResponse)?.statusCode ?? 0) < 400, !data.isEmpty {
                newHash = SHA256.hash(data: data).map { String(format: "%02x", Int($0)) }.joined()
                if newBytes <= 0, let range = (resp as? HTTPURLResponse)?
                    .value(forHTTPHeaderField: "Content-Range"),
                   let slash = range.lastIndex(of: "/"),
                   let n = Int64(range[range.index(after: slash)...]) {
                    newBytes = n
                }
            }
        }
        return PlaybackCacheRules.sameFile(oldBytes: oldBytes, newBytes: newBytes,
                                           oldHash: oldHash, newHash: newHash)
    }

    private func fail() {

        try? handle?.close()
        handle = nil
        try? FileManager.default.removeItem(at: partURL)
        try? FileManager.default.removeItem(at: sidecarURL)
        fillError("这一首的文件取不全了（源都换过，但不是同一份）")
    }

    private func fillError(_ message: String) {
        for p in pending {
            p.request.finishLoading(with: NSError(domain: "jz.cache", code: -1,
                                                  userInfo: [NSLocalizedDescriptionKey: message]))
        }
        pending.removeAll()
        finished = true
    }

    private func finishAllRequests() {
        finishStarvation()
        for p in pending { p.request.finishLoading() }
        pending.removeAll()
    }



    func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest) -> Bool {
        queue.async { self.attach(loadingRequest) }
        return true
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        didCancel loadingRequest: AVAssetResourceLoadingRequest) {
        queue.async {
            self.pending.removeAll { $0.request === loadingRequest }
        }
    }

    private func attach(_ request: AVAssetResourceLoadingRequest) {
        if let info = request.contentInformationRequest {
            info.contentType = contentType
            if totalBytes > 0 { info.contentLength = totalBytes }
            info.isByteRangeAccessSupported = true
        }
        guard let data = request.dataRequest else {
            request.finishLoading()
            return
        }
        let toEnd = data.requestsAllDataToEndOfResource
        var length = Int64(data.requestedLength)
        if toEnd, totalBytes > 0 { length = max(0, totalBytes - data.requestedOffset) }
        pending.append(Pending(request: request, offset: data.requestedOffset, sent: 0,
                               length: length, toEndOfResource: toEnd))
        pump()
    }


    private func pump() {
        guard !pending.isEmpty else {
            finishStarvation()
            return
        }
        var served: Int64 = 0
        var keep: [Pending] = []
        for var p in pending {
            while p.sent < p.length || (p.toEndOfResource && !completed) {
                let want = p.length > 0 ? p.length - p.sent : 262_144
                let available = frontier - (p.offset + p.sent)
                if available <= 0 { break }
                let n = Int(min(Int64(want), available))
                if let chunk = read(offset: p.offset + p.sent, length: n) {
                    p.request.dataRequest?.respond(with: chunk)
                    p.sent += Int64(chunk.count)
                    served += Int64(chunk.count)
                } else {
                    break
                }
                if p.length > 0, p.sent >= p.length { break }
                if p.toEndOfResource, completed, p.sent >= totalBytes - p.offset { break }
            }
            let done = p.length > 0 ? p.sent >= p.length
                : (completed && p.sent >= max(0, totalBytes - p.offset))
            if done {
                p.request.finishLoading()
            } else {
                keep.append(p)
            }
        }
        pending = keep


        if served > 0 || pending.isEmpty {
            finishStarvation()
        } else if starvingSince == nil {
            starvingSince = Date()
            starvingOffset = pending.first?.offset ?? 0
        }
    }


    private func finishStarvation() {
        guard let began = starvingSince else { return }
        let lasted = Date().timeIntervalSince(began)
        starvingSince = nil
        guard PlaybackTraceRules.isStarvation(lasted: lasted) else { return }
        trace("饥饿", "\(song.name) 等了 \(Int(lasted * 1000))ms @\(starvingOffset)B")
    }

    private func read(offset: Int64, length: Int) -> Data? {
        let url = completed ? finalURL : partURL
        guard length > 0, let fh = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? fh.close() }
        do {
            try fh.seek(toOffset: UInt64(offset))
            return try fh.read(upToCount: length) ?? Data()
        } catch {
            return nil
        }
    }
}
