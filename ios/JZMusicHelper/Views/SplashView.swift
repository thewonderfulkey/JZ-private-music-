import SwiftUI


























struct SplashView: View {

    var onExitStart: () -> Void

    var onFinished: () -> Void


    @State private var exitStart: Date?
    @State private var finished = false



    static let exitDuration: Double = 0.54


    private let unit: CGFloat = 240

    private let markSize: CGFloat = 150



    init(onExitStart: @escaping () -> Void = {}, onFinished: @escaping () -> Void) {
        self.onExitStart = onExitStart
        self.onFinished = onFinished
    }

    var body: some View {
        Group {
            if let start = exitStart {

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

        .accessibilityElement(children: .ignore)
        .accessibilityLabel("JZ 音乐")
        .accessibilityHint("轻点跳过开屏")
        .accessibilityAddTraits(.isButton)
        .task {




            LaunchBreadcrumbs.reportLastRun()
            LaunchBreadcrumbs.mark("splash-start")


            try? await Task.sleep(nanoseconds: UInt64(SplashTimeline.stillTotal * 1_000_000_000))
            beginExit()
        }
    }



    private static func progress(at date: Date, since start: Date) -> CGFloat {
        let t = date.timeIntervalSince(start) / exitDuration
        return CGFloat(min(1, max(0, t)))
    }


    private func beginExit() {
        guard exitStart == nil else { return }
        exitStart = Date()
        onExitStart()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(Self.exitDuration * 1_000_000_000))
            finish()
        }
    }


    private func finish() {
        guard !finished else { return }
        finished = true
        onFinished()
    }
















    private func exitLayer(_ p: CGFloat) -> some View {
        ZStack {

            let markP = min(1, max(0, p / 0.40))

            let holeP = min(1, max(0, (p - 0.32) / 0.68))

            paper(opacity: 1)
                .mask(revealMask(holeP))

            markShape(SplashTimeline.still)
                .scaleEffect(1 - 0.06 * markP)
                .opacity(1 - markP)
        }
    }

    private func paper(opacity: Double) -> some View {
        Tokens.Palette.splashPaper.opacity(opacity).ignoresSafeArea()
    }


    private func revealMask(_ p: CGFloat) -> some View {
        RevealHole(progress: p)
            .fill(style: FillStyle(eoFill: true))
    }

    private func markShape(_ s: SplashTimeline.Snapshot) -> some View {
        ZStack {
            soundWaves(s)
                .frame(width: unit, height: unit)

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

            .offset(x: dir * 6 * CGFloat(exit), y: 26 * (1 - p))


            .opacity(Double(min(1, p / 0.30)))
    }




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



    private var ink: Color { Tokens.Palette.splashInk }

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




private struct MarkShape: Shape {
    let points: [CGFloat]
    let mirror: Bool

    func path(in rect: CGRect) -> Path {
        SplashMarkPath.path(points, mirror: mirror)
    }
}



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
