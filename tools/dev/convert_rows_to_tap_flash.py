import io

def load(p):
    raw = io.open(p, 'rb').read()
    crlf = b'\r\n' in raw
    return raw.decode('utf-8').replace('\r\n', '\n'), crlf

def save(p, s, crlf):
    if crlf:
        s = s.replace('\n', '\r\n')
    io.open(p, 'wb').write(s.encode('utf-8'))

def patch(p, pairs):
    s, crlf = load(p)
    for i, (old, new) in enumerate(pairs, 1):
        assert old in s, f'{p}: pair {i} not found\n---\n{old[:200]}'
        s = s.replace(old, new, 1)
    save(p, s, crlf)
    print('patched', p)

V = 'ios/JZMusicHelper/Views/'

# ---------------------------------------------------------------- ArtistDetailView
patch(V + 'ArtistDetailView.swift', [
('''                            Button {
                                // 队列仍是这位歌手的全部歌（搜索只筛显示）
                                // 队列 = 当前可见（筛选后）列表；空查询时就是这位歌手的全部歌
                                play(visibleReleases.map(\\.song), at: index)
''',
 '''                            Button {
                                // 队列仍是这位歌手的全部歌（搜索只筛显示）
                                // 队列 = 当前可见（筛选后）列表；空查询时就是这位歌手的全部歌
                                // 第六十四轮：短按反馈改由动作触发（手指落下不亮 → 滚动不误闪）
                                RowTapFlash.shared.flash(release.song.id)
                                play(visibleReleases.map(\\.song), at: index)
'''),
('''                            .buttonStyle(.rowPressToPage)
                            // 第四十四轮：行 id 要让 ScrollViewReader 找得到
''',
 '''                            .buttonStyle(.plain)
                            .tapFlashRow(release.song.id)
                            // 第四十四轮：行 id 要让 ScrollViewReader 找得到
'''),
])

# ---------------------------------------------------------------- ChartSongsView
patch(V + 'ChartSongsView.swift', [
('''        Button {
            play(visibleSongs, at: index)
        } label: {
            SongRow(song: song,
''',
 '''        Button {
            RowTapFlash.shared.flash(song.id)
            play(visibleSongs, at: index)
        } label: {
            SongRow(song: song,
'''),
('''        .buttonStyle(.rowPressToPage)
        .id(song.id)
''',
 '''        .buttonStyle(.plain)
        .tapFlashRow(song.id)
        .id(song.id)
'''),
])

# ---------------------------------------------------------------- LibraryView
patch(V + 'LibraryView.swift', [
('''                                Button {
                                    // 第四十七轮：起播放回延后那一拍——它一执行就让整页重算，行里的按压高亮会被清掉，
                                    // 表现就是「一松手高亮就闪没了」。记最近仍然立刻做（它不改当前列表）。
                                    library.recordPlayed(song)
''',
 '''                                Button {
                                    // 第四十七轮：起播放回延后那一拍——它一执行就让整页重算，行里的按压高亮会被清掉，
                                    // 表现就是「一松手高亮就闪没了」。记最近仍然立刻做（它不改当前列表）。
                                    // 第六十四轮：短按反馈改由动作触发（手指落下不亮 → 滚动不误闪）
                                    RowTapFlash.shared.flash(song.id)
                                    library.recordPlayed(song)
'''),
('''                                .buttonStyle(.rowPressToPage)
                                // 第四十四轮：行 id 要让 ScrollViewReader 找得到
''',
 '''                                .buttonStyle(.plain)
                                .tapFlashRow(song.id)
                                // 第四十四轮：行 id 要让 ScrollViewReader 找得到
'''),
])

