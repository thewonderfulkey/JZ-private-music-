import SwiftUI











struct PlaylistSquareView: View {

    @Environment(SquareFeed.self) private var feed
    @Environment(DiscoverFeed.self) private var discoverFeed

    @Environment(\.accessibilityReduceMotion) private var reduceMotion


    private enum Source: String, CaseIterable, Identifiable {
        case kuwo
        case netease

        var id: String { rawValue }
        var title: String { self == .kuwo ? "酷我" : "网易" }
    }

    @State private var source: Source = .kuwo
    @State private var sort: KuwoPlaylist.Sort = .hot













    @State private var shownSource: Source = .kuwo
    @State private var shownSort: KuwoPlaylist.Sort = .hot

    @State private var slideForward = true

    private var items: [KuwoPlaylist.Summary] {
        shownSort == .hot ? feed.hot : feed.latest
    }

    private var state: SquareFeed.LoadState {
        shownSort == .hot ? feed.hotState : feed.latestState
    }

    private var hasMore: Bool {
        shownSort == .hot ? feed.hotHasMore : feed.latestHasMore
    }

    private var loadingMore: Bool {
        shownSort == .hot ? feed.loadingMoreHot : feed.loadingMoreLatest
    }

    private var total: Int {
        switch shownSource {
        case .kuwo: return shownSort == .hot ? feed.hotTotal : feed.latestTotal
        case .netease: return discoverFeed.neteasePlaylists.count
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Tokens.Spacing.m) {
                sourceChips



                chips
                    .opacity(shownSource == .kuwo ? 1 : 0)
                    .allowsHitTesting(shownSource == .kuwo)



                content
                    .id("\(shownSource.rawValue)-\(shownSort.rawValue)")
                    .transition(.asymmetric(
                        insertion: .move(edge: slideForward ? .trailing : .leading)
                            .combined(with: .opacity),
                        removal: .move(edge: slideForward ? .leading : .trailing)
                            .combined(with: .opacity)))
                MiniPlayerSpacer()
            }
            .padding(.top, Tokens.Spacing.xs)
            .readableWidth()
            .animation(reduceMotion ? nil : Tokens.Motion.pageSwap, value: shownSource)
            .animation(reduceMotion ? nil : Tokens.Motion.pageSwap, value: shownSort)
        }
        .scrollIndicators(.hidden)
        .background(Tokens.Palette.paper.ignoresSafeArea())
        .navigationTitle("歌单广场")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            switch source {
            case .kuwo: await feed.refresh(sort)
            case .netease: await discoverFeed.refreshNeteasePlaylists()
            }
        }
        .task {
            LaunchBreadcrumbs.markPage("歌单广场")
            reportSourceFact()
            await feed.loadIfNeeded()
            await feed.loadLatestIfNeeded()
            await discoverFeed.loadNeteasePlaylistsIfNeeded()
        }
        .onChange(of: source) { _, newValue in
            reportSourceFact()


            if newValue == .netease {
                Task { await discoverFeed.loadNeteasePlaylistsIfNeeded() }
            }
        }
        .onChange(of: sort) { _, _ in reportSourceFact() }
    }


    private func reportSourceFact() {
        LaunchBreadcrumbs.setFact("来源",
                                  source == .kuwo ? "酷我/\(sort.title)" : "网易/全部")
    }






    private var sourceChips: some View {


        TextSegmentedTabs(options: Source.allCases,
                          title: { $0.title },
                          selection: Binding(
                            get: { source },
                            set: { newValue in
                                guard newValue != source else { return }
                                choose(source: newValue, sort: sort)
                            }))
            .padding(.horizontal, Tokens.Spacing.pageMargin)
    }



    private var chips: some View {
        HStack(spacing: Tokens.Spacing.xs) {
            ForEach(KuwoPlaylist.Sort.allCases) { option in
                FilterPill(title: option.title, isSelected: sort == option) {
                    guard sort != option else { return }
                    choose(source: source, sort: option)
                    Task {
                        if option == .new { await feed.loadLatestIfNeeded() }
                    }
                }
            }
            Spacer(minLength: 0)
            if total > 0 {
                Text("\(total) 张")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
    }













    private func choose(source newSource: Source, sort newSort: KuwoPlaylist.Sort) {
        guard newSource != source || newSort != sort else { return }


        let forward: Bool
        if newSource != shownSource {
            let old = Source.allCases.firstIndex(of: shownSource) ?? 0
            let new = Source.allCases.firstIndex(of: newSource) ?? 0
            forward = new >= old
        } else {
            let old = KuwoPlaylist.Sort.allCases.firstIndex(of: shownSort) ?? 0
            let new = KuwoPlaylist.Sort.allCases.firstIndex(of: newSort) ?? 0
            forward = new >= old
        }

        slideForward = forward
        source = newSource
        sort = newSort

        DispatchQueue.main.async {
            if reduceMotion {
                shownSource = newSource
                shownSort = newSort
            } else {
                withAnimation(Tokens.Motion.pageSwap) {
                    shownSource = newSource
                    shownSort = newSort
                }
            }
        }
    }



    @ViewBuilder
    private var content: some View {
        switch shownSource {
        case .kuwo: kuwoContent
        case .netease: neteaseContent
        }
    }

    @ViewBuilder
    private var kuwoContent: some View {
        if items.isEmpty {
            if state == .failed {
                EmptyStateView(title: "歌单广场暂时取不到",
                               systemImage: "music.note.list",
                               description: "换个网络或稍后再试",
                               actionTitle: "重试") {
                    Task { await feed.refresh(sort) }
                }
                .padding(.top, Tokens.Spacing.xl)
            } else {
                skeleton
            }
        } else {
            grid
            footer
        }
    }


    @ViewBuilder
    private var neteaseContent: some View {
        if discoverFeed.neteasePlaylists.isEmpty {
            if discoverFeed.neteasePlaylistState == .failed {
                EmptyStateView(title: "网易歌单暂时取不到",
                               systemImage: "music.note.list",
                               description: discoverFeed.neteasePlaylistFailure ?? "换个网络或稍后再试",
                               actionTitle: "重试") {
                    Task { await discoverFeed.refreshNeteasePlaylists() }
                }
                .padding(.top, Tokens.Spacing.xl)
            } else {
                skeleton
            }
        } else {
            LazyVGrid(columns: columns, spacing: Tokens.Spacing.l) {
                ForEach(discoverFeed.neteasePlaylists, id: \.id) { brief in
                    NavigationLink {
                        NeteasePlaylistView(playlistID: brief.id, fallbackTitle: brief.name)
                    } label: {
                        NeteasePlaylistGridCard(brief: brief)
                    }
                    .buttonStyle(.pressSubtle)
                }
            }
            .padding(.horizontal, Tokens.Spacing.pageMargin)
        }
    }



    private var columns: [GridItem] {
        [GridItem(.flexible(), spacing: Tokens.Spacing.m),
         GridItem(.flexible(), spacing: Tokens.Spacing.m),
         GridItem(.flexible())]
    }

    private var grid: some View {
        LazyVGrid(columns: columns, spacing: Tokens.Spacing.l) {
            ForEach(items) { item in
                NavigationLink {
                    PlaylistDetailView(summary: item)
                } label: {
                    PlaylistGridCard(summary: item)
                }
                .buttonStyle(.pressSubtle)
                .onAppear {


                    if item.id == items.last?.id {
                        Task { await feed.loadMore(shownSort) }
                    }
                }
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
    }

    private var skeleton: some View {
        LazyVGrid(columns: columns, spacing: Tokens.Spacing.l) {

            ForEach(0..<9, id: \.self) { _ in
                RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                    .aspectRatio(1, contentMode: .fit)
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var footer: some View {
        if loadingMore {
            HStack {
                Spacer()
                ProgressView().scaleEffect(0.8)
                Spacer()
            }
            .padding(.vertical, Tokens.Spacing.s)
        } else if !hasMore, items.count > 0 {
            Text("没有更多了")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Tokens.Spacing.s)
        }
    }
}
