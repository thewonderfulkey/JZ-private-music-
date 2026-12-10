import Foundation

// 2026-12-10（老板第三次报《雨爱》）：只跑这一轮新增的四条断言，避免整份 SelfTest
// 在本机 WSL 的 zlib 桩上中止（见 run_mini_assertions.sh 的说明）。

var pass = 0
var fail = 0
func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok {
        pass += 1
        print("  ✅ \(name)")
    } else {
        fail += 1
        print("  ❌ \(name) \(extra)")
    }
}

func song(_ platform: MusicPlatform, _ name: String, _ singer: String,
          album: String = "", dur: Int = 269, id: String = UUID().uuidString) -> Song {
    Song(platform: platform, platformID: id, name: name, singer: singer,
         album: album, duration: Double(dur), picURL: nil)
}

print("== 《雨爱》版本闸 ==")

let yuai = song(.netease, "雨爱", "杨丞琳", album: "雨爱", dur: 260, id: "yuai_ne")
let yuaiMale = song(.kuwo, "雨爱 (高品质男声)", "杨丞琳",
                    album: "雨爱", dur: 260, id: "yuai_kw_male")

check("版本类认得出「高品质男声」",
      NameMatch.versionClass("雨爱 (高品质男声)") == ["lang", "quality"],
      "got=\(NameMatch.versionClass("雨爱 (高品质男声)"))")
check("原唱 vs「(高品质男声)」→ 拒",
      !NameMatch.sameRecording(src: yuai, cand: yuaiMale))
check("原唱 vs 原唱（另一平台）→ 通过（不能把原唱也误杀）",
      NameMatch.sameRecording(src: yuai,
                              cand: song(.kuwo, "雨爱", "杨丞琳",
                                         album: "雨爱", dur: 260, id: "yuai_kw")))

let seed = TrackSeed(title: "雨爱", singer: "杨丞琳", album: "雨爱")
check("榜单种子闸：这份候选 → .versionGate",
      TrackSeedMatch.rejectReason(seed: seed, candidate: yuaiMale) == .versionGate,
      "got=\(String(describing: TrackSeedMatch.rejectReason(seed: seed, candidate: yuaiMale)))")

print("通过 \(pass) / 失败 \(fail)")
exit(fail == 0 ? 0 : 1)
