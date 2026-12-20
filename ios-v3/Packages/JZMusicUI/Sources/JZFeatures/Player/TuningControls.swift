import SwiftUI
import JZCore
import JZUI

// 调参面板在播放页底部；封面/歌词态高 340（歌名/歌手露在上方）。面板挡住想看的部分时：
// 点面板右上 ▾ 收起看整页 → 再点底部「继续调参」回来。全局态预览固定在面板上方。

/// UI 调参面板的通用小控件（只给测试包 `JZ_UI_TUNING` 用；深色面板，不跟随外观）。

struct TuningSectionTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Typography.caption.weight(.semibold))
            .foregroundStyle(Palette.accent)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
    }
}

struct TuningSliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    var unit: String = "pt"
    var decimals: Int = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(title)
                    .font(Typography.caption)
                    .foregroundStyle(Color.white.opacity(0.82))
                Spacer(minLength: 8)
                Text(readout)
                    .font(Typography.caption.monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.6))
                    .accessibilityIdentifier("tuning.readout.\(title)")
            }
            Slider(value: $value, in: range, step: step)
                .tint(Palette.accent)
                .accessibilityIdentifier("tuning.slider.\(title)")
        }
        .padding(.vertical, 1)
    }

    private var readout: String {
        String(format: "%.\(decimals)f", value) + unit
    }
}

struct TuningPickerRow<Option: Hashable>: View {
    let title: String
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String

    init(title: String, options: [Option], selection: Binding<Option>,
         label: @escaping (Option) -> String) {
        self.title = title
        self.options = options
        self._selection = selection
        self.label = label
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(Typography.caption)
                .foregroundStyle(Color.white.opacity(0.82))
            Picker(title, selection: $selection) {
                ForEach(options, id: \.self) { option in
                    Text(label(option)).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("tuning.picker.\(title)")
        }
        .padding(.vertical, 1)
    }
}

struct TuningToggleRow: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(title, isOn: $isOn)
            .font(Typography.caption)
            .foregroundStyle(Color.white.opacity(0.82))
            .tint(Palette.accent)
    }
}
