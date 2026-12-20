import SwiftUI
import JZCore

/// 开屏三拍动画（老板拍板 P3-A：恢复旧版「落笔 → 戴上 → 出声」，约 1.5s）。
///
/// 图标本身就是一副耳机，所以开屏不另造图形，让它自己把三个动作做完：
///   ① 落笔（0–0.55s）：头梁沿自己的弧度长出来；
///   ② 戴上（0.42 / 0.48s 起）：两只耳罩自下弹入、微微外倾 6° 再收正（右耳罩晚 0.06s，一起落会像「啪」一下）；
///   ③ 出声（0.64 / 0.90s 起）：两道朱砂声波从耳罩外侧荡开，图标轻顶一下；
/// 然后（1.16–1.50s）纸底以图标为中心挖圆揭开、图标淡出上浮，露出下面的首页。
///
/// 四条硬约束：
///   · LaunchScreen 是同一张空白纸底：第一帧按 t=0 画（还没落笔），先出纸再起笔，不会「整只耳机先出现再消失」；
///   · 固定浅色（`Palette.splashPaper/splashInk`；开屏期间 `JZMusicApp` 传 `forceLight` 让整窗浅色）；
///   · 点任意处快速揭开跳过（约 0.18s）；Reduce Motion 下不做落笔/弹入/声波/位移，完整图标停 0.35s 后 0.30s 淡出；
///   · 整层是 Touch 拦截层：开屏期间首页不可点、不可读（由 `JZMusicApp` 的 `allowsHitTesting`/`accessibilityHidden` 保证）。
///
/// 时间轴与曲线全部在 `JZCore.SplashTimeline`（纯函数、有断言）；这里只管画与交棒。
@MainActor
public struct SplashView: View {
    /// `JZ_SPLASH_HOLD=1`（仅 DEBUG UI 用例）：三拍播完后停在完整图标、不自动结束，等点击跳过。
    private let holdsForTest: Bool
    /// 退场（圆孔开始揭开 / Reduce Motion 开始淡出 / 点击跳过）时回调一次：
    /// App 用它把「开屏强制浅色」交还给用户外观，避免暗色用户从圆孔里先看到浅色首页再跳深色。
    private let onRevealStart: () -> Void
    private let onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 起拍时刻：**第一帧真的被画出来之后**才置上。
    /// 构造发生在首帧之前（系统启动转场），提前计时会让首帧头梁已经画了一截 → 观感是「一出来就跳了一下」。
    @State private var start: Date?
    /// 点击跳过后：从当时的揭示进度接着快速揭开（不跳变），到 1 即交棒。
    @State private var skipStart: Date?
    @State private var skipFrom: Double = 0
    @State private var finished = false
    /// 退场开始只通知一次（自然退场 / 点击跳过 / Reduce Motion 淡出共用）。
    @State private var revealNotified = false

    /// 图标设计坐标系边长（与 `SplashMarkPath` 的 240×240 单位一致）。
    private let unit: CGFloat = 240
    /// 图标在屏幕上的边长（旧版同款 150pt）。
    private let markSize: CGFloat = 150
    /// 点击跳过的快速揭开时长（约 0.18s）。
    private static let skipReveal: Double = 0.18

    /// 显式写 init：结构体里有 `private` 的 @State，合成 init 会被降成 private，App 侧就 `SplashView { … }` 不进来。
    public init(holdsForTest: Bool = false,
                onRevealStart: @escaping () -> Void = {},
                onFinished: @escaping () -> Void) {
        self.holdsForTest = holdsForTest
        self.onRevealStart = onRevealStart
        self.onFinished = onFinished
    }

