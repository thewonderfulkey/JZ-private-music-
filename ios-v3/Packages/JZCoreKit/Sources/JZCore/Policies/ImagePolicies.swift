import Foundation

/// 图片来源：远程 http(s)（归一化后）或本地封面旁车（导入/下载写出的 `Download/Cover/...`、`file://`、绝对路径）。
/// 供 `RemoteImage`/`RemoteImageLoaderLive` 与封面契约共用；路径只表示“可读取的本地图”，不做身份判断。
public enum ImageSource: Equatable, Sendable {
    case remote(String)
    case local(String)

    public var urlString: String {
        switch self {
        case .remote(let value): return value
        case .local(let value): return value
        }
    }

    public var isLocal: Bool {
        if case .local = self { return true }
        return false
    }
}

/// 远程图片加载结果（图片管线唯一返回值；失败不缓存，占位由视图决定）。
public enum ImageLoadResult: Equatable, Sendable {
    case data(Data)
    case failed(AppFailure)
}

/// 远程图片加载端口（FR-HOME-009 前置）：视图只依赖本协议，网络/缓存实现在 `JZPlatform`。
public protocol RemoteImageLoading: Sendable {
    /// 加载一张远程图片并返回可展示字节。
    /// - Parameters:
    ///   - urlString: 原始封面/头像地址（实现端先用 `ImagePolicy.upgradedURLString` 归一化）。
    ///   - maxPixel: 期望解码边长上限；缓存键只按 URL，避免同一张图因尺寸不同重复下载。
    func load(urlString: String, maxPixel: Int) async -> ImageLoadResult
}

/// 图片管线唯一策略源：地址归一化、缓存键、大小/类型校验与缓存上限（G01 豁免位置）。
public enum ImagePolicy {
    /// 单图字节上限（6 MB）：超过视为异常/非图片响应，不缓存也不展示。
    public static let maxBytes = 6_000_000
    /// 内存缓存条数上限（覆盖一页 100 行 + 模块卡片）。
    public static let memoryCountLimit = 120
    /// 磁盘缓存文件数上限（`Library/Caches/Images/<md5>`）。
    public static let maxDiskFiles = 300
    /// 展示层默认解码边长上限（大图场景可单独传更大值）。
    public static let defaultMaxPixel = 1200
    /// `TrackArtwork` 下采样参数（M8-6 T7）：按槽位边长 ×3 屏估算，夹在 160…1400。
    /// 行 52pt → 160（≥3x 156px）；模块 46pt → 160；卡 104pt → 312；播放页 ~290pt → 870；
    /// 2.47MB 1024×1024 PNG 在列表里只解码到 160px/数十 KB；播放页再按大尺寸解码（同一原图磁盘缓存）。
    public static let downsampleScale = 3.0
    public static let downsampleMinPixel = 160
    public static let downsampleMaxPixel = 1400

    /// 给定展示边长（pt）的下采样上限（纯函数；`TrackArtwork` 与单测共用）。
    public static func downsampleMaxPixel(forSide side: Double) -> Int {
        let scaled = (side * downsampleScale).rounded(.up)
        let clamped = min(max(scaled, Double(downsampleMinPixel)), Double(downsampleMaxPixel))
        return Int(clamped)
    }
    /// 图片请求 UA（手机 Safari）与 Accept：部分源对默认 UA 返回 HTML/403。
    public static let requestUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 "
        + "(KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
    public static let requestAccept = "image/*,*/*"

    private static let legacyCDNHost = "img1.kwcdn.kuwo.cn"
    private static let mappedCDNHost = "img1.kuwo.cn"

