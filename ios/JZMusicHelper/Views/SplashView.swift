import SwiftUI

// MARK: - 开屏（静态品牌页）
//
// 2026-12-10（老板 17:44 录屏）：「开屏动画也还是原样并没有换静态」。
//
// 上一轮说"已换成静态品牌页"，实际只加了**退场**（耳机放大 + 纸底被洞顶开），
// 进场那套 1.64s 的逐帧动画（落笔 / 耳罩弹入 / 声波 / 轻顶）一行没动 ——
// 老板在录屏里看到的还是原来那套，所以说"还是原样"。这版是真的静态：
//
//   · 进来就是一枚**已经画完**的耳机标（`SplashTimeline.still`），不做任何逐帧变化
//   · 停 `stillHold` 秒，然后交棒给退场
//   · 退场保持上一版：耳机放大 2.4 倍淡出，纸底被一个从中心长开的洞顶开，
//     底下的发现页同时从 94% 涨到 100% —— 像"从耳机中间被撑开"
//
// 为什么不再用 `TimelineView`：静态画面不需要每帧重算，开屏期间主线程可以全留给首屏布局
// （这也是老板之前说"第一次安装还是卡"的一个可能来源）。
//
// `SplashTimeline` 的逐帧时间轴**保留**：它仍是那套曲线的唯一出处，`SelfTest` 有几十条断言钉着。
// 要恢复动画，把 `markShape(SplashTimeline.still)` 换回 `TimelineView(.animation) { … }`，
// 并把 `.task` 里的等待换回 `SplashTimeline.total`。
//
// 硬约束（没变）：
//   · 只在**冷启动**出现一次（由 `JZMusicHelperApp` 的 @State 控制，回前台不再播）
//   · 点任意处立刻退场
//   · 整层是 Touch 拦截层：开屏期间首页点不到，VoiceOver 也读不到
struct SplashView: View {

    var onFinished: () -> Void
    /// 退场进度 0→1：由外面驱动。
    /// 0 = 整张纸盖住屏幕；1 = 纸被"耳机中间那块"顶开，底下发现页整页可见。
    var reveal: CGFloat = 0

    @State private var finished = false

    /// 图标设计坐标系的边长（与 `SplashMarkPath` 一致）
    private let unit: CGFloat = 240
    /// 图标在屏幕上的边长
    private let markSize: CGFloat = 150

    /// 显式写 init：结构体里有 `private` 的 @State，合成的逐成员 init 会被降成 private，
    /// 别的文件就 `SplashView { … }` 不进来（编译期直接报 inaccessible）。
    init(onFinished: @escaping () -> Void, reveal: CGFloat = 0) {
        self.onFinished = onFinished
        self.reveal = reveal
    }

