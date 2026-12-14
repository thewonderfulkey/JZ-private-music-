import Foundation
import JZCore

/// 写回编排（FR-LIB-005）：纯逻辑，平台层只负责读文件字节 / 落盘 / 报失败。
///
/// 三道闸都在这里，平台层没有绕过去的入口：
///  1. 音频体逐字节自检（改动即失败，不落盘）；
///  2. 回读逐字段一致（自报成功不算）；
///  3. 封面回读存在性（有封面要求时）。
public enum TagWriteback {
    public static func write(_ data: Data, fields: TagFieldSet) -> TagContainerEditOutcome {
        perform(data, fields: fields,
                edit: TagContainerEditor.rewrite,
                readFacts: { TagContainerEditor.readFacts($0) })
    }

    /// 回读不一致的字段；比较口径来自 `LocalLibraryPolicies.Writeback.readBackFields`（唯一一份）。
    public static func mismatches(_ facts: LocalFileFacts,
                                  fields: TagFieldSet) -> [MetadataField] {
        LocalLibraryPolicies.Writeback.readBackFields.compactMap { raw in
            guard let field = MetadataField(rawValue: raw) else { return nil }
            guard let wanted = wantedText(field, fields) else { return nil }
            let have = TagBytes.cleanTextField(facts.value(for: field)) ?? ""
            return have == wanted ? nil : field
        }
    }

    static func perform(_ data: Data, fields: TagFieldSet,
                        edit: (Data, TagFieldSet) -> TagContainerEditOutcome
                            = TagContainerEditor.rewrite,
                        readFacts: (Data) -> LocalFileFacts
                            = { TagContainerEditor.readFacts($0) }) -> TagContainerEditOutcome {
        switch edit(data, fields) {
        case .sidecarOnly:
            return .sidecarOnly
        case .failed(let reason):
            return .failed(reason)
        case .rewritten(let rewritten):
            let container = TagContainerEditor.sniffContainer(data)
            guard TagContainerEditor.audioBodyUnchanged(data, rewritten, container: container) else {
                return .failed("写回会改动音频体，已拒绝")
            }
            let facts = readFacts(rewritten)
            guard !facts.unreadable else { return .failed("写回后标签读不回来") }
            let mismatch = mismatches(facts, fields: fields)
            guard mismatch.isEmpty else {
                return .failed("回读不一致：" + mismatch.map(\.rawValue).joined(separator: "、"))
            }
            if let cover = fields.coverData, !cover.isEmpty, !facts.hasCover {
                return .failed("回读缺封面")
            }
            return .rewritten(rewritten)
        }
    }

    private static func wantedText(_ field: MetadataField, _ fields: TagFieldSet) -> String? {
        let raw: String?
        switch field {
        case .title: raw = fields.title
        case .artist: raw = fields.artist
        case .album: raw = fields.album
        case .lyrics: raw = fields.lyrics
        case .cover, .duration: raw = nil
        }
        return TagBytes.nullFree(raw)
    }
}
