import Foundation
import JZCore

// MARK: - 目录数据（84 条 / 8 分类；旧版 `ios/JZMusicHelper/Services/SleepCatalog.swift` 原样搬运，只读事实）
//
// 只放相对 path（`/sounds/<category>/<id>.<ext>`）；完整 URL 只由 `JZNetwork/Sleep/SleepSourceAdapter` 生成。
// 拆成 main + 4 个 extension 满足 G06（每类型/扩展 ≤400 行、文件 ≤600）；分类内声明顺序 = 旧版卡片顺序。
public enum SleepCatalog {
    public static let categories: [SleepCategory] = [
        SleepCategory(id: .nature, name: "自然", symbol: "leaf.fill"),
        SleepCategory(id: .rain, name: "雨", symbol: "cloud.rain.fill"),
        SleepCategory(id: .animals, name: "动物", symbol: "pawprint.fill"),
        SleepCategory(id: .things, name: "器物", symbol: "clock.fill"),
        SleepCategory(id: .places, name: "场所", symbol: "building.2.fill"),
        SleepCategory(id: .transport, name: "交通", symbol: "tram.fill"),
        SleepCategory(id: .urban, name: "城市", symbol: "car.fill"),
        SleepCategory(id: .noise, name: "噪声", symbol: "waveform"),
        SleepCategory(id: .piano, name: "钢琴", symbol: "pianokeys"),
    ]

    /// 84 条全量（按胶囊分类顺序：nature → rain → animals → things → places → transport → urban → noise）。
    public static let all: [SleepSound] = natureSounds + rainSounds + animalsSounds + thingsSounds
        + placesSounds + transportSounds + urbanSounds + noiseSounds

    private static let lookup: [SleepSoundID: SleepSound] = Dictionary(
        uniqueKeysWithValues: all.map { ($0.id, $0) }
    )

    public static func find(_ id: SleepSoundID) -> SleepSound? { lookup[id] }

    public static func sounds(in category: SleepCategoryID) -> [SleepSound] {
        all.filter { $0.category == category }
    }

    public static func category(_ id: SleepCategoryID) -> SleepCategory? {
        categories.first { $0.id == id }
    }

    /// 旧版 6 套内置组合（D5：保留旧 6 套；caption 为手写诗意文案；内置不落盘）。
    public static let builtInPresets: [SleepPreset] = [
        SleepPreset(id: "rainy-night", name: "雨夜", caption: "大雨 + 远雷 + 窗上的雨", mix: [
            SleepMixItem(soundID: "heavy-rain", volume: 0.70),
            SleepMixItem(soundID: "thunder", volume: 0.25),
            SleepMixItem(soundID: "rain-on-window", volume: 0.45),
        ], isCustom: false),
        SleepPreset(id: "seaside", name: "海边", caption: "浪 + 风 + 远处海鸥", mix: [
            SleepMixItem(soundID: "waves", volume: 0.80),
            SleepMixItem(soundID: "wind", volume: 0.30),
            SleepMixItem(soundID: "seagulls", volume: 0.12),
        ], isCustom: false),
        SleepPreset(id: "forest-night", name: "森林夜", caption: "虫鸣 + 树梢风 + 猫头鹰", mix: [
            SleepMixItem(soundID: "crickets", volume: 0.60),
            SleepMixItem(soundID: "wind-in-trees", volume: 0.45),
            SleepMixItem(soundID: "owl", volume: 0.18),
        ], isCustom: false),
        SleepPreset(id: "fireplace", name: "壁炉", caption: "柴火 + 窗外风", mix: [
            SleepMixItem(soundID: "campfire", volume: 0.80),
            SleepMixItem(soundID: "howling-wind", volume: 0.20),
        ], isCustom: false),
        SleepPreset(id: "journey", name: "旅途", caption: "车厢 + 车窗上的雨", mix: [
            SleepMixItem(soundID: "train", volume: 0.70),
            SleepMixItem(soundID: "rain-on-window", volume: 0.35),
        ], isCustom: false),
        SleepPreset(id: "deep-sleep", name: "深睡", caption: "棕噪铺底 + 帐篷雨", mix: [
            SleepMixItem(soundID: "brown-noise", volume: 0.55),
            SleepMixItem(soundID: "rain-on-tent", volume: 0.40),
            SleepMixItem(soundID: "campfire", volume: 0.15),
        ], isCustom: false),
    ]
}
