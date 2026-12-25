import Observation
import JZCore

/// 发现栈的值路由（M7-S3：路径驱动导航，切 Tab/重建 NavigationStack 后仍能确定性回到助眠页；
/// M8-S1：增程序化搜索目的地 `.search(keyword:scope:)`，Intent/深链/播放页歌手共用）。
public enum DiscoverRoute: Hashable, Sendable {
    case sleep
    /// 导入歌单（M8-10 T10：入口从设置移到发现页侧边栏；仍使用同一个 ImportPlaylistScreen/Model）。
    case playlistImport
    case search(keyword: String?, scope: SearchScope)
}

/// 外壳路由状态（纯导航/展示；不是业务真值）。
///
/// - `selectedTab`：五 Tab 选中项（既有）；
/// - `showsSidebar`：发现页左侧抽屉是否打开（M7-S3）；
/// - `discoverPath`：发现栈的导航路径（唯一真值；`[.sleep]` = 停在助眠页；
///   `.search(keyword:scope:)` = 停在搜索页）。
///   用路径而不是瞬态 `isPresented` 布尔：切 Tab 时发现栈可能被重建，路径留在 ViewModel 里，
///   回来时 `NavigationStack(path:)` 会按路径稳定推回助眠页/搜索页；系统返回只把路径弹空。
/// - `linkNotice`：深链落点提示（只由 `AppIntentRouter` 设/清；未知链接回发现页时显示，页面顶部小条展示）。
@MainActor
@Observable
public final class RootViewModel {
    public var selectedTab: AppTab
    public var showsSidebar: Bool
    public var discoverPath: [DiscoverRoute]
    public var linkNotice: String?

    @ObservationIgnored private var searchModel: SearchModel?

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

    /// 绑定搜索模型（`AppIntentRouter.init` 唯一接线）：`openSearch` 要同时落搜索页范围/关键词，
    /// 而搜索模型在 App 组合根里晚于 `RootViewModel` 构造；未绑定时路由仍生效（`SearchScreen` 的
    /// `.task(id:)` 会带 scope 提交）。
    public func attachSearchModel(_ model: SearchModel) {
        searchModel = model
    }

    /// 发现页 ☰：打开侧栏抽屉。
    public func openSidebar() {
        showsSidebar = true
    }

    /// 点遮罩 / 左滑 / 选完入口：收起抽屉。
    public func closeSidebar() {
        showsSidebar = false
    }

    /// 助眠路由写入（幂等，不重复压栈）：仅供侧栏唯一入口调用，不对外暴露第二入口。
    private func openSleep() {
        guard !discoverPath.contains(.sleep) else { return }
        discoverPath.append(.sleep)
    }

    /// 侧栏唯一入口：收起抽屉、切到发现页并推入助眠页（12-21 老板口径：发现页不设月亮入口）。
    public func openSleepFromSidebar() {
        showsSidebar = false
        selectedTab = .discover
        openSleep()
    }

    /// 导入歌单路由写入（M8-10 T10；幂等，不重复压栈）。
    private func openPlaylistImport() {
        guard !discoverPath.contains(.playlistImport) else { return }
        discoverPath.append(.playlistImport)
    }

    /// 侧栏唯一入口：收起抽屉、切到发现页并推入导入歌单页（设置页不再保留导入入口）。
    public func openPlaylistImportFromSidebar() {
        showsSidebar = false
        selectedTab = .discover
        openPlaylistImport()
    }

    /// 程序化搜索唯一入口（FR-SRCH-014 / Intent「搜索歌曲」/ 深链 search）：
    /// 切发现页、落搜索范围与关键词（`nil` = 搜索页初始态）、过滤旧 `.search` 后只压一条
    /// `.search(keyword:scope:)`（不重复压栈；助眠等其它元素保留）。出结果由 `SearchScreen` 的
    /// `.task(id:)` 调 `SearchModel.submit(keyword:scope:)` 负责。
    public func openSearch(keyword: String?, scope: SearchScope) {
        selectedTab = .discover
        searchModel?.prepareInput(keyword, scope: scope)
        discoverPath.removeAll { route in
            switch route {
            case .search: return true
            case .sleep, .playlistImport: return false
            }
        }
        discoverPath.append(.search(keyword: keyword, scope: scope))
    }

    /// 设置深链落点提示（未知链接回发现页时由路由设）。
    public func setLinkNotice(_ notice: String) {
        linkNotice = notice
    }

    /// 清掉深链落点提示（成功路由 / 用户点关闭 / 发现页根部落点）。
    public func clearLinkNotice() {
        linkNotice = nil
    }
}
