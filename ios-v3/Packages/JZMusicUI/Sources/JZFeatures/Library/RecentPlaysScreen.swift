import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 最近播放页（FR-FAV-004）：头部标题 + 条数 + 清空（二次确认），行复用 `SongRow`。
/// 数据只从 `RecentPlayRecording` 读；写入由主 Agent 在播放器换歌时接（本页不改播放器）。
/// 本页可能被 push 在发现的导航栈里保活（U21）：切 Tab 期间播了新歌/在设置里清空过最近播放时，
/// 由 `tabReentryTick` 重入信号触发重读（旧版靠切 Tab 重建整页重跑 `.task`）。
@MainActor
public struct RecentPlaysScreen: View {
    @Environment(\.tabReentryTick) private var tabReentryTick
    private let store: any RecentPlayRecording
    private let favorites: FavoriteModel?
    /// 当前播放曲（定位用；由根壳/发现模块注入 player.current）。
    private let currentTrack: DisplayedTrack?
    private let onSelect: ([DisplayedTrack], TrackID) -> Void
    private let onCleared: (() -> Void)?

    @State private var tracks: [DisplayedTrack] = []
    @State private var asksClear = false
    @State private var locator = JZListLocator()

    public init(store: any RecentPlayRecording,
                favorites: FavoriteModel? = nil,
                currentTrack: DisplayedTrack? = nil,
                onCleared: (() -> Void)? = nil,
                onSelect: @escaping ([DisplayedTrack], TrackID) -> Void) {
        self.store = store
        self.favorites = favorites
        self.currentTrack = currentTrack
        self.onCleared = onCleared
        self.onSelect = onSelect
    }

    public var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                header(proxy: proxy)
                content(proxy: proxy)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Palette.background.ignoresSafeArea())
            .jzToast(locator.toast)
        }
        .task { await reload() }
        // U21 重入补位：切回已访问 Tab 时重读（保活下 `.task` 不再随重建重跑）。
        .onChange(of: tabReentryTick) { _, _ in
            Task { await reload() }
        }
        .alert("清空最近播放？", isPresented: $asksClear) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) {
                Task { await clear() }
            }
        } message: {
            Text("清空后不能找回这些记录")
        }
    }

    // MARK: - 固定 header

    private func header(proxy: ScrollViewProxy) -> some View {
        HStack(spacing: Spacing.s) {
            Text("最近播放")
                .font(Typography.pageTitle)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityIdentifier("screen.recent")
            Text("\(tracks.count) 首")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("recent.count")
            Spacer(minLength: Spacing.s)
            Button {
                locate(proxy: proxy)
            } label: {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "location.fill")
                    Text("定位")
                }
                .font(Typography.caption)
                .foregroundStyle(Palette.primaryText)
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.s)
                .background(Palette.surface)
                .clipShape(Capsule())
            }
            .buttonStyle(.jzPress)
            .accessibilityLabel("定位")
            .accessibilityIdentifier("recent.locate")
            Button {
                asksClear = true
            } label: {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "trash")
                    Text("清空")
                }
                .font(Typography.caption)
                .foregroundStyle(Palette.primaryText)
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.s)
                .background(Palette.surface)
                .clipShape(Capsule())
            }
            .buttonStyle(.jzPress)
            .disabled(tracks.isEmpty)
            .opacity(tracks.isEmpty ? 0.4 : 1)
            .accessibilityLabel("清空")
            .accessibilityIdentifier("recent.clear")
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .background(Palette.background)
    }

    // MARK: - 列表 / 空态

    @ViewBuilder
    private func content(proxy: ScrollViewProxy) -> some View {
        if tracks.isEmpty {
            emptyState
        } else {
            songList(proxy: proxy)
        }
    }

    private func songList(proxy: ScrollViewProxy) -> some View {
        let visible = tracks
        return List {
            ForEach(visible) { track in
                // U29：最近播放行心形常显（旧版 RecentPlaysView：showsFavorite: true），收藏态与全局同一份 FavoriteModel。
                SongRow(track: track,
                        identifier: "recent.row",
                        isFavorite: favorites?.isFavorite(track.id) ?? false,
                        favoriteIdentifier: favorites == nil ? nil : "recent.row.favorite",
                        onToggleFavorite: favorites == nil ? nil : {
                            Task { await favorites?.toggle(track) }
                        }) {
                    onSelect(visible, track.id)
                }
                .jzLocatedFlash(active: locator.isHighlighted(track.id))
                // 行契约双保险：List 默认 inset 不参与行高/行宽（SongRow 内也设了一次）。
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .id(track.id.key)
            }
        }
        .listStyle(.plain)
        .jzListBackground()
        .refreshable { await reload() }
    }

    /// 定位当前播放（U53 同一 JZListLocator；范围 = 全部最近播放）。
    private func locate(proxy: ScrollViewProxy) {
        locator.locate(all: tracks, visible: tracks, current: currentTrack) { index in
            guard tracks.indices.contains(index) else { return }
            proxy.scrollTo(tracks[index].id.key, anchor: .center)
        }
    }

    private var emptyState: some View {
        VStack(spacing: Spacing.s) {
            Image(systemName: "clock.arrow.circlepath")
                .font(Typography.largeSymbol)
                .foregroundStyle(Palette.accent)
            Text("还没有播放记录")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("recent.empty")
            Text("播放一首歌后会出现在这里")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 数据

    private func reload() async {
        tracks = await store.recentPlays()
    }

    private func clear() async {
        await store.clearRecentPlays()
        await reload()
        onCleared?()
    }
}
