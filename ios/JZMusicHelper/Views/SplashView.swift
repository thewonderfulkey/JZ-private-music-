import SwiftUI

// MARK: - 开屏（静态品牌页 + 耳机放大退场）
//
// 2026-12-10 两轮反馈合起来才看清：
//   · 17:44「开屏动画也还是原样并没有换静态」—— 进场那套逐帧动画一直没删；
//   · 18:10「完全就是静态的，没有最后耳机放大的过渡」—— 改成静态后，**退场也没演**。
//
// 第一版退场是这么做的（v2.4.214 起）：外面 `withAnimation(.easeInOut(0.62)) { splashReveal = 1 }`，
// 这个值同时驱动 ①开屏的洞 ②耳机的放大淡出 ③**整棵 RootTabView 的 scaleEffect(0.94→1)**。
// 录屏逐帧量下来（18:10 那份，15fps）：`1.40s` 还是完整耳机页，`1.47s` 就已经是**完全展开的发现页**
// —— 中间 0 个过渡帧，动画一帧都没走。三条线索指向同一个原因：
//   1. 同一个值每帧都要给 5 个 NavigationStack 的整棵树做 scaleEffect，一帧的成本就够把主线程打满；
//   2. 动画的中间帧全被丢掉，等到能渲染时动画已经过期，直接落到终值；
//   3. 所以"放大/撑开"这两件事从来没被看见过 —— 不是静态化之后才坏的，v2.4.214 也一样。
//
// 现在的做法：**退场不再经过 `withAnimation`，也不再碰整棵树**。
//   · 退场进度由 `TimelineView(.animation)` 每帧按"从开始到现在"算出来（时间驱动，不存在"动画事务丢失"）；
//   · 只重画开屏这一层（一块纸 + 一枚形状），成本极低；
//   · 整棵 RootTabView 的 scaleEffect **删掉**——"从耳机中间撑开"这件事由洞本身表达，
//     不再靠缩放首页（那是每帧重绘整树的那一笔）。
// 进场那套逐帧动画（落笔/耳罩/声波）仍然是静态的，`SplashTimeline` 只提供"画完的那一刻"。
//
// 硬约束（没变）：
//   · 只在**冷启动**出现一次（由 `JZMusicHelperApp` 的 @State 控制，回前台不再播）
//   · 点任意处立刻退场
//   · 整层是 Touch 拦截层：开屏期间首页点不到，VoiceOver 也读不到
struct SplashView: View {

    var onFinished: () -> Void

    /// 退场开始时刻。`nil` = 还在静态展示。
    @State private var exitStart: Date?
    @State private var finished = false

    /// 退场时长（秒）：耳机退场（前 42%）→ 纸被洞顶开（35%–100%），两个动作串行。
    /// 比上一版的 0.62s 略短：少了一个"放大"动作，不需要那么长。
    static let exitDuration: Double = 0.56

    /// 图标设计坐标系的边长（与 `SplashMarkPath` 一致）
    private let unit: CGFloat = 240
    /// 图标在屏幕上的边长
    private let markSize: CGFloat = 150

    /// 显式写 init：结构体里有 `private` 的 @State，合成的逐成员 init 会被降成 private，
    /// 别的文件就 `SplashView { … }` 不进来（编译期直接报 inaccessible）。
    init(onFinished: @escaping () -> Void) {
        self.onFinished = onFinished
    }

    var body: some View {
        Group {
            if let start = exitStart {
                // 时间驱动：每帧按"已经过了多久"算进度，不依赖动画事务。
                TimelineView(.animation) { context in
                    exitLayer(Self.progress(at: context.date, since: start))
                }
            } else {
                exitLayer(0)
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { beginExit() }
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
            // 这段空白正好把启动抖动藏掉。
            try? await Task.sleep(nanoseconds: UInt64(SplashTimeline.stillTotal * 1_000_000_000))
            beginExit()
        }
    }

    // MARK: - 退场

    private static func progress(at date: Date, since start: Date) -> CGFloat {
        let t = date.timeIntervalSince(start) / exitDuration
        return CGFloat(min(1, max(0, t)))
    }

    /// 开始退场（自然到点 / 点击跳过共用；只开一次）
    private func beginExit() {
        guard exitStart == nil else { return }
        exitStart = Date()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(Self.exitDuration * 1_000_000_000))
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

    /// 退场进度 `p` 下的整层画面。
    ///
    /// 2026-12-10（老板：「开屏到发现页的过渡体感有些凌乱，有没有更简约高级的」）：
    /// 上一版是**两个动作同时做** —— 耳机一边放大 3.4 倍一边淡出，纸底一边被洞顶开。
    /// 两个大运动叠在一起，眼睛不知道该看哪儿，就是"凌乱"。
    ///
    /// 现在改成**一前一后**（串行），只有一件事在动：
    /// · 前 42%：耳机**安安静静地退场**（淡出 + 缩到 0.94，不放大）—— 像把唱片放回封套；
    /// · 从 35% 起：纸底才被洞顶开，发现页从中心露出来。
    /// 两个动作有 7% 的重叠（约 40ms），所以不会出现"先停一下再动"的断层。
    ///
    /// 为什么去掉"放大"：放大 3.4 倍时耳机边缘会扫过整个屏幕，它比"页面出现"更抢眼，
    /// 观感就成了"logo 炸开、页面顺带露出来"。缩一点再淡出，注意力自然交给后面的页面。
    private func exitLayer(_ p: CGFloat) -> some View {
        ZStack {
            // ① 先让耳机退场（0 → 0.42）
            let markP = min(1, max(0, p / 0.42))
            // ② 再让纸底被顶开（0.35 → 1.0）
            let holeP = min(1, max(0, (p - 0.35) / 0.65))

            paper(opacity: 1)
                .mask(revealMask(holeP))

            markShape(SplashTimeline.still)
                .scaleEffect(1 - 0.06 * markP)
                .opacity(1 - markP)
        }
    }

    private func paper(opacity: Double) -> some View {
        Tokens.Palette.paper.opacity(opacity).ignoresSafeArea()
    }

    /// 退场用的"洞"：`RevealHole` 是"整块矩形 + 中间挖圆"，偶奇填充。
    private func revealMask(_ p: CGFloat) -> some View {
        RevealHole(progress: p)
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
