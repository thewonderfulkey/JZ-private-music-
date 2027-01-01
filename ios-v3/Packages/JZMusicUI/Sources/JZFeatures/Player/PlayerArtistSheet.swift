import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 播放页歌手点击的唯一解析入口（单歌手静默查 / 多歌手选择卡共用）：
/// 与歌手大全同源（`loadArtistSearch` + `DiscoverArtistSearchRank.bestMatch`）；查不到/失败返回 nil，
/// 调用方回退搜索（旧版 `resolveArtist` 口径）。
enum PlayerArtistResolver {
    static func resolve(name: String,
                        repository: any DiscoverRepositoryProtocol) async -> ArtistSummary? {
        let outcome = await repository.loadArtistSearch(keyword: name)
        guard case .success(let items) = outcome else { return nil }
        return DiscoverArtistSearchRank.bestMatch(items, for: name)
    }

    /// T120：未收录/无头像歌手的头像兜底——走 Domain 的 `ArtistCoverServing`（唯一搜索入口装配在组合根；
    /// 旧版 `resolveArtist` 的 `fetchArtistSongCover` 口径）；不可用/搜不到返回 nil。
    static func songCover(name: String, artistCover: (any ArtistCoverServing)?) async -> String? {
        guard let artistCover else { return nil }
        return await artistCover.coverURL(artistName: name)
    }
}

/// 播放页多歌手选择弹层（M8-10 T4；T27 回旧版 `artistChooserCard`；T35 全宽贴底；T41 完全不透明）：
/// - 只有多歌手才弹本层：暗色底部选择卡（无标题头；52 圆头像/名字/歌曲数/未收录），
///   选中已收录歌手 → `onFound`（由播放页随后弹完整歌手详情）；未收录行点击回搜索兜底；
/// - 单歌手不经过本弹层：播放页静默解析后直接弹完整歌手页（旧版 `openCurrentArtist` 口径：
///   解析结果出来前不弹中间透明弹层，避免「弹层展示动画中 dismiss」导致后续详情被吞）；
/// - 本弹层自身 UI 用普通按压（`JZRowShell` 默认 `.standard`），不套歌曲行的扩散亮带。
@MainActor
struct PlayerArtistSheet: View {
    struct Choice: Identifiable {
        enum Status: Equatable {
            case pending
            case found(ArtistSummary)
            case missing
        }

        let id: String
        let name: String
        var status: Status = .pending
        /// T120：按歌手名搜到的挂名歌曲专辑封面（未收录/无头像兜底，旧版 songCover 口径）。
        var coverFallbackURL: String? = nil

        var artist: ArtistSummary? {
            if case .found(let artist) = status { return artist }
            return nil
        }
    }

    let names: [String]
    let repository: any DiscoverRepositoryProtocol
    let artistCover: (any ArtistCoverServing)?
    let songCoverURL: String?
    let onFound: (ArtistSummary) -> Void
    let onFallbackSearch: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var choices: [Choice]
    @State private var didStart = false

    init(names: [String],
         repository: any DiscoverRepositoryProtocol,
         artistCover: (any ArtistCoverServing)? = nil,
         songCoverURL: String? = nil,
         onFound: @escaping (ArtistSummary) -> Void,
         onFallbackSearch: @escaping (String) -> Void) {
        self.names = names
        self.repository = repository
        self.artistCover = artistCover
        self.songCoverURL = songCoverURL
        self.onFound = onFound
        self.onFallbackSearch = onFallbackSearch
        _choices = State(initialValue: names.enumerated().map { index, name in
            Choice(id: "row-\(index)", name: name, status: .pending)
        })
    }

    var body: some View {
        chooserStage
            .task { await start() }
    }

    // MARK: - 解析

