// r476 迷你自测（2026-12-12 v2.4.228）：本轮新增的三件结构闸
//   ① 体积/码率合理性：5300kbps 的 MP3、94MB 的 142 秒歌，必须判死
//   ② 真无损兜底：MP3 不能因为 kbps 高就冒充无损
//   ③ 失败后换不换歌：没网 / 用户亲手点的歌，不许自动跳
// 为什么单独编：本机 WSL 的 zlib 桩跑不通，官方 SelfTest 会在歌词解密那节中止。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

func src(url: String = "https://x/y.mp3",
         backend: String = "test",
         quality: QualityLevel = .high,
         format: String = "mp3",
         kbps: Int64 = 0,
         bytes: Int64 = 0) -> StreamSource {
    var s = StreamSource(url: url, backendName: backend, platform: .netease,
                         quality: quality, format: format, note: "")
    s.kbps = kbps
    s.totalBytes = bytes
    return s
}

print("— ① 体积/码率合理性（真机 妖狐酷我 MP3 5300kbps / 94744628B / 142s）")
let bogus = src(quality: .high, format: "mp3", kbps: 5300, bytes: 94_744_628)
check("5300kbps 的 MP3 不合法", !PlaybackSourceSanity.isPlausible(bogus, songDurationSec: 142))
check("94MB 反推 5338kbps 不合法",
      !PlaybackSourceSanity.isPlausible(src(bytes: 94_744_628), songDurationSec: 142))
check("320kbps / 5.5MB / 142s 合法",
      PlaybackSourceSanity.isPlausible(src(kbps: 320, bytes: 5_680_000), songDurationSec: 142))
check("真 FLAC 900kbps / 26MB / 240s 合法",
      PlaybackSourceSanity.isPlausible(src(quality: .lossless, format: "flac",
                                           kbps: 900, bytes: 26_000_000),
                                       songDurationSec: 240))
check("码率未知、体积未知 → 不误杀",
      PlaybackSourceSanity.isPlausible(src(), songDurationSec: 142))

print("— ② 真无损兜底：高码率 MP3 不许冒充无损")
check("MP3 5300kbps（quality=lossless）不是真无损",
      !PlaybackSourceSanity.isTrueLossless(src(quality: .lossless, format: "mp3", kbps: 5300)))
check("FLAC 900kbps 是真无损",
      PlaybackSourceSanity.isTrueLossless(src(quality: .high, format: "flac", kbps: 900)))
check("M4A 96kbps 不是无损",
      !PlaybackSourceSanity.isTrueLossless(src(quality: .standard, format: "m4a", kbps: 96)))
check("5300kbps MP3 即使 allowLossless 也不可播",
      !PlaybackQualityRules.isUsable(bogus, songDurationSec: 142, allowLossless: true))
check("真 FLAC 在 allowLossless 下可播",
      PlaybackQualityRules.isUsable(src(quality: .high, format: "flac", kbps: 900),
                                    songDurationSec: 240, allowLossless: true))

print("— ③ 失败后换不换歌")
check("没网 + 自动续播 → 不换",
      !PlaybackRules.shouldAdvanceAfterFailure(kind: .offline, userInitiated: false,
                                               consecutiveSkips: 1, limit: 2))
check("没网 + 用户点歌 → 不换",
      !PlaybackRules.shouldAdvanceAfterFailure(kind: .offline, userInitiated: true,
                                               consecutiveSkips: 1, limit: 2))
check("无源 + 用户点歌 → 不换（停在原曲给重试）",
      !PlaybackRules.shouldAdvanceAfterFailure(kind: .noSource, userInitiated: true,
                                               consecutiveSkips: 1, limit: 2))
check("无源 + 自动续播第 1 首 → 换",
      PlaybackRules.shouldAdvanceAfterFailure(kind: .noSource, userInitiated: false,
                                              consecutiveSkips: 1, limit: 2))
check("无源 + 自动续播到上限 → 停",
      !PlaybackRules.shouldAdvanceAfterFailure(kind: .noSource, userInitiated: false,
                                               consecutiveSkips: 2, limit: 2))

print("")
print("结果：通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    for f in fail { print("  FAIL: \(f)") }
    exit(1)
}
exit(0)
