import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import JZCore
import JZDomain

/// 后台下载传输（`DownloadTransporting` 的 iOS 实现）。
///
/// iOS 用 `URLSessionConfiguration.background`：App 切后台/锁屏时由系统继续搬字节，
/// 进程被杀后重启仍能靠同一个 identifier 接回旧任务；其它平台降级成前台会话，只为编译与本地断言。
/// 这里只做「一次传输 → 一条事件」，队列/重试/校验都在 `DownloadEngine`。
public final class BackgroundDownloadTransfer: NSObject, URLSessionDownloadDelegate,
                                             DownloadTransporting, @unchecked Sendable {
    /// 进程内唯一后台会话持有者：URLSession background 每个 identifier 只许一个会话，
    /// AppDelegate（冷启动先到）与 AppContainer（后建）必须拿同一个实例。
    public static let shared = BackgroundDownloadTransfer() // singleton-ok 唯一持有者=AppDelegate/AppContainer；URLSession background 每个 identifier 只许一个会话
    /// 后台任务重启后只剩 `taskDescription`，所以目标路径要一起编进去（否则交接时不知道该落到哪）。
    private struct TaskDescriptor: Codable, Sendable {
        let id: String
        let path: String
    }

    /// 后台任务的收尾回调在 `urlSessionDidFinishEvents` 之后才允许执行，这里按盒转存。
    private final class CompletionBox: @unchecked Sendable {
        let handler: () -> Void

        init(_ handler: @escaping () -> Void) {
            self.handler = handler
        }
    }

    private let diagnostics: (any DiagnosticsPort)?
    private let lock = NSLock()
    private var continuations: [UUID: AsyncStream<DownloadTransferEvent>.Continuation] = [:]
    private var bufferedEvents: [DownloadTransferEvent] = []
    private var cancelledByUser: Set<String> = []
    private var backgroundCompletion: CompletionBox?
    private var awaitingBackgroundCompletion = false

    /// `URLSession` 的 delegate 必须是 self，而 self 要等 `super.init()` 之后才可用（懒初始化一次）。
    private lazy var session: URLSession = {
        URLSession(configuration: Self.makeConfiguration(), delegate: self, delegateQueue: nil)
    }()

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
        super.init()
        _ = session
    }

    /// 系统完成回调由 AppDelegate 转进来；后台重启时可能先到、这里先记着。
    public func setBackgroundEventsCompletion(_ handler: @escaping () -> Void) {
        let box = CompletionBox(handler)
        lock.lock()
        let runImmediately = awaitingBackgroundCompletion
        awaitingBackgroundCompletion = false
        if !runImmediately {
            backgroundCompletion = box
        }
        lock.unlock()
        if runImmediately {
            finishBackgroundEvents(box)
        }
    }

    // MARK: - DownloadTransporting

    public func start(_ transfer: DownloadTransfer) async throws(AppFailure) {
        var request = URLRequest(url: transfer.url)
        for (field, value) in transfer.headers {
            request.setValue(value, forHTTPHeaderField: field)
        }
        let task = session.downloadTask(with: request)
        let descriptor = TaskDescriptor(id: transfer.id.description,
                                        path: transfer.destinationPath)
        task.taskDescription = try Self.encode(descriptor)
        task.resume()
    }

    public func cancel(_ id: DownloadID) async {
        let target = id.description
        let matches = await currentTasks().filter { Self.decode($0.taskDescription)?.id == target }
        guard !matches.isEmpty else { return }
        lock.withLock {
            _ = cancelledByUser.insert(target)
        }
        for task in matches {
            task.cancel()
        }
    }

    public func events() async -> AsyncStream<DownloadTransferEvent> {
        AsyncStream { continuation in
            let token = UUID()
            lock.lock()
            continuations[token] = continuation
            let replay = bufferedEvents
            bufferedEvents.removeAll()
            for event in replay {
                continuation.yield(event)
            }
            lock.unlock()
            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                self.lock.lock()
                self.continuations[token] = nil
                self.lock.unlock()
            }
        }
    }

    /// 冷启动对账：会话里「已完成但没交接」的任务补一条完成/失败事件；还在跑的补最新进度。
    public func reconcile() async -> [DownloadTransferEvent] {
        var events: [DownloadTransferEvent] = []
        for task in await currentTasks() {
            guard let descriptor = Self.decode(task.taskDescription),
                  let id = DownloadID(string: descriptor.id) else { continue }
            switch task.state {
            case .completed:
                let url = fileURL(for: descriptor.path)
                if let bytes = fileSize(at: url) {
                    events.append(.completed(id, path: descriptor.path, bytes: bytes))
                } else {
                    events.append(.failed(id, .unknown("download-reconcile")))
                }
            case .running:
                events.append(.progress(id, DownloadProgress(
                    receivedBytes: task.countOfBytesReceived,
                    expectedBytes: task.countOfBytesExpectedToReceive)))
            case .suspended, .canceling:
                break
            @unknown default:
                break
            }
        }
        return events
    }

    // MARK: - URLSessionDownloadDelegate

    public func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                           didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                           totalBytesExpectedToWrite: Int64) {
        guard let id = downloadID(of: downloadTask) else { return }
        emit(.progress(id, DownloadProgress(receivedBytes: totalBytesWritten,
                                            expectedBytes: totalBytesExpectedToWrite)))
    }

    public func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                           didFinishDownloadingTo location: URL) {
        guard let descriptor = Self.decode(downloadTask.taskDescription),
              let id = DownloadID(string: descriptor.id) else {
            diagnostics?.record("download.handoff-without-descriptor", level: .error)
            return
        }
        let destination = fileURL(for: descriptor.path)
        do {
            try adopt(from: location, to: destination)
            let bytes = fileSize(at: destination) ?? 0
            emit(.completed(id, path: descriptor.path, bytes: bytes))
        } catch {
            diagnostics?.record("download.handoff-failed:\(error)", level: .error)
            emit(.failed(id, .unknown("download-move")))
        }
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask,
                           didCompleteWithError error: Error?) {
        guard let id = downloadID(of: task), let error else { return }
        lock.lock()
        let cancelled = cancelledByUser.remove(id.description) != nil
        lock.unlock()
        guard !cancelled else { return }
        emit(.failed(id, Self.failure(from: error)))
    }

    public func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        lock.lock()
        let box = backgroundCompletion
        backgroundCompletion = nil
        if box == nil {
            awaitingBackgroundCompletion = true
        }
        lock.unlock()
        guard let box else { return }
        finishBackgroundEvents(box)
    }

    /// 系统收尾回调固定回主线程执行（UIKit 的约定）。
    private func finishBackgroundEvents(_ box: CompletionBox) {
        DispatchQueue.main.async {
            box.handler()
        }
    }

    // MARK: - 临时文件交接

    private func adopt(from source: URL, to destination: URL) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: destination.deletingLastPathComponent(),
                                    withIntermediateDirectories: true)
        if manager.fileExists(atPath: destination.path) {
            try manager.removeItem(at: destination)
        }
        do {
            try manager.moveItem(at: source, to: destination)
        } catch {
            // 系统临时目录与自选保存位置可能不在同一卷：先复制、再删临时文件。
            try manager.copyItem(at: source, to: destination)
            removeTemporaryFile(source)
        }
    }

    private func removeTemporaryFile(_ url: URL) {
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            diagnostics?.record("download.temp-cleanup-failed", level: .warning)
        }
    }

    // MARK: - 会话与路径

    private static func makeConfiguration() -> URLSessionConfiguration {
        #if canImport(UIKit)
        let configuration = URLSessionConfiguration.background(
            withIdentifier: DownloadPolicies.backgroundSessionIdentifier)
        configuration.sessionSendsLaunchEvents = true
        configuration.isDiscretionary = false
        return configuration
        #else
        return URLSessionConfiguration.default
        #endif
    }

    private func currentTasks() async -> [URLSessionTask] {
        await withCheckedContinuation { continuation in
            session.getAllTasks { tasks in
                continuation.resume(returning: tasks)
            }
        }
    }

    private func downloadID(of task: URLSessionTask) -> DownloadID? {
        guard let descriptor = Self.decode(task.taskDescription) else { return nil }
        return DownloadID(string: descriptor.id)
    }

    /// 下载路径约定与 `DownloadFileWriter` 一致：`/` 开头是绝对路径，否则相对 Documents。
    private func fileURL(for path: String) -> URL {
        path.hasPrefix("/") ? URL(fileURLWithPath: path) : documentsDirectory.appendingPathComponent(path)
    }

    private var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
    }

    private func fileSize(at url: URL) -> Int64? {
        let manager = FileManager.default
        guard manager.fileExists(atPath: url.path) else { return nil }
        do {
            let attributes = try manager.attributesOfItem(atPath: url.path)
            return (attributes[.size] as? NSNumber)?.int64Value
        } catch {
            diagnostics?.record("download.size-read-failed", level: .warning)
            return nil
        }
    }

    // MARK: - 事件与错误

    private func emit(_ event: DownloadTransferEvent) {
        lock.lock()
        let targets = Array(continuations.values)
        if targets.isEmpty {
            // 没人订阅时只留每条下载的最新进度 + 终态事件，避免后台长下载把缓冲撑大。
            if case .progress(let id, _) = event {
                bufferedEvents.removeAll { buffered in
                    guard case .progress(let existing, _) = buffered else { return false }
                    return existing == id
                }
            }
            bufferedEvents.append(event)
        }
        lock.unlock()
        for continuation in targets {
            continuation.yield(event)
        }
    }

    private static func encode(_ descriptor: TaskDescriptor) throws(AppFailure) -> String {
        let data: Data
        do {
            data = try JSONEncoder().encode(descriptor)
        } catch {
            throw AppFailure.unknown("download-descriptor")
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw AppFailure.unknown("download-descriptor")
        }
        return text
    }

    private static func decode(_ text: String?) -> TaskDescriptor? {
        guard let text, let data = text.data(using: .utf8) else { return nil }
        do {
            return try JSONDecoder().decode(TaskDescriptor.self, from: data)
        } catch {
            return nil
        }
    }

    private static func failure(from error: Error) -> AppFailure {
        let nsError = error as NSError
        guard nsError.domain == NSURLErrorDomain else {
            return AppFailure.unknown("download-url")
        }
        switch nsError.code {
        case NSURLErrorCancelled:
            return .cancelled
        case NSURLErrorTimedOut:
            return .timeout
        case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost:
            return .offline
        case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost:
            return .noSource
        default:
            return AppFailure.unknown("download-url")
        }
    }
}
