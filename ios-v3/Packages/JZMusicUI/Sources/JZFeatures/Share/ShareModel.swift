import Foundation
import Observation
import JZCore
import JZDomain
import JZUI

/// T106 分享模式。
public enum ShareMode: String, CaseIterable, Equatable, Sendable {
    case card
    case song

    public var title: String {
        switch self {
        case .card: return ShareCopy.modeCard
        case .song: return ShareCopy.modeSong
        }
    }

    public var identifier: String { "share.mode.\(rawValue)" }
}

/// 发歌曲子流程（全部从分享临时下载的状态推导；没有第二份临时下载状态）。
public enum ShareSongFlow: Equatable, Sendable {
    case idle
    case preparing
    case confirming(DownloadItem)
    case downloading(DownloadItem)
    case verifying(DownloadItem)
    case embedding
    case sharing
    case done
    case failed(String)
    case qualityMismatch(downloaded: QualityTier)
}

/// T106 分享唯一视图模型：卡片（ImageRenderer + 系统分享）与歌曲（临时下载/已下载直发/
/// 元数据内嵌/分享后清理）共用。所有网络/文件/系统动作都经注入端口，视图层不碰 UIKit/FileManager。
@MainActor
@Observable
public final class ShareModel {
    public private(set) var track: DisplayedTrack?
    public private(set) var mode: ShareMode = .card
    public private(set) var coverData: Data?
    public private(set) var isPreparingCard = false
    public private(set) var downloadedQuality: QualityTier?
    public private(set) var songFlow: ShareSongFlow = .idle
    public private(set) var statusText: String?
    public private(set) var selectedTier: QualityTier?

    @ObservationIgnored private let share: any ShareSongServing
    @ObservationIgnored private let metadata: any ShareMetadataEmbedding
    @ObservationIgnored private let covers: any CoverResolving
    @ObservationIgnored private let images: any RemoteImageLoading
    @ObservationIgnored private let presenter: any SharePresenting
    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private var sessionToken = UUID()
    @ObservationIgnored private var pendingShareID: DownloadID?
    @ObservationIgnored private var handledCompletionID: DownloadID?
    @ObservationIgnored private var isPresenting = false

    public init(share: any ShareSongServing,
                metadata: any ShareMetadataEmbedding,
                covers: any CoverResolving,
                images: any RemoteImageLoading,
                presenter: any SharePresenting) {
        self.share = share
        self.metadata = metadata
        self.covers = covers
        self.images = images
        self.presenter = presenter
    }

    // MARK: - 投影

    public var cardContent: ShareCardContent? {
        track.map { ShareCardContent(track: $0) }
    }

    public var isSongBusy: Bool {
        switch songFlow {
        case .preparing, .confirming, .downloading, .verifying, .embedding, .sharing:
            return true
        default:
            return false
        }
    }

    public var downloadedTier: QualityTier? { downloadedQuality }

    // MARK: - 生命周期（打开 / 关面板 / 切换歌曲都要取消并清理）

    public func start() {
        ensureListening()
    }

    public func open(track: DisplayedTrack) {
        ensureListening()
        if self.track?.id == track.id { return }
        endSession()
        isPresenting = false
        let token = UUID()
        sessionToken = token
        self.track = track
        mode = .card
        coverData = nil
        isPreparingCard = false
        downloadedQuality = nil
        selectedTier = nil
        songFlow = .idle
        statusText = nil
        handledCompletionID = nil
        pendingShareID = nil
        Task { [weak self] in
            guard let self else { return }
            await self.loadCover(for: track, token: token)
        }
        Task { [weak self] in
            guard let self else { return }
            await self.refreshDownloaded(for: track, token: token)
        }
    }

    public func close() {
        endSession()
        isPresenting = false
        sessionToken = UUID()
        track = nil
        mode = .card
        coverData = nil
        isPreparingCard = false
        downloadedQuality = nil
        selectedTier = nil
        songFlow = .idle
        statusText = nil
        handledCompletionID = nil
    }

    private func endSession() {
        guard let id = pendingShareID else { return }
        pendingShareID = nil
        // 系统分享面板正在展示时，等 presenter 完成回调里走 finish（清理临时文件）；
        // 其它阶段（确认/下载/内嵌）直接取消并清理。
        if !isPresenting {
            Task { await share.cancelShareDownload(id) }
        }
    }

