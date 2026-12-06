import io

path = r'ios/JZMusicHelper/Views/Components.swift'
src = io.open(path, encoding='utf-8', newline='').read()

start_marker = '/// 按压态的唯一渲染层'
end_marker = '/// 0×0 探针：只给列表行用'

i = src.index(start_marker)
j = src.index(end_marker)

new_block = '''/// 按压态的唯一渲染层：把 `isPressed` 变成 LP 的单层横向亮带（行）或缩/压暗（按钮）。
///
/// 第六十二轮（2026-12-07，老板："长按根本没有什么作用，做这个前端动画显示也就没什么必要，
/// 所以可以只保留短按的动画，长按的取消掉即可，全局生效，全局只有短按反馈动画即可"）：
/// **长按那一整套整段删除** —— 0.30s 门槛、33% 亮区、0.80s 生长、松手 0.30s 淡出、
/// 以及配套的计时任务与状态。现在每一次按压只有一件事：
/// 亮带从 52% 宽铺满整行（0.16s）、亮度 0.10s 到 18%，松手 0.17s 淡掉。
/// 行里只剩**一层普通矩形**（连自定义 `Shape` 都没有了），对 `List` 的左滑干扰最小。
private struct PressFeedbackSurface<Content: View>: View {
    let isPressed: Bool
    let scale: CGFloat
    let dim: Double
    let isRow: Bool
    /// 要不要关掉所在 `UIScrollView` 的 `delaysContentTouches`。
    /// **有左滑的列表必须为 false**：关掉"触摸犹豫"后，横向拖拽会被行里的按钮先接住，
    /// List 的行就再也拖不动了（v2.4.174 加回来 → 下载 tab 左滑从此失效）。
    let snappyTouch: Bool
    let content: Content

    @Environment(\\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    /// 行亮带的宽度进度（0 = 52% 宽，1 = 整行）；按钮不用。
    @State private var washProgress: Double = 0
    /// 行亮带的亮度；按钮不用。
    @State private var washAlpha: Double = 0
    @State private var pressedAt = Date()
    @State private var releaseTask: Task<Void, Never>?
    @State private var expandTask: Task<Void, Never>?

    init(isPressed: Bool, scale: CGFloat, dim: Double, isRow: Bool,
         snappyTouch: Bool = true,
         @ViewBuilder content: () -> Content) {
        self.isPressed = isPressed
        self.scale = scale
        self.dim = dim
        self.isRow = isRow
        self.snappyTouch = snappyTouch
        self.content = content()
    }

    var body: some View {
        content
            .background {
                if isRow { rowWash }
            }
            .scaleEffect(!isRow && !reduceMotion && shown ? scale : 1)
            .opacity(!isRow && shown ? (reduceMotion ? min(dim, 0.7) : dim) : 1)
            // 只给行：关掉所在 UIScrollView/List 的 delaysContentTouches。
            // 搜索框/工具栏不挂，避免"点搜索没反应"；
            // **有左滑的列表不挂**（`snappyTouch == false`）：见 `RowPressButtonStyle.keepsSystemTouchDelay`。
            .background {
                if isRow && snappyTouch {
                    ScrollTouchFix().frame(width: 1, height: 1)
                }
            }
            .onAppear {
                if isPressed {
                    if isRow {
                        washProgress = 1
                        washAlpha = PressTiming.washAlphaTap
                    } else {
                        shown = true
                    }
                }
            }
            .onChange(of: isPressed) { _, pressed in
                releaseTask?.cancel()
                if isRow {
                    handleRowPress(pressed)
                } else if pressed {
                    pressedAt = Date()
                    withAnimation(Tokens.Motion.pressDown) { shown = true }
                } else {
                    let elapsed = Date().timeIntervalSince(pressedAt)
                    let remain = max(0, PressTiming.minVisible - elapsed)
                    releaseTask = Task { @MainActor in
                        if remain > 0 {
                            try? await Task.sleep(nanoseconds: UInt64(remain * 1_000_000_000))
                        }
                        guard !Task.isCancelled else { return }
                        withAnimation(Tokens.Motion.pressUp) { shown = false }
                    }
                }
            }
    }

    /// 行：亮带从中间铺开（52% → 100%），松手淡出。**只有这一层，不再区分短按/长按。**
    ///
    /// 第五十六轮（老板："肉眼上看起码不是圆角；动画略显死板"）两条修正：
    /// ① 亮带是**直角**；② 宽度和亮度**分开走曲线**：宽度 easeInOut 慢起步，
    /// 亮度 0.10s 先到位。同一条 easeOut 会把两者绑死，看起来就是"一块板被拉出来"。
    private func handleRowPress(_ pressed: Bool) {
        if pressed {
            pressedAt = Date()
            expandTask?.cancel()

            // 先把亮带摆回起手宽度：这一下不带动画、alpha 又是 0，看不见。
            // 等这一帧画出来再开始铺开——否则下一次按压会"整行直接闪出来"。
            var reset = Transaction()
            reset.disablesAnimations = true
            withTransaction(reset) {
                washProgress = 0
                washAlpha = 0
            }

            expandTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 16_000_000)
                guard !Task.isCancelled else { return }
                // 宽度和亮度必须**分两拍**提交：同一个 runloop 里的两次 withAnimation
                // 会被合并成一条曲线，那就又回到"板和光一起动"的死板感了。
                withAnimation(.easeInOut(duration: PressTiming.washExpand)) {
                    washProgress = 1
                }
                DispatchQueue.main.async {
                    withAnimation(.easeOut(duration: PressTiming.washAlphaIn)) {
                        washAlpha = PressTiming.washAlphaTap
                    }
                }
            }
            return
        }

        // 松手：铺开没走完的先补上，再淡掉。
        let elapsed = Date().timeIntervalSince(pressedAt)
        let wait = max(0, PressTiming.washSettled - elapsed)
        releaseTask = Task { @MainActor in
            if wait > 0 {
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                guard !Task.isCancelled else { return }
            }
            withAnimation(.easeOut(duration: PressTiming.tapFade)) {
                washAlpha = 0
            }
        }
    }

    @ViewBuilder private var rowWash: some View {
        // 直角亮带：高度一直是整行，只有宽度在变（所以不会"向上下扩散"）。
        // 用 `scaleEffect(x:)` 而不是自定义 Shape：不改布局、不建路径，
        // 行里就只剩一层最普通的矩形。
        Rectangle()
            .fill(Color.primary)
            .scaleEffect(x: reduceMotion
                            ? 1
                            : PressTiming.washStartWidth
                                + (1 - PressTiming.washStartWidth) * washProgress,
                         y: 1,
                         anchor: .center)
            .opacity(washAlpha)
            .allowsHitTesting(false)
    }
}

'''

src = src[:i] + new_block + src[j:]
io.open(path, 'w', encoding='utf-8', newline='').write(src)
print('rewritten; new length', len(src))