# ---------------------------------------------------------------- MyPlaylistViews（两处）
patch(V + 'MyPlaylistViews.swift', [
('''                        .buttonStyle(.rowPress)
                        .accessibilityHint("打开歌单")
''',
 '''                        // 第六十四轮：手指落下不亮（滚动不误闪）；点成功那一下回放亮带。
                        .buttonStyle(.plain)
                        .tapFlashRow(playlist.id)
                        .simultaneousGesture(TapGesture().onEnded {
                            RowTapFlash.shared.flash(playlist.id)
                        })
                        .accessibilityHint("打开歌单")
'''),
('''        Button {
            play(visibleSongs, at: index)
        } label: {
            SongRow(song: song,
                    showsFavorite: true,
''',
 '''        Button {
            RowTapFlash.shared.flash(song.id)
            play(visibleSongs, at: index)
        } label: {
            SongRow(song: song,
                    showsFavorite: true,
'''),
('''        .buttonStyle(.rowPressToPage)
        .id(song.id)
        .locatedFlash(active: locator.isHighlighted(song))
''',
 '''        .buttonStyle(.plain)
        .tapFlashRow(song.id)
        .id(song.id)
        .locatedFlash(active: locator.isHighlighted(song))
'''),
])

# ---------------------------------------------------------------- NeteaseChartSongsView
patch(V + 'NeteaseChartSongsView.swift', [
('''                        Button {
                            // 队列 = 当前可见（筛选后）列表；空查询时就是整榜
                            play(visibleSongs, at: index)
''',
 '''                        Button {
                            // 队列 = 当前可见（筛选后）列表；空查询时就是整榜
                            RowTapFlash.shared.flash(song.id)
                            play(visibleSongs, at: index)
'''),
('''                        .buttonStyle(.rowPressToPage)
                        .accessibilityLabel("第 \\(index + 1) 名，\\(song.name)，\\(song.singer)")
''',
 '''                        .buttonStyle(.plain)
                        .tapFlashRow(song.id)
                        .accessibilityLabel("第 \\(index + 1) 名，\\(song.name)，\\(song.singer)")
'''),
])

# ---------------------------------------------------------------- NeteasePlaylistView
patch(V + 'NeteasePlaylistView.swift', [
('''                Button {
                    // 队列 = 当前可见（筛选后）列表；空查询时就是整页
                    play(visibleSongs, at: index)
''',
 '''                Button {
                    // 队列 = 当前可见（筛选后）列表；空查询时就是整页
                    RowTapFlash.shared.flash(song.id)
                    play(visibleSongs, at: index)
'''),
('''                .buttonStyle(.rowPressToPage)
                .accessibilityLabel("第 \\(index + 1) 首，\\(song.name)，\\(song.singer)")
''',
 '''                .buttonStyle(.plain)
                .tapFlashRow(song.id)
                .accessibilityLabel("第 \\(index + 1) 首，\\(song.name)，\\(song.singer)")
'''),
])

# ---------------------------------------------------------------- NewSongsView
patch(V + 'NewSongsView.swift', [
('''        Button {
            play(visibleReleases.map(\\.song), at: index)
        } label: {
            SongRow(song: release.song,
''',
 '''        Button {
            RowTapFlash.shared.flash(release.song.id)
            play(visibleReleases.map(\\.song), at: index)
        } label: {
            SongRow(song: release.song,
'''),
('''        .buttonStyle(.rowPressToPage)
        .id(release.song.id)
''',
 '''        .buttonStyle(.plain)
        .tapFlashRow(release.song.id)
        .id(release.song.id)
'''),
])

# ---------------------------------------------------------------- PlaylistDetailView
patch(V + 'PlaylistDetailView.swift', [
('''        Button {
            play(visibleReleases.map(\\.song), at: index)
        } label: {
            SongRow(song: release.song,
''',
 '''        Button {
            RowTapFlash.shared.flash(release.song.id)
            play(visibleReleases.map(\\.song), at: index)
        } label: {
            SongRow(song: release.song,
'''),
('''        .buttonStyle(.rowPressToPage)
        .id(release.song.id)
''',
 '''        .buttonStyle(.plain)
        .tapFlashRow(release.song.id)
        .id(release.song.id)
'''),
])

