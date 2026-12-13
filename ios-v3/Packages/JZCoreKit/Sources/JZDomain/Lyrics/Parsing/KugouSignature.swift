import Foundation
import JZCore

/// 酷狗接口签名（照旧线 `LddcLyrics.kgQuery` 逐字节移植）。
/// `md5(salt + 排序后 key=value 直拼 + salt)`；`Lyric` 模块只追加 appid/clientver，
/// 搜索模块追加全套公共参数。签名失配不会报错、只会永远取不到词，所以这条必须有向量测试。
public enum KugouSignature {
    public static let salt = "LnT6xpN3khm36zse0QzvmgTZ3waWdRSA"

    public static func query(params: [(String, String)], module: String, mid: String,
                             clientTime: Int, dfid: String = "-") -> String {
        var all = params
        if module == "Lyric" {
            all.append(("appid", "3116"))
            all.append(("clientver", "11070"))
        } else {
            all.append(("userid", "0"))
            all.append(("appid", "3116"))
            all.append(("token", ""))
            all.append(("clienttime", String(clientTime)))
            all.append(("iscorrection", "1"))
            all.append(("uuid", "-"))
            all.append(("mid", mid))
            all.append(("dfid", dfid))
            all.append(("clientver", "11070"))
            all.append(("platform", "AndroidFilter"))
        }
        let sorted = all.sorted { $0.0 < $1.0 }
        let plain = sorted.map { "\($0.0)=\($0.1)" }.joined()
        let signature = Digest.md5Hex(salt + plain + salt)
        let encoded = sorted.map { "\($0.0)=\(percentEncode($0.1))" }.joined(separator: "&")
        return encoded + "&signature=" + signature
    }

    public static func percentEncode(_ value: String) -> String {
        let unreserved = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~".utf8)
        var out = ""
        for byte in value.utf8 {
            if unreserved.contains(byte) {
                out.append(Character(UnicodeScalar(byte)))
            } else {
                out.append(String(format: "%%%02X", byte))
            }
        }
        return out
    }
}
