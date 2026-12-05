// r341 迷你自测（2026-12-05 v2.4.163）：歌里有几位就几行（第五十九轮）
//
// 老板 12:49 录屏：`Aqu3ra/月見ヤチヨ (cv.早見沙織)/超かぐや姫！` 三位歌手，
// 选人卡只出 2 行——以前是"查到档案才加一行"，查不到的整行消失。
// 现在：名字先全部摆出来，档案到了再填；查不到标「未收录」，点它走搜索。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 歌手串拆名字：歌里有几位就是几位")
let three = ArtistSearchRules.uniqueTapNames("Aqu3ra/月見ヤチヨ (cv.早見沙織)/超かぐや姫！")
check("3 段拆成 3 位", three.count == 3, "\(three)")
check("顺序不变", three == ["Aqu3ra", "月見ヤチヨ (cv.早見沙織)", "超かぐや姫！"], "\(three)")
check("顿号也认",
      ArtistSearchRules.uniqueTapNames("周杰伦、袁咏琳").count == 2)
check("繁简重复算同一个人",
      ArtistSearchRules.uniqueTapNames("周杰倫/周杰伦").count == 1,
      "\(ArtistSearchRules.uniqueTapNames("周杰倫/周杰伦"))")
check("空白段丢掉", ArtistSearchRules.uniqueTapNames("周杰伦//袁咏琳/ ").count == 2)
check("上限生效（防脏串刷接口）",
      ArtistSearchRules.uniqueTapNames((1...20).map { "歌手\($0)" }.joined(separator: "/")).count == 12)

print("— 未收录歌手的头像：只认确实挂他名字的记录")
let soloRecord: [String: String] = ["ARTIST": "超かぐや姫！", "SONGNAME": "星降る海",
                                    "web_artistpic_short": "240/solo.jpg"]
let duetRecord: [String: String] = ["ARTIST": "Aqu3ra&超かぐや姫！", "SONGNAME": "别的歌",
                                    "web_artistpic_short": "240/duet.jpg"]
let otherRecord: [String: String] = ["ARTIST": "Aqu3ra&早見沙織", "SONGNAME": "星降る海",
                                     "web_artistpic_short": "240/other.jpg"]

check("单人记录优先（那张通常是他本人）",
      ArtistSearchRules.songCover(records: [duetRecord, soloRecord, otherRecord],
                                  artistName: "超かぐや姫！")
          == "https://img1.kuwo.cn/star/starheads/240/solo.jpg",
      ArtistSearchRules.songCover(records: [duetRecord, soloRecord], artistName: "超かぐや姫！") ?? "nil")
check("只有合唱记录时用合唱那张（兜底）",
      ArtistSearchRules.songCover(records: [duetRecord, otherRecord], artistName: "超かぐや姫！")
          == "https://img1.kuwo.cn/star/starheads/240/duet.jpg")
check("一条都没挂他 → nil（调用方退当前歌封面，别贴别人的脸）",
      ArtistSearchRules.songCover(records: [otherRecord], artistName: "超かぐや姫！") == nil)
check("繁简不影响认人",
      ArtistSearchRules.songCover(records: [soloRecord], artistName: "超かぐや姫") != nil)

print("")
print("通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    print("--- failures ---")
    for f in fail { print("  " + f) }
    exit(1)
}
