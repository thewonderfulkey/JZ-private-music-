import Foundation

// MARK: - 识曲候选（两条通道归一化后的同一种形状）
//
// 与 Android `RecognizeAdapter.Hit` 同字段：除了搜索要用的歌名/歌手/专辑，
// 还带上指纹服务给出的证据（通道来源、通道内位次、时长、酷狗的 is_original）。
struct RecognizeCandidate: Hashable {
    let title: String
    let artist: String
    let album: String
    /// 0 = 通道没给
    let durationSec: Int
    /// kugou / netease
    let source: String
    /// 通道内位次（0 = 该通道第一条）。**现在它就是结论**，见 `RecognizeScore.ordered`
    let rank: Int
    /// 仅酷狗：1 原唱 / 2 翻唱·他人版本 / 4 原唱但非录音室 / 0 未知 / -1 通道不提供
    let isOriginal: Int
}

// MARK: - 识曲顺序（2026-12-01 第三轮：把打分整段删掉）
//
// 老板拍的板：
//   「不如直接使用原始的识别，不要打分规则了，第一名的直接返回，剩下的放到其他版本。
//     因为指纹识别接口也是被官方排序过的，我们由于没有历史用户使用数据，是不如人家排的准的。」
//
// 为什么我们认了：那套 8 因子打分（原唱 +45 / 翻唱 −30 / 专辑==歌名 −20 / 有专辑 +15 …）
// 在真机上把**正确答案**（曲肖冰《谁》277s）打到 −29 分、排到第 4；
// 而它的对手（巡演现场版 83 分、DJ 版 34 分）全靠"有专辑名"和"标了原唱"赢的。
// 我们没有任何用户行为数据，硬编权重只会把官方的排序越改越歪。
//
// 现在的口径（就三条，没有别的）：
//   ① 酷狗有结果 → 直接用它的 `data[]` 原序，一个都不重排；
//   ② 酷狗没有结果 → 用网易的（同样按它自己的顺序）；
//   ③ 两边都没有 → 空数组 = 没听出来。
//
// 唯一保留的"顺序"逻辑不在这里，在 `RecognizeView.resolveVersions`：
// 按这个顺序逐条去解析成**可播的** Song，第一条解析成功的当主结果——
// 那是"能不能播"的兜底，不是重新排序。
enum RecognizeScore {

    static let sourceKugou = "kugou"
    static let sourceNetease = "netease"

    /// 官方顺序即结论
    static func ordered(kugou: [RecognizeCandidate],
                        netease: [RecognizeCandidate]) -> [RecognizeCandidate] {
        let primary = kugou.filter { !isBlank($0.title) }
        if !primary.isEmpty { return primary }
        return netease.filter { !isBlank($0.title) }
    }

    private static func isBlank(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
