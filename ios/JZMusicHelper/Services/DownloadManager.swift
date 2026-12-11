import AVFoundation
import CryptoKit
import Darwin
import Foundation
import UIKit
import UserNotifications








final class DownloadActivity: ObservableObject {

    static let shared = DownloadActivity()

    @Published private(set) var activeCount: Int = 0

    private init() {}

    func update(_ count: Int) {
        if activeCount != count { activeCount = count }
    }
}













final class DownloadManager: NSObject, ObservableObject {

    static let shared = DownloadManager()


    @Published var items: [DownloadItem] = [] {
        didSet {




            if progressOnlyWrite { return }



            revision &+= 1






            invalidateCachesForChangedItems()


            DownloadActivity.shared.update(activeCount)
        }
    }

    private var progressOnlyWrite = false


    var activeCount: Int {
        items.reduce(0) { partial, item in
            switch item.status {
            case .downloading, .pending: return partial + 1
            default: return partial
            }
        }
    }


    private(set) var revision: Int = 0
    @Published var backgroundTaskCount: Int = 0






    private var localFileCache: [String: String] = [:]

    private var localCoverCache: [String: String] = [:]

    private let localCacheLock = NSLock()

    private func cachedLocalFile(_ id: String) -> String? {
        localCacheLock.lock()
        defer { localCacheLock.unlock() }
        return localFileCache[id]
    }

    private func setLocalFile(_ id: String, _ value: String) {
        localCacheLock.lock()
        defer { localCacheLock.unlock() }
        localFileCache[id] = value
    }

    private func removeLocalFile(_ id: String) {
        localCacheLock.lock()
        defer { localCacheLock.unlock() }
        localFileCache.removeValue(forKey: id)
    }

    private func cachedLocalCover(_ id: String) -> String? {
        localCacheLock.lock()
        defer { localCacheLock.unlock() }
        return localCoverCache[id]
    }

    private func setLocalCover(_ id: String, _ value: String) {
        localCacheLock.lock()
        defer { localCacheLock.unlock() }
        localCoverCache[id] = value
    }

    private func removeLocalCover(_ id: String) {
        localCacheLock.lock()
        defer { localCacheLock.unlock() }
        localCoverCache.removeValue(forKey: id)
    }



    private var cacheSignatures: [UUID: DownloadCacheSignature] = [:]


    private var itemSongIDs: Set<String> = []









    @Published private(set) var rowFacts: [String: DownloadRowFacts] = [:]
    private var rowFactsToken = UUID()
    private let factsQueue = DispatchQueue(label: "com.jz.downloads.rowfacts", qos: .userInitiated)



    private var dirIndexCache: [String: ([String], [String: [String]])] = [:]
    private var dirIndexCacheAt: [String: Date] = [:]
    private let dirIndexTTL: TimeInterval = 5


    @Published var lastImportReport: String?

    @Published var importProgress: ImportProgress?

    var importCancelled = false

    @Published var songInfoWriteProgress: SongInfoWriteProgress?

    @Published var lastSongInfoWriteReport: String?

    var songInfoWriteCancelled = false

    @Published var fileStateScanProgress: SongInfoWriteProgress?

    @Published var lastFileStateReport: String?

    @Published var lastUnresolved: [SongInfoIssue] = []

    private let backgroundID = "com.jz.musichelper.downloads"

    private var foregroundSession: URLSession!
    private var backgroundSession: URLSession!


    private let taskLock = NSLock()
    private var taskMap: [Int: UUID] = [:]
    private var taskFileNames: [Int: String] = [:]


    private struct ProgressFact {
        let progress: Double
        let received: Int64
        let total: Int64
        init(progress: Double, received: Int64, total: Int64) {
            self.progress = progress
            self.received = received
            self.total = total
        }
    }

    private static let progressFlushInterval: TimeInterval = 0.35
    private var pendingProgress: [UUID: ProgressFact] = [:]
    private var progressFlushScheduled = false
    private var lastProgressFlushAt = Date.distantPast






    private let companionLock = NSLock()
    private var companionRunning: Set<UUID> = []
    private var companionCancelled: Set<UUID> = []









    static let companionConcurrency = 4

    static let companionMaxAttempts = CompanionRetryRules.maxAttempts

    static let companionBackoff: [TimeInterval] = CompanionRetryRules.backoff


    private var fillQueue: [UUID] = []

    private var fillInFlight: Set<UUID> = []

    private(set) var companionBatchTotal = 0
    private(set) var companionBatchDone = 0


