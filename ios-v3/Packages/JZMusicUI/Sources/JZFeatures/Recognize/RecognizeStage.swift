import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 舞台阶段（与 `RecognizeState` 一一对应；`recognize.stage.state` 的值就是 rawValue）。
enum RecognizeStagePhase: String, Equatable, Sendable {
    case idle
    case listening
    case resolving
    case result
    case noMatch
    case failed

    init(state: RecognizeState) {
        switch state {
        case .idle: self = .idle
        case .listening: self = .listening
        case .resolving: self = .resolving
        case .result: self = .result
        case .noMatch: self = .noMatch
        case .failed: self = .failed
        }
    }
}

/// 识曲舞台（FR-REC-001/002/009；旧版 `RecognizeStage` 移植 + v3 令牌）。
///
/// - 单按钮：`recognize.mic`（idle/result/noMatch/failed → 开始；listening/resolving → 取消）。
/// - 持续识别（T107）：`noMatch` 续轮间隙（`isRetrying`）不抖屏、无障碍标签仍是「取消」；
///   `isBusy`（含会话启动/续轮瞬间）语义为取消。
/// - 状态机值在 `recognize.stage.state`（值 = idle/listening/resolving/result/noMatch/failed），
///   按钮本身的 `accessibilityValue` 同值，动画/用例都可读。
/// - 动效全部来自 `RecognizeMotion` 纯函数；Reduce Motion 时去掉循环/位移，只留静态与淡入。
/// - 倒计时数字（`recognize.countdown`）是按钮的兄弟层，避免被按钮的合并无障碍吞掉。
@MainActor
struct RecognizeStage: View {
    let phase: RecognizeStagePhase
    let level: Float
    let remaining: Int
    let totalSeconds: Int
    let isBusy: Bool
    let isRetrying: Bool
    let onTap: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startedAt = Date()

    var body: some View {
        ZStack {
            Button(action: onTap) {
                stageContent
            }
            .buttonStyle(.jzPress)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityValue(phase.rawValue)
            .accessibilityIdentifier("recognize.mic")
            if phase == .listening {
                countdownText
            }
        }
        .frame(height: CGFloat(RecognizeMotion.stageHeight))
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recognize.stage.state")
        .accessibilityValue(phase.rawValue)
        .onChange(of: phase) { _, newPhase in
            startedAt = Date()
            // U62 触觉四拍（旧版 RecognizeStage.handlePhaseChange 同款）：开始/认出/没听出/失败。
            switch newPhase {
            case .listening: Haptics.listeningStart()
            case .result: Haptics.success()
            case .noMatch:
                // 持续识别续轮间隙不是「没听出来」终态：不抖屏（见 shakePaused）也不发警告触觉。
                if !isRetrying { Haptics.warning() }
            case .failed: Haptics.error()
            case .idle, .resolving: break
            }
        }
    }

    // MARK: - 可点区域（整块舞台；抖动作用在内容上）

    private var stageContent: some View {
        TimelineView(.animation(paused: shakePaused)) { context in
            let elapsed = context.date.timeIntervalSince(startedAt)
            ZStack {
                halo
                if phase == .listening {
                    if !reduceMotion { listeningLayer }
                    countdownRing
                }
                if phase == .resolving {
                    scanRing
                }
                if phase == .result, !reduceMotion {
                    burstRing
                }
                core
            }
            .frame(maxWidth: .infinity)
            .frame(height: CGFloat(RecognizeMotion.stageHeight))
            .offset(x: shakeOffset(elapsed: elapsed))
            .contentShape(Rectangle())
        }
    }

    private var shakePaused: Bool {
        reduceMotion || isRetrying || !(phase == .noMatch || phase == .failed)
    }

    private func shakeOffset(elapsed: Double) -> CGFloat {
        guard !isRetrying, phase == .noMatch || phase == .failed else { return 0 }
        return CGFloat(RecognizeMotion.shakeOffset(elapsed: elapsed))
    }

    // MARK: - 光晕

    private var halo: some View {
        Circle()
            .fill(Palette.accent.opacity(haloOpacity))
            .frame(width: CGFloat(RecognizeMotion.haloDiameter),
                   height: CGFloat(RecognizeMotion.haloDiameter))
            .scaleEffect(haloScale)
    }

    private var haloOpacity: Double {
        switch phase {
        case .idle: return RecognizeStageStyle.haloIdleOpacity
        case .listening: return RecognizeStageStyle.haloListeningOpacity
        case .resolving: return RecognizeStageStyle.haloResolvingOpacity
        case .result: return RecognizeStageStyle.haloResultOpacity
        case .noMatch, .failed: return RecognizeStageStyle.haloIdleOpacity
        }
    }

