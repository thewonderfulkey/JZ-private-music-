import JZUI

public enum AppTab: String, CaseIterable, Sendable {
    case discover
    case favorites
    case recognize
    case downloads
    case settings

    public var title: String {
        switch self {
        case .discover: return "发现"
        case .favorites: return "收藏"
        case .recognize: return "识曲"
        case .downloads: return "下载"
        case .settings: return "设置"
        }
    }

    public var systemImage: String {
        switch self {
        case .discover: return "sparkles"
        case .favorites: return "heart"
        case .recognize: return "waveform"
        case .downloads: return "arrow.down.circle"
        case .settings: return "gearshape"
        }
    }

    public var barItem: JZTabBarItem {
        JZTabBarItem(id: rawValue, title: title, systemImage: systemImage)
    }

    public static var barItems: [JZTabBarItem] {
        allCases.map(\.barItem)
    }
}