    private static let jpegMagic: [UInt8] = [0xFF, 0xD8, 0xFF]
    private static let pngMagic: [UInt8] = [0x89, 0x50, 0x4E, 0x47]
    private static let gifMagic: [UInt8] = [0x47, 0x49, 0x46, 0x38]
    private static let bmpMagic: [UInt8] = [0x42, 0x4D]
    private static let riffMagic: [UInt8] = [0x52, 0x49, 0x46, 0x46]
    private static let webpMagic: [UInt8] = [0x57, 0x45, 0x42, 0x50]
    private static let ftypMagic: [UInt8] = [0x66, 0x74, 0x79, 0x70]
    private static let heifBrands: Set<String> = [
        "heic", "heix", "hevc", "hevx", "heim", "heis", "hevm", "hevs", "heif", "mif1", "msf1",
    ]

    /// 归一化远程图片地址：trim；空/非 http(s)/无 host/含空白 → nil；
    /// `http://` 升级为 `https://`；`img1.kwcdn.kuwo.cn` 映射到 `img1.kuwo.cn`（保留路径与查询）。
    public static func upgradedURLString(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { return nil }
        guard var components = URLComponents(string: trimmed) else { return nil }
        guard let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return nil }
        guard let host = components.host, !host.isEmpty else { return nil }
        components.scheme = "https"
        if host.lowercased() == legacyCDNHost {
            components.host = mappedCDNHost
        }
        return components.url?.absoluteString
    }

    /// 本地封面路径（M8-6 T7）：导入/下载旁车写出的 `Download/Cover/<base>.jpg`、`file://` URL 或绝对路径。
    /// 只接受明确的本地图像引用，避免把任意普通字符串当文件路径；允许文件名含空格/中文。
    /// - `file://` → 解码后的绝对路径；
    /// - 绝对路径（`/` 开头）→ 原样；
    /// - 相对路径：`Download/`、`Cover/`、`Library/` 开头（相对 Documents）。
    public static func localFilePath(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.lowercased().hasPrefix("file://") {
            guard let url = URL(string: trimmed), url.isFileURL else { return nil }
            let path = url.path
            return path.isEmpty ? nil : path
        }
        if trimmed.hasPrefix("/") { return trimmed }
        for prefix in ["Download/", "Cover/", "Library/"] where trimmed.hasPrefix(prefix) {
            return trimmed
        }
        return nil
    }

    /// 把“远程 URL / 本地旁车路径”统一成一等来源；非法（空白、无 host、非受支持本地引用）→ nil。
    /// 注意：`upgradedURLString` 的 http(s) 语义不变；本地路径不走 http 校验、不做 https 升级。
    public static func source(for raw: String?) -> ImageSource? {
        if let remote = upgradedURLString(raw) { return .remote(remote) }
        if let local = localFilePath(raw) { return .local(local) }
        return nil
    }

    /// 缓存键：URL 字符串的 MD5 hex（内存与磁盘共用；磁盘文件名即 `<key>`）。
    public static func cacheKey(for urlString: String) -> String {
        Digest.md5Hex(urlString)
    }

    /// 按魔数判断是否受支持图片（JPEG/PNG/GIF/WebP/HEIC-HEIF/BMP）；
    /// 空体、HTML/JSON/纯文本/未知格式一律 false。
    public static func isImageData(_ data: Data) -> Bool {
        let bytes = [UInt8](data.prefix(12))
        guard !bytes.isEmpty else { return false }
        if bytes.starts(with: jpegMagic) { return true }
        if bytes.starts(with: pngMagic) { return true }
        if bytes.starts(with: gifMagic) { return true }
        if bytes.starts(with: bmpMagic) { return true }
        if bytes.count >= 12,
           Array(bytes[0..<4]) == riffMagic,
           Array(bytes[8..<12]) == webpMagic { return true }
        if bytes.count >= 12, Array(bytes[4..<8]) == ftypMagic {
            let brand = String(bytes: bytes[8..<12], encoding: .ascii)?.lowercased() ?? ""
            return heifBrands.contains(brand)
        }
        return false
    }

    /// 可缓存 = 合法图片魔数 且 体积不超过 `maxBytes`。
    public static func isCacheable(_ data: Data) -> Bool {
        data.count <= maxBytes && isImageData(data)
    }
}