# ---------------------------------------------------------------- RecognizeView（两处）
patch(V + 'RecognizeView.swift', [
('''                            Button {
                                play(song)
                            } label: {
                                versionRow(song)
                            }
                            .padding(.horizontal, Tokens.Spacing.pageMargin)
                            .buttonStyle(.rowPressToPage)
''',
 '''                            Button {
                                RowTapFlash.shared.flash(song.id)
                                play(song)
                            } label: {
                                versionRow(song)
                            }
                            .padding(.horizontal, Tokens.Spacing.pageMargin)
                            .buttonStyle(.plain)
                            .tapFlashRow(song.id)
'''),
('''                        Button {
                            play(song)
                        } label: {
                            SongRow(song: song)
                        }
                        .padding(.horizontal, Tokens.Spacing.pageMargin)
                        .buttonStyle(.rowPressToPage)
''',
 '''                        Button {
                            RowTapFlash.shared.flash(song.id)
                            play(song)
                        } label: {
                            SongRow(song: song)
                        }
                        .padding(.horizontal, Tokens.Spacing.pageMargin)
                        .buttonStyle(.plain)
                        .tapFlashRow(song.id)
'''),
])

# ---------------------------------------------------------------- SearchTabView（联想 + 结果）
patch(V + 'SearchTabView.swift', [
('''                    Button {
                        // 点一条 = 拿它当关键词直接搜（不是直接播放：用户可能还想看别的平台版本）
                        suggestActive = false
''',
 '''                    Button {
                        // 点一条 = 拿它当关键词直接搜（不是直接播放：用户可能还想看别的平台版本）
                        RowTapFlash.shared.flash(song.id)
                        suggestActive = false
'''),
('''                    .buttonStyle(.rowPress)
                    .accessibilityLabel("搜索 \\(song.name)")
''',
 '''                    .buttonStyle(.plain)
                    .tapFlashRow(song.id)
                    .accessibilityLabel("搜索 \\(song.name)")
'''),
('''                            Button {
                                // 第四十七轮：起播放回延后那一拍——它一执行就让整页重算，行里的按压高亮会被清掉，
                                // 表现就是「一松手高亮就闪没了」。记最近仍然立刻做（它不改当前列表）。
                                library.recordPlayed(song)
''',
 '''                            Button {
                                // 第四十七轮：起播放回延后那一拍——它一执行就让整页重算，行里的按压高亮会被清掉，
                                // 表现就是「一松手高亮就闪没了」。记最近仍然立刻做（它不改当前列表）。
                                // 第六十四轮：短按反馈改由动作触发（手指落下不亮 → 滚动不误闪）
                                RowTapFlash.shared.flash(song.id)
                                library.recordPlayed(song)
'''),
('''                            .buttonStyle(.rowPressToPage)
                            // 第四十四轮：行 id 要让 ScrollViewReader 找得到
''',
 '''                            .buttonStyle(.plain)
                            .tapFlashRow(song.id)
                            // 第四十四轮：行 id 要让 ScrollViewReader 找得到
'''),
])

# ---------------------------------------------------------------- NowPlayingView（歌词行 + 播放队列行）
patch(V + 'NowPlayingView.swift', [
('''            Button {
                onTap()
            } label: {
                textContent
                    .multilineTextAlignment(.center)
            }
            .buttonStyle(.rowPress)
''',
 '''            Button {
                // 第六十四轮：短按反馈改由动作触发（滚动歌词不会误闪）
                RowTapFlash.shared.flash("lyric-\\(index)")
                onTap()
            } label: {
                textContent
                    .multilineTextAlignment(.center)
            }
            .buttonStyle(.plain)
            .tapFlashRow("lyric-\\(index)")
'''),
('''        return Button {
            player.jump(to: index)
            dismiss()
        } label: {
''',
 '''        return Button {
            RowTapFlash.shared.flash(song.id)
            player.jump(to: index)
            dismiss()
        } label: {
'''),
('''        .buttonStyle(.rowPress)
        .accessibilityLabel("\\(index + 1) \\(song.name)，\\(song.singer)")
''',
 '''        .buttonStyle(.plain)
        .tapFlashRow(song.id)
        .accessibilityLabel("\\(index + 1) \\(song.name)，\\(song.singer)")
'''),
])

print('all pages converted')
