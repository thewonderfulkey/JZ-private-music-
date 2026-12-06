// 2026-12-06（A 方案）：QQ 搜索移动端点优先的纯逻辑断言
// 只验 URL / 解析 / 超时分配；网络行为由真机验证，不在本文件里打请求。
import Foundation

var pass = 0
var fail: [String] = []

func check(_ name: String, _ ok: Bool, _ extra: String = "") {
    if ok { pass += 1; print("  ✓ \(name)") }
    else { fail.append("\(name) \(extra)"); print("  ✗ \(name)  ← \(extra)") }
}

print("— QQ 搜索：第一腿走 shc 移动端点")
let u = QQSearchAdapter.mobileURL(keyword: "晴天", limit: 20, page: 1)
check("端点正确", u.contains("shc.y.qq.com/soso/fcgi-bin/search_for_qq_cp"), u)
check("带 from=android", u.contains("from=android"), u)
check("关键词 URL 编码", u.contains("w=%E6%99%B4%E5%A4%A9"), u)
check("页码/条数", u.contains("p=1") && u.contains("n=20"), u)

let capped = QQSearchAdapter.mobileURL(keyword: "x", limit: 999, page: 0)
check("limit 夹到 50、page 夹到 1", capped.contains("n=50") && capped.contains("p=1"), capped)

print("— QQ 搜索：第二腿仍是 c.y 网页")
let web = QQSearchAdapter.webURL(keyword: "晴天", limit: 20, page: 2)
check("c.y 网页端点", web.contains("c.y.qq.com/soso/fcgi-bin/client_search_cp"), web)
check("第二腿页码", web.contains("p=2"), web)

print("— QQ 搜索：超时分配 2/3/2，总 7s")
check("shc 2s", QQSearchAdapter.mobileTimeout == 2, "\(QQSearchAdapter.mobileTimeout)")
check("c.y 3s", QQSearchAdapter.webTimeout == 3, "\(QQSearchAdapter.webTimeout)")
check("第 1 页用 shc", QQSearchAdapter.usesMobileFirst(page: 1))
check("翻页直接走 c.y（shc 分页未验）", !QQSearchAdapter.usesMobileFirst(page: 2))

print("— QQ 搜索：两条腿共用 parse")
let fixture: [String: Any] = [
    "code": 0,
    "data": ["song": ["list": [[
        "songname": "晴天",
        "songmid": "0039MnYb0qxYhV",
        "singer": [["name": "周杰伦"]],
        "albumname": "叶惠美",
        "albummid": "000MkMni19ClKG",
        "interval": 269
    ]]]]
]
let songs = QQSearchAdapter.parse(fixture)
check("解析出 1 首", songs?.count == 1, "\(songs?.count ?? -1)")
check("mid 正确", songs?.first?.platformID == "0039MnYb0qxYhV", songs?.first?.platformID ?? "nil")
check("专辑正确", songs?.first?.album == "叶惠美", songs?.first?.album ?? "nil")
check("时长正确", songs?.first?.durationSec == 269, "\(songs?.first?.durationSec ?? -1)")
check("封面拼装", songs?.first?.picURL?.contains("000MkMni19ClKG") == true,
      songs?.first?.picURL ?? "nil")

let codeErr: [String: Any] = ["code": 1, "data": ["song": ["list": []]]]
check("code != 0 当失败", QQSearchAdapter.parse(codeErr) == nil)
let empty: [String: Any] = ["code": 0, "data": ["song": ["list": []]]]
check("空 list 当失败", QQSearchAdapter.parse(empty) == nil)

print("\n结果：通过 \(pass) / 失败 \(fail.count)")
