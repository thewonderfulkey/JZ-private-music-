import Foundation
import JZCore
import JZDomain

/// 写标签（`TagWritingPort` 唯一实现，FR-LIB-005/006）：
/// **三道闸只在 `TagWriteback` 里实现一份**（音频体自检 / 回读逐字段 / 封面存在），
/// 本类只做「读字节 → 纯逻辑写回 → 原子替换 → 失败保留原文件」。
public actor TagWritingLive: TagWritingPort {
    private let diagnostics: any DiagnosticsPort

    public init(diagnostics: any DiagnosticsPort) {
        self.diagnostics = diagnostics
    }

    public func write(_ fields: TagFieldSet, toPath path: String) async -> WritebackOutcome {
        let url = URL(fileURLWithPath: path)
        guard let original = try? Data(contentsOf: url) else {
            return .failed(.fileMissing)
        }
        switch TagWriteback.write(original, fields: fields) {
        case .rewritten(let rewritten):
            return replace(original: url, with: rewritten)
        case .sidecarOnly:
            return .sidecarOnly
        case .failed(let reason):
            diagnostics.record("tag-writeback-rejected:\(reason)", level: .warning)
            return .failed(.unknown("tag-writeback"))
        }
    }

    public func readBack(atPath path: String) async -> LocalFileFacts? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return nil }
        return TagContainerEditor.readFacts(data)
    }

    private func replace(original: URL, with data: Data) -> WritebackOutcome {
        let tempURL = original.deletingLastPathComponent()
            .appendingPathComponent(".jz-tag-\(UUID().uuidString).tmp")
        do {
            try data.write(to: tempURL, options: .atomic)
            _ = try FileManager.default.replaceItemAt(original, withItemAt: tempURL)
            return .written
        } catch {
            removeTemporaryFile(tempURL)
            diagnostics.record("tag-write-failed", level: .error)
            return .failed(.unknown("tag-write"))
        }
    }

    private func removeTemporaryFile(_ url: URL) {
        do {
            try FileManager.default.removeItem(at: url)
        } catch let failure {
            diagnostics.record("tag-temp-cleanup-failed-\(failure)", level: .info)
        }
    }
}
