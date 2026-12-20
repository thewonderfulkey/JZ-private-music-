import SwiftUI
import JZCore
import JZUI

/// 单层音量滑杆（音量弹层用原生 `Slider`）。
///
/// 拖动时用本地 `pending` 跟随手指，避免引擎异步回声前滑块回弹；值仍以模型快照为唯一真值，
/// 松开后等快照回声追平即清掉 `pending`。提交一律走 `onCommit`（由调用方转成 `SleepModel` 命令）。
@MainActor
struct SleepLevelSlider: View {
    let level: Float
    let identifier: String
    let accessibilityLabel: String
    let onCommit: (Float) -> Void

    @State private var pending: Double?

    var body: some View {
        Slider(value: binding, in: range, onEditingChanged: { editing in
            // 松手后交还快照真值：引擎回声随后追平；拖动中由 `pending` 跟随手指，避免回弹。
            if !editing { pending = nil }
        })
        .tint(Palette.accent)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityIdentifier(identifier)
        .onChange(of: level) { _, newValue in
            guard let pending else { return }
            if abs(pending - Double(newValue)) < SleepLevelSliderMetrics.matchEpsilon {
                self.pending = nil
            }
        }
    }

    private var range: ClosedRange<Double> {
        Double(SleepPolicies.layerVolumeRange.lowerBound)...Double(SleepPolicies.layerVolumeRange.upperBound)
    }

    private var binding: Binding<Double> {
        Binding(
            get: { pending ?? Double(level) },
            set: { newValue in
                pending = newValue
                onCommit(Float(newValue))
            }
        )
    }
}

/// 卡内迷你滑杆（U63；旧版 `MiniSlider`：11pt 圆点 / 3pt 轨道 / 16pt 行高；开层朱砂、未开支色）。
///
/// 视觉按旧版自绘；`pending` 跟随与 `onCommit` 口径同 `SleepLevelSlider`。
/// 无障碍用原生 `Slider` 表示，保留 `sleep.tile.<id>.level` 的滑块语义与 label；
/// 注意：XCUITest 的 `adjust(toNormalizedSliderPosition:)` 对无障碍表示的滑杆会因缺少 scrubber
/// 位置属性报错，`SleepUITests.moveSlider` 对卡内滑杆只走真实拖动（弹层原生 Slider 仍走 adjust）。
@MainActor
struct SleepMiniSlider: View {
    let level: Float
    let tint: Color
    let identifier: String
    let accessibilityLabel: String
    let onCommit: (Float) -> Void

    @State private var pending: Double?

    private var shownValue: Double { pending ?? Double(level) }

    private var range: ClosedRange<Double> {
        Double(SleepPolicies.layerVolumeRange.lowerBound)...Double(SleepPolicies.layerVolumeRange.upperBound)
    }

    private var binding: Binding<Double> {
        Binding(
            get: { shownValue },
            set: { newValue in
                commit(newValue)
            }
        )
    }

    var body: some View {
        GeometryReader { geometry in
            sliderTrack(width: max(geometry.size.width, SleepMetrics.miniSliderKnobSide + 1),
                        height: geometry.size.height)
        }
        .frame(height: SleepMetrics.miniSliderRowHeight)
        .accessibilityRepresentation {
            Slider(value: binding, in: range)
                .accessibilityLabel(Text(accessibilityLabel))
                .accessibilityIdentifier(identifier)
        }
        // 标识内外都挂：无障碍表示元素带标识；外层再挂一次，兼容 `app.sliders[identifier]` 两种查找路径。
        .accessibilityIdentifier(identifier)
        .onChange(of: level) { _, newValue in
            guard let pending else { return }
            if abs(pending - Double(newValue)) < SleepLevelSliderMetrics.matchEpsilon {
                self.pending = nil
            }
        }
    }

    private func sliderTrack(width: CGFloat, height: CGFloat) -> some View {
        let knob = SleepMetrics.miniSliderKnobSide
        let usable = width - knob
        let x = CGFloat(min(max(shownValue, 0), 1)) * usable
        return ZStack(alignment: .leading) {
            Capsule()
                .fill(Palette.primaryText.opacity(SleepMetrics.miniSliderTrackOpacity))
                .frame(height: SleepMetrics.miniSliderTrackHeight)
            Capsule()
                .fill(tint)
                .frame(width: max(SleepMetrics.miniSliderTrackHeight, x + knob / 2),
                       height: SleepMetrics.miniSliderTrackHeight)
            Circle()
                .fill(tint)
                .frame(width: knob, height: knob)
                .offset(x: x)
        }
        .frame(width: width, height: max(height, knob), alignment: .leading)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    let ratio = (drag.location.x - knob / 2) / max(usable, 1)
                    commit(Double(min(max(ratio, 0), 1)))
                }
        )
    }

    private func commit(_ value: Double) {
        pending = value
        onCommit(Float(value))
    }
}

private enum SleepLevelSliderMetrics {
    /// 引擎回声与本地拖动值的对齐误差（浮点存储精度；非业务阈值）。
    static let matchEpsilon = 0.005
}
