import io

p = 'ios/JZMusicHelper/Views/SleepView.swift'
raw = io.open(p, 'rb').read()
crlf = b'\r\n' in raw
s = raw.decode('utf-8').replace('\r\n', '\n')

# 调用点：onLongPress -> onDownload
old = '''                          onLongPress: { Haptics.tabChanged(); volumeTarget = s })'''
new = '''                          onDownload: { Haptics.tabChanged(); volumeTarget = s })'''
assert old in s, 'call site not found'
s = s.replace(old, new, 1)

# 说明文案：长按 -> 点名字
old = '''        Text("点左边图标开一层，拖动卡里的滑杆单独调音量；长按可以下载到本地。\\n已下载 \\(library.downloaded.count) 个 · 本地 \\(fmt(library.libraryBytes)) · 缓存 \\(fmt(library.cacheBytes))")'''
new = '''        Text("点左边图标开一层，拖动卡里的滑杆单独调音量；点名字可以下载到本地。\\n已下载 \\(library.downloaded.count) 个 · 本地 \\(fmt(library.libraryBytes)) · 缓存 \\(fmt(library.cacheBytes))")'''
assert old in s, 'footer note not found'
s = s.replace(old, new, 1)

# 卡片属性：onLongPress -> onDownload
old = '''    let onTap: () -> Void
    let onLevel: (Double) -> Void
    let onLongPress: () -> Void

    @State private var didLongPress = false
'''
new = '''    let onTap: () -> Void
    let onLevel: (Double) -> Void
    /// 点名字：下载到本地（第六十二轮：原来是长按，长按功能全部下线）
    let onDownload: () -> Void
'''
assert old in s, 'tile props not found'
s = s.replace(old, new, 1)

# 图标按钮：不再需要 didLongPress 防抖
old = '''            Button {
                if didLongPress { didLongPress = false; return }
                onTap()
            } label: {'''
new = '''            Button {
                onTap()
            } label: {'''
assert old in s, 'icon button not found'
s = s.replace(old, new, 1)

# 名字：长按 -> 单击
old = '''                .contentShape(Rectangle())
                // 长按名字（不是滑杆）才能调出下载面板
                .onLongPressGesture(minimumDuration: 0.4) {
                    didLongPress = true
                    onLongPress()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { didLongPress = false }
                }
'''
new = '''                .contentShape(Rectangle())
                // 第六十二轮：长按下线 —— 点名字直接调出下载面板（看得见的入口，不用猜）
                .onTapGesture { onDownload() }
'''
assert old in s, 'name long press not found'
s = s.replace(old, new, 1)

if crlf:
    s = s.replace('\n', '\r\n')
io.open(p, 'wb').write(s.encode('utf-8'))
print('sleep tile long press -> tap')
