import SwiftUI











struct PlayAllButtons: View {

    var isEnabled: Bool = true


    var compact: Bool = false
    var onPlayAll: () -> Void
    var onShuffle: () -> Void

    var body: some View {
        HStack(spacing: Tokens.Spacing.xs) {
            Button(action: onPlayAll) {
                label("播放全部", icon: "play.fill", primary: true)
            }
            .buttonStyle(.press)
            .disabled(!isEnabled)
            .accessibilityIdentifier("play-all-button")

            Button(action: onShuffle) {
                label("随机", icon: "shuffle", primary: false)
            }
            .buttonStyle(.press)
            .disabled(!isEnabled)
            .accessibilityIdentifier("shuffle-button")
            .accessibilityHint("从这份列表里随机挑一首开始播放")
        }

        .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(1)
        // 自定义胶囊不会自己变灰：禁用时明确降透明度，避免「看起来能点、点了没反应」。
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityHint(isEnabled ? "" : "列表还没有可播放的歌")
    }

    private func label(_ title: String, icon: String, primary: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.footnote.weight(.semibold))
            Text(title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }


        .frame(minHeight: 44)
        .padding(.horizontal, primary
                 ? (compact ? Tokens.Spacing.s : Tokens.Spacing.m)
                 : (compact ? Tokens.Spacing.s : Tokens.Spacing.s))
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                .fill(primary ? Tokens.Palette.vermilion : Tokens.Palette.paperElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                .strokeBorder(Color.primary.opacity(primary ? 0 : 0.10), lineWidth: 0.5)
        )
        .foregroundStyle(primary ? Color.white : Color.primary)
        .contentShape(Rectangle())
    }
}