    private var recordsURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("downloads.json")
    }

    private override init() {
        super.init()
        let fgConfig = URLSessionConfiguration.default
        fgConfig.timeoutIntervalForRequest = 60
        foregroundSession = URLSession(configuration: fgConfig, delegate: self, delegateQueue: nil)

        let bgConfig = URLSessionConfiguration.background(withIdentifier: backgroundID)
        bgConfig.sessionSendsLaunchEvents = true
        bgConfig.isDiscretionary = false
        backgroundSession = URLSession(configuration: bgConfig, delegate: self, delegateQueue: nil)

        loadPersisted()





        scheduleLaunchMaintenance()
    }






    private func scheduleLaunchMaintenance() {
        Task { @MainActor [weak self] in
            await LaunchGate.shared.waitForSplash()
            guard let self else { return }
            self.migrateLegacyMusicFolderIfNeeded()
            self.resumeCompanionBackfill()
        }
    }










    private func migrateLegacyMusicFolderIfNeeded() {
        let docs = DownloadLocation.documentsDirectory()
        let legacy = docs.appendingPathComponent("Music", isDirectory: true)
        guard FileManager.default.fileExists(atPath: legacy.path) else { return }

        let music = DownloadLocation.musicDirectory()
        let lyrics = DownloadLocation.lyricsDirectory()
        let covers = DownloadLocation.coverDirectory()

        var moved: [String: String] = [:]
        if let files = try? FileManager.default.contentsOfDirectory(
            at: legacy, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            for url in files {
                let ext = url.pathExtension.lowercased()
                let destinationDir: URL
                if ext == "lrc" {
                    destinationDir = lyrics
                } else if ["jpg", "jpeg", "png", "webp"].contains(ext) {
                    destinationDir = covers
                } else {
                    destinationDir = music
                }
                let target = destinationDir.appendingPathComponent(url.lastPathComponent)
                if FileManager.default.fileExists(atPath: target.path) {
                    try? FileManager.default.removeItem(at: target)
                }
                if (try? FileManager.default.moveItem(at: url, to: target)) != nil {
                    moved[url.lastPathComponent] = target.path
                }
            }
        }


        var changed = false
        for idx in items.indices {
            guard let old = items[idx].localPath, old.hasPrefix(legacy.path) else { continue }
            let name = URL(fileURLWithPath: old).lastPathComponent
            if let newPath = moved[name] {
                items[idx].localPath = newPath
                changed = true
            }
        }
        if changed { persist() }


        let remaining = (try? FileManager.default.contentsOfDirectory(atPath: legacy.path)) ?? []
        if remaining.isEmpty {
            try? FileManager.default.removeItem(at: legacy)
        }
    }










    var rootDirectory: URL {
        DownloadLocation.currentDirectory()
    }


    var musicDirectory: URL {
        DownloadLocation.musicDirectory()
    }


    var lyricsDirectory: URL {
        DownloadLocation.lyricsDirectory()
    }


    var coverDirectory: URL {
        DownloadLocation.coverDirectory()
    }


    private func sanitizeFileName(_ s: String) -> String {
        let illegal = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        return s.components(separatedBy: illegal).joined(separator: "_")
    }



    private func register(_ task: URLSessionTask, id: UUID, fileName: String) {
        taskLock.lock()
        taskMap[task.taskIdentifier] = id
        taskFileNames[task.taskIdentifier] = fileName
        taskLock.unlock()
    }

    private func itemID(for taskIdentifier: Int) -> UUID? {
        taskLock.lock()
        defer { taskLock.unlock() }
        return taskMap[taskIdentifier]
    }

    private func fileName(for taskIdentifier: Int) -> String? {
        taskLock.lock()
        defer { taskLock.unlock() }
        return taskFileNames[taskIdentifier]
    }

    private func unregister(_ taskIdentifier: Int) {
        taskLock.lock()
        taskMap[taskIdentifier] = nil
        taskFileNames[taskIdentifier] = nil
        taskLock.unlock()
    }

    private func taskIdentifier(forItem id: UUID) -> Int? {
        taskLock.lock()
        defer { taskLock.unlock() }
        return taskMap.first(where: { $0.value == id })?.key
    }






    @discardableResult
    func download(song: Song, streamSource: StreamSource, expectedBytes: Int64 = 0,
                  useBackground: Bool = true) -> UUID {

        if let active = activeItem(for: song) { return active.id }

        let ext = Self.extensionForFormat(streamSource.format, url: streamSource.url)
        let fileName = sanitizeFileName("\(song.singer) - \(song.name) [\(song.platform.shortName)/\(streamSource.backendName)].\(ext)")
        let expected = expectedBytes > 0 ? expectedBytes : streamSource.totalBytes
        var item = DownloadItem(song: song,
                                streamURL: streamSource.url,
                                backendName: streamSource.backendName,
                                quality: streamSource.quality,
                                fileName: fileName,
                                status: .pending,
                                totalBytes: max(expected, 0),
                                expectedBytes: expected > 0 ? expected : nil,
                                matchedName: streamSource.matchedName,
                                matchedSinger: streamSource.matchedSinger,
                                matchedPlatformID: streamSource.matchedPlatformID,
                                matchedDurationSec: streamSource.matchedDurationSec)
        let id = item.id
        guard let url = URL(string: streamSource.url) else {
            item.status = .failed
            item.errorMessage = "无效 URL"
            appendOrUpdate(item)
            return id
        }

        let session: URLSession = useBackground ? backgroundSession : foregroundSession
        let task = session.downloadTask(with: URLRequest.download(url))
        item.status = .downloading
        appendOrUpdate(item)
        register(task, id: id, fileName: fileName)
        task.resume()
        return id
    }




    func hasCompleted(song: Song) -> Bool {
        items.contains { $0.song.id == song.id && $0.status == .completed }
    }


    func activeItem(for song: Song) -> DownloadItem? {
        items.first {
            $0.song.id == song.id && ($0.status == .downloading || $0.status == .pending)
        }
    }







    @MainActor
    func localFileURL(for song: Song) -> URL? {
        let started = CFAbsoluteTimeGetCurrent()
        defer { PerfProbe.noteFileLookup(CFAbsoluteTimeGetCurrent() - started) }


        if let facts = rowFacts[song.id] {
            guard let path = facts.filePath else { return nil }
            let url = URL(fileURLWithPath: path)
            DownloadLocation.openScope(forFile: url)
            return url
        }


        if !itemSongIDs.isEmpty, !itemSongIDs.contains(song.id) {
            return nil
        }

        if let cached = cachedLocalFile(song.id) {
            guard !cached.isEmpty else { return nil }
            let url = URL(fileURLWithPath: cached)
            DownloadLocation.openScope(forFile: url)
            return url
        }
        guard let idx = items.firstIndex(where: { $0.song.id == song.id && $0.status == .completed }) else {
            setLocalFile(song.id, "")
            return nil
        }
        if let path = items[idx].localPath, FileManager.default.fileExists(atPath: path) {
            let url = URL(fileURLWithPath: path)

            DownloadLocation.openScope(forFile: url)
            setLocalFile(song.id, path)
            return url
        }
        guard let found = findExistingAudioFile(for: items[idx]) else {
            setLocalFile(song.id, "")
            return nil
        }
        DownloadLocation.openScope(forFile: found)
        items[idx].localPath = found.path
        setLocalFile(song.id, found.path)
        persist()
        return found
    }








    @MainActor
    func markLocalFileBroken(song: Song, reason: String) {
        removeLocalFile(song.id)
        rowFacts.removeValue(forKey: song.id)
        guard let idx = items.firstIndex(where: {
            $0.song.id == song.id && $0.status == .completed
        }) else {
            markDirectoryCacheDirty()
            return
        }
        var item = items[idx]
        item.status = .failed
        item.progress = 0
        item.errorMessage = "本地文件损坏：\(reason)"
        items[idx] = item
        persist()
        markDirectoryCacheDirty()
    }






    private func findExistingAudioFile(for item: DownloadItem) -> URL? {
        PerfProbe.noteFileFallback()
        let candidates = [DownloadLocation.musicDirectory(),
                          DownloadLocation.documentsDirectory().appendingPathComponent("Music", isDirectory: true)]
        for dir in candidates {
            let (names, index) = directorySnapshot(dir)
            guard let name = DownloadFileIndex.match(fileName: item.fileName, in: index),
                  names.contains(name) else { continue }
            let url = dir.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return nil
    }


    private func directorySnapshot(_ dir: URL) -> ([String], [String: [String]]) {
        let key = dir.path
        if let at = dirIndexCacheAt[key], Date().timeIntervalSince(at) < dirIndexTTL,
           let hit = dirIndexCache[key] {
            return hit
        }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: key)) ?? []
        let snapshot = (names, DownloadFileIndex.build(names: names))
        dirIndexCache[key] = snapshot
        dirIndexCacheAt[key] = Date()
        return snapshot
    }


    private func markDirectoryCacheDirty() {
        dirIndexCache.removeAll()
        dirIndexCacheAt.removeAll()
        scheduleRowFactsRebuild()
    }







    func localLyrics(for song: Song) -> [LyricLine]? {
        guard let audio = localFileURL(for: song) else { return nil }
        return DownloadCompanion.readLyrics(from: audio, in: [lyricsDirectory])
    }






    func persistFetchedLyrics(_ result: LyricsResult?, for song: Song) {
        guard let result, !result.lines.isEmpty else { return }
        guard let audio = localFileURL(for: song) else { return }
        let base = DownloadCompanion.baseName(for: audio)
        let url = DownloadCompanion.lyricsURL(in: lyricsDirectory, baseName: base)
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        let text = DownloadCompanion.lrcText(from: result.lines, title: song.name,
                                             artist: song.singer, durationSec: song.durationSec)
        guard !text.isEmpty else { return }
        _ = DownloadCompanion.writeSidecars(audio: audio, lyricsText: text, coverData: nil,
                                            lyricsDirectory: lyricsDirectory,
                                            coverDirectory: coverDirectory)
        CrashReporter.logMetadata(
            "lyrics-saved | \(song.name) | \(result.lines.count) 行 | \(result.source)")
        markDirectoryCacheDirty()
    }




    @MainActor
    func localCoverURL(for song: Song) -> URL? {

        if let facts = rowFacts[song.id] {
            guard let path = facts.coverPath else { return nil }
            return URL(fileURLWithPath: path)
        }
        if !itemSongIDs.isEmpty, !itemSongIDs.contains(song.id) { return nil }
        if let cached = cachedLocalCover(song.id) {
            guard !cached.isEmpty else { return nil }
            return URL(fileURLWithPath: cached)
        }
        guard let audio = localFileURL(for: song) else {
            setLocalCover(song.id, "")
            return nil
        }
        guard let path = Self.coverPath(forAudio: audio, coverDirectory: coverDirectory) else {
            setLocalCover(song.id, "")
            return nil
        }
        setLocalCover(song.id, path)
        return URL(fileURLWithPath: path)
    }



    static func coverPath(forAudio audio: URL, coverDirectory: URL) -> String? {
        let base = DownloadCompanion.baseName(for: audio)
        let candidates = [DownloadCompanion.coverURL(in: coverDirectory, baseName: base),
                          DownloadCompanion.legacyCoverURL(for: audio)]
        return candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) })?.path
    }






    var completedSongs: [Song] {
        items.filter { $0.status == .completed }.map(\.song)
    }




    private func invalidateCachesForChangedItems() {
        var next: [UUID: DownloadCacheSignature] = [:]
        next.reserveCapacity(items.count)
        var songs: Set<String> = []
        songs.reserveCapacity(items.count)
        var changed = false

        for item in items {
            songs.insert(item.song.id)
            let sig = DownloadCacheSignature(item)
            next[item.id] = sig
            if cacheSignatures[item.id] != sig {
                removeLocalFile(item.song.id)
                removeLocalCover(item.song.id)
                changed = true
            }
        }

        for (id, old) in cacheSignatures where next[id] == nil {
            if !songs.contains(old.songID) {
                removeLocalFile(old.songID)
                removeLocalCover(old.songID)
            }
            changed = true
        }

        cacheSignatures = next
        itemSongIDs = songs
        if changed { scheduleRowFactsRebuild() }
    }



    private func scheduleRowFactsRebuild() {
        let token = UUID()
        rowFactsToken = token
        let snapshot = items
        let music = musicDirectory
        let legacy = DownloadLocation.documentsDirectory().appendingPathComponent("Music", isDirectory: true)
        let covers = coverDirectory

        factsQueue.async { [weak self] in
            guard let self else { return }
            let musicIndex = DownloadFileIndex.build(
                names: (try? FileManager.default.contentsOfDirectory(atPath: music.path)) ?? [])
            let legacyIndex = DownloadFileIndex.build(
                names: (try? FileManager.default.contentsOfDirectory(atPath: legacy.path)) ?? [])

            var table: [String: DownloadRowFacts] = [:]
            table.reserveCapacity(snapshot.count)
            var repairs: [UUID: String] = [:]

            for item in snapshot {
                guard item.status == .completed else {
                    table[item.song.id] = DownloadRowFacts(filePath: nil, coverPath: nil)
                    continue
                }
                var filePath: String?
                if let p = item.localPath, FileManager.default.fileExists(atPath: p) {
                    filePath = p
                } else if let name = DownloadFileIndex.match(fileName: item.fileName, in: musicIndex) {
                    let candidate = music.appendingPathComponent(name).path
                    if FileManager.default.fileExists(atPath: candidate) { filePath = candidate }
                }
                if filePath == nil,
                   let name = DownloadFileIndex.match(fileName: item.fileName, in: legacyIndex) {
                    let candidate = legacy.appendingPathComponent(name).path
                    if FileManager.default.fileExists(atPath: candidate) { filePath = candidate }
                }

                if let path = filePath, path != item.localPath { repairs[item.id] = path }

                var coverPath: String?
                if let path = filePath {
                    coverPath = Self.coverPath(forAudio: URL(fileURLWithPath: path), coverDirectory: covers)
                }
                table[item.song.id] = DownloadRowFacts(filePath: filePath, coverPath: coverPath)
            }

            DispatchQueue.main.async {
                guard self.rowFactsToken == token else { return }
                self.rowFacts = table
                if !repairs.isEmpty { self.applyFactsRepairs(repairs) }
            }
        }
    }


    private func applyFactsRepairs(_ repairs: [UUID: String]) {
        var changed = false
        for idx in items.indices {
            guard let newPath = repairs[items[idx].id], items[idx].localPath != newPath else { continue }
            items[idx].localPath = newPath
            changed = true
        }
        if changed { persist() }
    }


    func cancel(itemID: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == itemID }) else { return }
        var item = items[idx]
        if let tid = taskIdentifier(forItem: itemID) {
            foregroundSession.getAllTasks { tasks in
                tasks.first(where: { $0.taskIdentifier == tid })?.cancel()
            }
            backgroundSession.getAllTasks { tasks in
                tasks.first(where: { $0.taskIdentifier == tid })?.cancel()
            }
        }
        item.status = .cancelled
        appendOrUpdate(item)
        persist()
    }


    func remove(itemID: UUID, deleteFile: Bool = true) {
        guard let idx = items.firstIndex(where: { $0.id == itemID }) else { return }
        let item = items[idx]

        if deleteFile {
            deleteFiles(of: item)
        } else {

            cancelCompanion(itemID)
        }
        items.remove(at: idx)

        markDirectoryCacheDirty()

        flushPersist()
    }


    func retry(itemID: UUID, useBackground: Bool = true) {
        guard let idx = items.firstIndex(where: { $0.id == itemID }) else { return }
        let item = items[idx]
        var newItem = DownloadItem(id: itemID, song: item.song, streamURL: item.streamURL,
                                   backendName: item.backendName, quality: item.quality,
                                   fileName: item.fileName, status: .pending,
                                   totalBytes: item.expectedBytes ?? item.totalBytes,
                                   expectedBytes: item.expectedBytes)
        guard let url = URL(string: item.streamURL) else {
            newItem.status = .failed
            newItem.errorMessage = "无效 URL"
            appendOrUpdate(newItem)
            return
        }
        let session: URLSession = useBackground ? backgroundSession : foregroundSession
        let task = session.downloadTask(with: URLRequest.download(url))
        newItem.status = .downloading
        appendOrUpdate(newItem)
        register(task, id: itemID, fileName: item.fileName)
        task.resume()
    }




    struct CompanionFillResult {

        var song: Song?
        var lyricsOK = false
        var coverOK = false
        var embedded = false
        var note: String?

        var suggestion: Song?
        var verdict: MatchVerdict = .reject

        var reason: String?

        var retryable = false

        var startedWith = ""
    }





    func startCompanionFill(itemID: UUID, song: Song, audioURL: URL) {
        enqueueCompanionFill(itemID: itemID)
    }


    func enqueueCompanionFill(itemID: UUID) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.enqueueCompanionFill(itemID: itemID) }
            return
        }
        companionLock.lock()
        let cancelled = companionCancelled.contains(itemID)
        let running = companionRunning.contains(itemID)
        companionLock.unlock()
        guard !cancelled, !running, !fillQueue.contains(itemID) else { return }
        fillQueue.append(itemID)
        pumpCompanionQueue()
    }


    private func pumpCompanionQueue() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.pumpCompanionQueue() }
            return
        }
        while fillInFlight.count < Self.companionConcurrency, !fillQueue.isEmpty {
            let id = fillQueue.removeFirst()
            guard let idx = items.firstIndex(where: { $0.id == id }),
                  items[idx].status == .completed,
                  let path = items[idx].localPath else {
                companionBatchDone += 1
                continue
            }
            let song = items[idx].song
            items[idx].companionState = .running
            items[idx].companionAttempts = (items[idx].companionAttempts ?? 0) + 1
            let attempt = items[idx].companionAttempts ?? 1
            fillInFlight.insert(id)
            companionLock.lock()
            companionRunning.insert(id)
            companionLock.unlock()
            persist()

            let audio = URL(fileURLWithPath: path)
            Task.detached(priority: .utility) { [weak self] in
                guard let self else { return }
                var result = await self.fillCompanion(itemID: id, song: song, audioURL: audio)
                result.startedWith = "\(song.name)|\(song.singer)"
                await MainActor.run {
                    self.completeCompanion(id, result: result, attempt: attempt)
                }
            }
        }

        if fillQueue.isEmpty, fillInFlight.isEmpty {
            companionBatchTotal = 0
            companionBatchDone = 0
        }
    }


    @MainActor
    private func completeCompanion(_ id: UUID, result: CompanionFillResult, attempt: Int) {
        fillInFlight.remove(id)
        companionLock.lock()
        companionRunning.remove(id)
        companionLock.unlock()
        companionBatchDone += 1

        guard let idx = items.firstIndex(where: { $0.id == id }) else {
            pumpCompanionQueue()
            return
        }


        if let newSong = result.song, !Self.sameMetadata(newSong, items[idx].song) {
            MetadataWriter.apply(newSong)
        }

        items[idx].companionsNote = result.note ?? items[idx].companionsNote
        items[idx].companionReason = result.reason
        items[idx].matchSuggest = result.suggestion
        if result.verdict == .confirm {
            items[idx].companionState = .confirm
        } else if result.retryable, attempt < Self.companionMaxAttempts {
            let backoff = Self.companionBackoff[min(attempt - 1, Self.companionBackoff.count - 1)]
            items[idx].companionState = .failed
            items[idx].companionNextAt = Date().addingTimeInterval(backoff)
            scheduleCompanionRetry(id: id, after: backoff)
        } else {
            items[idx].companionState = .done


            items[idx].companionNextAt = result.retryable
                ? Date().addingTimeInterval(CompanionRetryRules.cooldownAfterGivingUp)
                : nil
            if result.retryable {

                CrashReporter.logMetadata(
                    "companion | \(items[idx].song.name) | 重试 \(attempt) 次仍没词 · \(result.reason ?? "无原因")")
            }
        }
        persist()
        if result.coverOK {
            markDirectoryCacheDirty()





            _ = MetadataWriter.coverLanded(items[idx].song)
        }


        let now = "\(items[idx].song.name)|\(items[idx].song.singer)"
        if !result.startedWith.isEmpty, now != result.startedWith {
            enqueueCompanionFill(itemID: id)
        }
        pumpCompanionQueue()
    }

    private func scheduleCompanionRetry(id: UUID, after seconds: TimeInterval) {
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(0.2, seconds) * 1_000_000_000))
            await MainActor.run { self?.enqueueCompanionFill(itemID: id) }
        }
    }







    func resumeCompanionBackfill() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.resumeCompanionBackfill() }
            return
        }
        let now = Date()
        let lyricsDir = lyricsDirectory
        let pending = items.filter { item in
            guard item.status == .completed, item.localPath != nil else { return false }
            switch item.companionState {
            case .pending, .running:
                return true
            case .failed:
                guard (item.companionAttempts ?? 0) < Self.companionMaxAttempts else { return false }
                return (item.companionNextAt ?? .distantPast) <= now
            case .none:

                let audio = URL(fileURLWithPath: item.localPath ?? "")
                let base = DownloadCompanion.baseName(for: audio)
                let lrc = DownloadCompanion.lyricsURL(in: lyricsDir, baseName: base)
                return !FileManager.default.fileExists(atPath: lrc.path)
            case .done:


                guard (item.companionAttempts ?? 0) < Self.companionMaxAttempts,
                      (item.companionNextAt ?? .distantPast) <= now else { return false }
                let audio = URL(fileURLWithPath: item.localPath ?? "")
                let base = DownloadCompanion.baseName(for: audio)
                let lrc = DownloadCompanion.lyricsURL(in: lyricsDir, baseName: base)
                return !FileManager.default.fileExists(atPath: lrc.path)
            default:
                return false
            }
        }
        guard !pending.isEmpty else { return }
        CrashReporter.logMetadata("resume | \(pending.count) 首待补（断点续抓）")
        companionBatchTotal = pending.count
        companionBatchDone = 0
        for item in pending { enqueueCompanionFill(itemID: item.id) }
    }


    @discardableResult
    func backfillAllMissing() -> Int {
        let targets = items.filter { item in
            guard item.status == .completed, item.localPath != nil else { return false }
            if item.companionState != nil && item.companionState != .done { return true }
            if item.companionsNote == nil { return true }
            if item.song.meta?.matchedID == nil { return true }


            if let truth = item.fileTruth, truth.lyrics != .ok { return true }
            return false
        }
        companionBatchTotal = targets.count
        companionBatchDone = 0
        for item in targets { enqueueCompanionFill(itemID: item.id) }
        CrashReporter.logMetadata("backfill | 入队 \(targets.count) 首（并发 \(Self.companionConcurrency)）")
        return targets.count
    }


    struct CompanionGaps: Equatable {
        var noMatch = 0
        var noCover = 0
        var noLyrics = 0
        var total = 0
        var isClear: Bool { noMatch == 0 && noCover == 0 && noLyrics == 0 }
    }


    func companionGapCounts() async -> CompanionGaps {
        let snapshot: [DownloadItem] = await MainActor.run { self.items }
        let covers = coverDirectory
        let lyrics = lyricsDirectory
        return await Task.detached(priority: .utility) {
            var gaps = CompanionGaps()
            for item in snapshot where item.status == .completed {
                gaps.total += 1
                if item.song.meta?.matchedID == nil { gaps.noMatch += 1 }
                guard let path = item.localPath else {
                    gaps.noCover += 1
                    gaps.noLyrics += 1
                    continue
                }
                let audio = URL(fileURLWithPath: path)
                if Self.coverPath(forAudio: audio, coverDirectory: covers) == nil { gaps.noCover += 1 }
                let base = DownloadCompanion.baseName(for: audio)
                let lrc = DownloadCompanion.lyricsURL(in: lyrics, baseName: base)
                if !FileManager.default.fileExists(atPath: lrc.path) { gaps.noLyrics += 1 }
            }
            return gaps
        }.value
    }


    func fillCompanionsAfterMatch(song: Song, preferCoverURL: String?) async {
        await MainActor.run {
            guard let item = self.items.first(where: { $0.song.id == song.id }) else { return }
            self.enqueueCompanionFill(itemID: item.id)
        }
    }






    private func fillLyricsOnly(song: Song, audioURL: URL,
                                result: CompanionFillResult) async -> CompanionFillResult {
        var out = result
        let fetched = await LyricsService.shared.fetch(song)
        let lines = fetched?.lines ?? []
        let text = lines.isEmpty ? nil : DownloadCompanion.lrcText(
            from: lines, title: song.name, artist: song.singer, durationSec: song.durationSec)
        out.lyricsOK = !(text ?? "").isEmpty
        if !out.lyricsOK {
            out.reason = await LyricsService.shared.failureReason()
            out.retryable = true
        }
        if let text {
            _ = DownloadCompanion.writeSidecars(audio: audioURL, lyricsText: text, coverData: nil,
                                                lyricsDirectory: lyricsDirectory,
                                                coverDirectory: coverDirectory)
            if AudioTagEmbedder.canWriteTags(fileURL: audioURL) {



                if var fields = await AudioTagEmbedder.readFields(fileURL: audioURL) {
                    fields.lyrics = text
                    _ = await AudioTagEmbedder.writeTags(fileURL: audioURL, fields: fields)
                }
            }
            markDirectoryCacheDirty()
        }
        out.verdict = .reject
        out.note = out.lyricsOK ? "已补歌词（其余信息未改）" : "信息已内置，词源没取到"
        CrashReporter.logMetadata(
            "lyrics-only | \(song.name) | "
            + (out.lyricsOK ? "\(lines.count) 行" : "无 · \(out.reason ?? "未知原因")"))
        return out
    }


    func setMatchSuggestion(_ suggestion: Song, for song: Song) async {
        await MainActor.run {
            guard let idx = self.items.firstIndex(where: { $0.song.id == song.id }) else { return }
            self.items[idx].matchSuggest = suggestion
            self.items[idx].companionState = .confirm
            self.persist()
        }
    }


    private func fillCompanion(itemID: UUID, song: Song, audioURL: URL) async -> CompanionFillResult {
        var result = CompanionFillResult(song: song)
        guard await isCompletedDownload(itemID) else { return result }









        if let fields = await AudioTagEmbedder.readFields(fileURL: audioURL),
           DownloadCompanion.LocalTagRules.isSelfContained(fields: fields) {
            if DownloadCompanion.LocalTagRules.isFullySelfContained(fields: fields) {
                result.note = "已内置（未联网）"
                result.verdict = .reject
                CrashReporter.logMetadata("file-first | \(song.name) | 文件里已自带完整信息，跳过联网")
                return result
            }
            return await fillLyricsOnly(song: song, audioURL: audioURL, result: result)
        }


        var working = song
        if song.meta?.matchedID == nil, !song.name.isEmpty {
            let outcome = await MetadataIQ.match(song)
            result.verdict = outcome.verdict
            switch outcome.verdict {
            case .auto:
                if let best = outcome.best {
                    working = MetadataMatcher.merge(into: song, matched: best)
                    result.song = working
                }
            case .confirm:
                if let best = outcome.best {
                    result.suggestion = song.with(name: best.name, singer: best.singer,
                                                  album: best.album, picURL: best.picURL)
                }
            case .reject:
                break
            }
            CrashReporter.logMetadata(
                "match | \(song.platformID) | \(outcome.query) | 候选\(outcome.candidateCount) "
                + "| \(outcome.verdict.rawValue) | \(outcome.detail)"
                + (outcome.swapped ? " | A/B对调" : ""))
        }
        if isCompanionCancelled(itemID) { return result }


        var lines: [LyricLine] = []
        if let lyrics = await LyricsService.shared.fetch(working) { lines = lyrics.lines }
        let lyricsText = lines.isEmpty ? nil : DownloadCompanion.lrcText(
            from: lines, title: working.name, artist: working.singer,
            durationSec: working.durationSec)
        result.lyricsOK = !(lyricsText ?? "").isEmpty
        if !result.lyricsOK {
            result.reason = await LyricsService.shared.failureReason()
            result.retryable = true
        }


        CrashReporter.logMetadata(
            "lyrics | \(working.name) | "
            + (result.lyricsOK ? "\(lines.count) 行" : "无 · \(result.reason ?? "未知原因")"))
        if isCompanionCancelled(itemID) { return result }


        var coverURL = working.picURL
        if coverURL == nil || coverURL!.isEmpty {
            coverURL = await CoverResolver.shared.coverURLIgnoringOriginal(for: working)
        }
        var cover: CoverPayload?
        if let raw = coverURL, !raw.isEmpty {
            cover = await fetchCoverData(urlString: raw)
        }
        if cover == nil, coverURL != nil {

            await CoverResolver.shared.markDead(coverURL!, for: working)
        }
        result.coverOK = !(cover?.data.isEmpty ?? true)

        let coverData: Data? = cover.map {
            CoverImageCache.compressedCoverData($0.data, maxPixel: 600)
        }

        guard await isCompletedDownload(itemID) else { return result }


        var sidecars = DownloadCompanion.writeSidecars(audio: audioURL,
                                                       lyricsText: lyricsText,
                                                       coverData: coverData,
                                                       lyricsDirectory: lyricsDirectory,
                                                       coverDirectory: coverDirectory)








        var embedded = false
        if lyricsText != nil || cover != nil,
           AudioTagEmbedder.canWriteTags(fileURL: audioURL) {
            var fields = DownloadCompanion.ID3Tags.Fields()
            fields.title = working.name
            fields.artist = working.singer
            fields.album = working.album
            fields.durationMs = Int((working.duration * 1000).rounded())
            fields.cover = coverData
            fields.coverMime = cover?.mime ?? "image/jpeg"
            fields.lyrics = lyricsText
            let outcome = await AudioTagEmbedder.writeTags(fileURL: audioURL, fields: fields)
            switch outcome {
            case .replaced, .added, .already:
                embedded = true
            case .unsupported:
                embedded = false
            case .failed:

                switch audioURL.pathExtension.lowercased() {
                case "m4a", "mp4":
                    embedded = await AudioTagEmbedder.embedM4A(
                        fileURL: audioURL, title: working.name, artist: working.singer,
                        album: working.album, coverData: coverData, lyrics: lyricsText ?? "")
                case "mp3":
                    embedded = await AudioTagEmbedder.embedMP3(
                        fileURL: audioURL, title: working.name, artist: working.singer,
                        album: working.album, coverData: coverData,
                        coverMime: cover?.mime ?? "image/jpeg", lyrics: lyricsText ?? "")
                default:
                    embedded = false
                }
            }
        }
        sidecars.embedded = embedded
        result.embedded = embedded
        result.note = Self.companionsNote(lyricsText: lyricsText, coverData: coverData,
                                          sidecars: sidecars)
        if result.note == nil {
            result.reason = result.reason ?? (result.verdict == .reject
                                             ? "没匹配到，也没取到词/图" : "没取到词/图")
        }
        return result
    }


    private func finishCompanionBookkeeping(_ itemID: UUID) {
        companionLock.lock()
        companionRunning.remove(itemID)
        companionCancelled.remove(itemID)
        companionLock.unlock()
    }

    private func isCompanionCancelled(_ itemID: UUID) -> Bool {
        companionLock.lock()
        defer { companionLock.unlock() }
        return companionCancelled.contains(itemID)
    }



    private func cancelCompanion(_ itemID: UUID) {
        companionLock.lock()
        if companionRunning.contains(itemID) { companionCancelled.insert(itemID) }
        companionLock.unlock()
    }



    private func isCompletedDownload(_ itemID: UUID) async -> Bool {
        await MainActor.run {
            self.items.contains { $0.id == itemID && $0.status == .completed }
        }
    }


    private struct CoverPayload {
        let data: Data
        let mime: String
    }



    private func fetchCoverData(urlString: String, timeout: TimeInterval = NetTimeouts.api) async -> CoverPayload? {
        let raw = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, let url = URL(string: raw) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout

        request.setValue(APIClient.mobileUA, forHTTPHeaderField: "User-Agent")
        request.setValue("https://music.qq.com/", forHTTPHeaderField: "Referer")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return nil
            }
            guard !data.isEmpty else { return nil }
            return CoverPayload(data: data, mime: Self.imageMimeType(data, response: response))
        } catch {
            return nil
        }
    }



    private static func imageMimeType(_ data: Data, response: URLResponse?) -> String {
        if let mime = response?.mimeType?.lowercased(), mime.hasPrefix("image/") { return mime }
        if data.starts(with: [0xFF, 0xD8, 0xFF]) { return "image/jpeg" }
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "image/png" }
        if data.starts(with: [0x47, 0x49, 0x46, 0x38]) { return "image/gif" }
        if data.count >= 12, data.starts(with: [0x52, 0x49, 0x46, 0x46]),
           Array(data[8..<12]) == Array("WEBP".utf8) { return "image/webp" }
        return "image/jpeg"
    }


    private static func companionsNote(lyricsText: String?, coverData: Data?,
                                       sidecars: DownloadCompanion.Sidecars) -> String? {
        let hasLyrics = !(lyricsText ?? "").isEmpty
        let hasCover = !(coverData ?? Data()).isEmpty
        guard hasLyrics || hasCover else { return nil }
        if sidecars.embedded {
            if hasLyrics && hasCover { return "已内嵌歌词+封面" }
            return hasLyrics ? "已内嵌歌词" : "已内嵌封面"
        }
        let savedLyrics = sidecars.lyricsURL != nil
        let savedCover = sidecars.coverURL != nil
        guard savedLyrics || savedCover else { return nil }
        if savedLyrics && savedCover { return "歌词封面已存旁车" }
        return savedLyrics ? "歌词已存旁车" : "封面已存旁车"
    }








    private func loadPersisted() {
        guard let data = try? Data(contentsOf: recordsURL) else { return }
        Task.detached(priority: .userInitiated) { [weak self] in
            guard let saved = try? JSONDecoder().decode([DownloadItem].self, from: data) else { return }
            await MainActor.run {

                guard let self, self.items.isEmpty else { return }
                self.items = saved
            }
        }
    }





    private let persistQueue = DispatchQueue(label: "com.jz.downloads.persist", qos: .utility)
    private var lastPersistAt = Date.distantPast
    private var persistScheduled = false

    private func persist() {

        let now = Date()
        let since = now.timeIntervalSince(lastPersistAt)
        if since < 0.6 || persistScheduled {
            guard !persistScheduled else { return }
            persistScheduled = true
            let wait = max(0.05, 0.6 - since)
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
                guard let self else { return }
                self.persistScheduled = false
                self.lastPersistAt = Date()
                self.writeRecords()
            }
            return
        }
        lastPersistAt = now
        writeRecords()
    }


    func flushPersist() {
        persistScheduled = false
        lastPersistAt = Date()
        writeRecords()
    }

    private func writeRecords() {
        let snapshot = items
        let url = recordsURL
        persistQueue.async {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }



    func applySongMetadata(_ song: Song) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.applySongMetadata(song) }
            return
        }
        guard let idx = items.firstIndex(where: { $0.song.id == song.id }) else { return }
        let previous = items[idx].song
        guard !Self.sameMetadata(previous, song) else { return }
        items[idx].song = song


        items[idx].fileTruth = nil



        if song.coverRevision != previous.coverRevision, let path = items[idx].localPath {
            let audio = URL(fileURLWithPath: path)
            if let coverPath = Self.coverPath(forAudio: audio, coverDirectory: coverDirectory) {
                CoverImageCache.shared.invalidate(url: URL(fileURLWithPath: coverPath))
            }
        }

        markDirectoryCacheDirty()
        persist()
    }


    static func sameMetadata(_ a: Song, _ b: Song) -> Bool {
        a.name == b.name && a.singer == b.singer && a.album == b.album
            && a.picURL == b.picURL && a.meta == b.meta
    }

    private func appendOrUpdate(_ item: DownloadItem) {
        DispatchQueue.main.async {
            if let idx = self.items.firstIndex(where: { $0.id == item.id }) {
                self.items[idx] = item
            } else {
                self.items.append(item)
            }
            self.persist()
        }
    }

    private static func extensionForFormat(_ format: String, url: String) -> String {
        let f = format.lowercased()
        if f.contains("flac") { return "flac" }
        if f.contains("m4a") || f.contains("aac") || f.contains("m4b") { return "m4a" }
        if f.contains("ogg") { return "ogg" }
        if f.contains("mp3") { return "mp3" }
        if f.contains("wav") { return "wav" }
        if let path = URL(string: url)?.pathExtension, !path.isEmpty, path.count <= 5 {
            return path
        }
        return "mp3"
    }
}