    private var haloScale: CGFloat {
        guard !reduceMotion else { return 1 }
        let loud = RecognizeMotion.clamp01(Double(level))
        switch phase {
        case .listening: return CGFloat(1 + loud * RecognizeStageStyle.haloListeningLift)
        case .resolving: return CGFloat(RecognizeStageStyle.haloResolvingScale)
        case .result: return CGFloat(RecognizeStageStyle.haloResultScale)
        case .idle, .noMatch, .failed: return 1
        }
    }

    // MARK: - 聆听层：涟漪（3 圈错峰）+ 径向电平条（24 根）

    private var listeningLayer: some View {
        TimelineView(.animation) { context in
            let elapsed = context.date.timeIntervalSince(startedAt)
            ZStack {
                spectrum(elapsed: elapsed)
                ripples(elapsed: elapsed)
            }
        }
        .accessibilityHidden(true)
    }

    private func ripples(elapsed: Double) -> some View {
        ForEach(0..<RecognizeMotion.rippleCount, id: \.self) { index in
            let progress = RecognizeMotion.rippleProgress(elapsed: elapsed, index: index)
            Circle()
                .stroke(Palette.accent.opacity(RecognizeMotion.rippleOpacity(progress: progress)),
                        lineWidth: CGFloat(RecognizeMotion.rippleStroke))
                .frame(width: CGFloat(RecognizeMotion.coreDiameter),
                       height: CGFloat(RecognizeMotion.coreDiameter))
                .scaleEffect(CGFloat(RecognizeMotion.rippleScale(progress: progress)))
        }
    }

    private func spectrum(elapsed: Double) -> some View {
        let loud = RecognizeMotion.clamp01(Double(level))
        return ZStack {
            ForEach(0..<RecognizeMotion.barCount, id: \.self) { index in
                let length = RecognizeMotion.barLength(index: index, level: loud, elapsed: elapsed)
                Capsule(style: .continuous)
                    .fill(Palette.accent.opacity(RecognizeMotion.barOpacity(level: loud)))
                    .frame(width: CGFloat(RecognizeMotion.barWidth), height: CGFloat(length))
                    .offset(y: -CGFloat(RecognizeMotion.barRadius + length / 2))
                    .rotationEffect(.degrees(Double(index) * 360 / Double(RecognizeMotion.barCount)))
            }
        }
    }

    private var countdownRing: some View {
        ZStack {
            Circle()
                .stroke(Palette.secondaryText.opacity(RecognizeStageStyle.countdownTrackOpacity),
                        lineWidth: RecognizeStageStyle.ringLineWidth)
                .frame(width: CGFloat(RecognizeMotion.countdownDiameter),
                       height: CGFloat(RecognizeMotion.countdownDiameter))
            Circle()
                .trim(from: 0,
                      to: CGFloat(RecognizeMotion.countdownProgress(remaining: Double(remaining),
                                                                     total: Double(totalSeconds))))
                .stroke(Palette.accent, style: StrokeStyle(lineWidth: RecognizeStageStyle.ringLineWidth,
                                                           lineCap: .round))
                .frame(width: CGFloat(RecognizeMotion.countdownDiameter),
                       height: CGFloat(RecognizeMotion.countdownDiameter))
                .rotationEffect(.degrees(-90))
                // U18：Reduce Motion 下倒计时环不做每秒平滑过渡（仍按剩余秒数静态更新）。
                .animation(reduceMotion
                           ? nil
                           : .linear(duration: RecognizePolicies.tickInterval.timeInterval),
                           value: remaining)
        }
        .accessibilityHidden(true)
    }

    /// 倒计时数字：按钮的兄弟层（`allowsHitTesting(false)`，不抢点按；独立 staticText 供用例读取）。
    private var countdownText: some View {
        Text("\(remaining)")
            .font(Typography.caption.monospacedDigit())
            .foregroundStyle(Palette.secondaryText)
            .offset(y: RecognizeStageStyle.countdownTextOffset)
            .allowsHitTesting(false)
            .accessibilityIdentifier("recognize.countdown")
    }

    // MARK: - 辨认层：204pt 雷达弧旋转

