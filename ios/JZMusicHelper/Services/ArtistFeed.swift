import Foundation
import Observation

// MARK: - 歌手大全数据源
//
// 一个分类 + 一个字母（空串 = "热门"，不按字母）就是一份列表：
//   · 发现页模块用「全部 / 热门」第一页；
//   · 大全页切分类 / 点字母时调 `select(...)`，第一页按本地日缓存（只缓存"热门"那份）。
//
// 和歌单广场同一套口径：第一页当天只拉一次，翻页只在内存；刷新跟热门那一趟。
@MainActor
@Observable
final class ArtistFeed {

    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case failed
    }

    private(set) var items: [KuwoArtist.Artist] = []
    private(set) var total = 0
    private(set) var state: LoadState = .idle

    /// 当前筛选：分类 id（0 = 全部）与字母（"" = 热门）
    private(set) var category = 0
    private(set) var prefix = ""

    private var page = 1
    private var day = -1
    private var loadingMore = false

    var hasMore: Bool { items.count < total }

    init() {
        if let cached = KuwoArtist.cachedAnyDay(category: 0) {
            items = cached.items
            total = cached.total
            state = .loaded
        }
    }

    /// 发现页模块：全部 / 热门第一页
    func loadIfNeeded() async {
        if state == .loading { return }
        if day == DiscoverRules.today, !items.isEmpty, category == 0, prefix.isEmpty { return }
        if category == 0, prefix.isEmpty, let cached = KuwoArtist.cached(category: 0) {
            adopt(cached)
            day = DiscoverRules.today
            return
        }
        await load(category: category, prefix: prefix, force: false)
    }

    /// 切换分类 / 字母：清空旧列表再取（不保留旧筛选的内容，避免闪错内容）
    func select(category: Int, prefix: String) async {
        guard category != self.category || prefix != self.prefix else { return }
        self.category = category
        self.prefix = prefix
        items = []
        total = 0
        state = .loading
        page = 1

        // 只有"热门"（无字母）才有当天缓存
        if prefix.isEmpty, let cached = KuwoArtist.cached(category: category) {
            adopt(cached)
            day = DiscoverRules.today
            return
        }
        await load(category: category, prefix: prefix, force: true)
    }

    func refresh() async {
        await load(category: category, prefix: prefix, force: true)
    }

    func loadMore() async {
        guard !loadingMore, hasMore, state == .loaded else { return }
        loadingMore = true
        defer { loadingMore = false }
        let next = page + 1
        guard let result = try? await KuwoArtist.fetchDirectory(
            category: category, prefix: prefix, page: next) else { return }
        var seen = Set(items.map(\.id))
        var merged = items
        for artist in result.items where seen.insert(artist.id).inserted {
            merged.append(artist)
        }
        items = merged
        total = result.total
        page = next
    }

    // MARK: 搜索歌手（2026-12-02，老板：歌手大全 8,766 位没有搜索）
    //
    // 和浏览列表是**两份状态**：搜索跨分类、跨字母（酷我搜歌本来就不分），
    // 清空搜索框就回到原来那份浏览列表，不重新拉、也不丢进度。
    private(set) var searchKeyword = ""
    private(set) var searchResults: [KuwoArtist.Artist] = []
    private(set) var searchState: LoadState = .idle

    private var searchTask: Task<Void, Never>?

    /// 输入即搜：300ms 防抖，新输入一律取消上一轮——
    /// 中文输入法组合中多打一次也不会让旧结果后到、盖住新结果（按 keyword 再校一次）
    ///
    /// 2026-12-05（老板）：**先走歌手档案**（`ft=artist`），和"播放页点歌手"同一条腿。
    /// 以前这里用搜歌反推（`ft=music`），两个后果都踩到了：
    ///   · 名字只做小写/去标点，搜「黄霄云」永远匹配不到库里的「黄霄雲」→ 搜不到；
    ///   · 头像取的是"那条歌的配图"、曲目数恒为 0 → 同一个歌手在两个入口两副面孔。
    /// 搜歌反推只留作兜底（档案接口无结果时才用），且它不再贴歌记录的头像。
    func search(_ raw: String) {
        let keyword = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        searchTask?.cancel()
        searchKeyword = keyword
        guard !keyword.isEmpty else {
            searchResults = []
            searchState = .idle
            return
        }
        searchState = .loading
        searchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled, let self = self else { return }

            var results: [KuwoArtist.Artist] = []
            var attempts = 0
            var failures = 0

            // ① 歌手档案（真头像 / 真曲目数 / 官方 artistid）
            attempts += 1
            do {
                let profiles = try await KuwoArtist.fetchArtistProfiles(
                    keyword: keyword, limit: KuwoArtist.searchLimit)
                results = KuwoArtist.rankProfiles(profiles, keyword: keyword)
            } catch {
                failures += 1
            }

            // ② 兜底：搜歌反推（拼音/英文名等在档案接口没结果时仍有概率命中）
            if results.isEmpty {
                attempts += 1
                do {
                    results = try await KuwoArtist.fetchArtists(keyword: keyword)
                } catch {
                    failures += 1
                }
            }

            guard !Task.isCancelled, self.searchKeyword == keyword else { return }
            self.searchResults = results
            // 两条腿都报错才算失败；"搜到了但没这个人"是 loaded + 空，界面显示"没找到"
            self.searchState = (results.isEmpty && failures == attempts) ? .failed : .loaded
        }
    }

    /// 清空搜索：只丢搜索状态，浏览列表原样留着
    func clearSearch() {
        searchTask?.cancel()
        searchTask = nil
        searchKeyword = ""
        searchResults = []
        searchState = .idle
    }

    // MARK: 内部

    private func load(category: Int, prefix: String, force: Bool) async {
        if state == .loading, !force { return }
        if items.isEmpty { state = .loading }
        do {
            let result = try await KuwoArtist.fetchDirectory(
                category: category, prefix: prefix, page: 1)
            adopt(result)
            day = DiscoverRules.today
            page = 1
        } catch {
            state = items.isEmpty ? .failed : .loaded
        }
    }

    private func adopt(_ page: KuwoArtist.Page) {
        items = page.items
        total = page.total
        state = .loaded
    }
}
