import Foundation
import SwiftUI
import JZCore
import JZUI

/// 歌词单行（C8）：居中；当前行按字号三档（`l.fontSize/largeFontSize/extraLargeFontSize`）+ `l.currentWeight` +
/// `l.currentColor`；非当前行 `l.otherFontSize` 常规 + 白 `l.otherOpacity`；行内 `l.lineSpacing`。
/// 逐字（30fps）：当前行且 `line.hasWordLevel` 且非 Reduce Motion 时用 `TimelineView(.animation(minimumInterval: 1/30))`
/// 重算 `AttributedString`：`progress = clamp((positionMs + offsetMs - word.startMs) / 140, 0, 1)`，
/// 颜色从白 0.45 混到当前行色；Reduce Motion 不做逐字。
@MainActor
struct LyricLineRow: View {
    let model: PlayerModel
    let index: Int
    let line: LyricLine
    let isCurrent: Bool
    let lineCount: Int
    let onTap: () -> Void

    @Environment(\.uiTuning) private var tuning: UITuningStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var l: LyricVisualTuning { tuning?.values.lyrics ?? LyricVisualTuning() }

    var body: some View {
        Button(action: onTap) {
            textContent
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Spacing.xs)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.text)
        .accessibilityValue(isCurrent ? "第 \(index + 1) 行，共 \(lineCount) 行" : "")
        .accessibilityHint("跳到这一句")
        .accessibilityIdentifier("player.lyricLine.\(index)")
    }

    @ViewBuilder
    private var textContent: some View {
        if isCurrent {
            if line.hasWordLevel && !reduceMotion {
                TimelineView(.animation(minimumInterval: MotionPolicies.lyricFrameInterval,
                                        paused: !model.isPlaying)) { _ in
                    Text(wordHighlightedLine())
                        .font(currentFont)
                        .lineSpacing(CGFloat(l.lineSpacing))
                        .multilineTextAlignment(.center)
                }
            } else {
                Text(line.text)
                    .font(currentFont)
                    .lineSpacing(CGFloat(l.lineSpacing))
                    .foregroundStyle(TuningFont.color(l.currentColor).opacity(l.currentOpacity))
                    .multilineTextAlignment(.center)
            }
        } else {
            Text(line.text)
                .font(otherFont)
                .lineSpacing(CGFloat(l.lineSpacing))
                .foregroundStyle(Color.white.opacity(l.otherOpacity))
                .multilineTextAlignment(.center)
        }
    }

    /// 当前行字号：跟随系统 22 / 大 28 / 特大 34（调参值），字重 `l.currentWeight`。
    private var currentFont: Font {
        switch model.fontChoice {
        case .system:
            return TuningFont.font(family: .system, size: l.fontSize,
                                   weight: l.currentWeight, textStyle: .title2)
        case .large:
            return TuningFont.font(family: .system, size: l.largeFontSize,
                                   weight: l.currentWeight, textStyle: .title1)
        case .extraLarge:
            return TuningFont.font(family: .system, size: l.extraLargeFontSize,
                                   weight: l.currentWeight, textStyle: .largeTitle)
        }
    }

    private var otherFont: Font {
        TuningFont.font(family: .system, size: l.otherFontSize,
                        weight: .regular, textStyle: .body)
    }

    /// 逐字染色（30fps 重算）：每个词按 140ms 从白 0.45 过渡到当前行色；未开始的词保持 0.45。
    private func wordHighlightedLine() -> AttributedString {
        let base = TuningFont.color(l.currentColor)
        let target = milliseconds(fromTimeInterval: model.state.position) + model.offsetMs
        let span = Double(MotionPolicies.lyricWordMilliseconds)
        var result = AttributedString()
        for word in line.words {
            let raw = span > 0 ? Double(target - word.startMs) / span : 1
            let progress = min(max(raw, 0), 1)
            let alpha = (PlayerLayout.lyricUnsungOpacity
                         + (1 - PlayerLayout.lyricUnsungOpacity) * progress) * l.currentOpacity
            var piece = AttributedString(word.text)
            piece.foregroundColor = base.opacity(alpha)
            result.append(piece)
        }
        return result
    }
}
