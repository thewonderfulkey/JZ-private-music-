import Foundation
import JZCore

/// 下载落盘后的验真（纯规则：体积比例、假 200、加密包、容器/码率合理性）。
public enum DownloadVerifier {
    public static func evaluate(item: DownloadItem, size: Int64,
                                head: [UInt8]) -> StreamVerifier.Admission {
        guard size > 0 else { return .rejected(.fileMissing) }
        guard size <= DownloadPolicies.maxFileBytes else { return .rejected(.verifyFailed) }
        if let declared = item.progress.expectedBytes, declared > 0,
           Double(size) < Double(declared) * DownloadPolicies.sizeTolerance {
            return .rejected(.verifyFailed)
        }
        if StreamVerifier.looksLikeMarkup(head: head) {
            return .rejected(.fakeHTTP200)
        }
        if StreamVerifier.isEncryptedPackage(url: URL(fileURLWithPath: item.localPath ?? ""),
                                             head: head) {
            return .rejected(.encryptedRejected)
        }
        let sniffed = StreamVerifier.sniffContainer(head: head)
        let container = sniffed == .unknown ? (item.container ?? .unknown) : sniffed
        let duration = item.track.duration
        let facts = AudioFacts(container: container, totalBytes: size,
                               measuredKbps: StreamVerifier.kbps(totalBytes: size,
                                                                 duration: duration),
                               measuredDuration: duration > 0 ? duration : nil,
                               method: .localFile)
        let candidate = StreamCandidate(url: URL(fileURLWithPath: item.localPath ?? ""),
                                        backend: item.backend ?? BackendID("download"),
                                        declaredQuality: item.requestedQuality,
                                        declaredContainer: item.container,
                                        declaredDuration: duration > 0 ? duration : nil)
        return StreamVerifier.admit(candidate, facts: facts, expectedDuration: duration)
    }
}

/// 文件名规则（`歌手 - 歌名.扩展名`，去掉跨平台非法字符并截断）。
public enum DownloadFileNaming {
    public static func fileName(for track: DisplayedTrack, container: AudioContainer) -> String {
        let raw = "\(track.artistLine)\(DownloadPolicies.fileNameSeparator)\(track.title)"
        let cleaned = String(raw.unicodeScalars.map { scalar -> String in
            DownloadPolicies.forbiddenFileNameCharacters.contains(scalar) ? "_" : String(scalar)
        }.joined())
        let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = String(trimmed.prefix(DownloadPolicies.fileNameMaxLength))
        let name = base.isEmpty ? track.id.key : base
        return "\(name).\(container.fileExtension)"
    }

    /// T130：同一录音再下一份时另起文件名（不覆盖已有那份）：`歌手 - 歌名 (2).mp3`、`(3)`…
    /// `taken` 是其它记录已在用的文件名（大小写不敏感比较）。
    public static func uniqueFileName(_ fileName: String, taken: Set<String>) -> String {
        let lowered = Set(taken.map { $0.lowercased() })
        guard lowered.contains(fileName.lowercased()) else { return fileName }
        let ns = fileName as NSString
        let ext = ns.pathExtension
        let stem = ext.isEmpty ? fileName : ns.deletingPathExtension
        let suffix = ext.isEmpty ? "" : ".\(ext)"
        var index = 2
        while true {
            let candidate = "\(stem) (\(index))\(suffix)"
            if !lowered.contains(candidate.lowercased()) { return candidate }
            index += 1
        }
    }
}