    private func start() async {
        guard !didStart else { return }
        didStart = true
        // 顺序解析（与旧版 chooser 一致；不并发轰炸搜索接口）。
        for index in 0..<names.count {
            let name = names[index]
            let match = await PlayerArtistResolver.resolve(name: name, repository: repository)
            guard !Task.isCancelled else { return }
            // 查不到/搜索失败都按旧版口径回退：行标「未收录」仍可点去搜索。
            let status: Choice.Status = match.map { .found($0) } ?? .missing
            // T120：没有自己头像（未收录/档案缺图）时按旧版口径找该歌手挂名歌曲的专辑封面。
            var coverFallbackURL: String?
            if !Self.hasAvatar(match) {
                coverFallbackURL = await PlayerArtistResolver.songCover(name: name,
                                                                       artistCover: artistCover)
                guard !Task.isCancelled else { return }
            }
            if choices.indices.contains(index) {
                choices[index].status = status
                choices[index].coverFallbackURL = coverFallbackURL
            }
        }
        let deduped = Self.dedupedChoices(choices)
        guard deduped.count != choices.count else { return }
        // 去重后行数变化会让卡片高度变化：平滑收起，避免高度跳变。
        withAnimation(reduceMotion ? nil
                      : .easeInOut(duration: MotionPolicies.artistChooserDedupeDuration)) {
            choices = deduped
        }
    }

    private func finish(with artist: ArtistSummary) {
        onFound(artist)
        dismiss()
    }

    private func fallbackSearch(_ name: String) {
        onFallbackSearch(name)
        dismiss()
    }

    /// 多歌手：不同写法解析到同一位歌手时只保留一行（旧版 `duplicateArtistIndices` 口径）；
    /// 未收录/待解析的行不按 id 去重（没有 id）。
    private static func dedupedChoices(_ input: [Choice]) -> [Choice] {
        var seenIDs = Set<String>()
        var out: [Choice] = []
        for choice in input {
            if let artist = choice.artist {
                guard seenIDs.insert(artist.id).inserted else { continue }
            }
            out.append(choice)
        }
        return out
    }

    // MARK: - 多歌手选择（旧版暗色底部卡片）

    private var chooserStage: some View {
        ZStack(alignment: .bottom) {
            Color.clear
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { dismiss() }
            artistChooserCard
        }
    }

    private var artistChooserCard: some View {
        VStack(spacing: 0) {
            if ArtistChooserMetrics.scrolls(rows: choices.count) {
                ScrollView {
                    chooserRows
                }
                .frame(height: ArtistChooserMetrics.listHeight(rows: choices.count))
                .scrollIndicators(.hidden)
            } else {
                chooserRows
            }
        }
        .padding(.vertical, ArtistChooserMetrics.cardVerticalPadding)
        .frame(maxWidth: .infinity)
        .background {
            // T35：全宽贴底（只留上圆角），底色忽略底部安全区，与屏幕底边严丝合缝；
            // T41：底色完全不透明（`floatingDarkSurface = Color.black`），背后播放控件不可透见。
            UnevenRoundedRectangle(
                topLeadingRadius: ArtistChooserMetrics.topCornerRadius,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: ArtistChooserMetrics.topCornerRadius,
                style: .continuous
            )
            .fill(Palette.floatingDarkSurface)
            .overlay {
                UnevenRoundedRectangle(
                    topLeadingRadius: ArtistChooserMetrics.topCornerRadius,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: ArtistChooserMetrics.topCornerRadius,
                    style: .continuous
                )
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
            }
            .ignoresSafeArea(edges: .bottom)
        }
        // 旧版选择卡没有可见标题头：标识挂在不影响视觉的容器上，行按钮仍是独立可点元素。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("player.artist.chooser.title")
        .accessibilityLabel("选择歌手")
    }

    private var chooserRows: some View {
        VStack(spacing: 0) {
            ForEach(Array(choices.enumerated()), id: \.element.id) { index, choice in
                chooserRow(index: index, choice: choice)
            }
        }
    }

