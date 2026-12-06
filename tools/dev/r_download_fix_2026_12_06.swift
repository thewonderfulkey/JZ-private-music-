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

print("\n结果：通过 \(pass) / 失败 \(fail.count)")