private extension URLRequest {

    static func download(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.timeoutInterval = 300
        request.setValue(APIClient.mobileUA, forHTTPHeaderField: "User-Agent")
        request.setValue("https://music.qq.com/", forHTTPHeaderField: "Referer")
        return request
    }
}


extension DownloadManager: URLSessionDownloadDelegate {

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let id = itemID(for: downloadTask.taskIdentifier) else { return }
        let progress = totalBytesExpectedToWrite > 0 ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) : 0




        DispatchQueue.main.async {
            self.pendingProgress[id] = ProgressFact(progress: progress,
                                                    received: totalBytesWritten,
                                                    total: totalBytesExpectedToWrite)
            self.scheduleProgressFlush()
        }
    }


    private func scheduleProgressFlush() {
        guard !progressFlushScheduled else { return }
        let since = Date().timeIntervalSince(lastProgressFlushAt)
        let wait = max(0, Self.progressFlushInterval - since)
        progressFlushScheduled = true
        if wait <= 0 {

            DispatchQueue.main.async { [weak self] in self?.flushProgress() }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
                self?.flushProgress()
            }
        }
    }

    private func flushProgress() {
        progressFlushScheduled = false
        guard !pendingProgress.isEmpty else { return }
        let pending = pendingProgress
        pendingProgress.removeAll(keepingCapacity: true)
        lastProgressFlushAt = Date()

        var next = items
        var touched = false
        for (id, fact) in pending {
            guard let idx = next.firstIndex(where: { $0.id == id }) else { continue }

            switch next[idx].status {
            case .downloading, .pending: break
            default: continue
            }
            var item = next[idx]
            item.progress = min(fact.progress, 1.0)
            item.receivedBytes = fact.received

            if fact.total > 0 { item.totalBytes = fact.total }
            next[idx] = item
            touched = true
        }
        guard touched else { return }

        progressOnlyWrite = true
        items = next
        progressOnlyWrite = false
        persist()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let tid = downloadTask.taskIdentifier
        guard let id = itemID(for: tid) else { return }
        let plannedName = fileName(for: tid)
        unregister(tid)



        let dir = musicDirectory
        let target = dir.appendingPathComponent(plannedName ?? "download-\(id.uuidString).m4a")
        var moved = false
        var moveError: String?
        do {
            if FileManager.default.fileExists(atPath: target.path) {
                try? FileManager.default.removeItem(at: target)
            }
            try FileManager.default.moveItem(at: location, to: target)
            moved = true
        } catch {
            moveError = error.localizedDescription
        }



        var actualSize: Int64 = 0
        if moved,
           let attrs = try? FileManager.default.attributesOfItem(atPath: target.path),
           let size = attrs[.size] as? Int64 {
            actualSize = size
        }



        let prefix: [UInt8] = moved ? Self.readPrefix(of: target, count: 16) : []
        let fileFacts: LocalAudioFacts.Facts? = moved ? LocalAudioFacts.facts(url: target) : nil
        DispatchQueue.main.async {
            guard let idx = self.items.firstIndex(where: { $0.id == id }) else { return }
            let duration = self.items[idx].song.durationSec
            let verdict = moved
                ? DownloadGuard.verdict(prefix: prefix, size: actualSize, durationSec: duration)
                : nil
            self.finish(itemID: id, moved: moved, target: target,
                        actualSize: actualSize, moveError: moveError, verdict: verdict,
                        facts: fileFacts)
        }
    }





    private func finish(itemID id: UUID, moved: Bool, target: URL, actualSize: Int64,
                        moveError: String?, verdict: DownloadGuard.Verdict?,
                        facts: LocalAudioFacts.Facts? = nil) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        var item = items[idx]

        guard moved else {
            item.status = .failed
            item.progress = 0
            item.errorMessage = "文件写入失败：\(moveError ?? "未知原因")"
            items[idx] = item
            persist()
            return
        }

        item.totalBytes = actualSize
        let expected = item.expectedBytes ?? 0
        guard DownloadGuard.isComplete(actual: actualSize, expected: expected) else {
            try? FileManager.default.removeItem(at: target)
            item.localPath = nil
            item.status = .failed
            item.progress = 0
            item.errorMessage = "文件不完整（\(DownloadGuard.sizeText(actualSize)) / 预期 \(DownloadGuard.sizeText(expected))），已删除"
            items[idx] = item
            persist()
            return
        }







        let fileFacts = facts ?? LocalAudioFacts.facts(url: target)
        let integrity = DownloadIntegrityRules.check(
            facts: DownloadIntegrityRules.Facts(container: fileFacts.container,
                                                durationSec: fileFacts.durationSec,
                                                bytes: actualSize),
            displayedTitle: item.song.name,
            displayedSinger: item.song.singer,
            displayedDurationSec: item.song.durationSec,
            matchedName: item.matchedName,
            matchedSinger: item.matchedSinger,
            expectedBytes: expected,
            isLossless: item.quality == .lossless)
        switch integrity {
        case .reject(let reason):
            try? FileManager.default.removeItem(at: target)
            item.localPath = nil
            item.fileName = ""
            item.progress = 0
            item.status = .failed
            item.errorMessage = "无可靠源：\(reason)"



            if !reason.contains("不完整") {
                DownloadRejections.reject(songID: item.song.id, url: item.streamURL,
                                          totalBytes: item.totalBytes, reason: reason)
            }
            items[idx] = item
            persist()
            markDirectoryCacheDirty()
            let songName = item.song.name


            Task { @MainActor in
                PlaybackTrace.shared.log("下载拒收", "\(songName)：\(reason)")
            }
            return
        case .ok(let fileSeconds):
            item.fileDurationSec = fileSeconds
            if item.actualNote == nil, item.song.duration > 0,
               abs(fileSeconds - item.song.duration) > 0.01 {
                item.actualNote = "文件实测 \(DownloadIntegrityRules.timeText(fileSeconds))"
                    + "（曲目 \(DownloadIntegrityRules.timeText(item.song.duration))）"
            }
        }


        var finalURL = target
        if let verdict {
            if verdict.extensionName != finalURL.pathExtension.lowercased() {
                let renamed = finalURL.deletingPathExtension()
                    .appendingPathExtension(verdict.extensionName)
                if (try? FileManager.default.moveItem(at: finalURL, to: renamed)) != nil {
                    finalURL = renamed
                }
            }
            if verdict.quality != item.quality {
                item.actualNote = "实测 \(verdict.container.uppercased()) · \(verdict.kbps) kbps（\(verdict.quality.displayName)），与标注的 \(item.quality.displayName) 不一致"
                item.quality = verdict.quality
            }
        }

        item.fileName = finalURL.lastPathComponent
        item.localPath = finalURL.path
        item.status = .completed
        item.progress = 1.0
        item.finishedAt = Date()
        item.errorMessage = nil
        items[idx] = item
        persist()

        markDirectoryCacheDirty()
        notifyCompletion(item)


        startCompanionFill(itemID: id, song: item.song, audioURL: finalURL)
    }

    private static func readPrefix(of url: URL, count: Int) -> [UInt8] {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return [] }
        defer { try? handle.close() }
        let data = handle.readData(ofLength: count)
        return [UInt8](data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let id = itemID(for: task.taskIdentifier) else { return }
        if let error = error {
            unregister(task.taskIdentifier)
            DispatchQueue.main.async {
                guard let idx = self.items.firstIndex(where: { $0.id == id }) else { return }
                var item = self.items[idx]
                if item.status != .cancelled {
                    item.status = .failed
                    item.errorMessage = Self.friendlyError(error)
                }
                self.items[idx] = item
                self.persist()
            }
        }
    }


    static func friendlyError(_ error: Error) -> String {
        let ns = error as NSError
        guard ns.domain == NSURLErrorDomain else { return ns.localizedDescription }
        switch ns.code {
        case NSURLErrorNotConnectedToInternet: return "网络未连接（NSURLErrorNotConnectedToInternet）"
        case NSURLErrorTimedOut: return "下载超时，换 Wi-Fi 或稍后重试"
        case NSURLErrorNetworkConnectionLost: return "网络中断，下载没完成"
        case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost: return "连不上音源服务器"
        case NSURLErrorBadServerResponse: return "音源服务器返回错误（可能已失效或被拒绝）"
        case NSURLErrorHTTPTooManyRedirects: return "音源地址跳转异常"
        default: return "\(ns.localizedDescription)（\(ns.code)）"
        }
    }


    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        DispatchQueue.main.async {
            self.backgroundTaskCount = 0
            AppDelegate.completeBackgroundSession(for: session.configuration.identifier ?? "")
        }
    }

    private func notifyCompletion(_ item: DownloadItem) {
        guard item.status == .completed else { return }
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = "下载完成"
            content.body = "\(item.song.name) - \(item.song.singer)"
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
            let request = UNNotificationRequest(identifier: item.id.uuidString, content: content, trigger: trigger)
            UNUserNotificationCenter.current().add(request)
        }
    }
}





