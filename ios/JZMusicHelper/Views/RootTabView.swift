import SwiftUI















struct RootTabView: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(SettingsStore.self) private var settings
    @Environment(DownloadFlow.self) private var downloadFlow
    @Environment(DiscoverFeed.self) private var discoverFeed
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase

    @Environment(\.accessibilityReduceMotion) private var reduceMotion





    @ObservedObject private var activity = DownloadActivity.shared



    @State private var visited: Set<AppRouter.Tab> = [.discover]


    @State private var shownTab: AppRouter.Tab = .discover



    private var activeDownloads: Int { activity.activeCount }

    private var openPlayer: () -> Void {
        { router.showPlayer = true }
    }

    private var tabBinding: Binding<AppRouter.Tab> {
        Binding(get: { router.tab }, set: { newValue in
            if router.tab != newValue { router.tab = newValue }
        })
    }

    var body: some View {
        ZStack(alignment: .leading) {
            VStack(spacing: 0) {
                tabPages
                JZTabBar(selection: tabBinding, downloadBadge: activeDownloads)
            }

            SidebarOverlay(isOpen: Binding(get: { router.showSidebar },
                                           set: { router.showSidebar = $0 }),
                           onSleep: { router.pendingSleep = true })
        }
        .tint(Tokens.Palette.vermilion)

        .buttonStyle(.press)
        .background(Tokens.Palette.paper.ignoresSafeArea())
        .fullScreenCover(isPresented: Binding(get: { router.showPlayer },
                                             set: { router.showPlayer = $0 })) {
            NowPlayingView()
                .environment(player)
                .environment(library)
                .environment(settings)
                .environment(downloadFlow)
                .environment(router)
        }




        .sheet(isPresented: Binding(get: { downloadFlow.isPresented && !router.showPlayer },
                                    set: { downloadFlow.isPresented = $0 }),
               onDismiss: { downloadFlow.dismiss() }) {
            DownloadSheet()
                .environment(downloadFlow)
                .environment(settings)
                .environment(player)
                .environment(router)
                .environmentObject(DownloadManager.shared)
        }
        .onAppear {

            let music = player
            SleepAudioEngine.shared.onWillStart = { [weak music] in
                if music?.isPlaying == true { music?.toggle() }
            }
            visited.insert(router.tab)
            drainIntents()



            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                CarAudioAutoPlay.shared.attach(player: player, feed: discoverFeed, library: library)
            }
        }










        .task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            for tab in AppRouter.Tab.allCases where tab != .discover {
                guard !Task.isCancelled else { return }
                if visited.contains(tab) { continue }
                if router.tab != shownTab {

                    try? await Task.sleep(nanoseconds: 800_000_000)
                    continue
                }
                visited.insert(tab)
                try? await Task.sleep(nanoseconds: 600_000_000)
            }
        }
        .onChange(of: router.tab) { _, newValue in

            PerfProbe.tabSelected(newValue.rawValue)
            reveal(newValue)
        }
        .onChange(of: scenePhase) { _, phase in

            if phase == .active {
                drainIntents()


                player.recoverIfStalled()


                DownloadManager.shared.resumeCompanionBackfill()



                Task { await discoverFeed.loadHotIfNeeded() }
            }


            if phase == .background { player.flushSnapshot(force: true) }

        }
    }




    private var tabPages: some View {
        TabPagesContainer(visited: visited, shownTab: shownTab, onOpenPlayer: openPlayer)
            .equatable()
    }















    private func reveal(_ tab: AppRouter.Tab) {
        if visited.contains(tab) {
            if reduceMotion {
                shownTab = tab
            } else {
                withAnimation(Tokens.Motion.tabContent) { shownTab = tab }
            }
            PerfProbe.tabCommitted(tab.rawValue)
            return
        }







        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {

            guard router.tab == tab else { return }
            visited.insert(tab)
            shownTab = tab

            DispatchQueue.main.async {
                PerfProbe.tabCommitted(tab.rawValue)
            }
        }
    }



    private func drainIntents() {
        for request in IntentInbox.shared.takeAll() {
            handle(request)
        }
    }

    private func handle(_ request: IntentInbox.Request) {
        switch request {
        case .playFavorites:
            let favorites = library.favorites
            guard !favorites.isEmpty else {
                router.tab = .favorites
                return
            }
            player.replaceQueue(favorites, shuffle: true)

            if let song = player.currentSong { library.recordPlayed(song) }
            router.tab = .favorites
            router.showPlayer = true
        case .startRecognition:
            router.tab = .recognize
            router.pendingRecognize = true
        case .search(let keyword):
            router.pendingSearch = keyword
            router.tab = .discover
        }
    }
}







private struct FirstVisitReveal: ViewModifier {

    var duration: Double = 0.22

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false

    func body(content: Content) -> some View {
        content
            .opacity(revealed ? 1 : 0)
            .onAppear {
                if reduceMotion {
                    revealed = true
                } else {
                    withAnimation(.easeOut(duration: duration)) { revealed = true }
                }
            }
    }
}















private struct TabPagesContainer: View, Equatable {

    let visited: Set<AppRouter.Tab>
    let shownTab: AppRouter.Tab
    let onOpenPlayer: () -> Void


    static func == (a: Self, b: Self) -> Bool {
        a.visited == b.visited && a.shownTab == b.shownTab
    }

    var body: some View {
        ZStack {
            ForEach(AppRouter.Tab.allCases, id: \.self) { tab in

                if visited.contains(tab) {


                    TabPageBody(tab: tab, onOpenPlayer: onOpenPlayer)
                        .equatable()
                        .opacity(tab == shownTab ? 1 : 0)
                        .allowsHitTesting(tab == shownTab)
                        .accessibilityHidden(tab != shownTab)
                        .zIndex(tab == shownTab ? 1 : 0)
                }
            }
        }
    }
}








private struct TabPageBody: View, Equatable {

    let tab: AppRouter.Tab
    let onOpenPlayer: () -> Void

    static func == (a: Self, b: Self) -> Bool { a.tab == b.tab }

    var body: some View {
                switch tab {
                case .discover:
                    NavigationStack {
                        DiscoverView()
                            .paperBackground()
                            .navigationTitle("发现")
                    }
                    .miniPlayerBar(onTap: onOpenPlayer)
                    .modifier(FirstVisitReveal())

                case .favorites:
                    NavigationStack {
                        FavoritesView()
                            .paperBackground()
                    }
                    .miniPlayerBar(onTap: onOpenPlayer)
                    .modifier(FirstVisitReveal())

                case .recognize:
                    NavigationStack {
                        RecognizeView()
                            .paperBackground()
                            .navigationTitle("识曲")
                    }
                    .miniPlayerBar(onTap: onOpenPlayer)
                    .modifier(FirstVisitReveal())

                case .downloads:
                    NavigationStack {
                        DownloadsTabView()
                            .paperBackground()
                            .navigationTitle("下载")
                    }
                    .miniPlayerBar(onTap: onOpenPlayer)





                    .modifier(FirstVisitReveal(duration: 0.18))

                case .settings:
                    NavigationStack {
                        SettingsView()
                    }
                    .miniPlayerBar(onTap: onOpenPlayer)
                    .modifier(FirstVisitReveal())
                }
    }
}
