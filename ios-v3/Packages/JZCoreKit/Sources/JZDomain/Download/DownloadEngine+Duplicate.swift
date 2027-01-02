import Foundation
import JZCore

/// T130：下载重复确认的引擎侧（唯一入口）：查重只读 / 强制并存 / 覆盖删旧再下 / 唯一建项路径 /
/// 并存文件名去重；匹配与投影全部委托 `DownloadDuplicateRules`（唯一 IdentityEngine 口径）。
extension DownloadEngine {
    /// 新建一条下载（`enqueue` / 并存 / 覆盖共用的唯一建项路径）。
    func enqueueNew(_ track: DisplayedTrack, quality: QualityTier) async -> DownloadEnqueueResult {
        let machine = DownloadMachine()
        var mutable = machine
        let effects = mutable.reduce(.enqueued(DownloadRequest(track: track, quality: quality)))
        guard let created = mutable.item else { return .rejected(.unknown("download-create")) }
        machines[created.id] = mutable
        order.append(created.id)
        // 通知权限只在设置页开关打开时由 `DownloadNotificationCenter` 请求；入队不碰权限。
        await execute(effects, for: created.id)
        await pump()
        broadcast()
        return .queued(created.id)
    }

    /// 库里已有同一录音的已完成且文件在的条目（同一 TrackID 也算；只读；不触网、不改库）。
    public func duplicateEntries(for track: DisplayedTrack) async -> [DownloadItem] {
        await start()
        return DownloadDuplicateRules.matches(items: itemsInternal(), track: track)
    }

    /// 用户确认「仍然下载（两份并存）」：强制新建一份，不复用同 TrackID 的既有记录。
    public func enqueueKeepingBoth(_ track: DisplayedTrack, quality: QualityTier) async -> DownloadEnqueueResult {
        await start()
        if await blockedByNetwork() { return .rejected(.cellularBlocked) }
        return await enqueueNew(track, quality: quality)
    }

    /// 用户确认「覆盖本地（删旧再下）」：仅 Wi-Fi 在删之前先拦（被拦不删旧）；
    /// 只删提示里列出的、仍判为同一录音的已完成条目；删除失败返回明确失败，不发起新下载。
    public func enqueueReplacingDuplicates(_ track: DisplayedTrack, quality: QualityTier,
                                           deleteIDs: [DownloadID]) async -> DownloadEnqueueResult {
        await start()
        if await blockedByNetwork() { return .rejected(.cellularBlocked) }
        let matched = Set(DownloadDuplicateRules.matches(items: itemsInternal(), track: track).map(\.id))
        for id in deleteIDs where matched.contains(id) {
            guard await deleteForReplacement(id) else {
                diagnostics.record("download.replace-delete-failed \(id)", level: .error)
                return .rejected(.unknown(FailureCopy.downloadDuplicateDeleteFailedCode))
            }
        }
        return await enqueueNew(track, quality: quality)
    }

    /// 落盘文件名：与其它记录重名时另起 `(2)`、`(3)`…（并存两份不互相覆盖；先写回记录再取目的地）。
    func uniqueTransferFileName(for item: DownloadItem, id: DownloadID,
                                container: AudioContainer) -> String {
        let baseName = DownloadFileNaming.fileName(for: item.track, container: container)
        let taken = Set(itemsInternal().compactMap { other -> String? in
            guard other.id != id else { return nil }
            return other.fileName
        })
        return DownloadFileNaming.uniqueFileName(baseName, taken: taken)
    }

    /// 覆盖时删一条：封面/歌词旁车 → 音频 → 记录；每步删后回查是否真的没了（失败不静默）。
    /// 音频最后删：旁车删失败时音频与记录仍在（歌还能放），不出现「提示没删掉、音频却先没了」。
    private func deleteForReplacement(_ id: DownloadID) async -> Bool {
        guard let item = machines[id]?.item else { return true }
        if let fileName = item.fileName, !fileName.isEmpty {
            let cover = LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: fileName)
            let lyrics = LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: fileName)
            await files.remove(at: cover)
            if await files.exists(at: cover) { return false }
            await files.remove(at: lyrics)
            if await files.exists(at: lyrics) { return false }
        }
        if let path = item.localPath, !path.isEmpty {
            await files.remove(at: path)
            if await files.exists(at: path) { return false }
        }
        removeRecord(id)
        return true
    }
}