final class AppDelegate: NSObject, UIApplicationDelegate {


    private static var backgroundCompletionHandlers: [String: () -> Void] = [:]

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        CrashReporter.install()
        return true
    }

    func applicationDidEnterBackground(_ application: UIApplication) {

        DownloadManager.shared.flushPersist()
    }

    func applicationWillTerminate(_ application: UIApplication) {




        DownloadManager.shared.flushPersist()
        MainActor.assumeIsolated {
            NowPlayingCenter.shared.teardown()
        }
    }

    func application(_ application: UIApplication,
                     handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        AppDelegate.backgroundCompletionHandlers[identifier] = completionHandler

        _ = DownloadManager.shared
    }






    func application(_ app: UIApplication, open url: URL,
                     options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        DownloadManager.enqueueOpenIn([url])
        return true
    }


    static func completeBackgroundSession(for identifier: String) {
        backgroundCompletionHandlers[identifier]?()
        backgroundCompletionHandlers[identifier] = nil
    }
}


















enum PerfProbe {

    private static let queue = DispatchQueue(label: "com.jz.diagnostics.perf", qos: .utility)

    private static var tapAt: CFAbsoluteTime?
    private static var tapTab = ""
    private static var selectedAt: CFAbsoluteTime?
    private static var commitAt: CFAbsoluteTime?
    private static var bodyAt: CFAbsoluteTime?
    private static var firstRowAt: CFAbsoluteTime?
    private static var readyAt: CFAbsoluteTime?
    private static var readyLogged = false
    private static var bodyEvals = 0

    private static var fileLookupCount = 0
    private static var fileLookupMs = 0.0
    private static var fallbackCount = 0
    private static var artworkCount = 0

    private static var lastTick = CFAbsoluteTimeGetCurrent()
    private static var maxGapMs = 0.0
    private static var gapCount = 0
    private static var watchdog: DispatchSourceTimer?




    static func tabTapped(_ tab: String) {
        tapAt = CFAbsoluteTimeGetCurrent()
        tapTab = tab
        selectedAt = nil
        commitAt = nil
        bodyAt = nil
        firstRowAt = nil
        readyAt = nil
        readyLogged = false
        bodyEvals = 0
        fileLookupCount = 0
        fileLookupMs = 0
        fallbackCount = 0
        artworkCount = 0
        maxGapMs = 0
        gapCount = 0
        stopWatchdog()
        if tab == "downloads" { startWatchdog() }
    }



    static func tabSelected(_ tab: String) {
        guard tab == tapTab, tapAt != nil, selectedAt == nil else { return }
        selectedAt = CFAbsoluteTimeGetCurrent()
    }


    static func tabCommitted(_ tab: String) {
        guard tab == tapTab, tapAt != nil, commitAt == nil else { return }
        commitAt = CFAbsoluteTimeGetCurrent()
    }


