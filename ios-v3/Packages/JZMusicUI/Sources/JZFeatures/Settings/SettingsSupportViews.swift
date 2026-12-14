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

    var body: some View {
        Text(text)
            .font(Typography.caption)
            .foregroundStyle(Palette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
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
        Button(action: action) {
            Text(title)
                .font(Typography.caption)
                .foregroundStyle(Palette.onAccent)
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.s)
                .background(Palette.accentFill)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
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
                    .foregroundStyle(Palette.accent)
            }
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}

@MainActor
struct SettingsNavigationRow<Destination: View>: View {
    private let title: String
    private let value: String?
    private let identifier: String
    private let destination: Destination

    init(title: String, value: String? = nil, identifier: String,
         @ViewBuilder destination: () -> Destination) {
        self.title = title
        self.value = value
        self.identifier = identifier
        self.destination = destination()
    }

    var body: some View {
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
            }
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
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

@MainActor
struct SettingsConfirmOverlay: View {
    private let title: String
    private let onCancel: () -> Void
    private let onConfirm: () -> Void

    init(title: String, onCancel: @escaping () -> Void, onConfirm: @escaping () -> Void) {
        self.title = title
        self.onCancel = onCancel
        self.onConfirm = onConfirm
    }

    var body: some View {
        ZStack {
            Palette.secondaryText.opacity(0.5)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)
            VStack(spacing: Spacing.l) {
                Text(title)
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings.confirm.title")
                HStack(spacing: Spacing.m) {
                    Button(action: onCancel) {
                        Text("取消")
                            .font(Typography.body)
                            .foregroundStyle(Palette.primaryText)
                            .padding(.horizontal, Spacing.l)
                            .padding(.vertical, Spacing.s)
                            .background(Palette.background)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("settings.confirm.cancel")
                    Button(action: onConfirm) {
                        Text("确认清空")
                            .font(Typography.body)
                            .foregroundStyle(Palette.onAccent)
                            .padding(.horizontal, Spacing.l)
                            .padding(.vertical, Spacing.s)
                            .background(Palette.accentFill)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("settings.confirm")
                }
            }
            .padding(Spacing.l)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card))
            .padding(Spacing.xl)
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
