import Foundation
import JZCore

/// T76：无损升级成功后把记录从旧有损文件换到新无损文件（唯一记录真值在 `DownloadEngine.machines`）。
/// 顺序：新文件已验真 → 改记录 → 持久化 → 广播（触发既有自动回填）→ 再删旧文件/旧旁车；
/// 任何检查不通过返回 false，调用方负责清掉新下载的残留，旧文件与旧记录完全不动。
extension DownloadEngine: LosslessUpgradeApplying {
    public func losslessUpgradeCandidates() async -> [DownloadItem] {
        await start()
        return itemsInternal().filter { LosslessUpgradeRules.isCandidate($0) }
    }

    public func applyLosslessUpgrade(_ replacement: LosslessUpgradeReplacement) async -> Bool {
        guard let id = order.first(where: {
            machines[$0]?.item?.track.id == replacement.trackID
        }), var machine = machines[id], var item = machine.item,
              item.status == .completed, !item.fileMissing,
              item.localPath != replacement.localPath else {
            return false
        }
        let oldFileName = item.fileName
        let oldPath = item.localPath
        let oldBase = oldFileName.map {
            LocalLibraryPolicies.Writeback.sidecarBaseName(forFileName: $0)
        }
        let newBase = LocalLibraryPolicies.Writeback.sidecarBaseName(
            forFileName: replacement.fileName)
        item.fileName = replacement.fileName
        item.localPath = replacement.localPath
        item.container = replacement.container
        item.backend = replacement.backend
        item.requestedQuality = .lossless
        item.actualQuality = .lossless
        item.confirmedLowerQuality = false
        item.progress = DownloadProgress(receivedBytes: replacement.receivedBytes,
                                         expectedBytes: replacement.expectedBytes
                                             ?? replacement.receivedBytes)
        item.origin = .network
        item.finishedAt = Date()
        item.failure = nil
        item.fileMissing = false
        // 文件真值重新读取：新文件里有什么由下一次读标/自动回填决定（不沿用旧 MP3 的 facts）。
        item.fileFacts = nil
        machine.item = item
        machines[id] = machine
        await persistAll()
        broadcast()
        if let oldPath, oldPath != replacement.localPath {
            await files.remove(at: oldPath)
        }
        if let oldFileName, oldBase != newBase {
            await files.remove(at: LocalLibraryPolicies.Writeback.coverSidecarPath(
                forFileName: oldFileName))
            await files.remove(at: LocalLibraryPolicies.Writeback.lyricsSidecarPath(
                forFileName: oldFileName))
        }
        return true
    }
}
