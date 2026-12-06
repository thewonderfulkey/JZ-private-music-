import io

p = 'ios/JZMusicHelper/Views/DownloadsTabView.swift'
raw = io.open(p, 'rb').read()
crlf = b'\r\n' in raw
s = raw.decode('utf-8').replace('\r\n', '\n')

# 1) 新增闪烁状态（紧跟「左滑目标」那一段）
old = '''    /// 第 47 轮：左滑「歌曲信息」的目标条目（nil = 不弹）
    @State private var editingItem: DownloadItem?
'''
new = '''    /// 第 47 轮：左滑「歌曲信息」的目标条目（nil = 不弹）
    @State private var editingItem: DownloadItem?
    /// 第六十三轮：下载页的行要保留系统的触摸犹豫（左滑才拖得动），因此拿不到实时的
    /// `isPressed`。改成**点下去那一刻回放一次亮带**（`TapFlashBand`），保证"点了有反馈"。
    /// `tappedID` = 哪一行在闪，`tapToken` 每次 +1，用来让同一行连点也能重播动画。
    @State private var tappedID: UUID?
    @State private var tapToken = 0
'''
assert old in s, 'state anchor not found'
s = s.replace(old, new, 1)

# 2) 行动作触发 + 样式换成 .plain
old = '''        return Button {
            if selectMode {
                picked = BatchSelection.toggling(picked, item.id)
                return
            }
'''
new = '''        return Button {
            // 第六十三轮：先给一次短按反馈（这一行拿不到实时 isPressed，见 `tappedID` 注释）
            showTapFlash(item.id)
            if selectMode {
                picked = BatchSelection.toggling(picked, item.id)
                return
            }
'''
assert old in s, 'action anchor not found'
s = s.replace(old, new, 1)

old = '''        .buttonStyle(.rowPressSwipeable)
        // 2026-11-22：行一露脸就排队挂左滑（不等列表级 arm 的下一次触发）。
'''
new = '''        // 第六十三轮：**不能再挂 `.rowPressToPage`** —— 那个样式会关掉所在 List 的
        // `delaysContentTouches`，关掉之后横向拖拽被行里的按钮先接住，左滑就永远拖不动。
        // 这一行改成系统默认样式 + 点按回放（`TapFlashBand`）。
        .buttonStyle(.plain)
        .background {
            if tappedID == item.id {
                TapFlashBand().id(tapToken)
            }
        }
        // 2026-11-22：行一露脸就排队挂左滑（不等列表级 arm 的下一次触发）。
'''
assert old in s, 'style anchor not found'
s = s.replace(old, new, 1)

# 3) 辅助方法（放在 completedRow 前面）
old = '''    private func completedRow(_ item: DownloadItem) -> some View {
'''
new = '''    /// 第六十三轮：点一下行 → 回放一次短按亮带（0.16s 铺满 + 0.17s 淡掉）。
    private func showTapFlash(_ id: UUID) {
        tapToken &+= 1
        tappedID = id
        let token = tapToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) {
            if tapToken == token { tappedID = nil }
        }
    }

    private func completedRow(_ item: DownloadItem) -> some View {
'''
assert old in s, 'func anchor not found'
s = s.replace(old, new, 1)

if crlf:
    s = s.replace('\n', '\r\n')
io.open(p, 'wb').write(s.encode('utf-8'))
print('downloads row updated')
