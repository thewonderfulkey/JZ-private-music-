import io, re

# ---------- 1) 搜索行：长按菜单（下载…/收藏）整段删除 ----------
p = 'ios/JZMusicHelper/Views/SearchTabView.swift'
s = io.open(p, encoding='utf-8', newline='').read()
old = '''                            .contextMenu {
                                Button {
                                    downloadFlow.start(song: song, want: player.quality)
                                } label: {
                                    Label("下载…", systemImage: "arrow.down.circle")
                                }
                                Button {
                                    library.toggleFavorite(song)
                                } label: {
                                    Label(library.isFavorite(song) ? "取消收藏" : "收藏",
                                          systemImage: library.isFavorite(song) ? "heart.slash" : "heart")
                                }
                            }
'''
assert old in s, 'search contextMenu not found'
s = s.replace(old, '', 1)
io.open(p, 'w', encoding='utf-8', newline='').write(s)

# ---------- 2) 收藏行：长按菜单（下载…/取消收藏）整段删除 ----------
p = 'ios/JZMusicHelper/Views/LibraryView.swift'
s = io.open(p, encoding='utf-8', newline='').read()
old = '''                                .contextMenu {
                                    Button {
                                        downloadFlow.start(song: song, want: player.quality)
                                    } label: {
                                        Label("下载…", systemImage: "arrow.down.circle")
                                    }
                                    Button(role: .destructive) {
                                        library.toggleFavorite(song)
                                    } label: {
                                        Label("取消收藏", systemImage: "heart.slash")
                                    }
                                }
'''
assert old in s, 'library contextMenu not found'
s = s.replace(old, '', 1)
io.open(p, 'w', encoding='utf-8', newline='').write(s)

# ---------- 3) 下载页 正在下载 / 失败 行：长按菜单删除（左滑里已有同样动作） ----------
p = 'ios/JZMusicHelper/Views/DownloadsTabView.swift'
s = io.open(p, encoding='utf-8', newline='').read()
old = '''        .contextMenu {
            Button(role: .destructive) {
                downloads.cancel(itemID: item.id)
            } label: {
                Label("取消下载", systemImage: "xmark.circle")
            }
        }
'''
assert old in s, 'active row contextMenu not found'
s = s.replace(old, '', 1)
old = '''        .contextMenu {
            Button {
                downloads.retry(itemID: item.id, useBackground: true)
            } label: {
                Label("重试", systemImage: "arrow.clockwise")
            }
            Button(role: .destructive) {
                downloads.remove(itemID: item.id, deleteFile: true)
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
'''
assert old in s, 'failed row contextMenu not found'
s = s.replace(old, '', 1)
io.open(p, 'w', encoding='utf-8', newline='').write(s)

print('context menus removed from search / library / downloads')
