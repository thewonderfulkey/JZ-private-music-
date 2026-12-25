import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 播放页歌手底部弹层（M8-10 T4）：
/// - 单歌手：先按歌手大全同源（`loadArtistSearch` + `DiscoverArtistSearchRank.bestMatch`）查找；
///   找到 → 底部弹层展示该歌手歌曲（`ArtistDetailModel` 分页）；找不到 → 回调 **搜索兜底**（旧版口径）；
/// - 多歌手：先弹出选择页（头像/名字/歌曲数/未收录，旧版 chooser 口径）；选中已收录歌手后进入歌曲页，
///   选中未收录则搜索兜底；选中的已收录歌手不再重复查。
/// - 所有点击行用 `JZRowShell`（与收藏页同一亮带反馈）；点歌行走 `PlayerModel.play(from:tapped:origin:.artist)`。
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

    private enum Stage: Equatable {
        case resolving
        case chooser
        case songs
    }

    let names: [String]
    let repository: any DiscoverRepositoryProtocol
    let player: PlayerModel
    let favorites: FavoriteModel
    let onFallbackSearch: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var stage: Stage = .resolving
    @State private var choices: [Choice] = []
    @State private var selectedArtist: ArtistSummary?
    @State private var songsModel: ArtistDetailModel?
    @State private var didStart = false

    var body: some View {
        VStack(spacing: 0) {
            switch stage {
            case .resolving:
                resolvingView
            case .chooser:
                chooserView
            case .songs:
                songsView
            }
        }
        .background(Palette.background.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("player.artist.sheet")
        .task { await start() }
    }

    // MARK: - 解析

    private var resolvingView: some View {
        VStack(spacing: Spacing.m) {
            ProgressView()
                .tint(Palette.accent)
            Text(names.first.map { "正在查找「\($0)」…" } ?? "正在查找歌手…")
                .font(Typography.body)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("player.artist.loading")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func start() async {
        guard !didStart else { return }
        didStart = true
        choices = names.enumerated().map { index, name in
            Choice(id: "row-\(index)", name: name, status: .pending)
        }
        if names.count > 1 {
            stage = .chooser
        }
        // 顺序解析（与旧版 chooser 一致；不并发轰炸搜索接口）。
        for index in 0..<names.count {
            let name = names[index]
            let outcome = await repository.loadArtistSearch(keyword: name)
            guard !Task.isCancelled else { return }
            let match: ArtistSummary?
            switch outcome {
            case .success(let items):
                match = DiscoverArtistSearchRank.bestMatch(items, for: name)
            case .failure:
                // 查不到/搜索失败都按旧版口径回退：单歌手直接去搜索；多歌手行标「未收录」仍可点去搜索。
                match = nil
            }
            let status: Choice.Status = match.map { .found($0) } ?? .missing
            if names.count == 1 {
                if let match {
                    await showSongs(for: match)
                } else {
                    fallbackSearch(name)
                }
                return
            }
            if choices.indices.contains(index) {
                choices[index].status = status
            }
        }
        if names.count > 1 {
            choices = Self.dedupedChoices(choices)
        }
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

    // MARK: - 多歌手选择页（旧版 chooser 口径）

    private var chooserView: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("选择歌手")
                .font(Typography.title)
                .foregroundStyle(Palette.primaryText)
                .padding(.horizontal, Spacing.l)
                .padding(.top, Spacing.xl)
                .padding(.bottom, Spacing.xs)
                .accessibilityIdentifier("player.artist.chooser.title")
            Text("这是合唱歌曲，先选一位要查看的歌手")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .padding(.horizontal, Spacing.l)
                .padding(.bottom, Spacing.s)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(choices.indices, id: \.self) { index in
                        chooserRow(index: index, choice: choices[index])
                    }
                }
                .padding(.vertical, Spacing.xs)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func chooserRow(index: Int, choice: Choice) -> some View {
        JZRowShell(identifier: "player.artist.choice.\(index)",
                   accessibilityLabel: chooserAccessibilityLabel(choice),
                   delaysAction: false,
                   action: { choose(choice) }) {
            HStack(spacing: Spacing.m) {
                artistAvatar(choice.artist, side: 52)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(choice.name)
                        .font(Typography.body.weight(.medium))
                        .foregroundStyle(Palette.primaryText)
                        .lineLimit(1)
                    Text(chooserSubtitle(choice))
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: Spacing.s)
                if case .pending = choice.status {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(Palette.accent)
                } else {
                    Image(systemName: "chevron.right")
                        .font(Typography.caption.weight(.semibold))
                        .foregroundStyle(Palette.secondaryText)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, Spacing.l)
            .frame(minHeight: 68)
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
            Task { await showSongs(for: artist) }
        }
    }

    // MARK: - 歌手歌曲页

    private var songsView: some View {
        VStack(spacing: 0) {
            songsHeader
            songsContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var songsHeader: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(spacing: Spacing.m) {
                artistAvatar(selectedArtist, side: 52)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(selectedArtist?.name ?? "")
                        .font(Typography.title)
                        .foregroundStyle(Palette.primaryText)
                        .lineLimit(1)
                        .accessibilityIdentifier("player.artist.title")
                    Text(songsMetaText)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: Spacing.s)
                if names.count > 1 {
                    Button("换一位") {
                        stage = .chooser
                        selectedArtist = nil
                        songsModel = nil
                    }
                    .buttonStyle(.jzPress)
                    .font(Typography.caption.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .accessibilityIdentifier("player.artist.change")
                }
                Button("关闭") { dismiss() }
                    .buttonStyle(.jzPress)
                    .font(Typography.caption.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .accessibilityIdentifier("player.artist.close")
            }
            .padding(.horizontal, Spacing.l)
            .padding(.top, Spacing.l)
            .padding(.bottom, Spacing.s)
            Divider().overlay(Palette.primaryText.opacity(0.08))
        }
    }

    private var songsMetaText: String {
        guard let selectedArtist else { return "" }
        let total = max(selectedArtist.songCount, songsModel?.tracks.count ?? 0)
        let count = total > 0 ? "\(total) 首" : "网易/酷我歌手"
        if let alias = selectedArtist.alias, !alias.isEmpty {
            return "\(count) · \(alias)"
        }
        return count
    }

    @ViewBuilder
    private var songsContent: some View {
        if let model = songsModel {
            switch model.phase {
            case .loading:
                VStack(spacing: Spacing.s) {
                    ProgressView().tint(Palette.accent)
                    Text("正在取歌手歌曲…")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let failure):
                DiscoverListFailureView(reason: FailureCopy.message(for: failure),
                                        identifierPrefix: "player.artist") {
                    Task { await model.retry() }
                }
            case .empty:
                DiscoverListFailureView(reason: FailureCopy.discoverEmpty,
                                        symbol: "music.note.list",
                                        identifierPrefix: "player.artist") {
                    Task { await model.retry() }
                }
            case .ready:
                songsList(model)
            }
        } else {
            ProgressView().tint(Palette.accent)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func songsList(_ model: ArtistDetailModel) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(model.tracks) { track in
                    SongRow(track: track,
                            identifier: "player.artist.row",
                            isFavorite: favorites.isFavorite(track.id),
                            favoriteIdentifier: "player.artist.row.favorite",
                            onToggleFavorite: { Task { await favorites.toggle(track) } },
                            onTap: { startTrack(track, in: model) })
                }
                songsFooter(model)
            }
            .padding(.vertical, Spacing.xs)
        }
        .scrollIndicators(.hidden)
    }

    private func songsFooter(_ model: ArtistDetailModel) -> some View {
        DiscoverLoadMoreFooter(
            progressText: DiscoverCopy.artistProgress(shown: model.tracks.count,
                                                      total: model.progressTotal),
            progressIdentifier: "player.artist.progress",
            failureText: model.moreFailure.map { _ in
                DiscoverCopy.artistMoreFailed(shown: model.tracks.count,
                                              total: model.progressTotal)
            },
            isLoadingMore: model.isLoadingMore,
            hasMore: model.hasMore,
            manualMoreTitle: DiscoverCopy.artistLoadMore,
            manualMoreIdentifier: "player.artist.more",
            endText: model.hasMore ? nil : DiscoverCopy.artistAllLoaded(model.tracks.count),
            endIdentifier: "player.artist.allLoaded",
            onMore: { Task { await model.loadMore() } },
            onRetry: { Task { await model.retryMore() } }
        )
    }

    private func startTrack(_ track: DisplayedTrack, in model: ArtistDetailModel) {
        let queue = model.tracks
        Task {
            await player.play(from: queue, tapped: track.id, origin: .artist)
            dismiss()
        }
    }

    private func showSongs(for artist: ArtistSummary) async {
        selectedArtist = artist
        let model = ArtistDetailModel(artist: artist, repository: repository)
        songsModel = model
        stage = .songs
        await model.start()
    }

    private func fallbackSearch(_ name: String) {
        onFallbackSearch(name)
        dismiss()
    }

    // MARK: - 头像

    @ViewBuilder
    private func artistAvatar(_ artist: ArtistSummary?, side: CGFloat) -> some View {
        let shape = Circle()
        Group {
            if let url = artist?.avatarURL, !url.isEmpty {
                RemoteImage(urlString: url, contentMode: .fill, maxPixel: 300)
            } else {
                ZStack {
                    shape.fill(Palette.surface)
                    Text(String((artist?.name ?? "?").prefix(1)))
                        .font(Typography.title)
                        .foregroundStyle(Palette.secondaryText)
                }
            }
        }
        .frame(width: side, height: side)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Palette.primaryText.opacity(0.08), lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}

/// 播放页歌手弹层的展示输入（每次点击生成新 ID，保证同一歌手重复点也能重新弹出）。
struct PlayerArtistPrompt: Identifiable {
    let id = UUID()
    let names: [String]
}
