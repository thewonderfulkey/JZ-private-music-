import Foundation
#if canImport(ImageIO)
import ImageIO
#endif
#if canImport(UniformTypeIdentifiers)
import UniformTypeIdentifiers
#endif
import JZCore
import JZDomain

/// 最小远程图片加载器（FR-HOME-009 前置）：内存 LRU + 磁盘缓存 + 同 URL 单飞去重 + 超时/类型/大小闸。
/// 唯一图片网络实现；视图只通过 `RemoteImageLoading` 端口调用。
///
/// M8-6 T7：
/// - **下采样**：返回/入内存的是按 `maxPixel` 用 ImageIO thumbnail 解出的 JPEG 字节（`maxPixel` 真正生效，
///   两难类 2.47MB 1024×1024 PNG 不再全尺寸进内存）；磁盘仍存**原始字节**（按 URL MD5，供不同展示尺寸复用）。
/// - **来源**：`ImagePolicy.source(for:)` 统一的 http(s) 或本地封面旁车（`Download/Cover/...`/`file://`/绝对路径）；
///   本地图直接读 Documents 相对路径，不进网络/磁盘缓存（旁车本身是文件），仍做魔数/大小/下采样检查。
/// - **并发闸**：全 App 同时最多 4 路图片抓取（旧版 `CoverFetchGate=4` 教训），失败不缓存（由封面解析器记负缓存）。
public actor RemoteImageLoaderLive: RemoteImageLoading {
    private let transport: any HTTPTransport
    private let diagnostics: any DiagnosticsPort
    private let fileManager: FileManager
    private let directory: URL
    private let documentsDirectory: URL

    private var memory: [String: Data] = [:]
    private var memoryOrder: [String] = []
    private var inFlight: [String: Task<ImageLoadResult, Never>] = [:]

    /// 全 App 图片抓取并发上限（4；旧版 2.4.197 事故后写死 4）。
    private let maxConcurrentFetches = 4
    private var activeFetches = 0
    private var fetchWaiters: [CheckedContinuation<Void, Never>] = []

    public init(transport: any HTTPTransport,
                diagnostics: any DiagnosticsPort,
                fileManager: FileManager = .default,
                directory: URL? = nil,
                documentsDirectory: URL? = nil) {
        self.transport = transport
        self.diagnostics = diagnostics
        self.fileManager = fileManager
        self.directory = directory ?? Self.defaultDirectory(using: fileManager)
        self.documentsDirectory = documentsDirectory
            ?? fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
    }

    /// 加载并返回可展示图片字节（已按 `maxPixel` 下采样）。
    /// - Parameters:
    ///   - urlString: 原始地址：http(s) URL 或本地旁车路径（`Download/Cover/...`、`file://`、绝对路径）；
    ///     内部先经 `ImagePolicy.source(for:)` 归一化，非法地址按 `.decodeFailed` 返回。
    ///   - maxPixel: 解码/输出边长上限；内存缓存按 `URL#maxPixel` 存下采样结果，磁盘按原始 URL 存原图。
    public func load(urlString: String, maxPixel: Int) async -> ImageLoadResult {
        guard let source = ImagePolicy.source(for: urlString) else {
            diagnostics.record("image.invalid-url", level: .warning)
            return .failed(.decodeFailed)
        }
        switch source {
        case .local(let path):
            return await loadLocal(path: path, maxPixel: maxPixel)
        case .remote(let normalized):
            return await loadRemote(normalized: normalized, maxPixel: maxPixel)
        }
    }

    // MARK: - 远程加载

    private func loadRemote(normalized: String, maxPixel: Int) async -> ImageLoadResult {
        guard let url = URL(string: normalized) else {
            diagnostics.record("image.invalid-url", level: .warning)
            return .failed(.decodeFailed)
        }
        let rawKey = ImagePolicy.cacheKey(for: normalized)
        let loadKey = "\(rawKey)#\(maxPixel)"
        if let cached = memoryHit(forKey: loadKey) {
            return .data(cached)
        }
        if let pending = inFlight[loadKey] {
            return await pending.value
        }
        let task = Task<ImageLoadResult, Never> { [weak self] in
            guard let self else { return .failed(.cancelled) }
            return await self.performLoad(url: url, rawKey: rawKey, loadKey: loadKey, maxPixel: maxPixel)
        }
        inFlight[loadKey] = task
        return await task.value
    }

    // MARK: - 单次加载（单飞任务体；defer 保证失败后清 inFlight、下次可重试）

    private func performLoad(url: URL, rawKey: String, loadKey: String, maxPixel: Int) async -> ImageLoadResult {
        defer { inFlight[loadKey] = nil }
        if let raw = diskHit(forKey: rawKey) {
            if let processed = await downsample(raw, maxPixel: maxPixel) {
                storeInMemory(processed, forKey: loadKey)
                return .data(processed)
            }
            diagnostics.record("image.disk-decode-failed:\(rawKey)", level: .warning)
            removeDiskFile(at: directory.appendingPathComponent(rawKey))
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
            return await accept(response: response, rawKey: rawKey, loadKey: loadKey, maxPixel: maxPixel)
        }
    }

    private enum FetchOutcome: Sendable {
        case response(HTTPResponse)
        case failed(AppFailure)
    }

    /// 与 `TimeBudget.image` 赛跑：传输层按 deadline 超时/被取消都映射成 `.failed`，绝不无限挂起。
    /// 同时受全 App 图片抓取并发闸（4）约束。
    private func send(_ request: HTTPRequest, before deadline: Deadline) async -> FetchOutcome {
        await acquireFetchSlot()
        defer { releaseFetchSlot() }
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

    private func accept(response: HTTPResponse, rawKey: String, loadKey: String,
                        maxPixel: Int) async -> ImageLoadResult {
        guard response.isSuccess else {
            diagnostics.record("image.http-status:\(response.status)", level: .warning)
            return .failed(.httpStatus(response.status))
        }
        let raw = response.body
        guard ImagePolicy.isCacheable(raw) else {
            diagnostics.record("image.rejected-body:\(raw.count)", level: .warning)
            return .failed(.decodeFailed)
        }
        guard let processed = await downsample(raw, maxPixel: maxPixel) else {
            diagnostics.record("image.decode-failed:\(raw.count)", level: .warning)
            return .failed(.decodeFailed)
        }
        storeInMemory(processed, forKey: loadKey)
        writeDisk(raw, forKey: rawKey)
        return .data(processed)
    }

    // MARK: - 本地旁车（导入/下载封面；不进网络/磁盘缓存）

    private func loadLocal(path: String, maxPixel: Int) async -> ImageLoadResult {
        let url = localURL(for: path)
        guard let raw = try? Data(contentsOf: url) else {
            diagnostics.record("image.local-missing", level: .info)
            return .failed(.fileMissing)
        }
        guard ImagePolicy.isCacheable(raw) else {
            diagnostics.record("image.local-rejected:\(raw.count)", level: .warning)
            return .failed(.decodeFailed)
        }
        guard let processed = await downsample(raw, maxPixel: maxPixel) else {
            diagnostics.record("image.local-decode-failed:\(raw.count)", level: .warning)
            return .failed(.decodeFailed)
        }
        return .data(processed)
    }

    private func localURL(for path: String) -> URL {
        if path.hasPrefix("/") { return URL(fileURLWithPath: path) }
        return documentsDirectory.appendingPathComponent(path)
    }

    // MARK: - 下采样（ImageIO thumbnail；不整图解码）

    /// 把原始图片字节转成 `maxPixel` 边长的 JPEG；无法解码/编码 → nil（按 `.decodeFailed` 处理）。
    /// 在 actor 内同步执行（不占主线程）；输出体积/内存显著小于原图（如 2.47MB PNG → 几十 KB JPEG）。
    private func downsample(_ data: Data, maxPixel: Int) async -> Data? {
        #if canImport(ImageIO) && canImport(UniformTypeIdentifiers)
        guard maxPixel > 0 else { return data }
        return ImageDownsampler.downsample(data, maxPixel: maxPixel)
        #else
        _ = maxPixel
        return data
        #endif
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

    // MARK: - 抓取并发闸（4）

    private func acquireFetchSlot() async {
        if activeFetches < maxConcurrentFetches {
            activeFetches += 1
            return
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            fetchWaiters.append(continuation)
        }
    }

    private func releaseFetchSlot() {
        if !fetchWaiters.isEmpty {
            let next = fetchWaiters.removeFirst()
            next.resume()
        } else {
            activeFetches = max(0, activeFetches - 1)
        }
    }

    // MARK: - 目录

    private static func defaultDirectory(using fileManager: FileManager) -> URL {
        let base = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent(DiscoverCacheLocation.imagesFolderName, isDirectory: true)
    }
}

#if canImport(ImageIO) && canImport(UniformTypeIdentifiers)
/// ImageIO 缩略图下采样（唯一实现；不整图解码）。
enum ImageDownsampler {
    static func downsample(_ data: Data, maxPixel: Int) -> Data? {
        guard maxPixel > 0 else { return data }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        let properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.85]
        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}
#endif