    var body: some View {
        ZStack {
            // 纸底：退场时被"洞"顶开（洞外还是纸，看不到别的东西）
            paper(opacity: 1)
                .mask(revealMask)

            // 静态耳机标：整枚图标一起放大淡出
            markShape(SplashTimeline.still)
                .scaleEffect(1 + reveal * 2.4)
                .opacity(1 - reveal)
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        // 装饰图形对 VoiceOver 没有信息量，但"能跳过"这件事要有：当成一个按钮读出来
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("JZ 音乐")
        .accessibilityHint("轻点跳过开屏")
        .accessibilityAddTraits(.isButton)
        .task {
            // 2026-12-07（诊断包事故）：**顺序不能反**。
            // 原来先 mark("splash-start") 再 reportLastRun()，reportLastRun 读到的就是
            // 本次刚写的那条，于是两次闪退都显示"最后阶段=splash-start @本次启动时间"，
            // 这条证据等于没有。必须先读上次、再写本次。
            LaunchBreadcrumbs.reportLastRun()
            LaunchBreadcrumbs.mark("splash-start")
            // 起拍前空一拍：启动那一下的第一帧常常要 100~200ms 才真正呈现，
            // 这段空白正好把启动抖动藏掉（静态画面看不出，但也不该让状态栏晚出现）。
            try? await Task.sleep(nanoseconds: UInt64(SplashTimeline.stillTotal * 1_000_000_000))
            finish()
        }
    }

    /// 只交棒一次（自然结束与点击跳过可能几乎同时到）
    private func finish() {
        guard !finished else { return }
        finished = true
        onFinished()
    }

    // MARK: - 画面

    private func paper(opacity: Double) -> some View {
        Tokens.Palette.paper.opacity(opacity).ignoresSafeArea()
    }

    /// 退场用的"洞"：`RevealHole` 是"整块矩形 + 中间挖圆"，偶奇填充。
    private var revealMask: some View {
        RevealHole(progress: reveal)
            .fill(style: FillStyle(eoFill: true))
    }

    private func markShape(_ s: SplashTimeline.Snapshot) -> some View {
        ZStack {
            soundWaves(s)
                .frame(width: unit, height: unit)
            // 头梁：一块从弧心扫过去的扇形遮罩，让墨沿着弧的方向长出来（不是整块淡入）
            MarkShape(points: SplashMarkPath.band, mirror: false)
                .fill(ink)
                .mask(
                    BandWedge(endDegrees: 152 + (385 - 152) * s.band)
                        .fill(Color.black)
                        .blur(radius: 0.6)
                )
            cupGroup(points: SplashMarkPath.cup, mirrored: false, progress: s.cupLeft, exit: s.exit)
            cupGroup(points: SplashMarkPath.flank, mirrored: false, progress: s.cupLeft, exit: s.exit)
            cupGroup(points: SplashMarkPath.cup, mirrored: true, progress: s.cupRight, exit: s.exit)
            cupGroup(points: SplashMarkPath.flank, mirrored: true, progress: s.cupRight, exit: s.exit)
        }
        .frame(width: unit, height: unit)
        .scaleEffect(markSize / unit)
        .frame(width: markSize, height: markSize)
        // 静态画面下 s.exit 恒为 0、s.entrance 恒为 1，这两项都不再动；
        // 留着它们是为了退场/将来恢复动画时仍走同一条公式。
        .offset(y: -7 * s.exit)
        .scaleEffect(1 + 0.04 * s.thump - 0.015 * s.exit)
    }

    private func cupGroup(points: [CGFloat], mirrored: Bool,
                          progress: Double, exit: Double) -> some View {
        let dir: CGFloat = mirrored ? 1 : -1
        let p = CGFloat(progress)
        let anchor = UnitPoint(x: 120 / unit, y: 176 / unit)
        return MarkShape(points: points, mirror: mirrored)
            .fill(ink)
            .scaleEffect(0.86 + 0.14 * p, anchor: anchor)
            .rotationEffect(.degrees(Double(dir) * 6 * (1 - Double(p))), anchor: anchor)
            // 退场时两只耳罩各自向外让开 6 单位（像"张开"）
            .offset(x: dir * 6 * CGFloat(exit), y: 26 * (1 - p))
            // 2026-11-23：耳罩原来 0.087s（3 帧）就满不透明，一起落像"啪"一下；
            // 拉长到 0.19s，让两只耳罩是"浮"上来而不是"弹"出来。
            .opacity(Double(min(1, p / 0.30)))
    }

    /// 两道朱砂声波：**错开两拍**（0.66 起、0.80 起），一内一外，
    /// 荡开的同时按整拍匀速淡出 —— 2026-11-22 之前两道是同时的、且 0.1s 就淡没了，
    /// 于是"出声"这一拍等于没做，1.03–1.33 那 300ms 画面上什么都不动。
    private func soundWaves(_ s: SplashTimeline.Snapshot) -> some View {
        ZStack {
            waveArc(side: .left, radius: 26, progress: s.wave1)
            waveArc(side: .right, radius: 26, progress: s.wave1)
            waveArc(side: .left, radius: 41, progress: s.wave2)
            waveArc(side: .right, radius: 41, progress: s.wave2)
        }
    }

    private enum Side { case left, right }

    private func waveArc(side: Side, radius: CGFloat, progress: Double) -> some View {
        let center = CGPoint(x: side == .left ? 12 : 228, y: 176)
        let from: Double = side == .left ? 140 : -40
        let to: Double = side == .left ? 220 : 40
        return arcPath(center: center, radius: radius, from: from, to: to)
            .stroke(Tokens.Palette.vermilion,
                    style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
            .opacity(SplashTimeline.waveOpacity(progress: progress))
            .scaleEffect(SplashTimeline.waveScale(progress: progress),
                         anchor: UnitPoint(x: center.x / unit, y: center.y / unit))
    }

    // MARK: - 曲线

    private var ink: Color { Color(uiColor: .label) }

    private func arcPath(center: CGPoint, radius: CGFloat, from: Double, to: Double) -> Path {
        var path = Path()
        let steps = 24
        for i in 0...steps {
            let deg = from + (to - from) * Double(i) / Double(steps)
            let a = deg * Double.pi / 180
            let pt = CGPoint(x: center.x + radius * CGFloat(cos(a)),
                             y: center.y + radius * CGFloat(sin(a)))
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        return path
    }
}

// MARK: - 形状

/// 从 `SplashMarkPath` 的点阵描出来的形状（坐标就在 240×240 设计单位里，不吃 frame）
private struct MarkShape: Shape {
    let points: [CGFloat]
    let mirror: Bool

    func path(in rect: CGRect) -> Path {
        SplashMarkPath.path(points, mirror: mirror)
    }
}

/// 头梁的扇形遮罩：弧心 (120, 98)、半径 330，从 152° 扫到 `endDegrees`。
/// 前端是"垂直于头梁走向的一刀"，所以墨看起来是沿着弧长出来的。
private struct BandWedge: Shape {
    var endDegrees: Double

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: 120, y: 98)
        let radius: CGFloat = 330
        let steps = 48
        var path = Path()
        path.move(to: center)
        for i in 0...steps {
            let deg = 152 + (endDegrees - 152) * Double(i) / Double(steps)
            let a = deg * Double.pi / 180
            let pt = CGPoint(x: center.x + radius * CGFloat(cos(a)),
                             y: center.y + radius * CGFloat(sin(a)))
            path.addLine(to: pt)
        }
        path.closeSubpath()
        return path
    }
}

/// 开屏退场的"洞"：矩形减一个圆（偶奇填充 = 中间挖空）。
/// 圆半径从 0 长到盖住整屏；圆心就取图标所在的屏幕中心。
private struct RevealHole: Shape {

    var progress: CGFloat

    /// 不写这一段，自定义 Shape 的参数**不会参与动画**：洞会一步跳开，
    /// 而不是随 0.62s 长大（第一版就踩了这个）。
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        let p = max(0, min(1, progress))
        guard p > 0 else { return path }
        let maxR = hypot(rect.width, rect.height) * 0.62
        let r = maxR * p
        path.addEllipse(in: CGRect(x: rect.midX - r, y: rect.midY - r,
                                   width: r * 2, height: r * 2))
        return path
    }
}
