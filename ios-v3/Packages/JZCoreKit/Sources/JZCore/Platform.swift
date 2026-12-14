public enum MusicPlatform: String, Sendable, Codable, CaseIterable, Equatable, Hashable {
    case netease
    case qq
    case kuwo
    case kugou
    /// 本地导入的文件（没有在线平台 id；排在四个在线来源之后）。
    case local = "local"

    /// 需要在线搜索/取流的来源（本地文件不需要走适配器）。
    public var isOnline: Bool { self != .local }

    public static var onlineCases: [MusicPlatform] { allCases.filter(\.isOnline) }
}
