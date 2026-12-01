// r322 迷你自测（2026-12-01）：原唱证据（网易 originCoverType / 酷狗 is_original）
// 本机 WSL 的 zlib 桩跑不通，官方 SelfTest 会在歌词解密那节中止；这里只跑本轮新增断言。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— 网易 song/detail 解析")
let neteaseCover: [String: Any] = [
    "id": 2026812798,
    "name": "谁",
    "originCoverType": 2,
    "originSongSimpleData": [
        "songId": 566436427,
        "name": "谁 (Live版)",
        "artists": [["id": 13022016, "name": "廖俊涛"]],
    ],
]
let neCover = NeteaseSearchAdapter.originalInfo(fromDetail: neteaseCover)
check("网易 2 = 翻唱", neCover?.mark == .cover)
check("网易 2 带出原唱歌手", neCover?.artist == "廖俊涛", "got=\(neCover?.artist ?? "nil")")
check("网易 2 带出原唱 songId", neCover?.platformID == "566436427")
check("网易 1 = 原唱",
      NeteaseSearchAdapter.originalInfo(fromDetail: ["id": 566436427,
                                                     "originCoverType": 1])?.mark == .original)
check("网易没字段 → 不知道",
      NeteaseSearchAdapter.originalInfo(fromDetail: ["id": 1, "name": "谁"]) == nil)
check("网易 0 且无原唱数据 → 不知道",
      NeteaseSearchAdapter.originalInfo(fromDetail: ["id": 1, "originCoverType": 0]) == nil)

print("— 酷狗搜索 trans_param.is_original")
func kgItem(_ raw: Int?) -> [String: Any] {
    guard let raw else { return ["songname": "谁", "hash": "h"] }
    return ["songname": "谁", "hash": "h", "trans_param": ["is_original": raw]]
}
check("酷狗 1 = 原唱", KugouSearchAdapter.originalInfo(fromSearchItem: kgItem(1))?.mark == .original)
check("酷狗 2 = 翻唱（葵葵子这条）",
      KugouSearchAdapter.originalInfo(fromSearchItem: kgItem(2))?.mark == .cover)
check("酷狗 4 = 版本",
      KugouSearchAdapter.originalInfo(fromSearchItem: kgItem(4))?.mark == .variant)
check("酷狗 0 = 不知道", KugouSearchAdapter.originalInfo(fromSearchItem: kgItem(0)) == nil)
check("酷狗没字段 = 不知道", KugouSearchAdapter.originalInfo(fromSearchItem: kgItem(nil)) == nil)
check("酷狗顶层 isoriginal=1 兜底",
      KugouSearchAdapter.originalInfo(fromSearchItem: ["songname": "谁", "hash": "h",
                                                       "isoriginal": 1])?.mark == .original)

print("— 结果卡标签（防回归：不许再凭歌手推原唱）")
let playableCover = Song.make(platform: .kugou, platformID: "kuikui", name: "谁",
                              singer: "葵葵子", album: "", duration: 277, picURL: nil)
check("没有平台标注 → 不标（旧版这里会返回原唱）",
      OriginalRules.recognizeBadge(original: nil, channelSaysCover: false,
                                   candidateLooksVariant: false) == nil)
check("这条歌本身也没有 original", OriginalRules.searchBadge(playableCover) == nil)
check("确认翻唱但不知道原唱 → 「翻唱」",
      OriginalRules.recognizeBadge(original: OriginalInfo(source: "kugou", mark: .cover),
                                   channelSaysCover: false,
                                   candidateLooksVariant: false) == "翻唱")
check("确认翻唱 + 知道原唱 → 「翻唱 · 原唱：廖俊涛」",
      OriginalRules.recognizeBadge(original: OriginalInfo(source: "netease", mark: .cover,
                                                          artist: "廖俊涛"),
                                   channelSaysCover: false,
                                   candidateLooksVariant: false) == "翻唱 · 原唱：廖俊涛")
check("平台标原唱 → 「原唱」",
      OriginalRules.recognizeBadge(original: OriginalInfo(source: "netease", mark: .original),
                                   channelSaysCover: false,
                                   candidateLooksVariant: false) == "原唱")
check("通道标翻唱 → 「翻唱」",
      OriginalRules.recognizeBadge(original: nil, channelSaysCover: true,
                                   candidateLooksVariant: false) == "翻唱")
check("歌名像版本 → 「版本」",
      OriginalRules.recognizeBadge(original: nil, channelSaysCover: false,
                                   candidateLooksVariant: true) == "版本")

print("— 搜索：同曲原唱前置 / 跨平台继承 / 其他版本标签")
let coverSong = Song.make(platform: .kugou, platformID: "k1", name: "谁", singer: "葵葵子",
                          album: "", duration: 277, picURL: nil,
                          original: OriginalInfo(source: "kugou", mark: .cover))
let otherSong = Song.make(platform: .qq, platformID: "q1", name: "晴天", singer: "周杰伦",
                          album: "叶惠美", duration: 269, picURL: nil)
let originalSong = Song.make(platform: .netease, platformID: "n1", name: "谁", singer: "廖俊涛",
                             album: "这个人创作LIVE现场辑", duration: 254, picURL: nil,
                             original: OriginalInfo(source: "netease", mark: .original))

let promoted = OriginalRules.promote([coverSong, otherSong, originalSong])
check("确认原唱被前置到这一组第一位", promoted.first?.id == originalSong.id)
check("别的歌的位置不动（晴天仍在中间）", promoted.count == 3 && promoted[1].id == otherSong.id)
check("没有原唱的组保持原样",
      OriginalRules.promote([coverSong, otherSong]).map(\.id) == [coverSong.id, otherSong.id])

let qqCopy = Song.make(platform: .qq, platformID: "q9", name: "谁", singer: "葵葵子",
                       album: "", duration: 277, picURL: nil)
let inherited = OriginalRules.inherit([coverSong, qqCopy])
check("酷狗标的翻唱传到 QQ 副本上",
      inherited.first(where: { $0.id == qqCopy.id })?.original?.mark == .cover)
check("已经有结论的不被覆盖",
      inherited.first(where: { $0.id == coverSong.id })?.original?.mark == .cover)
check("歌名不同不继承",
      OriginalRules.inherit([coverSong, otherSong])
        .first(where: { $0.id == otherSong.id })?.original == nil)

check("只给平台标了原唱的那一行打标签",
      OriginalRules.confirmedOriginalID(in: [coverSong, originalSong,
          Song.make(platform: .qq, platformID: "q2", name: "谁", singer: "王贰浪",
                    album: "谁", duration: 209, picURL: nil)]) == originalSong.id)
check("一条都没标 → 不标",
      OriginalRules.confirmedOriginalID(in: [coverSong,
          Song.make(platform: .qq, platformID: "q3", name: "谁", singer: "廖俊涛",
                    album: "", duration: 254, picURL: nil)]) == nil)

print("\n通过 \(pass) / 失败 \(fail.count)")
for f in fail { print("  ✗ \(f)") }
exit(fail.isEmpty ? 0 : 1)
