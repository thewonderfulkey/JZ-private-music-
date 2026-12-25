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
}

/// 播放页多歌手选择弹层（M8-10 T4；M8-11 回旧版样式）：
/// - 只有多歌手才弹本层：旧版暗色底部选择卡（头像/名字/歌曲数/未收录），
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

        var artist: ArtistSummary? {
            if case .found(let artist) = status { return artist }
            return nil
        }
    }

    let names: [String]
    let repository: any DiscoverRepositoryProtocol
    let onFound: (ArtistSummary) -> Void
    let onFallbackSearch: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var choices: [Choice] = []
    @State private var didStart = false

    var body: some View {
        chooserStage
            .task { await start() }
    }

    // MARK: - 解析

    private func start() async {
        guard !didStart else { return }
        didStart = true
        choices = names.enumerated().map { index, name in
            Choice(id: "row-\(index)", name: name, status: .pending)
        }
        // 顺序解析（与旧版 chooser 一致；不并发轰炸搜索接口）。
        for index in 0..<names.count {
            let name = names[index]
            let match = await PlayerArtistResolver.resolve(name: name, repository: repository)
            guard !Task.isCancelled else { return }
            // 查不到/搜索失败都按旧版口径回退：行标「未收录」仍可点去搜索。
            let status: Choice.Status = match.map { .found($0) } ?? .missing
            if choices.indices.contains(index) {
                choices[index].status = status
            }
        }
        choices = Self.dedupedChoices(choices)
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
        let rows = VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("选择歌手")
                    .font(Typography.title.weight(.semibold))
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("player.artist.chooser.title")
                Text("这是合唱歌曲，先选一位要查看的歌手")
                    .font(Typography.caption)
                    .foregroundStyle(.white.opacity(0.5))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 8)
            ForEach(choices.indices, id: \.self) { index in
                chooserRow(index: index, choice: choices[index])
            }
        }

        return ScrollView {
            rows
        }
        .frame(maxHeight: 380)
        .scrollIndicators(.hidden)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Palette.floatingDarkSurface)
                .overlay {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
                }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 24)
    }

    private func chooserRow(index: Int, choice: Choice) -> some View {
        JZRowShell(identifier: "player.artist.choice.\(index)",
                   accessibilityLabel: chooserAccessibilityLabel(choice),
                   delaysAction: false,
                   action: { choose(choice) }) {
            HStack(spacing: 14) {
                artistAvatar(choice.artist, side: 52)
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
            .frame(height: 68)
            .contentShape(Rectangle())
        }
    }

    private func chooserSubtitle(_ choice: Choice) -> String {
        switch choice.status {
        case .pending: return "正在查找…"
        case .missing: return "未收录 · 点这里去搜索"
        case .found(let artist):
            return artist.songCount > 0 ? "\(artist.songCount) 首" : "已收录歌手"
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
    private func artistAvatar(_ artist: ArtistSummary?, side: CGFloat) -> some View {
        let shape = Circle()
        Group {
            if let url = artist?.avatarURL, !url.isEmpty {
                RemoteImage(urlString: url, contentMode: .fill, maxPixel: 300)
            } else {
                ZStack {
                    shape.fill(Color.white.opacity(0.10))
                    Text(String((artist?.name ?? "?").prefix(1)))
                        .font(Typography.title.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
        }
        .frame(width: side, height: side)
        .clipShape(shape)
        .accessibilityHidden(true)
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
