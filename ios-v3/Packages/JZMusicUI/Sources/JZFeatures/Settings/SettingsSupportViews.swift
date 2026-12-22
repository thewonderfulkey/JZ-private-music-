import SwiftUI
import JZCore
import JZDomain
import JZUI

@MainActor
struct SettingsGroup<Content: View>: View {
    private let title: String
    private let identifier: String
    private let content: Content

    init(title: String, identifier: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.identifier = identifier
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(title)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(identifier)
            VStack(spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card))
        }
    }
}

@MainActor
struct SettingsRow<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

@MainActor
struct SettingsDivider: View {
    var body: some View {
        Rectangle()
            .fill(Palette.secondaryText.opacity(0.18))
            .frame(height: 0.5)
            .padding(.leading, Spacing.m)
    }
}

@MainActor
struct SettingsNote: View {
    private let text: String
    private let identifier: String

    init(_ text: String, identifier: String) {
        self.text = text
        self.identifier = identifier
    }

    /// U65：说明文字放回分组卡片内（旧版 Form 的 Section 说明层级），与 `SettingsRow` 同内边距。
    var body: some View {
        Text(text)
            .font(Typography.caption)
            .foregroundStyle(Palette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.m)
            .accessibilityIdentifier(identifier)
    }
}

@MainActor
struct SettingsSegmentedRow<Value: Hashable>: View {
    private let title: String
    private let pickerIdentifier: String
    private let selection: Binding<Value>
    private let options: [(value: Value, title: String, identifier: String)]

    init(title: String,
         pickerIdentifier: String,
         selection: Binding<Value>,
         options: [(value: Value, title: String, identifier: String)]) {
        self.title = title
        self.pickerIdentifier = pickerIdentifier
        self.selection = selection
        self.options = options
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(title)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
            Picker(title, selection: selection) {
                ForEach(options.indices, id: \.self) { index in
                    let option = options[index]
                    Text(option.title)
                        .tag(option.value)
                        .accessibilityIdentifier(option.identifier)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel(Text(title))
            .accessibilityIdentifier(pickerIdentifier)
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

@MainActor
struct SettingsLimitRow: View {
    private let title: String
    private let valueText: String
    private let valueIdentifier: String
    private let stepperIdentifier: String
    private let value: Binding<Int>
    private let range: ClosedRange<Int>
    private let step: Int

    init(title: String,
         valueText: String,
         valueIdentifier: String,
         stepperIdentifier: String,
         value: Binding<Int>,
         range: ClosedRange<Int>,
         step: Int) {
        self.title = title
        self.valueText = valueText
        self.valueIdentifier = valueIdentifier
        self.stepperIdentifier = stepperIdentifier
        self.value = value
        self.range = range
        self.step = step
    }

    var body: some View {
        HStack(spacing: Spacing.s) {
            Text(title)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
            Spacer(minLength: Spacing.s)
            Text(valueText)
                .font(Typography.body)
                .foregroundStyle(Palette.secondaryText)
                .monospacedDigit()
                .accessibilityIdentifier(valueIdentifier)
            Stepper("", value: value, in: range, step: step)
                .labelsHidden()
                .tint(Palette.accent)
                .accessibilityLabel(Text(title))
                .accessibilityValue(Text(valueText))
                .accessibilityHint(Text("每次调整 \(step) 首"))
                .accessibilityIdentifier(stepperIdentifier)
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

@MainActor
struct SettingsCapsuleButton: View {
    private let title: String
    private let identifier: String
    private let action: () -> Void

    init(title: String, identifier: String, action: @escaping () -> Void) {
        self.title = title
        self.identifier = identifier
        self.action = action
    }

    var body: some View {
        // U70：清空类危险动作统一红字 + 红 10% 底（旧版 `role: .destructive` 的红色语义；不再用主色胶囊）。
        // U12：胶囊视觉尺寸不变，外层 44pt 命中区（`contentShape(Rectangle())`）。
        Button(action: action) {
            Text(title)
                .font(Typography.caption.weight(.semibold))
                .foregroundStyle(Palette.danger)
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.s)
                .background(Capsule().fill(Palette.danger.opacity(0.10)))
                .overlay(Capsule().strokeBorder(Palette.danger.opacity(0.25), lineWidth: 0.5))
                .frame(minHeight: SettingsRowMetrics.hitSide)
                .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityHint("会先确认再清空")
        .accessibilityIdentifier(identifier)
    }
}

@MainActor
struct SettingsButtonRow: View {
    private let title: String
    private let systemImage: String
    private let identifier: String
    private let action: () -> Void

    init(title: String, systemImage: String, identifier: String,
         action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.identifier = identifier
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.s) {
                Text(title)
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                Spacer(minLength: Spacing.s)
                Image(systemName: systemImage)
                    .font(Typography.body)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier(identifier)
    }
}

@MainActor
struct SettingsNavigationRow<Destination: View>: View {
    private let title: String
    private let value: String?
    private let hint: String?
    private let identifier: String
    private let destination: Destination

    init(title: String, value: String? = nil, hint: String? = nil, identifier: String,
         @ViewBuilder destination: () -> Destination) {
        self.title = title
        self.value = value
        self.hint = hint
        self.identifier = identifier
        self.destination = destination()
    }

    var body: some View {
        if let hint = self.hint {
            link.accessibilityHint(Text(hint))
        } else {
            link
        }
    }

    private var link: some View {
        NavigationLink {
            destination
        } label: {
            HStack(spacing: Spacing.s) {
                Text(title)
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                Spacer(minLength: Spacing.s)
                if let value = value {
                    Text(value)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier(identifier)
    }
}

/// 设置页尺寸常量（U12：可点控件 44pt 命中区；行内视觉尺寸不变）。
private enum SettingsRowMetrics {
    static let hitSide: CGFloat = 44
}

enum SettingsClearAction: Identifiable, Equatable {
    case lyricsCache(count: Int)
    case playbackCache(count: Int)
    case searchHistory(count: Int)
    case recentPlays(count: Int)
    case recognizeHistory(count: Int)

    var id: String {
        switch self {
        case .lyricsCache: return "lyrics"
        case .playbackCache: return "playback"
        case .searchHistory: return "search"
        case .recentPlays: return "recent"
        case .recognizeHistory: return "recognize"
        }
    }

    var title: String {
        switch self {
        case .lyricsCache(let count): return "清空 \(count) 首歌词缓存？"
        case .playbackCache(let count): return "清空 \(count) 首播放缓存？"
        case .searchHistory(let count): return "清空 \(count) 条搜索历史？"
        case .recentPlays(let count): return "清空 \(count) 首最近播放？"
        case .recognizeHistory(let count): return "清空 \(count) 首识曲历史？"
        }
    }
}


extension AppearanceMode {
    var settingsLabel: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }
}

/// 清空确认弹窗文案（系统 `.alert`；U70）。标题来自 `SettingsClearAction.title`。
enum SettingsClearCopy {
    static let cancel = "取消"
    static let confirm = "确认清空"
    static let message = "清空后不可恢复。"
}
