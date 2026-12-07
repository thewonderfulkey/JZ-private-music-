import io

p = 'ios/JZMusicHelper/Views/DiscoverView.swift'
raw = io.open(p, 'rb').read()
crlf = b'\r\n' in raw
s = raw.decode('utf-8').replace('\r\n', '\n')

anchor = '// MARK: - 十六进制色'
assert anchor in s

block = '''// MARK: - 最近播放整页（发现页「最近播放 → 查看全部」）
//
// 第六十五轮（老板）：模块里横滑只露 8 首，可库里其实存到 50 首，剩下的一直没有入口。
// 版式与「搜索结果 / 收藏」一致：整行 SongRow，点一首就把**整份最近播放**当队列从这首起播。
// 行的短按反馈走全局那一套（`.plain` + 行动作回放），和别的列表同一个观感。
struct RecentPlaysView: View {

    @Environment(LibraryStore.self) private var library
    @Environment(PlayerEngine.self) private var player
    @Environment(AppRouter.self) private var router

    @State private var locator = SongLocator()

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(library.recentSongs.enumerated()), id: \\.element.id) { index, song in
                    Button {
                        RowTapFlash.shared.flash(song.id)
                        // 队列要在记录之前取好：`recordPlayed` 会把这句挪到最前面，
                        // 先取一份快照，`startAt: index` 才对准用户点的那一首。
                        let queue = library.recentSongs
                        library.recordPlayed(song)
                        RowTap.afterHighlight {
                            player.play(queue: queue, startAt: index)
                            router.showPlayer = true
                        }
                    } label: {
                        SongRow(song: song,
                                showsFavorite: true,
                                isFavorite: library.isFavorite(song),
                                onFavorite: {
                                    Haptics.favorite()
                                    withAnimation(Tokens.Motion.favorite) {
                                        library.toggleFavorite(song)
                                    }
                                })
                            .padding(.horizontal, Tokens.Spacing.pageMargin)
                    }
                    .buttonStyle(.plain)
                    .tapFlashRow(song.id)
                    .id(song.id)
                    .locatedFlash(active: locator.isHighlighted(song))
                }
                MiniPlayerSpacer()
            }
            .padding(.top, Tokens.Spacing.xs)
            .readableWidth()
        }
        .scrollIndicators(.hidden)
        .background(Tokens.Palette.paper.ignoresSafeArea())
        .navigationTitle("最近播放")
        .navigationBarTitleDisplayMode(.inline)
    }
}

'''

s = s.replace(anchor, block + anchor, 1)
if crlf:
    s = s.replace('\n', '\r\n')
io.open(p, 'wb').write(s.encode('utf-8'))
print('RecentPlaysView appended')