    public var body: some View {
        TimelineView(.animation) { context in
            let current = frame(at: context.date)
            ZStack {
                if reduceMotion {
                    // 减弱动效：不挖圆、不位移；整层（纸 + 完整图标）一起淡出（0.35s 停 + 0.30s 淡出）。
                    Palette.splashPaper
                        .ignoresSafeArea()
                        .opacity(current.paperOpacity)
                    markShape(current.snapshot, markOpacity: current.markOpacity)
                } else {
                    paper(reveal: current.reveal)
                    markShape(current.snapshot, markOpacity: current.markOpacity)
                }
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { handleTap() }
        // 装饰图形对 VoiceOver 没有信息量，但「能跳过」这件事要有：当成一个按钮读出来
        // （XCUITest 用 `descendants(matching: .any)["splash.root"]` 找，不依赖它落在 buttons 还是 otherElements）。
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("splash.root")
        .accessibilityLabel("JZ 音乐")
        .accessibilityHint("轻点跳过开屏动画")
        .accessibilityAddTraits(.isButton)
        .task { await runTimeline() }
    }

    // MARK: - 定时

    /// 起拍：正常路径先空一拍（`startDelay`）再计时，把启动首帧抖动藏进「还没落笔」的空白纸；
    /// Reduce Motion 不计空拍（图标直接完整出现），0.35s 停 + 0.30s 淡出 = 0.65s。
    private func runTimeline() async {
        if reduceMotion {
            if start == nil { start = Date() }
            try? await Task.sleep(nanoseconds: UInt64(SplashTimeline.reduceMotionHold * 1_000_000_000))
            guard !Task.isCancelled else { return }
            guard !holdsForTest else { return }
            notifyRevealStart()
            try? await Task.sleep(nanoseconds: UInt64(SplashTimeline.reduceMotionFade * 1_000_000_000))
            guard !Task.isCancelled else { return }
            finish()
            return
        }
        try? await Task.sleep(nanoseconds: UInt64(SplashTimeline.startDelay * 1_000_000_000))
        guard !Task.isCancelled else { return }
        if start == nil { start = Date() }
        // 先空拍到退场起点（1.16s）：此时才把整窗外观交还用户设置，圆孔里露出的就是用户自己的首页。
        try? await Task.sleep(nanoseconds: UInt64(SplashTimeline.revealStart * 1_000_000_000))
        guard !Task.isCancelled else { return }
        guard !holdsForTest else { return }
        notifyRevealStart()
        let exitRemain = max(0, SplashTimeline.total - SplashTimeline.revealStart)
        try? await Task.sleep(nanoseconds: UInt64(exitRemain * 1_000_000_000))
        guard !Task.isCancelled else { return }
        finish()
    }

    /// 退场开始（自然 / 跳过 / Reduce Motion 淡出）只通知一次。
    private func notifyRevealStart() {
        guard !revealNotified else { return }
        revealNotified = true
        onRevealStart()
    }

    /// 只交棒一次（自然结束、点击跳过、Reduce Motion 淡出可能几乎同时到）。
    private func finish() {
        guard !finished else { return }
        finished = true
        onFinished()
    }

    // MARK: - 点击跳过

    private func handleTap() {
        guard !finished, skipStart == nil else { return }
        notifyRevealStart()
        if reduceMotion {
            finish()
            return
        }
        let now = Date()
        skipFrom = currentReveal(at: now)
        skipStart = now
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(Self.skipReveal * 1_000_000_000))
            guard !Task.isCancelled else { return }
            finish()
        }
    }

    private func currentReveal(at date: Date) -> Double {
        guard let start else { return 0 }
        let elapsed = max(0, date.timeIntervalSince(start))
        let t = holdsForTest ? min(elapsed, SplashTimeline.exit.start) : elapsed
        return SplashTimeline.revealProgress(at: t)
    }

    // MARK: - 每帧状态

    /// 一帧要画的全部量：时间轴快照 + 纸底圆孔进度 + 图标/纸的不透明度。
    private struct SplashFrame {
        var snapshot: SplashTimeline.Snapshot
        var reveal: Double
        var paperOpacity: Double
        var markOpacity: Double
    }

