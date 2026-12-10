import SwiftUI













struct RecognizeStage: View {

    let phase: RecognizeView.Phase
    let level: Float
    let remaining: Int
    let totalSeconds: Int
    let onTap: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var listeningStart = Date()
    @State private var analyzingStart = Date()
    @State private var shakeTrigger = 0

    private var isListening: Bool { phase == .listening }
    private var isRecognizing: Bool { phase == .recognizing }
    private var isResult: Bool { phase == .result }

    var body: some View {
        Button(action: onTap) {
            stage
                .frame(height: CGFloat(RecognizeMotion.stageHeight))
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedbackButtonStyle(scale: 0.96, dim: 0.9))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(.isButton)
        .onChange(of: phase) { _, newPhase in
            handlePhaseChange(newPhase)
        }
    }



    private var stage: some View {
        ZStack {
            halo
            if isListening, !reduceMotion {
                listeningLayer
                    .transition(.opacity)
            }
            if isListening {
                countdownRing
                    .transition(.opacity)
            }
            if isRecognizing {
                scanRing
                    .transition(.opacity)
            }
            if isResult, !reduceMotion {
                SuccessBurst(diameter: CGFloat(RecognizeMotion.coreDiameter))
                    .transition(.opacity)
            }
            core
        }
        .animation(reduceMotion ? .easeOut(duration: RecognizeMotion.reduceFade)
                                : .easeInOut(duration: 0.22),
                   value: phase)
        .keyframeAnimator(initialValue: ShakeValues(), trigger: shakeTrigger) { content, value in
            content.offset(x: CGFloat(value.x))
        } keyframes: { _ in
            KeyframeTrack(\.x) {
                CubicKeyframe(RecognizeMotion.shakeAmplitude, duration: 0.06)
                CubicKeyframe(-RecognizeMotion.shakeAmplitude, duration: 0.09)
                CubicKeyframe(RecognizeMotion.shakeAmplitude * 0.60, duration: 0.08)
                CubicKeyframe(-RecognizeMotion.shakeAmplitude * 0.35, duration: 0.07)
                CubicKeyframe(0, duration: 0.06)
            }
        }
    }



    private var halo: some View {
        Circle()
            .fill(Tokens.Palette.vermilion.opacity(haloOpacity))
            .frame(width: CGFloat(RecognizeMotion.haloDiameter),
                   height: CGFloat(RecognizeMotion.haloDiameter))
            .scaleEffect(haloScale)
            .animation(.easeOut(duration: 0.12), value: level)
            .animation(.easeOut(duration: 0.30), value: phase)
    }

    private var haloOpacity: Double {
        switch phase {
        case .listening: return 0.05
        case .recognizing: return 0.08
        case .result: return 0.10
        case .noMatch, .failed: return 0.05
        case .idle: return 0.05
        }
    }

    private var haloScale: CGFloat {
        guard !reduceMotion else { return 1 }
        let loud = CGFloat(RecognizeMotion.clamp01(Double(level)))
        switch phase {
        case .listening: return 1 + loud * 0.06
        case .recognizing: return 1.02
        case .result: return 1.10
        default: return 1
        }
    }



