import Foundation
import JZCore

/// T88：播放页技术标签（容器/码率/平台/品质/已下载）。内容标签不足时补位，
/// 与音源详情 `SourceSheet` 共用同一份格式化口径（旧 factChips 迁回，唯一实现）。
enum PlayerTechnicalFacts {
    /// 技术标签候选（顺序：容器 → 码率 → 平台 → 品质 → 已下载；取不到的字段省略）。
    static func chips(for track: DisplayedTrack?, audio: ResolvedAudio?,
                      downloaded: Bool) -> [String] {
        guard let track else { return [] }
        var chips: [String] = []
        if let audio {
            if audio.facts.container != .unknown {
                chips.append(audio.facts.container.rawValue.uppercased())
            }
            let kbps = audio.facts.measuredKbps
            if kbps > 0 { chips.append("\(kbps) kbps") }
        }
        chips.append(PlatformText.shortName(for: track))
        if let audio, let quality = qualityText(audio) {
            chips.append(quality)
        }
        if downloaded { chips.append("已下载") }
        return chips
    }

    /// 品质文案（唯一实现；`SourceSheet` 与播放页标签共用）。
    static func qualityText(_ audio: ResolvedAudio) -> String? {
        if audio.facts.container.isLossless { return "无损" }
        let kbps = audio.facts.measuredKbps
        if kbps >= PlayerLayout.highBitrateKbps { return "320k 档" }
        if kbps > 0 { return "实测 \(kbps)kbps" }
        return nil
    }
}
