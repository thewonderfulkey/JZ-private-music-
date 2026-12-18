import Observation

/// 外壳路由状态（纯导航/展示；不是业务真值）。
///
/// - `selectedTab`：五 Tab 选中项（既有）；
/// - `showsSidebar`：发现页左侧抽屉是否打开（M7-S3）；
/// - `sleepPresented`：发现栈里是否停在助眠页（由系统返回置回 false；切 Tab 保留，回发现页仍停在助眠页）。
@MainActor
@Observable
public final class RootViewModel {
    public var selectedTab: AppTab
    public var showsSidebar: Bool
    public var sleepPresented: Bool

    public init(selectedTab: AppTab = .discover,
                showsSidebar: Bool = false,
                sleepPresented: Bool = false) {
        self.selectedTab = selectedTab
        self.showsSidebar = showsSidebar
        self.sleepPresented = sleepPresented
    }

    /// 发现页 ☰：打开侧栏抽屉。
    public func openSidebar() {
        showsSidebar = true
    }

    /// 点遮罩 / 左滑 / 选完入口：收起抽屉。
    public func closeSidebar() {
        showsSidebar = false
    }

    /// 发现页月亮入口：直接进助眠页（只改 `sleepPresented`）。
    public func openSleep() {
        sleepPresented = true
    }

    /// 侧栏唯一入口：收起抽屉、切到发现页并推入助眠页。
    public func openSleepFromSidebar() {
        showsSidebar = false
        selectedTab = .discover
        sleepPresented = true
    }
}