    static func pageBody(_ page: String) {
        guard page == tapTab, tapAt != nil else { return }
        bodyEvals += 1
        if bodyAt == nil { bodyAt = CFAbsoluteTimeGetCurrent() }
    }


    static func firstRow(_ page: String) {
        guard page == tapTab, tapAt != nil, firstRowAt == nil else { return }
        firstRowAt = CFAbsoluteTimeGetCurrent()
    }


    static func pageReady(_ page: String, rows: Int) {
        guard page == tapTab, tapAt != nil, !readyLogged else { return }
        readyLogged = true
        readyAt = CFAbsoluteTimeGetCurrent()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            writeSummary(rows: rows)
        }
    }

    static func noteFileLookup(_ seconds: Double) {
        fileLookupCount += 1
        fileLookupMs += seconds * 1000
    }

    static func noteFileFallback() { fallbackCount += 1 }
    static func noteArtwork() { artworkCount += 1 }




    static func startWatchdog() {
        guard watchdog == nil else { return }
        lastTick = CFAbsoluteTimeGetCurrent()
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 0.1, repeating: 0.1, leeway: .milliseconds(10))
        timer.setEventHandler {
            let now = CFAbsoluteTimeGetCurrent()
            let gap = (now - lastTick) * 1000
            lastTick = now
            if gap > 150 {
                gapCount += 1
                maxGapMs = max(maxGapMs, gap)
            }
        }
        timer.resume()
        watchdog = timer
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
            if watchdog === timer { stopWatchdog() }
        }
    }

    static func stopWatchdog() {
        watchdog?.cancel()
        watchdog = nil
    }



    private static func writeSummary(rows: Int) {
        stopWatchdog()
        guard let start = tapAt, tapTab == "downloads" else { return }
        let selectedMs = selectedAt.map { ($0 - start) * 1000 } ?? -1
        let bodyMs = bodyAt.map { ($0 - start) * 1000 } ?? -1
        let commitMs = commitAt.map { ($0 - start) * 1000 } ?? -1
        let readyMs = readyAt.map { ($0 - start) * 1000 } ?? -1
        let rowMs = firstRowAt.map { ($0 - start) * 1000 } ?? -1
        let line = "tab=downloads"
            + " t0→选中=\(ms(selectedMs))"
            + " t0→t1=\(ms(commitMs))"
            + " t0→t2=\(ms(bodyMs))"
            + " t0→t3=\(ms(readyMs))"
            + " t0→首行=\(ms(rowMs))"
            + " rows=\(rows) evals=\(bodyEvals)"
            + " file=\(fileLookupCount)次/\(ms(fileLookupMs))ms"
            + " fallback=\(fallbackCount)次"
            + " art=\(artworkCount)次"
            + " maxGap=\(ms(maxGapMs))ms gaps>150ms=\(gapCount)"
        write(line)
    }

    private static func ms(_ v: Double) -> String {
        v < 0 ? "-" : String(format: "%.0f", v)
    }

    private static func write(_ line: String) {
        queue.async {
            let url = CrashReporter.directory().appendingPathComponent("perf.log")
            let text = "\(perfStamp()) \(line)\n"
            guard let data = text.data(using: .utf8) else { return }
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            } else {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    private static func perfStamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm:ss.SSS"
        return f.string(from: Date())
    }
}











enum CrashReporter {

    static let folderName = "诊断"

    static func directory() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent(folderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static var installed = false

    static func install() {
        guard !installed else { return }
        installed = true
        _ = directory()


        NSSetUncaughtExceptionHandler(jzUncaughtExceptionHandler)

        log("app launched · v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")")



        let errPath = directory().appendingPathComponent("stderr.log").path
        if let cPath = errPath.cString(using: .utf8) {
            freopen(cPath, "a", stderr)
        }



        for (sig, name) in [(SIGTRAP, "signal-TRAP.log"), (SIGSEGV, "signal-SEGV.log"),
                            (SIGABRT, "signal-ABRT.log"), (SIGBUS, "signal-BUS.log")] {
            let url = directory().appendingPathComponent(name)
            try? Data().write(to: url, options: .atomic)
            let fd = url.withUnsafeFileSystemRepresentation { path -> Int32 in
                guard let path else { return -1 }
                return open(path, O_WRONLY | O_APPEND)
            }
            switch sig {
            case SIGTRAP: gFDtrap = fd
            case SIGSEGV: gFDsegv = fd
            case SIGABRT: gFDabrt = fd
            case SIGBUS: gFDbus = fd
            default: break
            }
            signal(sig, jzSignalHandler)
        }
        for name in [UIApplication.didEnterBackgroundNotification,
                     UIApplication.willEnterForegroundNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                log(name == UIApplication.didEnterBackgroundNotification ? "→ background" : "→ foreground")
            }
        }
    }

    static func log(_ line: String) {
        append("\(stamp()) \(line)\n", to: "life.log")
    }



    private static let traceQueue = DispatchQueue(label: "com.jz.diagnostics.trace", qos: .utility)



    static func logImportSniff(_ name: String, head: Data, verdict: String) {
        let hex = head.map { String(format: "%02x", $0) }.joined(separator: " ")
        append("\(stamp()) \(name) | \(hex) | \(verdict)\n", to: "import-sniff.log")
    }







    static func logImport(_ line: String) {
        append("\(stamp()) \(line)\n", to: "import.log")
    }







    static func logMetadata(_ line: String) {
        append("\(stamp()) \(line)\n", to: "metadata.log")
    }


    static func trace(_ line: String) {
        let url = directory().appendingPathComponent("trace.log")
        traceQueue.async {
            let text = line + "\n"
            guard let data = text.data(using: .utf8) else { return }
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
                if let size = try? handle.offsetInFile, size > 200_000 {
                    try? FileManager.default.removeItem(at: url)
                }
            } else {
                try? data.write(to: url, options: .atomic)
            }
        }
    }




    static func stamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm:ss"
        return f.string(from: Date())
    }

    fileprivate static func append(_ text: String, to name: String) {
        guard let data = text.data(using: .utf8) else { return }
        appendData(data, to: name, in: directory(), rotateAfter: rotateLimit(for: name))
    }


    static func appendData(_ data: Data, to name: String, in dir: URL, rotateAfter limit: Int) {
        let url = dir.appendingPathComponent(name)
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: url, options: .atomic)
        }

        if let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? Int,
           size > limit {
            try? FileManager.default.removeItem(at: url)
        }
    }


    static func overwrite(_ text: String, to name: String, in dir: URL) {
        let url = dir.appendingPathComponent(name)
        guard let data = text.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            try? handle.truncate(atOffset: 0)
            _ = try? handle.seek(toOffset: 0)
            try? handle.write(contentsOf: data)


            try? handle.truncate(atOffset: UInt64(data.count))
        } else {
            try? data.write(to: url, options: .atomic)
        }
    }


    static func tailLines(_ name: String, count: Int) -> [String] {
        let url = directory().appendingPathComponent(name)
        guard let text = try? String(contentsOf: url, encoding: .utf8), !text.isEmpty else { return [] }
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        return Array(lines.suffix(max(1, count)))
    }

    fileprivate static func rotateLimit(for name: String) -> Int {
        switch name {
        case "life.log": return 200_000
        case "ui.log": return 300_000
        case "trace.log": return 200_000
        default: return 1_000_000
        }
    }


    static func residentMB() -> Double {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size
                                           / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        return Double(info.resident_size) / 1024 / 1024
    }
}












extension DownloadManager {


    struct ImportReport {
        var added = 0
        var duplicateFiles = 0
        var duplicateSongs = 0
        var unsupported: [String] = []
        var failed: [String] = []

        var failureReasons: [String] = []

        var missed = 0
        var missedReason: String?
        var addedNames: [String] = []

        var summary: String {
            var parts: [String] = []
            if added > 0 { parts.append("导入 \(added) 首") }
            if duplicateFiles > 0 { parts.append("跳过同文件 \(duplicateFiles) 个") }
            if duplicateSongs > 0 {
                parts.append("跳过重复歌曲 \(duplicateSongs) 首（已有更好的音质）")
            }
            if !unsupported.isEmpty { parts.append("不支持 \(unsupported.count) 个") }
            if !failed.isEmpty { parts.append("读取失败 \(failed.count) 个") }
            if missed > 0 { parts.append(ImportGrabRules.missedSummary(missed)) }
            return parts.isEmpty ? "没有可导入的音频文件" : parts.joined(separator: " · ")
        }

        var detail: String {
            var lines: [String] = [summary]
            if !unsupported.isEmpty {
                let extText = ImportRules.extensionSummary(unsupported)
                lines.append("不支持（\(extText)）\(unsupported.count) 个："
                             + nameList(unsupported))
                if ImportRules.hasOnlyUndecodableExtensions(unsupported) {
                    lines.append("这些格式 iOS 系统本身没有解码器（ape / wma / dsf / ogg…），导进来也是无声，所以直接跳过了。")
                } else {
                    lines.append("认不出这些文件的容器（也可能是别的 App 的加密包，例如 Light Player 的 .lexClip）。")
                }
            }
            if !failed.isEmpty {
                lines.append("读取失败 \(failed.count) 个：" + nameList(failed))
                let reasons = Set(failureReasons).filter { !$0.isEmpty }.sorted()
                if !reasons.isEmpty { lines.append("原因：" + reasons.joined(separator: "；")) }
            }
            if missed > 0, let why = missedReason, !why.isEmpty {
                lines.append("没拿到 \(missed) 个。\(why)")
            }
            return lines.joined(separator: "\n")
        }


        private func nameList(_ names: [String]) -> String {
            let head = names.prefix(6).joined(separator: "、")
            guard names.count > 6 else { return head }
            return head + " …（还有 \(names.count - 6) 个）"
        }
    }






