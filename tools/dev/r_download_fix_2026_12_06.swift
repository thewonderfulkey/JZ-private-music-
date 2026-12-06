// 2026-12-06：0:00 换源循环 + 无损截断闸的纯逻辑断言
// 只验判定，不发请求；真机行为由录屏/实机验证。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 本地文件失败路径：必须和播放缓存分开")
check("本地文件不是播放缓存",
      PlaybackCacheRules.isDownloadedLocalSource("本地文件")
        && !PlaybackCacheRules.isCacheBackedLocalSource("本地文件"))
check("播放缓存仍按播放缓存处理",
      PlaybackCacheRules.isCacheBackedLocalSource("播放缓存")
        && !PlaybackCacheRules.isDownloadedLocalSource("播放缓存"))

print("— 无损最小体积：截断的 FLAC 不能标“已下载”")
let tiny = DownloadIntegrityRules.Facts(container: "flac", durationSec: 229.5,
                                        bytes: 5_000_000)
if case .reject(let r) = DownloadIntegrityRules.check(
    facts: tiny, displayedTitle: "See You Again", displayedSinger: "Wiz Khalifa",
    displayedDurationSec: 229, matchedName: nil, matchedSinger: nil,
    expectedBytes: 0, isLossless: true) {
    check("5MB 的“无损” → 拒", r.contains("不完整"), r)
} else {
    check("5MB 的“无损” → 拒", false)
}

let full = DownloadIntegrityRules.Facts(container: "flac", durationSec: 229.53,
                                        bytes: 22_898_323)
check("22.9MB / 229.5s 的真无损 → 放行",
      DownloadIntegrityRules.check(
        facts: full, displayedTitle: "See You Again", displayedSinger: "Wiz Khalifa",
        displayedDurationSec: 229, matchedName: nil, matchedSinger: nil,
        expectedBytes: 0, isLossless: true) == .ok(229.53))

print("— 320k 兜底：预检按候选自己的档位，不按“无损”规则")
let mp3_320 = StreamSource(url: "https://example.com/a.mp3", backendName: "meting 网易",
                           platform: .netease, quality: .high, format: "mp3",
                           note: "", directId: false, kbps: 320,
                           totalBytes: 9_183_652, rangeOK: true)
check("320k 源按 320k 预检通过（能进兜底）",
      DownloadPreflight.check(mp3_320, want: .high, durationSec: 229).ok)
check("同一源按无损预检被拒（只用于精确档）",
      !DownloadPreflight.check(mp3_320, want: .lossless, durationSec: 229).ok)

print("— 下载全源：QQ 两腿按 mid 去重，不再被坏 mid 独吞")
let qqBad = Song.make(platform: .qq, platformID: "004PgwF51nV0bL",
                      name: "See You Again", singer: "Wiz Khalifa/Charlie Puth",
                      album: "See You Again", duration: 229, picURL: nil)
let qqGood = Song.make(platform: .qq, platformID: "0015PIgd3dVsjL",
                       name: "See You Again", singer: "Wiz Khalifa/Charlie Puth",
                       album: "Furious 7", duration: 229, picURL: nil)
let merged = QQSearchAdapter.mergeByMid([qqBad, qqGood, qqBad], limit: 10)
check("shc + c.y 两条腿都保留（按 mid 去重）",
      merged.count == 2
        && merged.map { $0.platformID } == [qqBad.platformID, qqGood.platformID],
      "merged=\(merged.map { $0.platformID })")
check("坏 mid 不会再是唯一条目",
      merged.contains { $0.platformID == qqGood.platformID })

print("— 本地优先：同一录音的标题括号/歌手分隔符差异")
let local = Song.make(platform: .kugou, platformID: "local",
                      name: "See You Again (feat. Charlie Puth)",
                      singer: "Wiz Khalifa、Charlie Puth",
                      album: "Furious 7 (Original Motion Picture Soundtrack)",
                      duration: 229, picURL: nil)
check("feat 括号 + 歌手分隔符 + 专辑不同 → 认同一首",
      FavoriteRules.isSameRecording(local, qqBad))

print("— 下载全源：搜索词必须有“只搜歌名”兜底")
let qs = SearchQueryVariants.downloadQueries(name: "See You Again",
                                             singer: "Wiz Khalifa/Charlie Puth")
check("无括号歌名也生成 title-only 搜索词",
      qs.contains("See You Again"), "queries=\(qs)")
check("歌名+歌手仍是第一条", qs.first?.hasPrefix("See You Again ") == true,
      "queries=\(qs)")
check("普通 queries 不新增播放搜索词（速度不变）",
      SearchQueryVariants.queries(name: "See You Again",
                                  singer: "Wiz Khalifa/Charlie Puth").count == 1)

print("\n结果：通过 \(pass) / 失败 \(fail.count)")

