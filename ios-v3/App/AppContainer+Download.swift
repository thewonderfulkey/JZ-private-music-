import Foundation
import JZCore
import JZDomain
import JZAudio
import JZPlatform
import JZFeatures

// 下载工厂从 AppContainer.swift 拆出（G06 文件/单类型规模上限）；装配仍只在组合根。
extension AppContainer {
    /// 下载完成通知唯一真值源：设置页与 `DownloadNotifierLive` 共用 AppContainer 的同一实例。
    /// demo（仅 DEBUG + `JZ_DEMO=1`）注入恒授权假权限，避免模拟器 UI 用例弹系统通知权限窗；
    /// 真实路径（Release 与 DEBUG 非 demo）注入 `DownloadNotificationPermissionLive`。
    static func makeDownloadNotifications(demo: Bool, settings: SettingsStore,
                                          diagnostics: any DiagnosticsPort)
        -> DownloadNotificationCenter {
        #if DEBUG
        let permission: any DownloadNotificationPermissioning
        if demo {
            permission = DemoDownloadNotificationPermission()
        } else {
            permission = DownloadNotificationPermissionLive()
        }
        #else
        let permission: any DownloadNotificationPermissioning = DownloadNotificationPermissionLive()
        #endif
        return DownloadNotificationCenter(settings: settings, permission: permission,
                                          diagnostics: diagnostics)
    }

    /// 下载引擎 + T76 无损升级服务（同一传输/取流/文件端口；demo 不接升级）。
    static func makeDownloadService(demo: Bool, settings: SettingsStore,
                                    files: any FileStore,
                                    downloadFiles: DownloadFileWriter,
                                    notifications: DownloadNotificationCenter,
                                    streams: any QualityStreamServing,
                                    diagnostics: any DiagnosticsPort,
                                    seeds: any TrackSeedProviding)
        -> (any DownloadServing, any LocalRecordWriting, (any LosslessUpgradeServing)?, any ShareSongServing) {
        #if DEBUG
        if demo {
            // G-3 空态 CTA 的 UI 判据：`JZ_DEMO_EMPTY_DOWNLOADS=1` 时用空下载列表（仅 DEBUG，不影响其它 demo 用例）。
            let empty = ProcessInfo.processInfo.environment["JZ_DEMO_EMPTY_DOWNLOADS"] == "1"
            // M8-26 T123：大库夹具（681 首）用 `JZ_DEMO_DOWNLOAD_COUNT`；默认仍 7 条 seed。
            let demoCount = Int(ProcessInfo.processInfo.environment["JZ_DEMO_DOWNLOAD_COUNT"] ?? "") ?? 0
            let seedItems = empty ? [] : (demoCount > 0 ? DemoDownloadServing.seed(count: demoCount)
                                                        : DemoDownloadServing.seed())
            let demoService = DemoDownloadServing(items: seedItems)
            return (demoService, demoService, nil, DemoShareServing())
        }
        #endif
        let records = DownloadRecordStore(files: files, diagnostics: diagnostics)
        let network = DownloadNetworkLive()
        let settingsPort = DownloadSettingsAdapter(settings: settings, diagnostics: diagnostics)
        let transport = BackgroundDownloadTransfer.shared
        let engine = DownloadEngine(
            streams: streams,
            transport: transport,
            files: downloadFiles,
            records: records,
            network: network,
            settings: settingsPort,
            notifier: DownloadNotifierLive(center: notifications, diagnostics: diagnostics),
            diagnostics: diagnostics,
            seeds: seeds
        )
        let upgrade = LosslessUpgradeEngine(
            applier: engine,
            streams: streams,
            seeds: seeds,
            transport: transport,
            files: downloadFiles,
            network: network,
            settings: settingsPort,
            diagnostics: diagnostics
        )
        return (engine, engine, upgrade, engine)
    }

    /// T106 分享装配（真实：DownloadEngine 分享临时下载 + LocalLibrary 内嵌标签 + SharePresenterLive；
    /// demo：DemoShareServing/DemoShareMetadata/DemoSharePresenter，系统分享面板不会真的弹出）。
    @MainActor
    static func makeShareModel(demo: Bool,
                               factory: FeatureFactory,
                               shareService: any ShareSongServing,
                               localLibrary: LocalLibrary,
                               covers: any CoverResolving,
                               images: any RemoteImageLoading,
                               diagnostics: any DiagnosticsPort) -> ShareModel {
        let metadata: any ShareMetadataEmbedding
        let presenter: any SharePresenting
        #if DEBUG
        if demo {
            metadata = DemoShareMetadata()
            presenter = DemoSharePresenter()
        } else {
            metadata = localLibrary
            presenter = SharePresenterLive(diagnostics: diagnostics)
        }
        #else
        metadata = localLibrary
        presenter = SharePresenterLive(diagnostics: diagnostics)
        #endif
        return factory.makeShareModel(share: shareService,
                                      metadata: metadata,
                                      covers: covers,
                                      images: images,
                                      presenter: presenter)
    }
}
