// r385 迷你自测（2026-12-07 v2.4.193）：广场翻页闸 + 第一页去重
//   2026-12-07 下滑闪退那一轮加的。测的是 KuwoPlaylist.SquareMerge 三条纯函数，
//   不拉起 UI、不发网络。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

func sq(_ id: String, _ name: String) -> KuwoPlaylist.Summary {
    KuwoPlaylist.Summary(id: id, name: name, cover: "", creator: "",
                         songCount: 10, playCount: 100)
}

print("— 第一页去重")
let page = [sq("a", "A"), sq("b", "B"), sq("a", "A2"), sq("c", "C")]
let deduped = KuwoPlaylist.SquareMerge.dedup(page)
check("去重后 3 条", deduped.count == 3)
check("重复 id 保留第一次出现的名字", deduped.first { $0.id == "a" }?.name == "A")
check("去重保序", deduped.map(\.id) == ["a", "b", "c"])

print("— 翻页合并")
let merged = KuwoPlaylist.SquareMerge.merge([sq("a", "A"), sq("b", "B")],
                                            [sq("b", "B2"), sq("c", "C")])
check("合并后 3 条", merged.count == 3)
check("重复项不追加、保留老的那条", merged.first { $0.id == "b" }?.name == "B")
check("合并保序", merged.map(\.id) == ["a", "b", "c"])

print("— 翻页闸")
check("没请求过的页 → 发",
      KuwoPlaylist.SquareMerge.shouldRequest(page: 2, requested: [1], hasMore: true, loading: false))
check("已请求过的页 → 不发",
      !KuwoPlaylist.SquareMerge.shouldRequest(page: 2, requested: [1, 2], hasMore: true, loading: false))
check("正在加载 → 不发",
      !KuwoPlaylist.SquareMerge.shouldRequest(page: 3, requested: [1], hasMore: true, loading: true))
check("没有更多 → 不发",
      !KuwoPlaylist.SquareMerge.shouldRequest(page: 2, requested: [1], hasMore: false, loading: false))

print("\n结果：通过 \(pass) / 失败 \(fail.count)")
if !fail.isEmpty {
    for f in fail { print("  FAIL: \(f)") }
    exit(1)
}
exit(0)
