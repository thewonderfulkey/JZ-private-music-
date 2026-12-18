import Foundation
import JZCore

/// 自定义搭配组合的纯规则（`SleepPreset`/`SleepMixItem` 在 JZDomain，JZCore 不反向依赖）。
///
/// 口径（旧版保存规则 + 拍板 D5）：
/// - 名称去首尾空白；去完为空 → `SleepCopy.defaultPresetName`；
/// - 空 mix 拒绝（`upsert` 返回 nil）；
/// - 同名（去空白后相等）先移除再插到 index 0；新项在最前；
/// - `isCustom` 恒为 true（不信调用方/文件里的标记）；内置组合 id 不允许作为自定义条目；
/// - caption 复用 `SleepCopy.presetCaption`：已知名字用 " + " 连接，全空回退「N 层」。
public enum SleepPresetRules {
    /// 自定义组合卡副行（名字取自目录；缺失的名字忽略，全缺回退层数）。
    public static func caption(mix: [SleepMixItem], soundNames: [SleepSoundID: String]) -> String {
        let names = mix.compactMap { soundNames[$0.soundID] }
        return SleepCopy.presetCaption(names, count: mix.count)
    }

    /// 新建/同名覆盖一个自定义组合；返回替换后的完整自定义列表（新项在 index 0）。
    /// 空 mix 拒绝返回 nil。`existing` 只应传自定义列表（内置不参与覆盖）。
    public static func upsert(name: String, mix: [SleepMixItem], id: SleepPresetID,
                              existing: [SleepPreset], soundNames: [SleepSoundID: String]) -> [SleepPreset]? {
        guard !mix.isEmpty else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? SleepCopy.defaultPresetName : trimmed
        let preset = SleepPreset(id: id, name: finalName,
                                 caption: caption(mix: mix, soundNames: soundNames),
                                 mix: mix, isCustom: true)
        let rest = existing.filter {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines) != finalName
        }
        return [preset] + rest
    }

    /// 按 id 删除一个自定义组合（找不到则原样返回）。
    public static func remove(_ id: SleepPresetID, from existing: [SleepPreset]) -> [SleepPreset] {
        existing.filter { $0.id != id }
    }

    /// 只保留可落盘/可展示的自定义组合：丢弃内置 id、空 mix 与重复 id（保留靠前项）；
    /// `isCustom` 强制 true（文件/调用方里的标记不作为真值）。
    public static func customOnly(_ presets: [SleepPreset]) -> [SleepPreset] {
        let builtInIDs = Set(SleepCatalog.builtInPresets.map(\.id))
        var seen: Set<SleepPresetID> = []
        var result: [SleepPreset] = []
        for preset in presets {
            guard !builtInIDs.contains(preset.id), !preset.mix.isEmpty else { continue }
            guard seen.insert(preset.id).inserted else { continue }
            result.append(SleepPreset(id: preset.id, name: preset.name, caption: preset.caption,
                                      mix: preset.mix, isCustom: true))
        }
        return result
    }
}
