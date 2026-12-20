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

    /// 底栏图标（旧版 `AppRouter.Tab.symbol`）：发现 house / 收藏 heart / 识曲 waveform /
    /// 下载 arrow.down.circle / 设置 gearshape。
    public var systemImage: String {
        switch self {
        case .discover: return "house"
        case .favorites: return "heart"
        case .recognize: return "waveform"
        case .downloads: return "arrow.down.circle"
        case .settings: return "gearshape"
        }
    }

    /// 选中态实心图标（旧版 `AppRouter.Tab.filledSymbol`）；识曲没有实心版，沿用 `waveform`。
    public var selectedSystemImage: String {
        switch self {
        case .discover: return "house.fill"
        case .favorites: return "heart.fill"
        case .recognize: return "waveform"
        case .downloads: return "arrow.down.circle.fill"
        case .settings: return "gearshape.fill"
        }
    }

    /// 无障碍完整名（旧版 `AppRouter.Tab.accessibilityTitle`）：收藏 →「我的收藏」，其余同标题。
    public var accessibilityLabel: String {
        switch self {
        case .discover: return "发现"
        case .favorites: return "我的收藏"
        case .recognize: return "识曲"
        case .downloads: return "下载"
        case .settings: return "设置"
        }
    }

    public var barItem: JZTabBarItem {
        JZTabBarItem(id: rawValue,
                     title: title,
                     systemImage: systemImage,
                     selectedSystemImage: selectedSystemImage,
                     accessibilityLabel: accessibilityLabel)
    }

    public static var barItems: [JZTabBarItem] {
        allCases.map(\.barItem)
    }
}