    private var listeningLayer: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let elapsed = context.date.timeIntervalSince(listeningStart)
            ZStack {

                spectrum(elapsed: elapsed)
                ripples(elapsed: elapsed)
            }
        }
    }

    private func ripples(elapsed: Double) -> some View {
        ForEach(0..<RecognizeMotion.rippleCount, id: \.self) { index in
            let progress = RecognizeMotion.rippleProgress(elapsed: elapsed, index: index)
            Circle()
                .stroke(Tokens.Palette.vermilion.opacity(RecognizeMotion.rippleOpacity(progress: progress)),
                        lineWidth: CGFloat(RecognizeMotion.rippleStroke))
                .frame(width: CGFloat(RecognizeMotion.coreDiameter),
                       height: CGFloat(RecognizeMotion.coreDiameter))
                .scaleEffect(CGFloat(RecognizeMotion.rippleScale(progress: progress)))
        }
    }

    private func spectrum(elapsed: Double) -> some View {
        let loud = Double(RecognizeMotion.clamp01(Double(level)))
        return ZStack {
            ForEach(0..<RecognizeMotion.barCount, id: \.self) { index in
                let length = RecognizeMotion.barLength(index: index, level: loud, elapsed: elapsed)
                Capsule(style: .continuous)
                    .fill(Tokens.Palette.vermilion.opacity(RecognizeMotion.barOpacity(level: loud)))
                    .frame(width: CGFloat(RecognizeMotion.barWidth), height: CGFloat(length))

                    .offset(y: -CGFloat(RecognizeMotion.barRadius + length / 2))
                    .rotationEffect(.degrees(Double(index) * 360 / Double(RecognizeMotion.barCount)))
            }
        }
    }



    private var countdownRing: some View {
        ZStack {

            Circle()
                .stroke(Color.primary.opacity(0.08), lineWidth: 2)
                .frame(width: CGFloat(RecognizeMotion.countdownDiameter),
                       height: CGFloat(RecognizeMotion.countdownDiameter))
            Circle()
                .trim(from: 0,
                      to: CGFloat(RecognizeMotion.countdownProgress(remaining: Double(remaining),
                                                                     total: Double(totalSeconds))))
                .stroke(Tokens.Palette.vermilion.opacity(0.90),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .frame(width: CGFloat(RecognizeMotion.countdownDiameter),
                       height: CGFloat(RecognizeMotion.countdownDiameter))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.9), value: remaining)
        }
        .accessibilityHidden(true)
    }



    private var scanRing: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
            let progress = reduceMotion
                ? 0.25
                : RecognizeMotion.scanRotation(elapsed: context.date.timeIntervalSince(analyzingStart))
            ZStack {
                Circle()
                    .stroke(Tokens.Palette.vermilion.opacity(0.10), lineWidth: 2)
                    .frame(width: CGFloat(RecognizeMotion.countdownDiameter),
                           height: CGFloat(RecognizeMotion.countdownDiameter))
                Circle()
                    .trim(from: 0, to: CGFloat(RecognizeMotion.scanSpan))
                    .stroke(AngularGradient(
                        gradient: Gradient(colors: [Tokens.Palette.vermilion.opacity(0),
                                                     Tokens.Palette.vermilion]),
                        center: .center),
                        style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .frame(width: CGFloat(RecognizeMotion.countdownDiameter),
                           height: CGFloat(RecognizeMotion.countdownDiameter))
                    .rotationEffect(.degrees(progress * 360 - 90))
            }
        }
        .accessibilityHidden(true)
    }



    private var core: some View {
        ZStack {
            Circle()
                .fill(Tokens.Palette.paperElevated)
                .frame(width: CGFloat(RecognizeMotion.coreDiameter),
                       height: CGFloat(RecognizeMotion.coreDiameter))
                .overlay(
                    Circle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                )
            icon
        }
        .scaleEffect(coreScale)
        .animation(.easeOut(duration: 0.12), value: level)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : Tokens.Motion.stagePop, value: phase)
    }

    private var coreScale: CGFloat {
        guard !reduceMotion else { return 1 }
        switch phase {
        case .listening: return 1 + CGFloat(RecognizeMotion.clamp01(Double(level))) * 0.03
        case .recognizing: return 0.97
        case .result: return 1.05
        default: return 1
        }
    }

    private var icon: some View {
        Image(systemName: iconName)
            .font(.system(size: 36, weight: .regular))
            .foregroundStyle(iconColor)
            .contentTransition(.symbolEffect(.replace))
            .symbolEffect(.variableColor.iterative.reversing,
                          options: .repeating,
                          isActive: isRecognizing && !reduceMotion)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : Tokens.Motion.stagePop, value: phase)
    }

    private var iconName: String {
        switch phase {
        case .idle: return "mic.fill"
        case .listening: return "stop.fill"
        case .recognizing: return "waveform"
        case .result: return "checkmark"
        case .noMatch: return "waveform.slash"
        case .failed: return "mic.slash.fill"
        }
    }

    private var iconColor: Color {
        switch phase {
        case .listening, .result: return Tokens.Palette.vermilion
        case .noMatch, .failed: return Color.secondary
        default: return Color.primary
        }
    }



    private func handlePhaseChange(_ newPhase: RecognizeView.Phase) {
        switch newPhase {
        case .listening:
            listeningStart = Date()
            Haptics.listeningStart()
        case .recognizing:
            analyzingStart = Date()
        case .result:
            Haptics.success()
        case .noMatch:
            shakeTrigger += 1
            Haptics.warning()
        case .failed:
            shakeTrigger += 1
            Haptics.error()
        case .idle:


            break
        }
    }

    private var accessibilityLabel: String {
        switch phase {
        case .listening: return "正在聆听，轻点停止"
        case .recognizing: return "正在辨认"
        case .result: return "已识别出歌曲，轻点再听一次"
        case .noMatch: return "这次没听出来，轻点再试一次"
        case .failed: return "识别没成功，轻点再试一次"
        case .idle: return "开始识曲"
        }
    }



    private struct ShakeValues {
        var x: Double = 0
    }
}



private struct SuccessBurst: View {

    let diameter: CGFloat
    @State private var expand = false

    var body: some View {
        Circle()
            .stroke(Tokens.Palette.vermilion.opacity(expand ? 0 : 0.55), lineWidth: 2)
            .frame(width: diameter, height: diameter)
            .scaleEffect(expand ? CGFloat(RecognizeMotion.burstMaxScale) : 1)
            .onAppear {
                withAnimation(.easeOut(duration: RecognizeMotion.burstCycle)) { expand = true }
            }
            .accessibilityHidden(true)
    }
}