    func importAudioFiles(_ urls: [URL]) async -> ImportReport {
        var report = ImportReport()
        await MainActor.run { self.lastImportReport = nil }
        CrashReporter.logImport("import: 开始，收到 \(urls.count) 个选中项")
        let musicDir = musicDirectory
        try? FileManager.default.createDirectory(at: musicDir, withIntermediateDirectories: true)


        let existing: [DownloadItem] = await MainActor.run { self.items }
        var taken = Set(existing.compactMap {
            $0.fileName.isEmpty ? nil : ($0.fileName as NSString).deletingPathExtension
        })
        if let onDisk = try? FileManager.default.contentsOfDirectory(
            at: musicDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            for url in onDisk { taken.insert(url.deletingPathExtension().lastPathComponent) }
        }
        var known = existing



        let staging = Self.importStagingDirectory()
        Self.resetImportStaging(staging)
        defer { Self.resetImportStaging(staging) }



        var expanded: [URL] = []
        for picked in urls {
            let scope = picked.startAccessingSecurityScopedResource()
            expanded.append(contentsOf: Self.expandImportTargets(picked))
            if scope { picked.stopAccessingSecurityScopedResource() }
        }
        let totalFiles = max(1, expanded.count)
        CrashReporter.logImport("import: 展开成 \(expanded.count) 个文件")



        struct Grabbed {
            var original: String
            var ext: String
            var staged: URL
        }
        var grabbed: [Grabbed] = []
        let grabStart = Date()
        var consecutiveMissing = 0
        var stoppedEarly = false

        for (index, src) in expanded.enumerated() {
            let cancelled: Bool = await MainActor.run { self.importCancelled }
            if cancelled { stoppedEarly = true; break }

            let elapsed = Date().timeIntervalSince(grabStart)
            if ImportGrabRules.shouldStopGrabbing(elapsed: elapsed, consecutiveMissing: consecutiveMissing) {
                stoppedEarly = true
                CrashReporter.logImport(
                    "import: 停止抢取 · 已用 \(Int(elapsed))s · 连续不存在 \(consecutiveMissing) 个 · 已抢 \(grabbed.count)/\(expanded.count)")
                break
            }

            await MainActor.run {
                self.importProgress = ImportProgress(phase: .grabbing, done: index, total: totalFiles,
                                                     name: src.lastPathComponent)
            }

            let scope = src.startAccessingSecurityScopedResource()
            defer { if scope { src.stopAccessingSecurityScopedResource() } }

            var ext = src.pathExtension.lowercased()

            if !ImportRules.isPlayable(extension: ext) {
                let head = Self.headBytes(of: src, count: 16) ?? Data()
                if let sniffed = Self.sniffAudioExtension(of: src) {
                    CrashReporter.logImportSniff(src.lastPathComponent, head: head,
                                                 verdict: "嗅探成 \(sniffed)，按该扩展名导入")
                    ext = sniffed
                } else {
                    CrashReporter.logImportSniff(src.lastPathComponent, head: head,
                                                 verdict: "不认识（判为不支持）")
                    CrashReporter.logImport("import: 不支持 · \(src.lastPathComponent)")
                    report.unsupported.append(src.lastPathComponent)
                    continue
                }
            }

            let dest = staging.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
            do {
                try FileManager.default.copyItem(at: src, to: dest)
                grabbed.append(Grabbed(original: src.lastPathComponent, ext: ext, staged: dest))
                consecutiveMissing = 0

                if Self.isPickerStagingFile(src) { try? FileManager.default.removeItem(at: src) }
            } catch {
                let ns = error as NSError
                consecutiveMissing = ImportGrabRules.isMissingFile(domain: ns.domain, code: ns.code)
                    ? consecutiveMissing + 1 : 0
                CrashReporter.logImport(
                    "import: 抢取失败 · \(src.lastPathComponent) · \(ns.domain)/\(ns.code) · \(error.localizedDescription)")
            }
        }


        let missedCount = max(0, expanded.count - grabbed.count - report.unsupported.count)
        report.missed = missedCount
        if missedCount > 0 {
            report.missedReason = ImportGrabRules.missedReason(count: missedCount, abortedEarly: stoppedEarly)
        }
        CrashReporter.logImport(
            "import: 抢完 \(grabbed.count) 个 · 不支持 \(report.unsupported.count) 个 · 没拿到 \(missedCount) 个 · 用时 \(Int(Date().timeIntervalSince(grabStart)))s")


        var done = 0

        for g in grabbed {
            let cancelled: Bool = await MainActor.run { self.importCancelled }
            if cancelled { break }

            await MainActor.run {
                self.importProgress = ImportProgress(done: done, total: totalFiles, name: g.original)
            }


            let outcome = await Self.localMetadata(of: g.staged, originalName: g.original)
            guard let meta = outcome.meta else {
                CrashReporter.logImport("import: 读取失败 · \(g.original) · \(outcome.failure)")
                report.failed.append(g.original)
                report.failureReasons.append(outcome.failure)
                done += 1
                continue
            }


            if known.contains(where: { $0.status == .completed && $0.contentHash == meta.hash }) {
                report.duplicateFiles += 1
                done += 1
                continue
            }

            let kbps: Int64 = meta.duration > 0
                ? Int64((Double(meta.bytes) * 8 / meta.duration / 1000).rounded()) : 0
            let container = (g.ext == "m4a" || g.ext == "m4b" || g.ext == "aac") ? "m4a" : g.ext
            let quality = QualityFacts.quality(container: container, kbps: kbps)



            let importedMeta = MetaProvenance(source: meta.guessed ? .filenameGuess : .tag)

            let incoming = Song.make(platform: .local,
                                     platformID: "imp_" + String(meta.hash.prefix(12)),
                                     name: meta.title, singer: meta.artist, album: meta.album,
                                     duration: meta.duration, picURL: nil, meta: importedMeta)


            if let dup = known.first(where: {
                $0.status == .completed && FavoriteRules.isSameRecording($0.song, incoming)
            }) {
                if Self.kbps(of: dup) >= kbps {
                    report.duplicateSongs += 1
                    done += 1
                    continue
                }
                await MainActor.run { self.remove(itemID: dup.id, deleteFile: true) }
                known.removeAll { $0.id == dup.id }
            }



            let wantedBase: String = {
                if !meta.artist.isEmpty && !meta.title.isEmpty {
                    return "\(meta.artist) - \(meta.title)"
                }
                if !meta.title.isEmpty { return meta.title }
                return ImportRules.parseFileName(g.original).title
            }()
            let base = ImportRules.uniqueBaseName(wantedBase, taken: taken)
            let dest = musicDir.appendingPathComponent(base).appendingPathExtension(g.ext)
            var landed = false
            do {
                try FileManager.default.moveItem(at: g.staged, to: dest)
                landed = true
            } catch {


                do {
                    try FileManager.default.copyItem(at: g.staged, to: dest)
                    try? FileManager.default.removeItem(at: g.staged)
                    landed = true
                } catch {
                    CrashReporter.logImport("import: 入库失败 · \(g.original) · \(error.localizedDescription)")
                    report.failed.append(g.original)
                    report.failureReasons.append("移入音乐文件夹失败（\(error.localizedDescription)）")
                }
            }
            guard landed else { done += 1; continue }
            taken.insert(base)




            let hasArt = !(meta.artwork?.isEmpty ?? true)
            let hasWords = !(meta.lyrics?.isEmpty ?? true)
            if hasArt || hasWords {
                let compact = hasArt
                    ? CoverImageCache.compressedCoverData(meta.artwork!, maxPixel: 600)
                    : nil
                _ = DownloadCompanion.writeSidecars(audio: dest, lyricsText: meta.lyrics,
                                                    coverData: compact,
                                                    lyricsDirectory: lyricsDirectory,
                                                    coverDirectory: coverDirectory)
            }

            let id = UUID()
            let song = Song.make(platform: .local,
                                 platformID: "imp_" + String(meta.hash.prefix(12)),
                                 name: meta.title, singer: meta.artist, album: meta.album,
                                 duration: meta.duration, picURL: nil, meta: importedMeta)


            let fileFields = await AudioTagEmbedder.readFields(fileURL: dest)
            let selfContained = DownloadCompanion.LocalTagRules.isSelfContained(fields: fileFields)
            let item = DownloadItem(id: id, song: song, streamURL: dest.absoluteString,
                                    backendName: "本地导入", quality: quality,
                                    fileName: dest.lastPathComponent, localPath: dest.path,
                                    status: .completed, progress: 1,
                                    receivedBytes: meta.bytes, totalBytes: meta.bytes,
                                    expectedBytes: meta.bytes,
                                    createdAt: Date(), finishedAt: Date(),
                                    actualNote: "导入 · \(kbps) kbps",
                                    companionsNote: selfContained
                                        ? "已内置（未联网）"
                                        : (meta.artwork != nil ? "封面已存旁车" : nil),
                                    origin: "import", contentHash: meta.hash,
                                    companionState: selfContained ? .done : .pending,
                                    companionAttempts: 0)

            CrashReporter.logMetadata(
                "import | \(g.original) | tag=\(meta.guessed ? "no" : "yes") "
                + "| \(meta.title) | \(meta.artist) | \(meta.album.isEmpty ? "-" : meta.album)")
            await MainActor.run {
                self.appendOrUpdate(item)


                if !selfContained {
                    self.startCompanionFill(itemID: id, song: song, audioURL: dest)
                }
            }
            known.append(item)
            report.added += 1
            report.addedNames.append(song.name)
            done += 1
        }

        await MainActor.run {
            self.importProgress = nil
            self.lastImportReport = report.detail

            self.markDirectoryCacheDirty()
        }
        CrashReporter.logImport("import: 结束 → \(report.summary)")
        return report
    }






    struct ImportProgress: Equatable {
        enum Phase: Equatable {
            case grabbing
            case importing
        }
        var phase: Phase = .importing
        var done: Int
        var total: Int
        var name: String
    }


    static func headBytes(of url: URL, count: Int) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: count)) ?? nil
    }


    static func sniffAudioExtension(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let head = (try? handle.read(upToCount: 16)) ?? nil, !head.isEmpty else { return nil }
        switch StreamVerifier.sniffHead([UInt8](head)) {
        case "flac": return "flac"
        case "mp3": return "mp3"
        case "m4a": return "m4a"
        case "wav": return "wav"
        default: return nil
        }
    }


    func cancelImport() { importCancelled = true }






    static func audioFilesInDocuments(limit: Int = 5000) -> [URL] {
        let root = DownloadLocation.documentsDirectory()
        let downloadedDir = DownloadLocation.musicDirectory().path
        guard let en = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        var out: [URL] = []
        var folders = 0
        while let f = en.nextObject() as? URL {
            if out.count >= limit { break }
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: f.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                folders += 1


                if ImportRules.browserHides(name: f.lastPathComponent) || f.path == downloadedDir {
                    en.skipDescendants()
                }
                continue
            }
            if ImportRules.isPlayable(extension: f.pathExtension) { out.append(f) }
        }
        CrashReporter.logImport("browser: 全容器扫描 → \(out.count) 首 / \(folders) 个文件夹")
        return out
    }







    static func importFromOpenIn(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        let names = urls.prefix(3).map(\.lastPathComponent).joined(separator: "、")
        CrashReporter.logImport("open-in: \(urls.count) 个 → \(names)")
        Task.detached(priority: .userInitiated) {
            _ = await DownloadManager.shared.importAudioFiles(urls)
        }
    }




    private static var pendingOpenIn: [URL] = []
    private static var pendingOpenInWork: DispatchWorkItem?

    static func enqueueOpenIn(_ urls: [URL]) {
        for url in urls where !pendingOpenIn.contains(where: { $0.path == url.path }) {
            pendingOpenIn.append(url)
        }
        pendingOpenInWork?.cancel()
        let work = DispatchWorkItem {
            let batch = pendingOpenIn
            pendingOpenIn = []
            importFromOpenIn(batch)
        }
        pendingOpenInWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }


    static func expandImportTargets(_ picked: URL) -> [URL] {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: picked.path, isDirectory: &isDir) else { return [] }
        if !isDir.boolValue { return [picked] }
        guard let en = FileManager.default.enumerator(
            at: picked, includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        var out: [URL] = []
        while let f = en.nextObject() as? URL {
            if out.count >= 5000 { break }
            if ImportRules.isPlayable(extension: f.pathExtension) { out.append(f) }
        }
        return out
    }


    func localDuplicate(of song: Song) -> DownloadItem? {
        items.first { $0.status == .completed && FavoriteRules.isSameRecording($0.song, song) }
    }


    @discardableResult











    func dedupeSameRecording() async -> (merged: Int, freedBytes: Int64) {
        let snapshot = await MainActor.run { self.items }
        let plan = await Task.detached(priority: .userInitiated) { () -> DuplicateSweep.Plan in
            DuplicateSweep.plan(snapshot)
        }.value
        guard !plan.isEmpty else { return (0, 0) }
        return await MainActor.run { self.applyDedupe(plan) }
    }


    private func applyDedupe(_ plan: DuplicateSweep.Plan) -> (merged: Int, freedBytes: Int64) {
        let loserIDs = Set(plan.losers)




        let survivorPaths = Set(items.filter { !loserIDs.contains($0.id) }
            .compactMap { $0.localPath }.filter { !$0.isEmpty })
        let byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })



        var handedOver: Set<UUID> = []
        var songRemap: [String: Song] = [:]
        for (loserID, winnerID) in plan.winnerOf {
            guard loserIDs.contains(loserID), let li = byID[loserID] else { continue }
            if let wi = byID[winnerID], wi.song.id != li.song.id {
                songRemap[li.song.id] = wi.song
            }
            guard let lp = li.localPath, !lp.isEmpty,
                  FileManager.default.fileExists(atPath: lp),
                  let wIdx = items.firstIndex(where: { $0.id == winnerID }) else { continue }
            let winnerHasFile = items[wIdx].localPath
                .map { FileManager.default.fileExists(atPath: $0) } ?? false
            if !winnerHasFile {
                items[wIdx].localPath = lp
                items[wIdx].fileName = li.fileName
                items[wIdx].totalBytes = li.totalBytes
                items[wIdx].quality = li.quality
                items[wIdx].fileMissing = false
                handedOver.insert(loserID)
                CrashReporter.logMetadata("dedupe | 文件接管给幸存那条 "
                                          + URL(fileURLWithPath: lp).lastPathComponent)
            }
        }
        var freed: Int64 = 0
        for item in items where loserIDs.contains(item.id) {
            if handedOver.contains(item.id) {
                cancelCompanion(item.id)
            } else if let path = item.localPath, survivorPaths.contains(path) {
                CrashReporter.logMetadata("dedupe | 保留共用文件 \(URL(fileURLWithPath: path).lastPathComponent)")
                cancelCompanion(item.id)
            } else {
                deleteFiles(of: item)
            }
            freed += item.totalBytes
        }
        items.removeAll { loserIDs.contains($0.id) }
        markDirectoryCacheDirty()
        flushPersist()


        LibraryStore.shared.remapDedupedSongs(songRemap)
        CrashReporter.logMetadata("dedupe | 合并 \(plan.merged) 组 · 删 \(plan.losers.count) 条 · "
                                  + "接管文件 \(handedOver.count) 条 · 改引用 \(songRemap.count) 条 · "
                                  + "释放 \(freed / 1_048_576) MB")
        return (plan.merged, freed)
    }



    private func deleteFiles(of item: DownloadItem) {
        cancelCompanion(item.id)
        guard let path = item.localPath, !path.isEmpty else { return }
        let audio = URL(fileURLWithPath: path)

        DownloadLocation.openScope(forFile: audio)

        DownloadCompanion.removeSidecars(audio: audio,
                                         lyricsDirectory: lyricsDirectory,
                                         coverDirectory: coverDirectory)
        try? FileManager.default.removeItem(at: audio)
    }



    static func kbps(of item: DownloadItem) -> Int64 {
        let dur = item.song.duration
        guard dur > 0, item.totalBytes > 0 else { return 0 }
        return Int64((Double(item.totalBytes) * 8 / dur / 1000).rounded())
    }


    struct LocalMeta {
        var title = ""
        var artist = ""
        var album = ""
        var duration: TimeInterval = 0
        var artwork: Data?

        var lyrics: String?
        var hash = ""
        var bytes: Int64 = 0


        var guessed = false
    }






    private static func localMetadata(of url: URL, originalName: String) async -> (meta: LocalMeta?, failure: String) {
        let bytes = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
        guard let hash = sha256Hex(of: url) else {
            return (nil, "读不到文件内容（\(fileReadFailureText(url))）")
        }

        let asset = AVURLAsset(url: url)
        var duration = (try? await asset.load(.duration))?.seconds ?? 0



        if !(duration > 0) {
            duration = coreAudioDuration(of: url)
            if duration > 0 {
                CrashReporter.logImport("import: AVURLAsset 读不出时长，Core Audio 兜底成 \(Int(duration))s · \(originalName)")
            }
        }
        let common = (try? await asset.load(.commonMetadata)) ?? []

        var title = ""
        var artist = ""
        var album = ""
        var artwork: Data?

        var lyricsText: String?

        for item in common {
            guard let key = item.commonKey else { continue }
            switch key {
            case .commonKeyTitle:
                if let v = try? await item.load(.stringValue) { title = repairMojibake(v) }
            case .commonKeyArtist:
                if let v = try? await item.load(.stringValue) { artist = repairMojibake(v) }
            case .commonKeyAlbumName:
                if let v = try? await item.load(.stringValue) { album = repairMojibake(v) }
            case .commonKeyArtwork:
                if let data = try? await item.load(.dataValue) { artwork = data }
            default:
                break
            }
        }









        if title.isEmpty || artist.isEmpty || album.isEmpty || artwork == nil {
            if let fields = await AudioTagEmbedder.readFields(fileURL: url) {
                let tagTitle = DownloadCompanion.ID3Tags.trim(fields.title)
                let tagArtist = DownloadCompanion.ID3Tags.trim(fields.artist)
                let tagAlbum = DownloadCompanion.ID3Tags.trim(fields.album)
                if title.isEmpty, !tagTitle.isEmpty { title = repairMojibake(tagTitle) }
                if artist.isEmpty, !tagArtist.isEmpty { artist = repairMojibake(tagArtist) }
                if album.isEmpty, !tagAlbum.isEmpty { album = repairMojibake(tagAlbum) }
                if artwork == nil, let cover = fields.cover, !cover.isEmpty { artwork = cover }
                if lyricsText == nil {
                    let words = DownloadCompanion.ID3Tags.trim(fields.lyrics ?? "")
                    if !words.isEmpty { lyricsText = words }
                }
            }
        }






        let parsed = ImportRules.parseFileName(originalName)
        let picked = ImportRules.pickImportedFields(tagTitle: title, tagArtist: artist,
                                                    tagAlbum: album,
                                                    fileTitle: parsed.title,
                                                    fileArtist: parsed.artist)
        title = picked.title
        artist = picked.artist
        album = picked.album
        let guessed = picked.guessed
        if title.isEmpty { title = (originalName as NSString).deletingPathExtension }
        if duration <= 0 {
            return (nil, "\(url.pathExtension.lowercased()) 读不出时长（文件损坏或加密包）")
        }

        var meta = LocalMeta()
        meta.title = title
        meta.artist = artist
        meta.album = album
        meta.duration = duration
        meta.artwork = artwork
        meta.lyrics = lyricsText
        meta.hash = hash
        meta.bytes = bytes
        meta.guessed = guessed || album.isEmpty
        return (meta, "")
    }






    static func importStagingDirectory() -> URL {
        let dir = DownloadLocation.documentsDirectory()
            .appendingPathComponent(importStagingFolderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }


    static let importStagingFolderName = "ImportStaging"


    static func resetImportStaging(_ dir: URL) {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: nil) else { return }
        for f in files { try? FileManager.default.removeItem(at: f) }
    }


    static func fileReadFailureText(_ url: URL) -> String {
        do {
            let handle = try FileHandle(forReadingFrom: url)
            try? handle.close()
            return "能打开但读不出内容"
        } catch {
            let ns = error as NSError
            return "\(ns.domain)/\(ns.code) \(error.localizedDescription)"
        }
    }






    static func isPickerStagingFile(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        let docs = DownloadLocation.documentsDirectory().standardizedFileURL.path
        if path.hasPrefix(docs + "/Inbox/") { return true }
        let tmp = NSTemporaryDirectory()
        if !tmp.isEmpty, path.hasPrefix(tmp) { return true }
        return false
    }



    private static func coreAudioDuration(of url: URL) -> TimeInterval {
        guard let file = try? AVAudioFile(forReading: url) else { return 0 }
        let rate = file.fileFormat.sampleRate
        guard rate > 0, file.length > 0 else { return 0 }
        return Double(file.length) / rate
    }


    private static func sha256Hex(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = (try? handle.read(upToCount: 1 << 20)) ?? nil
            guard let chunk, !chunk.isEmpty else { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }



    private static func repairMojibake(_ s: String) -> String {
        guard !s.isEmpty else { return s }
        let hasCJK = s.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
        if hasCJK { return s }
        guard let latin1 = s.data(using: .isoLatin1), !latin1.isEmpty else { return s }
        let gb = CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
        guard let fixed = String(data: latin1, encoding: String.Encoding(rawValue: gb)),
              fixed.unicodeScalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) })
        else { return s }
        return fixed
    }
}






















