import SwiftUI
import JZCore
import JZUI

@MainActor
struct PlayerScreen: View {
    private let model: PlayerModel
    private let favorites: FavoriteModel
    private let downloads: DownloadModel
    private let onOpenArtist: (String) -> Void

    @State private var showsLyrics = false
    @State private var showsQueue = false
    @State private var showsSource = false
    @State private var showsMore = false
    @State private var pending: PendingPanel?

    init(model: PlayerModel, favorites: FavoriteModel, downloads: DownloadModel,
         onOpenArtist: @escaping (String) -> Void = { _ in }) {
        self.model = model
        self.favorites = favorites
        self.downloads = downloads
        self.onOpenArtist = onOpenArtist
    }

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                if model.mode == .heartbeat {
                    HeartbeatStrip(model: model)
                        .padding(.bottom, Spacing.s)
                }
                pane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                bottomBar
            }
            .padding(.horizontal, Spacing.l)
            .padding(.bottom, Spacing.l)
        }
        .sheet(isPresented: $showsQueue) {
            QueueSheet(model: model)
        }
        .sheet(isPresented: $showsSource) {
            SourceSheet(model: model)
        }
        .sheet(isPresented: $showsMore, onDismiss: runPending) {
            MoreMenu(model: model,
                     onArtist: { keyword in queue(.artist(keyword)) },
                     onRetryResolve: retryResolve,
                     onDownload: { queue(.download) },
                     onSource: { queue(.source) },
                     onDislike: { Task { await model.dislikeCurrent() } })
        }
        .downloadPanelOverlay(model: downloads)
    }

    private var topBar: some View {
        HStack(spacing: Spacing.m) {
            Button {
                model.closePlayer()
            } label: {
                Image(systemName: "chevron.down")
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .frame(width: PlayerMetrics.hitSide, height: PlayerMetrics.hitSide)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("收起")
            .accessibilityIdentifier("player.close")

            Spacer(minLength: 0)

            Text(model.mode.displayName)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)

            Spacer(minLength: 0)

            Button {
                showsMore = true
            } label: {
                Image(systemName: "ellipsis")
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .frame(width: PlayerMetrics.hitSide, height: PlayerMetrics.hitSide)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("更多")
            .accessibilityIdentifier("player.more")
        }
        .padding(.top, Spacing.s)
    }

    @ViewBuilder
    private var pane: some View {
        if showsLyrics {
            LyricsPane(model: model, onReturnToCover: { showsLyrics = false })
        } else {
            CoverPane(model: model,
                      favorites: favorites,
                      onArtist: openArtist,
                      onShowLyrics: { showsLyrics = true })
        }
    }

    private var bottomBar: some View {
        VStack(spacing: Spacing.m) {
            ProgressPane(model: model)
            ControlPane(model: model)
            HStack(spacing: Spacing.s) {
                Button {
                    showsQueue = true
                } label: {
                    HStack(spacing: Spacing.xs) {
                        Image(systemName: "list.bullet")
                        Text("播放列表")
                    }
                    .font(Typography.caption)
                    .foregroundStyle(Palette.primaryText)
                    .padding(.horizontal, Spacing.m)
                    .padding(.vertical, Spacing.s)
                    .background(Palette.surface)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("player.showQueue")

                Button {
                    if let track = model.current {
                        downloads.open(track: track)
                    }
                } label: {
                    HStack(spacing: Spacing.xs) {
                        Image(systemName: "arrow.down.circle")
                        Text("下载")
                    }
                    .font(Typography.caption)
                    .foregroundStyle(Palette.primaryText)
                    .padding(.horizontal, Spacing.m)
                    .padding(.vertical, Spacing.s)
                    .background(Palette.surface)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("player.download")
            }
        }
        .padding(.top, Spacing.s)
    }

    private func queue(_ panel: PendingPanel) {
        pending = panel
        showsMore = false
    }

    private func runPending() {
        guard let panel = pending else { return }
        pending = nil
        switch panel {
        case .download:
            if let track = model.current {
                downloads.open(track: track)
            }
        case .source:
            showsSource = true
        case .artist(let keyword):
            openArtist(keyword)
        }
    }

    private func openArtist(_ keyword: String) {
        model.closePlayer()
        onOpenArtist(keyword)
    }

    private func retryResolve() {
        Task {
            await model.retryLyrics()
            await model.seek(to: model.state.position)
        }
    }
}

private enum PendingPanel {
    case download
    case source
    case artist(String)
}

private enum PlayerMetrics {
    static let hitSide: CGFloat = 44
}
