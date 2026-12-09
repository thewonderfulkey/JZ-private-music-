import Foundation

// MARK: - 发现页「Bilibili全站音乐榜」模块状态
//
// 老板 2026-12-09：
//   · 位置在「网易热歌榜」与「歌单广场」之间
//   · 样式照抄酷我/网易两块（3 行一页 + 查看全部）
//   · **接口失效整块隐藏**，不留"暂无"占位
//   · 刷新节奏跟接口走（热歌榜周五、二创榜周二，均为周更）——所以期数缓存 6 小时，
//     曲目按期永久缓存；这里没有任何定时器，每次进发现页问一次期数即可。

@MainActor
@Observable
final class BiliChartFeed {

    enum LoadState {
        case idle
        case loading
        case loaded
        case failed
    }

    private(set) var state: LoadState = .idle
    /// 模块只展示前 21 首（3 行一页 × 7 页），与酷我/网易两块一致
    private(set) var items: [BiliChartItem] = []
    private(set) var period: BiliPeriod?

    /// 失败/空数据一律不显示（老板要求整块隐藏）
    var isVisible: Bool { state == .loaded && !items.isEmpty }

    private let rowLimit = 21

    func loadIfNeeded() async {
        guard state == .idle else { return }
        await reload()
    }

    func reload() async {
        state = .loading
        do {
            let periods = try await BiliChartService.shared.periods(.hot)
            guard let latest = periods.first else {
                fail()
                return
            }
            let all = try await BiliChartService.shared.chart(listID: latest.id)
            guard !all.isEmpty else {
                fail()
                return
            }
            items = Array(all.prefix(rowLimit))
            period = latest
            state = .loaded
        } catch {
            fail()
        }
    }

    private func fail() {
        items = []
        period = nil
        state = .failed
    }
}
