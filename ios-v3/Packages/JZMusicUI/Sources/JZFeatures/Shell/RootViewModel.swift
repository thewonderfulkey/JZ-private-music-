import Observation

/// 发现栈的值路由（M7-S3：路径驱动导航，切 Tab/重建 NavigationStack 后仍能确定性回到助眠页）。
public enum DiscoverRoute: Hashable, Sendable {
    case sleep
}

/// 外壳路由状态（纯导航/展示；不是业务真值）。
///
/// - `selectedTab`：五 Tab 选中项（既有）；
/// - `showsSidebar`：发现页左侧抽屉是否打开（M7-S3）；
/// - `discoverPath`：发现栈的导航路径（唯一真值；`[.sleep]` = 停在助眠页）。
///   用路径而不是瞬态 `isPresented` 布尔：切 Tab 时发现栈可能被重建，路径留在 ViewModel 里，
///   回来时 `NavigationStack(path:)` 会按路径稳定推回助眠页；系统返回只把路径弹空。
@MainActor
@Observable
public final class RootViewModel {
    public var selectedTab: AppTab
    public var showsSidebar: Bool
    public var discoverPath: [DiscoverRoute]

    /// 发现栈里是否停在助眠页（由 `discoverPath` 派生，不存第二份）。
    public var sleepPresented: Bool {
        discoverPath.contains(.sleep)
    }

    public init(selectedTab: AppTab = .discover,
                showsSidebar: Bool = false,
                discoverPath: [DiscoverRoute] = []) {
        self.selectedTab = selectedTab
        self.showsSidebar = showsSidebar
        self.discoverPath = discoverPath
    }

    /// 发现页 ☰：打开侧栏抽屉。
    public func openSidebar() {
        showsSidebar = true
    }

    /// 点遮罩 / 左滑 / 选完入口：收起抽屉。
    public func closeSidebar() {
        showsSidebar = false
    }

    /// 发现页月亮入口：直接进助眠页（幂等，不重复压栈）。
    public func openSleep() {
        guard !discoverPath.contains(.sleep) else { return }
        discoverPath.append(.sleep)
    }

    /// 侧栏唯一入口：收起抽屉、切到发现页并推入助眠页。
    public func openSleepFromSidebar() {
        showsSidebar = false
        selectedTab = .discover
        openSleep()
    }
}
