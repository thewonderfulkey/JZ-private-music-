import SwiftUI
import JZCore
import JZUI

/// 单层音量滑杆（卡内与音量弹层共用同一实现）。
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

private enum SleepLevelSliderMetrics {
    /// 引擎回声与本地拖动值的对齐误差（浮点存储精度；非业务阈值）。
    static let matchEpsilon = 0.005
}
