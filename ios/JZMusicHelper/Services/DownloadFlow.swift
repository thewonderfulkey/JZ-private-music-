import Foundation
import Network
import Observation






final class NetworkStatus: @unchecked Sendable {

    static let shared = NetworkStatus()

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.jz.musichelper.network")
    private let lock = NSLock()
    private var wifi = true
    private var started = false

    private init() {}

    func start() {
        lock.lock()
        if started {
            lock.unlock()
            return
        }
        started = true
        lock.unlock()

        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let isWifi = path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet)
            self.lock.lock()
            self.wifi = isWifi
            self.lock.unlock()
        }
        monitor.start(queue: queue)
    }

    var isOnWiFi: Bool {
        start()
        lock.lock()
        defer { lock.unlock() }
        return wifi
    }
}











@MainActor
@Observable
final class DownloadFlow {

    enum Stage {

        case choosing

        case resolving

        case offer

        case started

        case failed
    }

    struct Offer {
        let quality: QualityLevel
        let source: StreamSource

        let isExact: Bool
        let note: String

        let debug: [String]
    }

    private(set) var stage: Stage = .choosing
    private(set) var song: Song?
    private(set) var want: QualityLevel = .lossless
    private(set) var offer: Offer?
    private(set) var message: String?

    private(set) var lastDebug: [String] = []

    private(set) var startedDownload = false


    var isPresented = false

    private var resolveTask: Task<Void, Never>?




    private(set) var duplicatePrompt: DownloadItem?
    private var pendingAfterPrompt: (song: Song, want: QualityLevel)?

    enum DuplicateChoice { case keepBoth, replace, cancel }

    func start(song: Song, want: QualityLevel) {

        DownloadNotifications.requestIfNeeded()

        if let local = DownloadManager.shared.localDuplicate(of: song) {
            duplicatePrompt = local
            pendingAfterPrompt = (song, want)
            return
        }
        begin(song: song, want: want)
    }


    func resolveDuplicate(_ choice: DuplicateChoice) {
        let local = duplicatePrompt
        let pending = pendingAfterPrompt
        duplicatePrompt = nil
        pendingAfterPrompt = nil
        guard let pending else { return }
        switch choice {
        case .cancel:
            return
        case .replace:
            if let local { DownloadManager.shared.remove(itemID: local.id, deleteFile: true) }
            begin(song: pending.song, want: pending.want)
        case .keepBoth:
            begin(song: pending.song, want: pending.want)
        }
    }

    private func begin(song: Song, want: QualityLevel) {
        resolveTask?.cancel()
        self.song = song
        self.want = want
        offer = nil
        message = nil
        startedDownload = false
        stage = .choosing
        isPresented = true
        lastDebug = []
    }

    func dismiss() {
        resolveTask?.cancel()
        isPresented = false
        stage = .choosing
        offer = nil
        message = nil
        lastDebug = []
    }



    func choose(_ quality: QualityLevel) {
        guard let song else { return }
        want = quality
        message = nil
        offer = nil
        stage = .resolving
        resolveTask?.cancel()
        resolveTask = Task { @MainActor in
            var plan = await DownloadResolver.plan(song: song, want: quality)
            guard !Task.isCancelled else { return }




            if let candidate = plan.picked?.source ?? plan.fallback,
               let verdict = await DownloadHeadProbe.check(candidate, song: song),
               !verdict.ok {
                guard !Task.isCancelled else { return }
                DownloadRejections.reject(candidate, song: song, reason: verdict.reason)
                PlaybackTrace.shared.log("下载前探头部判死", "\(song.name)：\(verdict.reason)")
                plan = await DownloadResolver.plan(song: song, want: quality)
                guard !Task.isCancelled else { return }
            }
            lastDebug = plan.debug
            PlaybackTrace.shared.log("下载取源", "\(song.name)：\(plan.debug.joined(separator: " / "))")
            apply(plan)
        }
    }


    func retry() {
        guard let song else { return }
        choose(want)
    }

    private func apply(_ plan: DownloadResolver.Plan) {
        if let exact = plan.exact.first {
            let offer = Offer(quality: exact.quality,
                              source: exact,
                              isExact: true,
                              note: plan.switched ? "本平台无源，已换到 \(exact.platform.shortName)" : "",
                              debug: plan.debug)
            self.offer = offer

            start(offer)
        } else if let fallback = plan.fallback {
            offer = Offer(quality: fallback.quality,
                          source: fallback,
                          isExact: false,
                          note: plan.fallbackReason,
                          debug: plan.debug)
            stage = .offer
        } else {
            message = "这首歌暂时没有可用音源（可能是风控冷却/候选被拒）。"
                + "点下面的「取源诊断」看详情；稍后点「重试」再来一次。"
            stage = .failed
        }
    }




    private func start(_ offer: Offer) {
        guard let song else { return }

        if let reason = DownloadGuard.refusalReason(
            wifiOnly: SettingsStore.shared.wifiOnlyDownload,
            onWiFi: NetworkStatus.shared.isOnWiFi) {
            message = reason
            stage = .failed
            return
        }

        DownloadManager.shared.download(
            song: song,
            streamSource: offer.source,
            expectedBytes: offer.source.totalBytes,
            useBackground: SettingsStore.shared.backgroundDownload)

        startedDownload = true
        stage = .started
        Haptics.success()


        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            if stage == .started { dismiss() }
        }
    }


    func confirm() {
        guard let offer else { return }
        start(offer)
    }


    func isDownloaded(_ song: Song) -> Bool {
        DownloadManager.shared.hasCompleted(song: song)
    }
}
