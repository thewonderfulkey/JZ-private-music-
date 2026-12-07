import io

p = 'ios/JZMusicHelper/Views/Components.swift'
raw = io.open(p, 'rb').read()
crlf = b'\r\n' in raw
s = raw.decode('utf-8').replace('\r\n', '\n')

anchor = '''private struct ScrollTouchFix: UIViewRepresentable {
'''
assert anchor in s

addition = '''/// 全局"刚点过哪一行"。**所有列表行共用这一套短按反馈**：
/// 手指落下**不亮**（所以上下滑动不会误触发亮带），点成功那一下才回放亮带。
///
/// 为什么不用 `isPressed`：列表要能滚动就得保留系统的触摸犹豫（`delaysContentTouches`），
/// 而这个犹豫会让 `isPressed` 来得太晚 —— 快速点按看不到，滑动却能看到（更糟）。
/// 改成"动作触发"两件事一起解决：滚动绝不误闪，点按一定看得见。
///
/// 用法：行动作里先 `RowTapFlash.shared.flash(id)`，行上加 `.tapFlashRow(id)`。
final class RowTapFlash: ObservableObject {

    static let shared = RowTapFlash()

    /// 正在回放的那一行（nil = 没有）
    @Published private(set) var rowID: String?
    /// 每次点按 +1：同一行连点也能重新播放动画
    @Published private(set) var token = 0
    /// 最后一次请求的序号，用来丢弃过期的清除任务
    private var latest = 0

    private init() {}

    func flash(_ id: String) {
        token &+= 1
        latest = token
        rowID = id
        let stamp = token
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) { [weak self] in
            guard let self, self.latest == stamp else { return }
            self.rowID = nil
        }
    }
}

private struct TapFlashRowModifier: ViewModifier {

    let id: String

    @ObservedObject private var flash = RowTapFlash.shared

    func body(content: Content) -> some View {
        content.background {
            if flash.rowID == id {
                TapFlashBand().id(flash.token)
            }
        }
    }
}

extension View {
    /// 行背景的短按回放（配合 `RowTapFlash.shared.flash(id)`）
    func tapFlashRow(_ id: String) -> some View {
        modifier(TapFlashRowModifier(id: id))
    }
}

'''

s = s.replace(anchor, addition + anchor, 1)
if crlf:
    s = s.replace('\n', '\r\n')
io.open(p, 'wb').write(s.encode('utf-8'))
print('RowTapFlash added')
