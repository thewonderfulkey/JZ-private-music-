import Foundation
import JZCore
import JZDomain

/// 最小远程图片加载器（FR-HOME-009 前置）：内存 LRU + 磁盘缓存 + 同 URL 单飞去重 + 超时/类型/大小闸。
/// 唯一图片网络实现；视图只通过 `RemoteImageLoading` 端口调用。
public actor RemoteImageLoaderLive: RemoteImageLoading {
    private let transport: any HTTPTransport
    private let diagnostics: any DiagnosticsPort
    private let fileManager: FileManager
    private let directory: URL

    private var memory: [String: Data] = [:]
    private var memoryOrder: [String] = []
    private var inFlight: [String: Task<ImageLoadResult, Never>] = [:]

    public init(transport: any HTTPTransport,
                diagnostics: any DiagnosticsPort,
                fileManager: FileManager = .default,
                directory: URL? = nil) {
        self.transport = transport
        self.diagnostics = diagnostics
        self.fileManager = fileManager
        self.directory = directory ?? Self.defaultDirectory(using: fileManager)
    }

    /// 加载并返回图片字节。
    /// - Parameters:
    ///   - urlString: 原始地址；内部先经 `ImagePolicy.upgradedURLString` 归一化，非法地址按 `.decodeFailed` 返回。
    ///   - maxPixel: 端口预留的解码边长上限；缓存键只按 URL，避免同一张图因展示尺寸不同重复下载，
    ///     解码尺寸由展示层决定。
    public func load(urlString: String, maxPixel: Int) async -> ImageLoadResult {
        guard let normalized = ImagePolicy.upgradedURLString(urlString),
              let url = URL(string: normalized) else {
            diagnostics.record("image.invalid-url", level: .warning)
            return .failed(.decodeFailed)
        }
        let key = ImagePolicy.cacheKey(for: normalized)
        if let cached = memoryHit(forKey: key) {
            return .data(cached)
        }
        if let pending = inFlight[key] {
            return await pending.value
        }
        let task = Task<ImageLoadResult, Never> { [weak self] in
            guard let self else { return .failed(.cancelled) }
            return await self.performLoad(url: url, key: key)
        }
        inFlight[key] = task
        return await task.value
    }

    // MARK: - 单次加载（单飞任务体；defer 保证失败后清 inFlight、下次可重试）

    private func performLoad(url: URL, key: String) async -> ImageLoadResult {
        defer { inFlight[key] = nil }
        if let disk = diskHit(forKey: key) {
            storeInMemory(disk, forKey: key)
            return .data(disk)
        }
        let request = HTTPRequest(
            method: .get,
            url: url,
            headers: [
                "User-Agent": ImagePolicy.requestUserAgent,
                "Accept": ImagePolicy.requestAccept,
            ]
        )
        let expiry = Deadline.after(TimeBudget.image)
        let outcome = await send(request, before: expiry)
        switch outcome {
        case .failed(let failure):
            diagnostics.record("image.load-failed:\(failure)", level: .warning)
            return .failed(failure)
        case .response(let response):
            return accept(response: response, key: key)
        }
    }

    private enum FetchOutcome: Sendable {
        case response(HTTPResponse)
        case failed(AppFailure)
    }

    /// 与 `TimeBudget.image` 赛跑：传输层按 deadline 超时/被取消都映射成 `.failed`，绝不无限挂起。
    /// 传输层需遵守 `HTTPTransport` 契约（URLSessionHTTPClient 会按 deadline 设超时并响应取消）。
    private func send(_ request: HTTPRequest, before deadline: Deadline) async -> FetchOutcome {
        let transport = self.transport
        let winner = await withTaskGroup(of: FetchOutcome?.self) { group -> FetchOutcome? in
            group.addTask {
                do {
                    let response = try await transport.send(request, before: deadline)
                    return .response(response)
                } catch let failure as AppFailure {
                    return .failed(failure)
                } catch {
                    return .failed(.unknown("image-transport"))
                }
            }
            group.addTask {
                do {
                    try await ContinuousClock().sleep(until: deadline.instant)
                } catch {
                    return nil
                }
                return .failed(.timeout)
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        return winner ?? .failed(.timeout)
    }

    private func accept(response: HTTPResponse, key: String) -> ImageLoadResult {
        guard response.isSuccess else {
            diagnostics.record("image.http-status:\(response.status)", level: .warning)
            return .failed(.httpStatus(response.status))
        }
        let data = response.body
        guard ImagePolicy.isCacheable(data) else {
            diagnostics.record("image.rejected-body:\(data.count)", level: .warning)
            return .failed(.decodeFailed)
        }
        storeInMemory(data, forKey: key)
        writeDisk(data, forKey: key)
        return .data(data)
    }

    // MARK: - 内存缓存（actor 内字典 + 顺序数组；LRU 淘汰，上限 ImagePolicy.memoryCountLimit）

    private func memoryHit(forKey key: String) -> Data? {
        guard let data = memory[key] else { return nil }
        touchMemory(key)
        return data
    }

    private func touchMemory(_ key: String) {
        if let index = memoryOrder.firstIndex(of: key) {
            memoryOrder.remove(at: index)
        }
        memoryOrder.append(key)
    }

    private func storeInMemory(_ data: Data, forKey key: String) {
        memory[key] = data
        touchMemory(key)
        let overflow = memoryOrder.count - ImagePolicy.memoryCountLimit
        guard overflow > 0 else { return }
        for stale in memoryOrder.prefix(overflow) {
            memory[stale] = nil
        }
        memoryOrder.removeFirst(overflow)
    }

    // MARK: - 磁盘缓存（<Caches>/Images/<md5>；上限 ImagePolicy.maxDiskFiles，超出尽力删最旧）

    private func diskHit(forKey key: String) -> Data? {
        let url = directory.appendingPathComponent(key)
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        if let bytes = fileSize(of: url), bytes > Int64(ImagePolicy.maxBytes) {
            diagnostics.record("image.disk-oversized:\(key)", level: .warning)
            removeDiskFile(at: url)
            return nil
        }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            diagnostics.record("image.disk-read-failed:\(key)", level: .warning)
            return nil
        }
        guard ImagePolicy.isCacheable(data) else {
            diagnostics.record("image.disk-rejected:\(key)", level: .warning)
            removeDiskFile(at: url)
            return nil
        }
        touchDiskFile(at: url)
        return data
    }

    /// 写盘失败只记诊断、不抛错（本次仍返回已校验的 data）；写成功后再做文件数淘汰。
    private func writeDisk(_ data: Data, forKey key: String) {
        do {
            try ensureDirectory()
            let target = directory.appendingPathComponent(key)
            try data.write(to: target, options: .atomic)
            evictDiskIfNeeded(keeping: key)
        } catch {
            diagnostics.record("image.disk-write-failed:\(key)", level: .warning)
        }
    }

    private func ensureDirectory() throws {
        if fileManager.fileExists(atPath: directory.path) { return }
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private func evictDiskIfNeeded(keeping key: String) {
        let files: [URL]
        do {
            files = try fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
            )
        } catch {
            diagnostics.record("image.disk-list-failed", level: .warning)
            return
        }
        let overflow = files.count - ImagePolicy.maxDiskFiles
        guard overflow > 0 else { return }
        let candidates = files
            .filter { $0.lastPathComponent != key }
            .map { (url: $0, modified: modificationDate(of: $0)) }
            .sorted { lhs, rhs in
                if lhs.modified != rhs.modified { return lhs.modified < rhs.modified }
                return lhs.url.lastPathComponent < rhs.url.lastPathComponent
            }
        for entry in candidates.prefix(overflow) {
            removeDiskFile(at: entry.url)
            diagnostics.record("image.disk-evicted:\(entry.url.lastPathComponent)", level: .info)
        }
    }

    private func touchDiskFile(at url: URL) {
        do {
            try fileManager.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        } catch {
            diagnostics.record("image.disk-touch-failed:\(url.lastPathComponent)", level: .warning)
        }
    }

    private func fileSize(of url: URL) -> Int64? {
        do {
            let values = try url.resourceValues(forKeys: [.fileSizeKey])
            return Int64(values.fileSize ?? 0)
        } catch {
            diagnostics.record("image.disk-size-failed:\(url.lastPathComponent)", level: .warning)
            return nil
        }
    }

    private func modificationDate(of url: URL) -> Date {
        do {
            let values = try url.resourceValues(forKeys: [.contentModificationDateKey])
            return values.contentModificationDate ?? .distantPast
        } catch {
            diagnostics.record("image.disk-mtime-failed:\(url.lastPathComponent)", level: .warning)
            return .distantPast
        }
    }

    private func removeDiskFile(at url: URL) {
        guard fileManager.fileExists(atPath: url.path) else { return }
        do {
            try fileManager.removeItem(at: url)
        } catch {
            diagnostics.record("image.disk-remove-failed:\(url.lastPathComponent)", level: .warning)
        }
    }

    // MARK: - 目录

    private static func defaultDirectory(using fileManager: FileManager) -> URL {
        let base = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent(DiscoverCacheLocation.imagesFolderName, isDirectory: true)
    }
}
