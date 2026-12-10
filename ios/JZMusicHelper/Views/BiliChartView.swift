import SwiftUI











struct BiliChartHomeView: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(AppRouter.self) private var router
    @Environment(LibraryStore.self) private var library

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var kind: BiliChartKind = .hot


    @State private var shownKind: BiliChartKind = .hot
    @State private var periods: [BiliPeriod] = []
    @State private var selected: BiliPeriod?
    @State private var items: [BiliChartItem] = []
    @State private var loading = true
    @State private var failed = false

    @State private var switching = false

    @State private var switchToken = 0
    @State private var showPeriods = false


    @State private var search = ListSearchState()








    @State private var locator = SongLocator()
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?


    @State private var resolved: [String: Song] = [:]


    private struct ChartPayload {
        let periods: [BiliPeriod]
        let selected: BiliPeriod
        let items: [BiliChartItem]
        let fetchedAt: Date
    }






    @State private var cache: [BiliChartKind: ChartPayload] = [:]
    @State private var prepareTask: Task<Void, Never>?

    private var visibleItems: [BiliChartItem] {
        let q = search.committed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return items }
        return items.filter {
            $0.title.localizedStandardContains(q)
                || $0.singer.localizedStandardContains(q)
                || $0.album.localizedStandardContains(q)
        }
    }

    var body: some View {








        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                header

                ScrollView {
                    LazyVStack(spacing: 0) {





                        rowsBlock
                            .id(shownKind)
                            .transition(.opacity)

                        MiniPlayerSpacer()
                    }
                }
                .scrollIndicators(.hidden)
            }
            .background(Tokens.Palette.paper.ignoresSafeArea())
            .readableWidth()
            .nowPlayingLocator(locator, current: player.currentSong,
                               songs: locateSongsForLocator, proxy: proxy)
            .navigationTitle("Bilibili全站音乐榜")
            .navigationBarTitleDisplayMode(.inline)
            .task { await load(kind: kind) }
            .onDisappear {
                prepareTask?.cancel()
                search.clear()
            }
            .onChange(of: kind) { _, newValue in

                search.clear()
                Task { await switchKind(to: newValue) }
            }
            .sheet(isPresented: $showPeriods) { periodSheet }
            .overlay(alignment: .bottom) {
                if let toast {
                    ToastView(text: toast)
                }
            }
        }
    }


    private var locateSongsForLocator: [Song] { visibleSongs }


    private func isLocated(_ item: BiliChartItem) -> Bool {
        guard let song = resolved[item.id] else { return false }
        return locator.isHighlighted(song)
    }







    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s) {
            TextSegmentedTabs(options: BiliChartKind.allCases,
                              title: { $0.title },
                              selection: $kind)
                .padding(.horizontal, Tokens.Spacing.pageMargin)

            if !items.isEmpty {
                SongHeaderStack {

                    HStack(spacing: Tokens.Spacing.s) {
                        periodPill

                        Spacer(minLength: 0)
                    }
                    SongActionRow(isEnabled: !visibleItems.isEmpty,
                                  onPlayAll: { playAllAction() },
                                  onShuffle: { shuffleAction() })
                    SongHeaderCaption(text: "共 \(items.count) 首")
                    SongHeaderSearch(search: $search,
                                     shownCount: visibleItems.count,
                                     totalCount: items.count)
                }
            }
        }
        .padding(.top, Tokens.Spacing.xs)
        .padding(.bottom, Tokens.Spacing.xs)

        .background(Tokens.Palette.paper)
    }



    @ViewBuilder
    private var rowsBlock: some View {
        if items.isEmpty && (loading || switching) {
            SkeletonRows(count: 10)
                .padding(.horizontal, Tokens.Spacing.pageMargin)
                .padding(.top, Tokens.Spacing.xs)
        } else if items.isEmpty && failed {
            EmptyStateView(title: "B站榜单暂时取不到",
                           systemImage: "chart.bar",
                           description: "接口可能变了或网络不通，换个网络再试",
                           actionTitle: "重试") {
                Task { await load(kind: kind) }
            }
            .padding(.horizontal, Tokens.Spacing.pageMargin)
            .padding(.top, Tokens.Spacing.xl)
        } else {
            VStack(spacing: 0) {
                if visibleItems.isEmpty && !search.committed.isEmpty {
                    ListNoMatchRow(query: search.committed) { search.clear() }
                }
                ForEach(Array(visibleItems.enumerated()), id: \.element.id) { index, item in
                    row(item, index: index)

                        .locatedFlash(active: isLocated(item))
                        .id(resolved[item.id]?.id ?? item.id)
                }
            }
        }
    }



    private var periodPill: some View {
        Button {
            showPeriods = true
        } label: {
            HStack(spacing: 6) {
                Text(periodTitle)
                    .font(.footnote.weight(.medium))
                    .lineLimit(1)



                    .minimumScaleFactor(0.85)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 10)
            .frame(minHeight: 30)
            .background(Capsule().fill(Tokens.Palette.paperElevated))
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        }
        .buttonStyle(.press)
        .disabled(periods.isEmpty)
        .accessibilityLabel("切换往期，当前\(periodTitle)")
    }

    private var periodTitle: String {
        guard let p = selected else { return "选择期数" }
        return "第\(p.period)期 · \(Self.dateText(p.publishedAt))"
    }



    private func row(_ item: BiliChartItem, index: Int) -> some View {
        Button {
            RowTapFlash.shared.flash(item.id)
            playRow(item, index: index)
        } label: {
            HStack(spacing: Tokens.Spacing.s) {
                Text(String(format: "%02d", item.rank))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(item.rank <= 3 ? Tokens.Palette.vermilion : Color.secondary)
                    .frame(width: 26, alignment: .trailing)

                RemoteArtwork(url: displayCover(item), size: Tokens.Size.songRowArtwork)
                    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.artworkSmall,
                                                style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(displayTitle(item))
                        .font(FontRole.songTitle)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Text(displaySubtitle(item))
                        .font(FontRole.songSubtitle)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: Tokens.Spacing.xs)

                Image(systemName: "play.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .frame(minHeight: Tokens.Size.songRowHeight)
            .padding(.vertical, Tokens.Spacing.xxs)
            .padding(.horizontal, Tokens.Spacing.xxs)
            .padding(.horizontal, Tokens.Spacing.pageMargin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .tapFlashRow(item.id)
        .songListRow()
        .accessibilityLabel("第 \(item.rank) 名，\(item.title)，\(item.singer)")
        .accessibilityHint("点一下播放原曲")
    }



    private var periodSheet: some View {
        NavigationStack {
            List(periods) { p in
                Button {
                    showPeriods = false
                    Task { await select(p) }
                } label: {
                    HStack(spacing: Tokens.Spacing.s) {
                        Text("第\(p.period)期")
                            .font(.subheadline)
                        Spacer(minLength: 0)
                        Text(Self.dateText(p.publishedAt))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        if p.id == selected?.id {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Tokens.Palette.vermilion)
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .listStyle(.plain)
            .navigationTitle("往期")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { showPeriods = false }
                }
            }
        }
    }



    private func load(kind: BiliChartKind) async {
        loading = true
        failed = false
        items = []
        do {
            let list = try await BiliChartService.shared.periods(kind)
            periods = list
            guard let target = list.first else {
                failed = true
                loading = false
                return
            }
            let newItems = try await BiliChartService.shared.chart(listID: target.id)
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.26)) {
                selected = target
                items = newItems
            }
            loading = false
            cache[kind] = ChartPayload(periods: list, selected: target,
                                       items: newItems, fetchedAt: Date())

            prefetchTheOther(than: kind)
            prepareChart()
        } catch {
            failed = true
            loading = false
        }
    }















    private func switchKind(to newKind: BiliChartKind) async {
        switchToken += 1
        let token = switchToken
        switching = true
        defer { if token == switchToken { switching = false } }


        if let hit = cache[newKind], Date().timeIntervalSince(hit.fetchedAt) < Self.cacheTTL {
            apply(hit, kind: newKind)
            prefetchTheOther(than: newKind)
            return
        }


        do {
            let list = try await BiliChartService.shared.periods(newKind)
            guard token == switchToken else { return }
            guard let target = list.first else {
                flash("这一期暂时取不到")
                return
            }
            let newItems = try await BiliChartService.shared.chart(listID: target.id)
            guard token == switchToken else { return }

            let payload = ChartPayload(periods: list, selected: target,
                                       items: newItems, fetchedAt: Date())
            cache[newKind] = payload
            DispatchQueue.main.async {
                guard token == self.switchToken else { return }
                self.apply(payload, kind: newKind)
            }
        } catch {
            guard token == switchToken else { return }
            flash("这一期暂时取不到，稍后再试")
        }
    }


    private static let cacheTTL: TimeInterval = 300


    private func apply(_ payload: ChartPayload, kind newKind: BiliChartKind) {
        let swap = {
            self.shownKind = newKind
            self.periods = payload.periods
            self.selected = payload.selected
            self.items = payload.items
        }
        if reduceMotion {
            swap()
        } else {
            withAnimation(Tokens.Motion.pageSwap) { swap() }
        }
        prepareChart()
    }


    private func prefetchTheOther(than kind: BiliChartKind) {
        for other in BiliChartKind.allCases where other != kind {
            if let hit = cache[other], Date().timeIntervalSince(hit.fetchedAt) < Self.cacheTTL {
                continue
            }
            Task { @MainActor in
                guard let list = try? await BiliChartService.shared.periods(other),
                      let target = list.first,
                      let items = try? await BiliChartService.shared.chart(listID: target.id)
                else { return }

                self.cache[other] = ChartPayload(periods: list, selected: target,
                                                 items: items, fetchedAt: Date())
            }
        }
    }


    private func select(_ p: BiliPeriod) async {
        guard p.id != selected?.id else { return }
        failed = false
        do {
            let newItems = try await BiliChartService.shared.chart(listID: p.id)
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.28)) {
                selected = p
                items = newItems
            }
            prepareChart()
        } catch {
            flash("这一期暂时取不到，稍后再试")
        }
    }




    private var songs: [Song] {
        items.compactMap { resolved[$0.id] }
    }


    private var visibleSongs: [Song] {
        let q = search.committed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return songs }
        return songs.filter {
            $0.name.localizedStandardContains(q)
                || $0.singer.localizedStandardContains(q)
                || $0.album.localizedStandardContains(q)
        }
    }


    private func play(_ list: [Song], at index: Int) {
        guard list.indices.contains(index) else { return }
        library.recordPlayed(list[index])
        RowTap.afterHighlight {
            player.play(queue: list, startAt: index)
            router.showPlayer = true
        }
    }



    private func playRow(_ item: BiliChartItem, index: Int) {
        if let song = resolved[item.id],
           let idx = visibleSongs.firstIndex(where: { $0.id == song.id }) {
            play(visibleSongs, at: idx)
            return
        }
        Task { @MainActor in
            guard let song = await BiliSongResolver.song(for: item) else {
                flash("没搜到《\(item.title)》的原曲")
                return
            }
            resolved[item.id] = song
            if let idx = visibleSongs.firstIndex(where: { $0.id == song.id }) {
                play(visibleSongs, at: idx)
            } else {
                play([song], at: 0)
            }
        }
    }



    private func shufflePlay() {
        guard !visibleSongs.isEmpty else { return }
        player.replaceQueue(visibleSongs, shuffle: true)
    }


    private func playAllAction() {
        if visibleSongs.isEmpty {
            BiliChartPlayback.play(items: visibleItems,
                                   startAt: 0,
                                   shuffle: false,
                                   player: player,
                                   router: router) { flash($0) }
        } else {
            play(visibleSongs, at: 0)
        }
    }


    private func shuffleAction() {
        if visibleSongs.isEmpty {
            prepareChart()
            return
        }
        shufflePlay()
    }










    private func prepareChart() {
        let snapshot = items
        resolved = [:]
        prepareTask?.cancel()
        prepareTask = Task { @MainActor in
            await BiliChartPlayback.prepare(items: snapshot) { map, failed in

                guard self.items.map(\.id) == snapshot.map(\.id) else { return }

                guard map.count + failed.count >= snapshot.count else { return }
                self.resolved = map
            }
        }
    }




    private func flash(_ text: String) {
        Haptics.refresh()
        withAnimation(Tokens.Motion.stateChange) { toast = text }
        toastTask?.cancel()
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { toast = nil }
        }
    }




    private func displayTitle(_ item: BiliChartItem) -> String {
        resolved[item.id]?.name ?? item.title
    }

    private func displayCover(_ item: BiliChartItem) -> String {
        resolved[item.id]?.picURL ?? item.cover
    }

    private func displaySubtitle(_ item: BiliChartItem) -> String {
        guard let song = resolved[item.id] else { return subtitle(item) }
        let text = [song.singer, song.album].filter { !$0.isEmpty }.joined(separator: " · ")
        return text.isEmpty ? "未知歌手" : text
    }


    private func subtitle(_ item: BiliChartItem) -> String {
        [item.singer, item.album]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        return f
    }()

    static func dateText(_ date: Date) -> String {
        dateFormatter.string(from: date)
    }
}










struct BiliChartMiniRow: View {

    let item: BiliChartItem

    var body: some View {
        HStack(spacing: Tokens.Spacing.s) {
            Text(String(format: "%02d", item.rank))
                .font(.caption.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(item.rank <= 3 ? Tokens.Palette.vermilion : Color.secondary)
                .frame(width: 26, alignment: .trailing)

            RemoteArtwork(url: item.cover, size: 46)
                .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.artworkSmall,
                                            style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                Text([item.singer, item.album].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: Tokens.Spacing.xxs)

            Image(systemName: "play.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}