    private func frame(at date: Date) -> SplashFrame {
        // start 还没置上（首帧/空拍）就按 t=0 画：空白纸 + 一个点都还没落笔。
        let elapsed = start.map { max(0, date.timeIntervalSince($0)) } ?? 0
        if reduceMotion {
            let opacity = SplashTimeline.markOpacity(at: elapsed, reduceMotion: true)
            return SplashFrame(snapshot: SplashTimeline.still, reveal: 0,
                               paperOpacity: opacity, markOpacity: opacity)
        }
        // 测试缝：三拍播完后停在完整图标（不进入退场），等点击跳过。
        let t = holdsForTest ? min(elapsed, SplashTimeline.exit.start) : elapsed
        let base = SplashTimeline.snapshot(at: t)
        var reveal = base.exit
        var markOpacity = base.markOpacity
        if let skipStart {
            let p = SplashTimeline.clamp01(date.timeIntervalSince(skipStart) / Self.skipReveal)
            reveal = max(reveal, skipFrom + (1 - skipFrom) * SplashTimeline.easeOut(p))
            markOpacity = min(markOpacity, 1 - p)
        }
        return SplashFrame(snapshot: base, reveal: reveal, paperOpacity: 1, markOpacity: markOpacity)
    }

    // MARK: - 画面

    /// 纸底 + 偶奇填充的圆孔：圆半径从 0 长到盖住整屏，底下首页从图标中间露出来。
    private func paper(reveal: Double) -> some View {
        Palette.splashPaper
            .ignoresSafeArea()
            .mask(
                RevealHole(progress: CGFloat(reveal))
                    .fill(style: FillStyle(eoFill: true))
            )
    }

    private func markShape(_ s: SplashTimeline.Snapshot, markOpacity: Double) -> some View {
        let exit = CGFloat(s.exit)
        let entrance = CGFloat(s.entrance)
        return ZStack {
            soundWaves(s)
                .frame(width: unit, height: unit)
            // 头梁：一块从弧心扫过去的扇形遮罩，让墨沿着弧的方向长出来（不是整块淡入）。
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
        // 进场：从 1.04 缩到 1、下移 4pt 浮上来；轻顶：+4%；退场：整体上浮 7pt、缩回 1.5%。
        .offset(y: -7 * exit + 4 * (1 - entrance))
        .scaleEffect(1 + 0.04 * CGFloat(s.thump) + 0.04 * (1 - entrance) - 0.015 * exit)
        // 进场柔化（entrance）+ 退场淡出（时间轴 markOpacity）；Reduce Motion 时 entrance = 1（still）。
        .opacity(markOpacity * s.entrance)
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
            // 退场时两只耳罩各自向外让开 6 单位（像「张开」）；自下 26 单位弹上来。
            .offset(x: dir * 6 * CGFloat(exit), y: 26 * (1 - p))
            .opacity(Double(min(1, p / 0.30)))
    }

    /// 两道朱砂声波：错开两拍（0.64 起、0.90 起），一内一外，荡开的同时按整拍匀速淡出。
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
            .stroke(Palette.accent, style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
            .opacity(SplashTimeline.waveOpacity(progress: progress))
            .scaleEffect(CGFloat(SplashTimeline.waveScale(progress: progress)),
                         anchor: UnitPoint(x: center.x / unit, y: center.y / unit))
    }

    private var ink: Color { Palette.splashInk }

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

// MARK: - 形状（240×240 设计单位，不吃 frame）

/// 从 `SplashMarkPath` 的点阵描出来的形状（头梁/杯体/耳罩共用）。
private struct MarkShape: Shape {
    let points: [CGFloat]
    let mirror: Bool

    func path(in rect: CGRect) -> Path {
        SplashMarkPath.path(points, mirror: mirror)
    }
}

/// 头梁的扇形遮罩：弧心 (120, 98)、半径 330，从 152° 扫到 `endDegrees`。
/// 前端是「垂直于头梁走向的一刀」，所以墨看起来是沿着弧长出来的。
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

/// 开屏退场的「洞」：矩形减一个圆（偶奇填充 = 中间挖空）。
/// 圆心取屏幕中心（与图标中心重合），半径从 0 长到 `0.62 × 屏幕斜边`（大于中心到角，能盖住整屏）。
/// `animatableData` 让进度可动画；本视图每帧由 `TimelineView` 驱动，保留它以便外部也能直接动画。
private struct RevealHole: Shape {
    var progress: CGFloat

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
