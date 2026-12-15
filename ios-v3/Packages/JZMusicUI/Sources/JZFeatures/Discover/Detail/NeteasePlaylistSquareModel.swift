import Foundation
import Observation
import JZCore
import JZDomain

/// 歌单广场整页 · 网易来源（S2）：网易 `playlist/list` 无 total/offset 分页语义，只取一页 30 张。
///
/// - 与首页「网易歌单子行」共用仓库 `loadNeteasePlaylistSquare(page: 1, force:)` / `square-netease-p1` 日缓存；
/// - 无排序参数（网易时 UI 隐藏酷我热门/最新 chips）、无分页、无「没有更多了」；到底只显示
///   `DiscoverCopy.squareNeteaseShown(count)`（「已显示 N 张 · 网易歌单」）；
/// - 刷新失败且已有内容：保留旧内容 + `FailureCopy.discoverStaleNotice`；无内容：`.failed`；
/// - 列表项是 `PlaylistSummary` 哨兵（`creator == ""`、`playCount == 0`），卡片不显示创建者/播放量。
@MainActor
@Observable
public final class NeteasePlaylistSquareModel {
    public private(set) var phase: DiscoverListPhase = .loading
    public private(set) var items: [PlaylistSummary] = []
    public private(set) var notice: String?

    private let repository: any DiscoverRepositoryProtocol

    @ObservationIgnored private var started = false
    @ObservationIgnored private var isLoading = false

    public init(repository: any DiscoverRepositoryProtocol) {
        self.repository = repository
    }

    public func start() async {
        guard !started else { return }
        started = true
        await load(force: false)
    }

    /// 下拉刷新当前来源：强制重取（绕过当日缓存）。
    public func refresh() async {
        await load(force: true)
    }

    /// 失败态/空态重试：强制重取。
    public func retry() async {
        await load(force: true)
    }

    private func load(force: Bool) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        // 首载/失败后重试显示骨架；已有内容刷新时不闪骨架、不清空。
        if items.isEmpty {
            phase = .loading
        }
        let outcome = await repository.loadNeteasePlaylistSquare(page: 1, force: force)
        switch outcome {
        case .success(let page):
            items = page.items
            notice = nil
            phase = page.items.isEmpty ? .empty : .ready
        case .failure(let failure):
            if items.isEmpty {
                phase = .failed(failure)
            } else {
                notice = FailureCopy.discoverStaleNotice
            }
        }
    }
}