    public func setMode(_ newMode: ShareMode) {
        mode = newMode
        guard newMode == .song, let track else { return }
        let token = sessionToken
        Task { await refreshDownloaded(for: track, token: token) }
    }

    // MARK: - 卡片

    public func sendCard() async {
        guard let track, let content = cardContent, !isPreparingCard else { return }
        let token = sessionToken
        isPreparingCard = true
        statusText = ShareCopy.cardGenerating
        let png = ShareCardImageRenderer.render(content: content, coverData: coverData)
        isPreparingCard = false
        guard sessionToken == token, self.track?.id == track.id else { return }
        guard let png else {
            statusText = ShareCopy.cardRenderFailed
            return
        }
        statusText = nil
        isPresenting = true
        presenter.present(.imagePNG(png, suggestedFileName: SharePolicies.cardFileName)) { [weak self] completed in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isPresenting = false
                guard self.sessionToken == token else { return }
                self.statusText = completed ? ShareCopy.shareDone : ShareCopy.shareCancelled
            }
        }
    }

    // MARK: - 歌曲

    public func selectTier(_ tier: QualityTier) async {
        guard let track, !isSongBusy else { return }
        let token = sessionToken
        selectedTier = tier
        songFlow = .preparing
        statusText = FailureCopy.downloadPreparing
        let result = await share.beginShareDownload(track, quality: tier)
        guard sessionToken == token, self.track?.id == track.id else {
            if case .started(let id) = result {
                await share.cancelShareDownload(id)
            }
            return
        }
        switch result {
        case .useExisting(let file):
            downloadedQuality = file.quality
            presentFile(file.url, shareID: nil, token: token)
        case .qualityMismatch(let downloaded):
            downloadedQuality = downloaded
            selectedTier = nil
            songFlow = .qualityMismatch(downloaded: downloaded)
            statusText = ShareCopy.qualityMismatch(downloaded: downloaded)
        case .started(let id):
            pendingShareID = id
            songFlow = .preparing
            // 补偿竞态：resolve 可能在 beginShareDownload 返回前就完成/失败并广播过；
            // 订阅初始快照之外的早期状态在这里用当前快照对齐一次。
            let snapshot = await share.shareItems()
            guard sessionToken == token, self.track?.id == track.id else {
                await share.cancelShareDownload(id)
                return
            }
            // 只有监听流还没推过任何状态时才用快照补偿，避免旧快照覆盖更新的状态。
            if case .preparing = songFlow {
                applyShareItems(snapshot)
            }
        case .rejected(let failure):
            let message = FailureCopy.message(for: failure)
            songFlow = .failed(message)
            statusText = message
        }
    }

    public func confirmTier() async {
        guard let id = pendingShareID else { return }
        statusText = FailureCopy.downloadPreparing
        await share.confirmShareDownload(id)
    }

    public func declineTier() async {
        guard let id = pendingShareID else { return }
        let token = sessionToken
        pendingShareID = nil
        await share.declineShareDownload(id)
        guard sessionToken == token else { return }
        songFlow = .idle
        selectedTier = nil
        statusText = ShareCopy.shareCancelled
    }

    public func cancelSong() async {
        guard let id = pendingShareID else { return }
        let token = sessionToken
        pendingShareID = nil
        await share.cancelShareDownload(id)
        guard sessionToken == token else { return }
        songFlow = .idle
        selectedTier = nil
        statusText = ShareCopy.shareCancelled
    }

    // MARK: - 分享临时下载状态

    private func ensureListening() {
        guard listener == nil else { return }
        listener = Task { [weak self] in
            guard let self else { return }
            let stream = await self.share.shareChanges()
            for await items in stream {
                guard !Task.isCancelled else { return }
                await self.applyShareItems(items)
            }
        }
    }

    private func applyShareItems(_ items: [DownloadItem]) {
        guard let id = pendingShareID, let item = items.first(where: { $0.id == id }) else {
            return
        }
        switch item.status {
        case .queued, .resolving:
            songFlow = .preparing
            statusText = FailureCopy.downloadPreparing
        case .awaitingConfirmation:
            songFlow = .confirming(item)
            statusText = FailureCopy.qualityLower(
                requested: item.requestedQuality,
                actual: item.actualQuality ?? item.requestedQuality)
        case .downloading:
            songFlow = .downloading(item)
            statusText = FailureCopy.downloadInProgress
        case .verifying:
            songFlow = .verifying(item)
            statusText = FailureCopy.downloadVerifying
        case .completed:
            songFlow = .embedding
            statusText = ShareCopy.embedding
            guard handledCompletionID != id else { return }
            handledCompletionID = id
            let token = sessionToken
            Task { await self.embedAndShare(item: item, token: token) }
        case .failed:
            let message = FailureCopy.message(for: item.failure ?? .unknown("share-download"))
            songFlow = .failed(message)
            statusText = message
            pendingShareID = nil
            handledCompletionID = nil
            Task { await self.share.finishShareDownload(id) }
        case .cancelled:
            break
        }
    }

    private func embedAndShare(item: DownloadItem, token: UUID) async {
        guard sessionToken == token, let track = self.track else { return }
        let id = item.id
        // beginShareDownload 已先查已下载；走到这里只可能是未下载的临时项，除非取流命中本地缓存。
        // 本地 origin 是已有文件（可能是用户文件），只分享、绝不内嵌改写、绝不删除。
        if item.origin?.isLocal != true {
            guard let path = item.localPath else {
                await failShare(id: id, token: token, message: ShareCopy.songFileUnavailable)
                return
            }
            let outcome = await metadata.embedShareMetadata(
                for: track,
                filePath: path,
                container: item.container ?? .unknown)
            guard sessionToken == token else { return }
            switch outcome {
            case .written:
                break
            case .missingCover:
                await failShare(id: id, token: token, message: ShareCopy.missingCoverForShare)
                return
            case .sidecarOnly:
                await failShare(id: id, token: token, message: ShareCopy.embeddingUnsupported)
                return
            case .failed(let failure):
                await failShare(id: id, token: token,
                                message: FailureCopy.message(for: failure))
                return
            }
        }
        guard sessionToken == token else { return }
        guard let url = await share.shareFileURL(for: id) else {
            await failShare(id: id, token: token, message: ShareCopy.songFileUnavailable)
            return
        }
        guard sessionToken == token else { return }
        presentFile(url, shareID: id, token: token)
    }

    private func failShare(id: DownloadID, token: UUID, message: String) async {
        await share.finishShareDownload(id)
        guard sessionToken == token else { return }
        if pendingShareID == id { pendingShareID = nil }
        handledCompletionID = nil
        songFlow = .failed(message)
        statusText = message
    }

    private func presentFile(_ url: URL, shareID: DownloadID?, token: UUID) {
        songFlow = .sharing
        statusText = ShareCopy.shareSending
        isPresenting = true
        presenter.present(.audioFile(url)) { [weak self] completed in
            Task { @MainActor [weak self] in
                await self?.presentationFinished(shareID: shareID, token: token,
                                                 completed: completed)
            }
        }
    }

    private func presentationFinished(shareID: DownloadID?, token: UUID, completed: Bool) async {
        // 已下载同档（shareID == nil）只分享、永不删除；临时项由 finishShareDownload 清理。
        // 用户取消也走这里（completed=false），临时文件同样清理。
        if let shareID {
            await share.finishShareDownload(shareID)
        }
        isPresenting = false
        guard sessionToken == token else { return }
        if let shareID, pendingShareID == shareID { pendingShareID = nil }
        songFlow = .done
        statusText = completed ? ShareCopy.shareDone : ShareCopy.shareCancelled
    }

    // MARK: - 封面 / 已下载档位

    private func loadCover(for track: DisplayedTrack, token: UUID) async {
        let resolution = await covers.cover(
            for: CoverQuery(track: track, existingURL: track.coverURL))
        var loaded: Data?
        if let urlString = resolution.imageURLString,
           case .data(let data) = await images.load(urlString: urlString,
                                                    maxPixel: SharePolicies.coverMaxPixel) {
            loaded = data
        }
        guard sessionToken == token, self.track?.id == track.id else { return }
        coverData = loaded
    }

    private func refreshDownloaded(for track: DisplayedTrack, token: UUID) async {
        let file = await share.downloadedFileForShare(for: track.id)
        guard sessionToken == token, self.track?.id == track.id else { return }
        downloadedQuality = file?.quality
    }
}
