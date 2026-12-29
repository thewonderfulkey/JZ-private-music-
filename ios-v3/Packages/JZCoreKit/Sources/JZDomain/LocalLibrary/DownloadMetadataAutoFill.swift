import Foundation
import JZCore

/// 下载完成即自动补全元数据（T77/T79）：
/// 订阅下载列表变化，看到「新的 completed」就调唯一的 `MetadataAutoFilling`；
/// 启动时先做一次只补缺的回填。去重按记录签名（id+文件名+finishedAt），回填/写回自身触发的
/// 列表广播不会再次触发，避免网络/写文件循环。
public actor DownloadMetadataAutoFill {
    private let downloads: any DownloadServing
    private let filler: any MetadataAutoFilling
    private let diagnostics: any DiagnosticsPort
    private var task: Task<Void, Never>?
    private var handled: Set<String> = []

    public init(downloads: any DownloadServing,
                filler: any MetadataAutoFilling,
                diagnostics: any DiagnosticsPort) {
        self.downloads = downloads
        self.filler = filler
        self.diagnostics = diagnostics
    }

    /// 启动观察 + 启动回填（幂等；由组合根在下载引擎启动后调用一次）。
    public func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            await self?.run()
        }
    }

    private func signature(_ item: DownloadItem) -> String {
        let finished = item.finishedAt?.timeIntervalSince1970 ?? 0
        return "\(item.id.rawValue)|\(item.fileName ?? "")|\(finished)"
    }

    private func run() async {
        let stream = await downloads.changes()
        let initial = await downloads.items()
        for item in initial where item.status == .completed {
            handled.insert(signature(item))
        }
        await filler.autoFillMissingMetadata()
        diagnostics.record("metadata.auto-start initial=\(initial.count)", level: .info)
        for await items in stream {
            for item in items where item.status == .completed && !item.fileMissing {
                guard handled.insert(signature(item)).inserted else { continue }
                await filler.autoFillMetadata(for: item.track.id)
            }
        }
    }
}
