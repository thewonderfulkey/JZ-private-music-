import io

p = 'ios/JZMusicHelper/Views/Components.swift'
raw = io.open(p, 'rb').read()
crlf = b'\r\n' in raw
s = raw.decode('utf-8').replace('\r\n', '\n')

# 1) RowPressButtonStyle：去掉 keepsSystemTouchDelay（下载行改用 .plain + 行动作回放）
old = '''    /// 这一行所在的列表有没有 `swipeActions`。
    /// **有左滑的列表必须保持系统的触摸犹豫**，否则行根本拖不动（见 `ScrollTouchFix` 的注释）。
    /// 目前只有下载页的「已下载」列表挂了左滑。
    var keepsSystemTouchDelay: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        PressFeedbackSurface(isPressed: configuration.isPressed,
                             scale: 1, dim: 1, isRow: true,
                             snappyTouch: !keepsSystemTouchDelay) {
            configuration.label
        }
    }
'''
new = '''    func makeBody(configuration: Configuration) -> some View {
        PressFeedbackSurface(isPressed: configuration.isPressed,
                             scale: 1, dim: 1, isRow: true) {
            configuration.label
        }
    }
'''
assert old in s
s = s.replace(old, new, 1)

old = '''    /// 用法（**有左滑的列表行**，目前只有下载页）：保留 `delaysContentTouches`，
    /// 否则横向拖拽会被行里的按钮吃掉，`.swipeActions` 永远不触发。
    static var rowPressSwipeable: RowPressButtonStyle {
        RowPressButtonStyle(keepsSystemTouchDelay: true)
    }
'''
assert old in s
s = s.replace(old, '', 1)

# 2) PressFeedbackSurface：去掉 snappyTouch，恢复"行就挂 ScrollTouchFix"
old = '''    /// 要不要关掉所在 `UIScrollView` 的 `delaysContentTouches`。
    /// **有左滑的列表必须为 false**：关掉"触摸犹豫"后，横向拖拽会被行里的按钮先接住，
    /// List 的行就再也拖不动了（v2.4.174 加回来 → 下载 tab 左滑从此失效）。
    let snappyTouch: Bool
'''
assert old in s
s = s.replace(old, '', 1)

old = '''    init(isPressed: Bool, scale: CGFloat, dim: Double, isRow: Bool,
         snappyTouch: Bool = true,
         @ViewBuilder content: () -> Content) {
        self.isPressed = isPressed
        self.scale = scale
        self.dim = dim
        self.isRow = isRow
        self.snappyTouch = snappyTouch
        self.content = content()
    }
'''
new = '''    init(isPressed: Bool, scale: CGFloat, dim: Double, isRow: Bool,
         @ViewBuilder content: () -> Content) {
        self.isPressed = isPressed
        self.scale = scale
        self.dim = dim
        self.isRow = isRow
        self.content = content()
    }
'''
assert old in s
s = s.replace(old, new, 1)

old = '''            // 只给行：关掉所在 UIScrollView/List 的 delaysContentTouches。
            // 搜索框/工具栏不挂，避免"点搜索没反应"；
            // **有左滑的列表不挂**（`snappyTouch == false`）：见 `RowPressButtonStyle.keepsSystemTouchDelay`。
            .background {
                if isRow && snappyTouch {
                    ScrollTouchFix().frame(width: 1, height: 1)
                }
            }
'''
new = '''            // 只给行：关掉所在 UIScrollView/List 的 delaysContentTouches。
            // 搜索框/工具栏不挂，避免"点搜索没反应"。
            // 有左滑的列表**不用这个样式**（下载页的行用 `.plain` + 行动作回放），
            // 因为关了触摸犹豫，`swipeActions` 就再也拖不动。
            .background {
                if isRow {
                    ScrollTouchFix().frame(width: 1, height: 1)
                }
            }
'''
assert old in s
s = s.replace(old, new, 1)

# 3) ScrollTouchFix 注释同步
old = '''/// 所以现在**按列表分流**：有左滑的列表用 `.rowPressSwipeable`（不挂这个探针），
/// 其它列表照旧（点了立刻亮）。
'''
new = '''/// 所以有左滑的列表（下载页）**不用这个样式**：那几行用 `.plain` + 行动作触发的
/// 亮带回放（`TapFlashBand`），既保留系统的触摸犹豫（左滑能拖），又有一次看得见的反馈。
'''
assert old in s
s = s.replace(old, new, 1)

# 4) 追加 TapFlashBand（放在 ScrollTouchFix 之后）
old = '''private struct ScrollTouchFix: UIViewRepresentable {
'''
new = '''/// 一次"短按"亮带回放 —— 给**拿不到实时 `isPressed`** 的行用（下载页那几行）。
///
/// 为什么需要它：那几行所在的 List 必须保留 `delaysContentTouches`（否则左滑拖不动），
/// 代价是 `isPressed` 在快速点按时根本来不及渲染 —— 老板看到的"点了没反馈"。
/// 所以改成**行动作触发**：点下去（Button action 执行）那一刻把同一段亮带回放一次：
/// 52% → 100%（0.16s）+ 0.10s 到 18%，再 0.17s 淡掉。和别的列表是同一套参数。
struct TapFlashBand: View {

    @State private var progress: CGFloat = 0
    @State private var alpha: Double = 0

    var body: some View {
        Rectangle()
            .fill(Color.primary)
            .scaleEffect(x: CGFloat(PressTiming.washStartWidth)
                            + (1 - CGFloat(PressTiming.washStartWidth)) * progress,
                         y: 1, anchor: .center)
            .opacity(alpha)
            .allowsHitTesting(false)
            .onAppear {
                withAnimation(.easeInOut(duration: PressTiming.washExpand)) { progress = 1 }
                withAnimation(.easeOut(duration: PressTiming.washAlphaIn)) {
                    alpha = PressTiming.washAlphaTap
                }
                withAnimation(.easeOut(duration: PressTiming.tapFade)
                                .delay(PressTiming.washExpand + 0.04)) { alpha = 0 }
            }
    }
}

private struct ScrollTouchFix: UIViewRepresentable {
'''
assert old in s
s = s.replace(old, new, 1)

if crlf:
    s = s.replace('\n', '\r\n')
io.open(p, 'wb').write(s.encode('utf-8'))
print('components updated')