    private var scanRing: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let progress = reduceMotion
                ? RecognizeStageStyle.scanIdlePhase
                : RecognizeMotion.scanRotation(elapsed: context.date.timeIntervalSince(startedAt))
            ZStack {
                Circle()
                    .stroke(Palette.accent.opacity(RecognizeStageStyle.scanTrackOpacity),
                            lineWidth: RecognizeStageStyle.ringLineWidth)
                    .frame(width: CGFloat(RecognizeMotion.countdownDiameter),
                           height: CGFloat(RecognizeMotion.countdownDiameter))
                Circle()
                    .trim(from: 0, to: CGFloat(RecognizeMotion.scanSpan))
                    .stroke(AngularGradient(gradient: Gradient(colors: [Palette.accent.opacity(0),
                                                                        Palette.accent]),
                                            center: .center),
                            style: StrokeStyle(lineWidth: RecognizeStageStyle.scanLineWidth,
                                               lineCap: .round))
                    .frame(width: CGFloat(RecognizeMotion.countdownDiameter),
                           height: CGFloat(RecognizeMotion.countdownDiameter))
                    .rotationEffect(.degrees(progress * 360 - 90))
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: - 成功脉冲（一次性；来自 burstScale / burstOpacity）

    private var burstRing: some View {
        TimelineView(.animation) { context in
            let elapsed = context.date.timeIntervalSince(startedAt)
            Circle()
                .stroke(Palette.accent.opacity(RecognizeMotion.burstOpacity(elapsed: elapsed)),
                        lineWidth: RecognizeStageStyle.ringLineWidth)
                .frame(width: CGFloat(RecognizeMotion.coreDiameter),
                       height: CGFloat(RecognizeMotion.coreDiameter))
                .scaleEffect(CGFloat(RecognizeMotion.burstScale(elapsed: elapsed)))
        }
        .accessibilityHidden(true)
    }

    // MARK: - 核心圆盘 + 图标

    private var core: some View {
        ZStack {
            Circle()
                .fill(coreFill)
                .frame(width: CGFloat(RecognizeMotion.coreDiameter),
                       height: CGFloat(RecognizeMotion.coreDiameter))
                .overlay(
                    Circle().strokeBorder(Palette.primaryText.opacity(RecognizeStageStyle.coreBorderOpacity),
                                          lineWidth: RecognizeStageStyle.coreBorderWidth)
                )
            Image(systemName: iconName)
                .font(Typography.largeSymbol)
                .foregroundStyle(iconColor)
                // U62：阶段切换图标 replace（旧版 RecognizeStage.icon 同款；U18：Reduce Motion 关替换动画）。
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                .symbolEffect(.variableColor.iterative.reversing,
                              options: .repeating,
                              isActive: phase == .resolving && !reduceMotion)
                .animation(reduceMotion
                           ? .easeOut(duration: RecognizeMotion.reduceFade)
                           : .spring(response: MotionPolicies.recognizeStagePopResponse,
                                     dampingFraction: MotionPolicies.recognizeStagePopDamping),
                           value: phase)
                .accessibilityHidden(true)
        }
        .scaleEffect(coreScale)
    }

    private var coreFill: Color {
        switch phase {
        case .listening, .result: return Palette.accentFill
        case .idle, .resolving, .noMatch, .failed: return Palette.surface
        }
    }

    private var coreScale: CGFloat {
        guard !reduceMotion else { return 1 }
        switch phase {
        case .listening: return CGFloat(1 + RecognizeMotion.clamp01(Double(level)) * RecognizeStageStyle.coreListeningLift)
        case .resolving: return CGFloat(RecognizeStageStyle.coreResolvingScale)
        case .result: return CGFloat(RecognizeStageStyle.coreResultScale)
        case .idle, .noMatch, .failed: return 1
        }
    }

    private var iconName: String {
        switch phase {
        case .idle: return "mic.fill"
        case .listening: return "stop.fill"
        case .resolving: return "waveform"
        case .result: return "checkmark"
        case .noMatch: return "waveform.slash"
        case .failed: return "mic.slash.fill"
        }
    }

    private var iconColor: Color {
        switch phase {
        case .listening, .result: return Palette.onAccent
        case .noMatch, .failed: return Palette.secondaryText
        case .idle, .resolving: return Palette.accent
        }
    }

    /// 单按钮语义：会话进行中（含 noMatch 续轮间隙）/聆听/辨认 = 「取消」，其余 = 「开始」。
    private var accessibilityLabel: String {
        if isBusy || isRetrying { return RecognizeCopy.cancelAccessibility }
        switch phase {
        case .listening, .resolving: return RecognizeCopy.cancelAccessibility
        case .idle, .result, .noMatch, .failed: return RecognizeCopy.startAccessibility
        }
    }
}

/// 舞台装饰常量（只读；动效时间/尺寸/系数在 `RecognizeMotion` 与 `RecognizePolicies`）。
private enum RecognizeStageStyle {
    static let haloIdleOpacity: Double = 0.05
    static let haloListeningOpacity: Double = 0.07
    static let haloResolvingOpacity: Double = 0.08
    static let haloResultOpacity: Double = 0.10
    static let haloListeningLift: Double = 0.06
    static let haloResolvingScale: Double = 1.02
    static let haloResultScale: Double = 1.10
    static let coreListeningLift: Double = 0.03
    static let coreResolvingScale: Double = 0.97
    static let coreResultScale: Double = 1.05
    static let coreBorderOpacity: Double = 0.08
    static let coreBorderWidth: CGFloat = 0.5
    static let countdownTrackOpacity: Double = 0.16
    static let countdownTextOffset: CGFloat = 44
    static let ringLineWidth: CGFloat = 2
    static let scanLineWidth: CGFloat = 2.5
    static let scanTrackOpacity: Double = 0.10
    static let scanIdlePhase: Double = 0.25
}
