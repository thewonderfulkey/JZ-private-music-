import Foundation

/// 深链落点（K4；FR-APP-012）。`about` 没有深链，所以不在路由表里。
public enum AppLinkRoute: Equatable, Sendable {
    case discover
    case favorites
    case recognize
    case downloads
    case settings
    case search(String?)
    case player
}

/// 解析结果：`isKnown == false` 表示本 scheme 但目标未知/参数坏了，调用方落到发现页并提示。
public struct AppLinkRequest: Equatable, Sendable {
    public let route: AppLinkRoute
    public let isKnown: Bool

    public init(route: AppLinkRoute, isKnown: Bool) {
        self.route = route
        self.isKnown = isKnown
    }
}

/// 深链 scheme、URL 构造与解析的唯一出处（G28 R5：`jzmusic://` 字面量只允许出现在本文件）。
///
/// 路由表：`jzmusic://discover|favorites|recognize|downloads|settings|search?q=|player`。
/// 非本 scheme 一律返回 nil（交给系统/其它 App 继续处理）；本 scheme 的未知目标或坏百分号编码
/// 回落到 `.discover` + `isKnown: false`，由路由层显示 `unknownNotice`，不白屏。
public enum AppLinkPolicy {
    public static let scheme: String = "jzmusic"
    public static let unknownNotice = "这个链接没有对应页面，已回到发现页"

    private static let targetDiscover = "discover"
    private static let targetFavorites = "favorites"
    private static let targetRecognize = "recognize"
    private static let targetDownloads = "downloads"
    private static let targetSettings = "settings"
    private static let targetSearch = "search"
    private static let targetPlayer = "player"

    private static let queryKey = "q"
    private static let pairSeparator: Character = "&"
    private static let keyValueSeparator: Character = "="
    private static let pathSeparator: Character = "/"
    private static let percentByte: UInt8 = 0x25
    private static let hexRadix: UInt8 = 16
    private static let hexLetterOffset: UInt8 = 10
    private static let asciiZero: UInt8 = 0x30
    private static let asciiNine: UInt8 = 0x39
    private static let asciiUpperA: UInt8 = 0x41
    private static let asciiUpperF: UInt8 = 0x46
    private static let asciiLowerA: UInt8 = 0x61
    private static let asciiLowerF: UInt8 = 0x66

    /// 整块 Widget 的点击落点：发现页根部（K2；不自动播放、不弹播放页）。
    public static var widgetURL: URL? {
        url(for: .discover)
    }

    /// 由路由构造 URL（URLComponents；query 里的中文/特殊字符由 URLQueryItem 做 percent 编码）。
    public static func url(for route: AppLinkRoute) -> URL? {
        var components = URLComponents()
        components.scheme = scheme
        switch route {
        case .discover:
            components.host = targetDiscover
        case .favorites:
            components.host = targetFavorites
        case .recognize:
            components.host = targetRecognize
        case .downloads:
            components.host = targetDownloads
        case .settings:
            components.host = targetSettings
        case .player:
            components.host = targetPlayer
        case .search(let keyword):
            components.host = targetSearch
            if let keyword,
               !keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                components.queryItems = [URLQueryItem(name: queryKey, value: keyword)]
            }
        }
        return components.url
    }

    /// 解析外部传入的 URL。非本 scheme → nil；本 scheme 未知目标/坏百分号 → `.discover` 且 `isKnown: false`。
    public static func parse(_ url: URL) -> AppLinkRequest? {
        guard url.scheme?.lowercased() == scheme else { return nil }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return fallback()
        }
        // 兼容 `jzmusic://discover` 与 `jzmusic:///discover`（后者 host 为空、目标在 path 里）。
        let host = (components.host ?? "").trimmingCharacters(in: pathSeparatorSet).lowercased()
        let path = components.path.trimmingCharacters(in: pathSeparatorSet).lowercased()
        let target = host.isEmpty ? path : host
        switch target {
        case targetDiscover:
            return AppLinkRequest(route: .discover, isKnown: true)
        case targetFavorites:
            return AppLinkRequest(route: .favorites, isKnown: true)
        case targetRecognize:
            return AppLinkRequest(route: .recognize, isKnown: true)
        case targetDownloads:
            return AppLinkRequest(route: .downloads, isKnown: true)
        case targetSettings:
            return AppLinkRequest(route: .settings, isKnown: true)
        case targetPlayer:
            return AppLinkRequest(route: .player, isKnown: true)
        case targetSearch:
            return searchRequest(from: components)
        default:
            return fallback()
        }
    }

    // MARK: - 查询串

    private static let pathSeparatorSet = CharacterSet(charactersIn: String(pathSeparator))

    private static func fallback() -> AppLinkRequest {
        AppLinkRequest(route: .discover, isKnown: false)
    }

    /// `search`：无 `q` / 空 `q` / 纯空白 → `.search(nil), isKnown: true`；
    /// 任意参数出现坏百分号或非法 UTF-8 → 回落到发现页（`isKnown: false`）。
    private static func searchRequest(from components: URLComponents) -> AppLinkRequest {
        guard let rawQuery = components.percentEncodedQuery, !rawQuery.isEmpty else {
            return AppLinkRequest(route: .search(nil), isKnown: true)
        }
        let pairs = rawQuery.split(separator: pairSeparator, omittingEmptySubsequences: false)
        var foundQuery = false
        var keyword: String?
        for pair in pairs {
            let parts = pair.split(separator: keyValueSeparator, maxSplits: 1,
                                   omittingEmptySubsequences: false)
            guard let rawName = parts.first,
                  let name = percentDecode(String(rawName)) else {
                return fallback()
            }
            var value: String?
            if parts.count > 1 {
                guard let decoded = percentDecode(String(parts[1])) else {
                    return fallback()
                }
                value = decoded
            }
            if name == queryKey, !foundQuery {
                foundQuery = true
                keyword = value
            }
        }
        guard foundQuery, let keyword else {
            return AppLinkRequest(route: .search(nil), isKnown: true)
        }
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        return AppLinkRequest(route: .search(trimmed.isEmpty ? nil : trimmed), isKnown: true)
    }

    /// 严格 percent 解码：`%` 后必须紧跟两位十六进制；不把 `+` 当空格（与 URLQueryItem 编码一致）。
    private static func percentDecode(_ raw: String) -> String? {
        let bytes = Array(raw.utf8)
        var decoded: [UInt8] = []
        decoded.reserveCapacity(bytes.count)
        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            if byte == percentByte {
                guard index + 2 < bytes.count,
                      let high = hexValue(bytes[index + 1]),
                      let low = hexValue(bytes[index + 2]) else {
                    return nil
                }
                decoded.append(high * hexRadix + low)
                index += 3
            } else {
                decoded.append(byte)
                index += 1
            }
        }
        return String(bytes: decoded, encoding: .utf8)
    }

    private static func hexValue(_ byte: UInt8) -> UInt8? {
        switch byte {
        case asciiZero...asciiNine:
            return byte - asciiZero
        case asciiUpperA...asciiUpperF:
            return byte - asciiUpperA + hexLetterOffset
        case asciiLowerA...asciiLowerF:
            return byte - asciiLowerA + hexLetterOffset
        default:
            return nil
        }
    }
}