extension DownloadManager {


    struct SongInfoWriteProgress: Equatable {
        var done: Int
        var total: Int
        var name: String
    }


    struct SongInfoIssue: Identifiable, Equatable {

        let id: UUID
        var name: String

        var reason: String

        var fields: String
    }


    struct SongInfoWriteReport: Equatable {
        var total = 0
        var replaced = 0
        var added = 0
        var already = 0
        var empty = 0
        var unsupported = 0
        var failed = 0
        var cancelled = false

        var fileMissing = 0

        var issues: [SongInfoIssue] = []

        var summary: String {
            var parts: [String] = []
            if replaced > 0 { parts.append("改写 \(replaced)") }
            if added > 0 { parts.append("新增 \(added)") }
            if already > 0 { parts.append("本来一致 \(already)") }
            if empty > 0 { parts.append("没信息可写 \(empty)") }
            if unsupported > 0 { parts.append("格式不支持 \(unsupported)") }
            if failed > 0 { parts.append("失败 \(failed)") }
            let head = cancelled ? "已停止" : "歌曲信息已写回文件"
            return parts.isEmpty ? "\(head)：没有可写的" : "\(head)：\(parts.joined(separator: " · "))"
        }


        var note: String? {
            var lines: [String] = []
            if fileMissing > 0 {
                lines.append("有 \(fileMissing) 首的记录还在、本地文件已经不在了（多半是整理重复或手动删掉后留下的旧记录）"
                             + " —— 已跳过，不再算失败，也不会每次都提示。")
            }
            if empty > 0 {
                lines.append("没信息可写 \(empty) 首：既没有本地封面，也没取到在线封面（歌名/歌手仍会写入）。")
            }
            if unsupported > 0 {
                lines.append("格式不支持 \(unsupported) 首：wav / ape / ogg 这类容器没有可靠写法，只写了旁车。"
                             + "（flac / mp3 / m4a 都支持了）")
            }
            if failed > 0 {
                lines.append("失败 \(failed) 首：原文件一个字节都没动（先写临时文件、校验通过才替换）。"
                             + "逐首明细见「诊断/metadata.log」里的 `song-info |`。")
            }
            return lines.isEmpty ? nil : lines.joined(separator: "\n")
        }
    }

    private enum SongInfoWriteStep: String {
        case replaced, added, already, empty, unsupported, failed, cancelled
    }

    private struct SongInfoResult {
        var itemID: UUID
        var name: String
        var kind: SongInfoWriteStep
        var truth: SongFileTruth
        var reason: String?

        var container: String = ""

        var fileMissing: Bool = false
    }


    @discardableResult





    func writeSongInfoToFiles() -> Int {
        let all = items.filter { $0.status == .completed && $0.localPath != nil }
        let split = SongInfoWriteRules.pending(all)
        return runSongInfoWrite(targets: split.targets, skipped: split.skipped)
    }


    @discardableResult
    func retryUnresolvedSongInfo() -> Int {
        let ids = Set(lastUnresolved.map(\.id))
        guard !ids.isEmpty else {
            lastSongInfoWriteReport = "没有需要重跑的歌"
            return 0
        }
        return runSongInfoWrite(targets: items.filter { ids.contains($0.id) })
    }


