import Foundation
import SwiftUI
import JZCore
import JZUI

/// 歌词单行（C8）：居中；当前行按字号三档（`l.fontSize/largeFontSize/extraLargeFontSize`）+ `l.currentWeight` +
/// `l.currentColor`；非当前行 `l.otherFontSize` 常规 + 白 `l.otherOpacity`；行内 `l.lineSpacing`。
/// 逐字（30fps）：当前行且 `line.hasWordLevel` 且非 Reduce Motion 时用 `TimelineView(.animation(minimumInterval: 1/30))`
/// 重算 `AttributedString`：`progress = clamp((positionMs + offsetMs - word.startMs) / 140, 0, 1)`，
/// 颜色从白 0.45 混到当前行色；Reduce Motion 不做逐字。
/// 交互：点击命中区只覆盖文字（含聚焦内边距），不占满整行；聚焦行显示白色低透明圆角底与行时间
/// （`player.lyricTime.N`）；文字中心点由 preference 回传给 `LyricsList` 选居中行。
/// 非当前行按 `focusDistance`（离视觉焦点行数）做 proximity 缩放与透明度渐变；
/// 槽位由 `lineHeightReserve` 固定，缩放不占布局；Reduce Motion 只保留透明度对比（不缩放/不动画）。
@MainActor
struct LyricLineRow: View {
    let model: PlayerModel
    let index: Int
    let line: LyricLine
    let isCurrent: Bool
    let isFocused: Bool
    /// 视觉焦点行（自动跟随=当前播放行；手动滚动=居中行）：白色半透明底常显，不等停稳。
    let isHighlighted: Bool
    /// 离视觉焦点行的距离（0=焦点，已按上限截断）；当前播放行保持自身样式，不参与邻行缩放。
    let focusDistance: Int
    let lineCount: Int
    let onTap: () -> Void

    @Environment(\.uiTuning) private var tuning: UITuningStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var l: LyricVisualTuning { tuning?.values.lyrics ?? LyricVisualTuning() }

    private var proximity: Double {
        PlayerLayout.lyricProximity(distance: focusDistance)
    }

    /// 非当前行：`lyricOtherScale` 为基线，随 proximity 向 `lyricFocusScale` 放大；Reduce Motion 不缩放。
    private var rowScale: CGFloat {
        guard !reduceMotion, !isCurrent else { return 1 }
        let base = PlayerLayout.lyricOtherScale
        let focus = PlayerLayout.lyricFocusScale
        return base + (focus - base) * CGFloat(proximity)
    }

    /// 非当前行透明度系数：带下限的 proximity（与 `l.otherOpacity` 相乘，避免远处行过黑）。
    private var proximityOpacity: Double {
        guard !isCurrent else { return 1 }
        let floor = PlayerLayout.lyricOtherOpacityFloor
        return floor + (1 - floor) * proximity
    }

    private var rowAnimation: Animation? {
        reduceMotion ? nil : .spring(response: MotionPolicies.lyricAdvanceResponse,
                                     dampingFraction: MotionPolicies.lyricAdvanceDamping)
    }

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            Button(action: onTap) {
                VStack(spacing: Spacing.xs) {
                    textContent
                        .frame(minHeight: lineHeightReserve)
                        .scaleEffect(rowScale, anchor: .center)
                        .opacity(proximityOpacity)
                        .animation(rowAnimation, value: focusDistance)
                        .animation(rowAnimation, value: isCurrent)
                        .multilineTextAlignment(.center)
                        .background(
                            GeometryReader { geo in
                                Color.clear.preference(
                                    key: LyricRowCenterPreferenceKey.self,
                                    value: [index: geo.frame(
                                        in: .named(PlayerLayout.lyricViewportCoordinateSpace)
                                    ).midY])
                            }
                            .allowsHitTesting(false)
                        )
                    if isFocused {
                        Text(timeText)
                            .font(timeFont)
                            .foregroundStyle(Color.white.opacity(PlayerLayout.lyricPillTextOpacity))
                            .accessibilityIdentifier("player.lyricTime.\(index)")
                    }
                }
                .padding(.horizontal, Spacing.s)
                .padding(.vertical, Spacing.xs)
                .background {
                    if isHighlighted {
                        RoundedRectangle(cornerRadius: Radius.row)
                            .fill(Color.white.opacity(PlayerLayout.lyricHighlightFillOpacity))
                            .animation(rowAnimation, value: isHighlighted)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityLabel(line.text)
            .accessibilityValue(isCurrent ? "第 \(index + 1) 行，共 \(lineCount) 行" : "")
            .accessibilityHint("跳到这一句")
            .accessibilityIdentifier("player.lyricLine.\(index)")
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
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
    private var currentFontSize: CGFloat {
        switch model.fontChoice {
        case .system: return CGFloat(l.fontSize)
        case .large: return CGFloat(l.largeFontSize)
        case .extraLarge: return CGFloat(l.extraLargeFontSize)
        }
    }

    /// 同一行高槽位（按当前行字号预留）：换行时邻行不跳、滚动居中不抖；非当前行只缩排视觉字号。
    private var lineHeightReserve: CGFloat {
        currentFontSize * PlayerLayout.lyricLineHeightFactor
    }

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

    private var timeFont: Font {
        TuningFont.font(family: .system, size: l.metaFontSize,
                        weight: .regular, textStyle: .caption1)
            .monospacedDigit()
    }

    /// 聚焦行时间点（mm:ss）。
    private var timeText: String {
        let total = max(0, Int(line.start.rounded()))
        return String(format: "%02d:%02d", total / 60, total % 60)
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

/// 歌词行文字中心点（相对歌词滚动区），供 `LyricsList` 在手动滚动停稳后选离中心最近的行。
struct LyricRowCenterPreferenceKey: PreferenceKey {
    static var defaultValue: [Int: CGFloat] = [:]

    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}
