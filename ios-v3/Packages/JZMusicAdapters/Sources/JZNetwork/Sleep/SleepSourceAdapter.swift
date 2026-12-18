import Foundation
import JZCore
import JZDomain

/// 助眠在线音源适配器（U13 隔离：全仓唯一出现源域名与 URL 模板的位置）。
///
/// 只生成 URL，不发请求；`SleepCatalog` 只存相对 `path`（`/sounds/<category>/<id>.<ext>`）。
/// 换 CDN/换源只改 `baseURL` 与本文的路径校验，其余层不感知源。
public struct SleepSourceAdapter: SleepSourceAdapting {
    /// 旧版唯一音源；换源只改这一处。
    public static let baseURL = URL(string: "https://moodist.mvze.net")!

    public init() {}

    /// `baseURL + sound.path`。
    /// 非法 path（非 `/sounds/` 开头、含 `..`/`//`/查询/片段/反斜杠/空白，或拼出的 URL 非 https/异 host）
    /// 抛 `AppFailure.unknown("sleep-url")`，不静默返回坏地址。
    public func url(for sound: SleepSound) throws(AppFailure) -> URL {
        guard Self.isValid(path: sound.path),
              let url = URL(string: Self.baseURL.absoluteString + sound.path),
              url.scheme == Self.baseURL.scheme,
              url.host == Self.baseURL.host else {
            throw AppFailure.unknown("sleep-url")
        }
        return url
    }

    private static func isValid(path: String) -> Bool {
        let prefix = "/sounds/"
        guard path.hasPrefix(prefix), path.count > prefix.count else { return false }
        guard !path.contains(".."), !path.contains("//"), !path.contains("?"),
              !path.contains("#"), !path.contains("\\") else { return false }
        return path.rangeOfCharacter(from: .whitespacesAndNewlines) == nil
    }
}
