import Foundation
import JZCore

// MARK: - 下载 / 清理 / 提示（FR-SLEEP-005/008）

extension SleepEngine {
    /// 单条下载：成功清下载类提示；失败给 `FailureCopy.sleepDownloadFailed` 提示（不冒充成功、不自动消失）。
    /// 资产类诊断（`sleep.asset:*`）与快照资产状态由资产存储的 `changes()` 推送（单一来源，避免旧值回写）。
    public func download(_ id: SleepSoundID) async {
        guard let sound = soundsByID[id] else { return }
        let result = await assets.download(sound)
        switch result {
        case .success:
            clearDownloadNoticeOnSuccess()
        case .failure(let failure):
            setNotice(kind: .downloadFailed,
                      message: FailureCopy.sleepDownloadFailure(failure, soundName: sound.name))
        }
        publishSnapshot()
    }

    /// 整类下载：逐条由资产存储执行；部分失败不冒充全成功（`sleepDownloadPartial`），全部失败按单条失败文案。
    public func downloadCategory(_ category: SleepCategoryID) async {
        let sounds = SleepCatalog.sounds(in: category)
        let failures = await assets.downloadCategory(category)
        if let first = sounds.first(where: { failures[$0.id] != nil }) {
            if failures.count >= sounds.count {
                let failure = failures[first.id] ?? AppFailure.unknown("download")
                setNotice(kind: .downloadFailed,
                          message: FailureCopy.sleepDownloadFailure(failure, soundName: first.name))
            } else {
                setNotice(kind: .downloadPartial, message: FailureCopy.sleepDownloadPartial(first.name))
            }
        } else {
            clearDownloadNoticeOnSuccess()
        }
        publishSnapshot()
    }

    public func removeDownload(_ id: SleepSoundID) async {
        await assets.removeDownload(id)
    }

    public func removeAllDownloads() async {
        await assets.removeAllDownloads()
    }

    public func clearCache() async {
        await assets.clearCache()
    }

    /// 关闭提示（提示持续可见直到关闭或重试成功；不自动消失）。
    public func dismissNotice() async {
        guard notice != nil else { return }
        notice = nil
        publishSnapshot()
    }
}