    @discardableResult
    private func runSongInfoWrite(targets: [DownloadItem], skipped: Int = 0) -> Int {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in _ = self?.runSongInfoWrite(targets: targets, skipped: skipped) }
            return 0
        }
        guard !targets.isEmpty else {
            lastSongInfoWriteReport = "还没有下载或导入的歌"
            return 0
        }
        songInfoWriteCancelled = false
        lastSongInfoWriteReport = nil
        lastUnresolved = []
        songInfoWriteProgress = SongInfoWriteProgress(done: 0, total: targets.count, name: "")
        CrashReporter.logMetadata("song-info | 开始，\(targets.count) 首")

        Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            var report = SongInfoWriteReport()
            report.total = targets.count
            var done = 0
            let concurrency = 3
            var start = 0



            var collected: [(UUID, SongFileTruth, Bool)] = []
            collected.reserveCapacity(targets.count)
            var lastProgressAt = Date.distantPast
            while start < targets.count {
                if self.songInfoWriteCancelled {
                    report.cancelled = true
                    break
                }
                let end = min(start + concurrency, targets.count)
                let chunk = Array(targets[start..<end])
                await withTaskGroup(of: SongInfoResult.self) { group in
                    for item in chunk {
                        group.addTask { [weak self] in
                            guard let self else {
                                return SongInfoResult(itemID: item.id, name: item.song.name,
                                                      kind: .cancelled, truth: SongFileTruth(), reason: nil)
                            }
                            return await self.writeSongInfoStep(for: item)
                        }
                    }
                    for await result in group {
                        done += 1
                        if result.fileMissing {

                            report.fileMissing += 1
                        } else {
                            switch result.kind {
                            case .replaced: report.replaced += 1
                            case .added: report.added += 1
                            case .already: report.already += 1
                            case .empty: report.empty += 1
                            case .unsupported: report.unsupported += 1
                            case .failed: report.failed += 1
                            case .cancelled: report.cancelled = true
                            }
                        }
                        if !result.fileMissing, !result.truth.isAligned || result.kind == .failed {
                            report.issues.append(SongInfoIssue(
                                id: result.itemID,
                                name: result.name,
                                reason: result.reason ?? result.truth.problems.joined(separator: "、"),
                                fields: result.truth.compact))
                        }


                        let detail = "song-info | \(result.name) | \(result.kind.rawValue)"
                            + " | \(result.truth.compact)"
                            + (result.container.isEmpty ? "" : " | \(result.container)")
                            + (result.reason.map { " | \($0)" } ?? "")
                        CrashReporter.logMetadata(detail)

                        collected.append((result.itemID, result.truth, result.fileMissing))

                        let now = Date()
                        if done == targets.count || now.timeIntervalSince(lastProgressAt) > 0.2 {
                            lastProgressAt = now
                            let snapshot = (done: done, total: targets.count, name: result.name)
                            await MainActor.run {
                                self.songInfoWriteProgress = SongInfoWriteProgress(done: snapshot.done,
                                                                                   total: snapshot.total,
                                                                                   name: snapshot.name)
                            }
                        }
                    }
                }
                start = end
            }
            let pendingTruths = collected
            let summary = report.summary


            let folders = "目录：Music \(Self.fileCount(in: self.musicDirectory))"
                + " · Cover \(Self.fileCount(in: self.coverDirectory))"
                + " · Lyrics \(Self.fileCount(in: self.lyricsDirectory))"
            let issues = report.issues
            CrashReporter.logMetadata("song-info | 结束 → \(summary) | \(folders) | 未对齐 \(issues.count) 首")
            await MainActor.run {

                if !pendingTruths.isEmpty {
                    var byID: [UUID: SongFileTruth] = [:]
                    var missingIDs = Set<UUID>()
                    byID.reserveCapacity(pendingTruths.count)
                    for (id, truth, missing) in pendingTruths {
                        byID[id] = truth
                        if missing { missingIDs.insert(id) }
                    }
                    for idx in self.items.indices {
                        let id = self.items[idx].id
                        if let truth = byID[id] { self.items[idx].fileTruth = truth }

                        if missingIDs.contains(id) { self.items[idx].fileMissing = true }
                    }
                }
                self.songInfoWriteProgress = nil
                self.lastUnresolved = issues
                self.persist()
                var lines = [summary, folders]
                if skipped > 0 {
                    lines.insert("跳过了 \(skipped) 首上次已对齐的（不重复写）", at: 1)
                }
                if let note = report.note { lines.append(note) }
                if !issues.isEmpty {
                    lines.append("未对齐 \(issues.count) 首 —— 点「查看明细」看名单，可复制、可只重跑这些。")
                }
                self.lastSongInfoWriteReport = lines.joined(separator: "\n")
            }
        }
        return targets.count
    }


    func cancelSongInfoWrite() {
        songInfoWriteCancelled = true
    }


    func writeSongInfo(for song: Song) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.writeSongInfo(for: song) }
            return
        }
        guard let item = items.first(where: { $0.song.id == song.id }) else { return }
        Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            let result = await self.writeSongInfoStep(for: item)
            await MainActor.run {
                if let idx = self.items.firstIndex(where: { $0.id == result.itemID }) {
                    if result.fileMissing { self.items[idx].fileMissing = true }
                    self.items[idx].fileTruth = result.truth
                }
                self.persist()
            }
        }
    }







    private func writeSongInfoStep(for item: DownloadItem) async -> SongInfoResult {
        var result = SongInfoResult(itemID: item.id, name: item.song.name,
                                    kind: .failed, truth: SongFileTruth(), reason: nil)
        if songInfoWriteCancelled {
            result.kind = .cancelled
            return result
        }
        guard let path = item.localPath, !path.isEmpty else {
            result.reason = "没有本地文件"
            return result
        }
        let audio = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else {


            result.fileMissing = true
            result.kind = .unsupported
            result.truth = DownloadCompanion.FileTruth.unsupported(
                coverSidecar: nil, lyricsSidecar: nil, note: "本地文件不在了")
            result.reason = "本地文件不在了"
            return result
        }


        var cover = DownloadCompanion.readCover(from: audio, in: [coverDirectory])
        var wroteSidecar = false


        if cover == nil || cover?.isEmpty == true {
            var raw = item.song.picURL
            if raw == nil || raw?.isEmpty == true {
                raw = await CoverResolver.shared.coverURLIgnoringOriginal(for: item.song)
            }
            if let url = raw, !url.isEmpty, let payload = await fetchCoverData(urlString: url) {
                let compact = CoverImageCache.compressedCoverData(payload.data, maxPixel: 600)
                let written = DownloadCompanion.writeSidecars(audio: audio, lyricsText: nil,
                                                              coverData: compact,
                                                              lyricsDirectory: lyricsDirectory,
                                                              coverDirectory: coverDirectory)
                wroteSidecar = written.coverURL != nil
                cover = compact
            }
        }
        if wroteSidecar {
            await MainActor.run {
                self.markDirectoryCacheDirty()
                _ = MetadataWriter.coverLanded(item.song)
            }
        }

        let lyricsText = Self.sidecarLyricsText(for: audio, in: lyricsDirectory)


        let container = AudioTagEmbedder.container(of: audio)
        result.container = Self.containerNote(for: audio)
        if container == .unknown {
            result.kind = .unsupported
            result.truth = DownloadCompanion.FileTruth.unsupported(
                coverSidecar: cover, lyricsSidecar: lyricsText,
                note: "读不出文件头（文件可能不在本地，或者不是音频）")
            result.reason = "读不出文件头（文件可能不在本地）"
            result.container = Self.containerNote(for: audio)
            return result
        }
        guard container.canWriteTags else {
            let note = "实际是 \(container.displayName)，写不了标签（只能靠旁车）"
            result.kind = .unsupported
            result.truth = DownloadCompanion.FileTruth.unsupported(coverSidecar: cover,
                                                                   lyricsSidecar: lyricsText,
                                                                   note: note)
            result.reason = note
            result.container = Self.containerNote(for: audio)
            return result
        }


        var fields = DownloadCompanion.ID3Tags.Fields()
        fields.title = item.song.name
        fields.artist = item.song.singer
        fields.album = item.song.album
        fields.durationMs = Int((item.song.duration * 1000).rounded())
        fields.cover = cover
        fields.coverMime = Self.mimeType(forCover: cover ?? Data())
        fields.lyrics = lyricsText
        guard !fields.isEmpty else {
            result.kind = .empty
            result.reason = "没有可写的信息"
            return result
        }

        let outcome = await AudioTagEmbedder.writeTags(fileURL: audio, fields: fields)

        let verified = await self.fileTruth(for: item)
        result.truth = verified
        switch outcome {
        case .replaced: result.kind = .replaced
        case .added: result.kind = .added
        case .already: result.kind = .already
        case .unsupported: result.kind = .unsupported
        case .failed: result.kind = .failed
        }
        if !verified.isAligned {
            result.reason = verified.problems.joined(separator: "、")

            if result.kind == .replaced || result.kind == .added || result.kind == .already {
                result.kind = .failed
            }
        }
        return result
    }


    static func sidecarLyricsText(for audio: URL, in directory: URL) -> String? {
        let base = DownloadCompanion.baseName(for: audio)
        var candidates = [DownloadCompanion.lyricsURL(in: directory, baseName: base)]
        candidates.append(DownloadCompanion.legacyLyricsURL(for: audio))
        for url in candidates {
            guard let data = try? Data(contentsOf: url), !data.isEmpty,
                  let text = String(data: data, encoding: .utf8),
                  !DownloadCompanion.ID3Tags.trim(text).isEmpty else { continue }
            return text
        }
        return nil
    }


    static func fileCount(in directory: URL) -> Int {
        (try? FileManager.default.contentsOfDirectory(atPath: directory.path))?.count ?? 0
    }




    func readFileFields(for item: DownloadItem) async -> DownloadCompanion.ID3Tags.Fields? {
        guard let path = item.localPath, !path.isEmpty else { return nil }
        return await AudioTagEmbedder.readFields(fileURL: URL(fileURLWithPath: path))
    }


    func fileTruth(for item: DownloadItem) async -> SongFileTruth {
        let coverSidecar = item.localPath.flatMap { path -> Data? in
            guard !path.isEmpty else { return nil }
            return DownloadCompanion.readCover(from: URL(fileURLWithPath: path), in: [coverDirectory])
        }
        let lyricsSidecar = item.localPath.flatMap { path -> String? in
            guard !path.isEmpty else { return nil }
            return Self.sidecarLyricsText(for: URL(fileURLWithPath: path), in: lyricsDirectory)
        }
        guard let path = item.localPath, !path.isEmpty else {
            return DownloadCompanion.FileTruth.unsupported(coverSidecar: coverSidecar,
                                                           lyricsSidecar: lyricsSidecar,
                                                           note: "没有本地文件")
        }
        let audio = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else {
            return DownloadCompanion.FileTruth.unsupported(coverSidecar: coverSidecar,
                                                           lyricsSidecar: lyricsSidecar,
                                                           note: "本地文件不在了")
        }


        let container = AudioTagEmbedder.container(of: audio)
        guard container != .unknown else {
            return DownloadCompanion.FileTruth.unsupported(
                coverSidecar: coverSidecar, lyricsSidecar: lyricsSidecar,
                note: "读不出文件头（文件可能不在本地，或者不是音频）")
        }
        guard container.canWriteTags else {
            return DownloadCompanion.FileTruth.unsupported(
                coverSidecar: coverSidecar, lyricsSidecar: lyricsSidecar,
                note: "实际是 \(container.displayName)，写不了标签（只能靠旁车）")
        }
        let fields = await AudioTagEmbedder.readFields(fileURL: audio)
            ?? DownloadCompanion.ID3Tags.Fields()
        return DownloadCompanion.FileTruth.truth(file: fields, song: item.song,
                                                 coverSidecar: coverSidecar,
                                                 lyricsSidecar: lyricsSidecar)
    }


    static func containerNote(for audio: URL) -> String {
        let container = AudioTagEmbedder.container(of: audio)
        let ext = audio.pathExtension.lowercased()
        if container == .unknown { return "容器=认不出 ext=.\(ext)" }
        let actual = container.rawValue
        return actual == ext ? "容器=\(actual)" : "容器=\(actual) ext=.\(ext)（扩展名不符）"
    }



    @discardableResult
    func scanFileStates() -> Int {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in _ = self?.scanFileStates() }
            return 0
        }
        let targets = items.filter { $0.status == .completed && $0.localPath != nil }
        guard !targets.isEmpty else {
            lastFileStateReport = "还没有下载或导入的歌"
            return 0
        }
        lastFileStateReport = nil
        fileStateScanProgress = SongInfoWriteProgress(done: 0, total: targets.count, name: "")
        CrashReporter.logMetadata("file-state | 开始检查，\(targets.count) 首")

        Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            var counts: [SongFileState: Int] = [:]
            var fieldIssues: [String: Int] = [:]
            var results: [(UUID, SongFileTruth, Bool)] = []
            var missingCount = 0
            var issues: [SongInfoIssue] = []
            var done = 0
            var lastProgressAt = Date.distantPast
            let concurrency = 4
            var start = 0
            while start < targets.count {
                let end = min(start + concurrency, targets.count)
                let chunk = Array(targets[start..<end])
                await withTaskGroup(of: (UUID, SongFileTruth, String, Bool).self) { group in
                    for item in chunk {
                        group.addTask { [weak self] in
                            let exists = item.localPath.map { FileManager.default.fileExists(atPath: $0) } ?? false
                            guard let self else {
                                return (item.id, SongFileTruth(), item.song.name, exists)
                            }
                            return (item.id, await self.fileTruth(for: item), item.song.name, exists)
                        }
                    }
                    for await (id, truth, name, exists) in group {
                        done += 1
                        results.append((id, truth, !exists))
                        if !exists {

                            missingCount += 1
                        } else {
                            counts[truth.state, default: 0] += 1
                            for problem in truth.problems {
                                fieldIssues[problem, default: 0] += 1
                            }
                            if !truth.isAligned {
                                issues.append(SongInfoIssue(id: id, name: name,
                                                            reason: truth.problems.joined(separator: "、"),
                                                            fields: truth.compact))
                            }
                        }


                        let now = Date()
                        if done == targets.count || now.timeIntervalSince(lastProgressAt) > 0.2 {
                            lastProgressAt = now
                            let snapshot = (done: done, total: targets.count, name: name)
                            await MainActor.run {
                                self.fileStateScanProgress = SongInfoWriteProgress(done: snapshot.done,
                                                                                   total: snapshot.total,
                                                                                   name: snapshot.name)
                            }
                        }
                    }
                }
                start = end
            }

            let inSync = counts[.inSync] ?? 0
            let sidecar = counts[.sidecarOnly] ?? 0
            let missing = counts[.missing] ?? 0
            let unsupported = counts[.unsupported] ?? 0
            var summary = "对齐检查（\(targets.count) 首）：文件已对齐 \(inSync)"
                + (missingCount > 0 ? " · 文件已不在 \(missingCount)" : "")
                + " · 只在旁车 \(sidecar) · 没封面 \(missing) · 容器不支持 \(unsupported)"
            if !fieldIssues.isEmpty {
                let detail = fieldIssues.sorted { $0.value > $1.value }
                    .prefix(5)
                    .map { "\($0.key) \($0.value)" }
                    .joined(separator: " · ")
                summary += "\n问题字段：\(detail)"
            }
            let issueList = issues
            CrashReporter.logMetadata("file-state | 结束 → \(summary.replacingOccurrences(of: "\n", with: " "))")
            await MainActor.run {
                for (id, truth, missing) in results {
                    if let idx = self.items.firstIndex(where: { $0.id == id }) {
                        self.items[idx].fileTruth = truth
                        if missing { self.items[idx].fileMissing = true }
                    }
                }
                self.lastUnresolved = issueList
                self.persist()
                self.fileStateScanProgress = nil
                var lines = [summary,
                             "绿点=五个字段都对齐；灰点=只有旁车；橙点=连图都没有。",
                             "问题字段按出现次数算（一首可以有多项）。"]
                if !issueList.isEmpty {
                    lines.append("未对齐 \(issueList.count) 首 —— 点「查看明细」看名单，可复制、可只重跑这些。")
                }
                self.lastFileStateReport = lines.joined(separator: "\n")
            }
        }
        return targets.count
    }


    static func mimeType(forCover data: Data) -> String {
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "image/png" }
        if data.starts(with: [0xFF, 0xD8, 0xFF]) { return "image/jpeg" }
        if data.starts(with: [0x47, 0x49, 0x46, 0x38]) { return "image/gif" }
        if data.count >= 12, data.starts(with: [0x52, 0x49, 0x46, 0x46]),
           Array(data[8..<12]) == Array("WEBP".utf8) { return "image/webp" }
        return "image/jpeg"
    }

}



private func jzUncaughtExceptionHandler(_ ex: NSException) {
    let text = """
    ==== uncaught exception ====
    \(Date())
    \(ex.name.rawValue): \(ex.reason ?? "")
    \(ex.callStackSymbols.joined(separator: "\n"))

    """
    CrashReporter.append(text, to: "crash-\(CrashReporter.stamp()).log")
}




private let gFrames: UnsafeMutablePointer<UnsafeMutableRawPointer?>? = {
    let p = UnsafeMutablePointer<UnsafeMutableRawPointer?>.allocate(capacity: 64)
    p.initialize(repeating: nil, count: 64)
    return p
}()

private var gFDtrap: Int32 = -1
private var gFDsegv: Int32 = -1
private var gFDabrt: Int32 = -1
private var gFDbus: Int32 = -1



private func jzSignalHandler(_ sig: Int32) {
    var fd: Int32 = -1
    if sig == SIGTRAP { fd = gFDtrap }
    else if sig == SIGSEGV { fd = gFDsegv }
    else if sig == SIGABRT { fd = gFDabrt }
    else if sig == SIGBUS { fd = gFDbus }
    if fd >= 0 {
        var byte: UInt8 = 0x31
        _ = withUnsafePointer(to: &byte) { write(fd, $0, 1) }

        if let frames = gFrames {
            let n = backtrace(frames, Int32(64))
            backtrace_symbols_fd(frames, n, fd)
        }
    }
    signal(sig, SIG_DFL)
    raise(sig)
}
