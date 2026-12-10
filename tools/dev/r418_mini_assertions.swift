import Foundation

// 2026-12-10（老板 17:44 录屏）：开屏"换成静态"这件事本身要被钉住。
// 只跑这一轮新增的断言，避免整份 SelfTest 在本机 WSL 的 zlib 桩上中止。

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

print("== 静态开屏（SplashTimeline.still）==")

check("头梁画满", SplashTimeline.still.band == 1,
      "band=\(SplashTimeline.still.band)")
check("两只耳罩都落位", SplashTimeline.still.cupLeft == 1 && SplashTimeline.still.cupRight == 1,
      "cup=\(SplashTimeline.still.cupLeft)/\(SplashTimeline.still.cupRight)")
check("进场柔化已到 1（不是半透明的半成品）", SplashTimeline.still.entrance == 1,
      "entrance=\(SplashTimeline.still.entrance)")
check("没有声波（静态画面不许有横向荡开的弧）",
      SplashTimeline.still.wave1 == 0 && SplashTimeline.still.wave2 == 0)
check("没有轻顶", SplashTimeline.still.thump == 0)
check("没有淡出（退场由 reveal 驱动，不在这份快照里）",
      SplashTimeline.still.exit == 0 && SplashTimeline.still.markOpacity == 1)

print("== 静态开屏的时长 ==")

check("停 0.4–0.9s", SplashTimeline.stillHold >= 0.4 && SplashTimeline.stillHold <= 0.9,
      "stillHold=\(SplashTimeline.stillHold)")
check("起拍到交棒 ≤ 1.1s", SplashTimeline.stillTotal <= 1.1,
      "stillTotal=\(SplashTimeline.stillTotal)")
check("比逐帧版短（换静态的目的之一就是别让人等）",
      SplashTimeline.stillTotal < SplashTimeline.total,
      "still=\(SplashTimeline.stillTotal) anim=\(SplashTimeline.total)")

print("")
print("通过 \(pass) / 失败 \(fail)")
exit(fail == 0 ? 0 : 1)