    private func chooserRow(index: Int, choice: Choice) -> some View {
        JZRowShell(identifier: "player.artist.choice.\(index)",
                   accessibilityLabel: chooserAccessibilityLabel(choice),
                   delaysAction: false,
                   action: { choose(choice) }) {
            HStack(spacing: 14) {
                artistAvatar(choice, side: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(choice.name)
                        .font(Typography.body.weight(.medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(chooserSubtitle(choice))
                        .font(Typography.caption)
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                }
                Spacer(minLength: Spacing.s)
                if case .pending = choice.status {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(.white.opacity(0.5))
                } else {
                    Image(systemName: "chevron.right")
                        .font(Typography.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.3))
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 18)
            .frame(height: ArtistChooserMetrics.rowHeight)
            .contentShape(Rectangle())
        }
    }

    private func chooserSubtitle(_ choice: Choice) -> String {
        switch choice.status {
        case .pending: return "…"
        case .missing: return "未收录"
        case .found(let artist):
            return artist.songCount > 0 ? "\(artist.songCount) 首" : "歌手"
        }
    }

    private func chooserAccessibilityLabel(_ choice: Choice) -> String {
        "\(choice.name)，\(chooserSubtitle(choice))"
    }

    private func choose(_ choice: Choice) {
        switch choice.status {
        case .pending:
            return
        case .missing:
            fallbackSearch(choice.name)
        case .found(let artist):
            finish(with: artist)
        }
    }

    // MARK: - 头像（旧版暗色 chooser）

    @ViewBuilder
    private func artistAvatar(_ choice: Choice, side: CGFloat) -> some View {
        let shape = Circle()
        Group {
            if let url = Self.avatarURL(for: choice, songCoverURL: songCoverURL) {
                RemoteImage(urlString: url, contentMode: .fill, maxPixel: 300)
            } else {
                ZStack {
                    shape.fill(Color.white.opacity(0.10))
                    Text(Self.initial(for: choice.artist?.name ?? choice.name))
                        .font(Typography.title.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
        }
        .frame(width: side, height: side)
        .clipShape(shape)
        .accessibilityHidden(true)
    }

    /// T120 头像优先级（旧版 resolveArtist 口径）：歌手自己的头像 → 按歌手名搜到的挂名歌曲专辑封面
    /// → 当前播放歌曲封面 → 首字占位（绝不空白）。
    private static func avatarURL(for choice: Choice, songCoverURL: String?) -> String? {
        for candidate in [choice.artist?.avatarURL, choice.coverFallbackURL, songCoverURL] {
            if let url = candidate?.trimmingCharacters(in: .whitespacesAndNewlines), !url.isEmpty {
                return url
            }
        }
        return nil
    }

    private static func hasAvatar(_ artist: ArtistSummary?) -> Bool {
        guard let url = artist?.avatarURL?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return false
        }
        return !url.isEmpty
    }

    private static func initial(for name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard let first = trimmed.first else { return "?" }
        return String(first).uppercased()
    }
}

/// 旧版 `ArtistChooserLayout` 口径：行高 76、最多可见 4 行、上下内边距合计 16（最多 320）。
private enum ArtistChooserMetrics {
    static let rowHeight: CGFloat = 76
    static let maxVisibleRows = 4
    static let verticalPadding: CGFloat = 16
    static let cardVerticalPadding: CGFloat = verticalPadding / 2
    static let topCornerRadius: CGFloat = 24

    static func contentHeight(rows: Int) -> CGFloat {
        CGFloat(min(max(0, rows), maxVisibleRows)) * rowHeight + verticalPadding
    }

    static func listHeight(rows: Int) -> CGFloat {
        contentHeight(rows: rows) - verticalPadding
    }

    static func scrolls(rows: Int) -> Bool {
        max(0, rows) > maxVisibleRows
    }
}

/// 播放页歌手详情弹层（旧版 `NowPlayingView` 的 `NavigationStack + ArtistDetailView` 口径）：
/// 完整歌手页（88 圆头像/名称/别名/meta + 播放全部/随机/定位 + 本页搜索 + 歌曲列表），
/// 顶栏「关闭」；使用 App 外观（不再被播放页强制深色拖成黑底裸列表）。
@MainActor
struct PlayerArtistDetailSheet: View {
    let artist: ArtistSummary
    let repository: any DiscoverRepositoryProtocol
    let player: PlayerModel
    let favorites: FavoriteModel

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // 标识挂在普通容器上（不放 NavigationStack 本体）：XCUITest 能稳定查到
        // `player.artist.sheet` 这个弹层根，旧回归用例（SystemSurfaceUITests）继续生效。
        ZStack {
            NavigationStack {
                ArtistDetailScreen(
                    artist: artist,
                    repository: repository,
                    player: player,
                    favorites: favorites,
                    rowIdentifier: "player.artist.row",
                    favoriteIdentifier: "player.artist.row.favorite",
                    titleIdentifier: "player.artist.title",
                    navigationTitleText: artist.name
                )
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("关闭") { dismiss() }
                            .accessibilityIdentifier("player.artist.close")
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("player.artist.sheet")
    }
}

/// 播放页歌手弹层的展示输入（每次点击生成新 ID，保证同一歌手重复点也能重新弹出）。
struct PlayerArtistPrompt: Identifiable {
    let id = UUID()
    let names: [String]
}
