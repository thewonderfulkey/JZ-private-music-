import io

def load(p):
    raw = io.open(p, 'rb').read()
    crlf = b'\r\n' in raw
    text = raw.decode('utf-8').replace('\r\n', '\n')
    return text, crlf

def save(p, text, crlf):
    if crlf:
        text = text.replace('\n', '\r\n')
    io.open(p, 'wb').write(text.encode('utf-8'))

# ---------- 助眠：自定义组合的删除从长按菜单改成卡片右上角的 ✕ ----------
p = 'ios/JZMusicHelper/Views/SleepView.swift'
s, crlf = load(p)

old = '''                    ForEach(store.custom) { p in
                        Button { Haptics.success(); engine.apply(p) } label: { presetCard(p) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) {
                                    Haptics.warning()
                                    store.delete(p.id)
                                } label: { Label("删除这个组合", systemImage: "trash") }
                            }
                    }
'''
new = '''                    ForEach(store.custom) { p in
                        // 第六十二轮：长按菜单下线（全局不要"长按才有"的功能）。
                        // 组合的删除改成卡片右上角一个 ✕ —— 看得见、点得到。
                        ZStack(alignment: .topTrailing) {
                            Button { Haptics.success(); engine.apply(p) } label: { presetCard(p) }
                                .buttonStyle(.plain)
                            Button {
                                Haptics.warning()
                                store.delete(p.id)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 15))
                                    .foregroundStyle(Color.secondary)
                                    .padding(6)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("删除组合「\\(p.name)」")
                        }
                    }
'''
assert old in s, 'sleep preset menu not found'
s = s.replace(old, new, 1)
save(p, s, crlf)
print('sleep preset delete -> visible x')

# ---------- 歌单：删除从长按菜单改成详情页工具栏的垃圾桶 ----------
p = 'ios/JZMusicHelper/Views/MyPlaylistViews.swift'
s, crlf = load(p)

old = '''                        .buttonStyle(.rowPress)
                        .contextMenu {
                            Button("删除歌单", role: .destructive) {
                                store.remove(playlist.id)
                            }
                        }
'''
new = '''                        .buttonStyle(.rowPress)
'''
assert old in s, 'playlist row menu not found'
s = s.replace(old, new, 1)

old = '''    @Environment(MyPlaylistStore.self) private var store
    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router

    /// 第四十四轮：「定位到正在播放」的状态
    @State private var locator = SongLocator()
'''
new = '''    @Environment(MyPlaylistStore.self) private var store
    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router
    @Environment(\\.dismiss) private var dismiss

    /// 第四十四轮：「定位到正在播放」的状态
    @State private var locator = SongLocator()
    /// 第六十二轮：长按菜单下线，歌单删除挪到工具栏的垃圾桶（要一次确认）。
    @State private var confirmingDelete = false
'''
assert old in s, 'playlist detail state block not found'
s = s.replace(old, new, 1)

old = '''            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    LocateNowPlayingButton {
                        locator.locate(current: player.currentSong,
                                       songs: playlist?.songs ?? [],
                                       proxy: proxy)
                    }
                }
            }
'''
new = '''            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if let playlist {
                        Button(role: .destructive) {
                            confirmingDelete = true
                        } label: {
                            Image(systemName: "trash")
                        }
                        .accessibilityLabel("删除歌单「\\(playlist.name)」")
                    }
                    LocateNowPlayingButton {
                        locator.locate(current: player.currentSong,
                                       songs: playlist?.songs ?? [],
                                       proxy: proxy)
                    }
                }
            }
            .confirmationDialog("删除「\\(playlist?.name ?? "这个歌单")」？",
                                isPresented: $confirmingDelete,
                                titleVisibility: .visible) {
                Button("删除歌单", role: .destructive) {
                    guard let id = playlist?.id else { return }
                    store.remove(id)
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            }
'''
assert old in s, 'playlist toolbar not found'
s = s.replace(old, new, 1)
save(p, s, crlf)
print('playlist delete -> toolbar trash + confirm')
