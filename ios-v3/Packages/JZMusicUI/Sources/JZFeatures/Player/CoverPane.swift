import SwiftUI
import JZCore
import JZUI

@MainActor
struct CoverPane: View {
    private let model: PlayerModel
    private let onArtist: (String) -> Void
    private let onShowLyrics: () -> Void

    init(model: PlayerModel,
         onArtist: @escaping (String) -> Void,
         onShowLyrics: @escaping () -> Void) {
        self.model = model
        self.onArtist = onArtist
        self.onShowLyrics = onShowLyrics
    }

    var body: some View {
        VStack(spacing: Spacing.xl) {
            cover
            titles
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, Spacing.l)
    }

    private var cover: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.card)
                .fill(Palette.surface)
            Image(systemName: "music.note")
                .font(Typography.heroSymbol)
                .foregroundStyle(Palette.accent)
                .accessibilityIdentifier("player.cover")
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: CoverMetrics.maxSide)
        .contentShape(Rectangle())
        .onTapGesture(perform: onShowLyrics)
    }

    private var titles: some View {
        VStack(spacing: Spacing.s) {
            Text(model.current?.title ?? "")
                .font(Typography.playerTitle)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
                .accessibilityIdentifier("player.title")
            Button {
                guard let keyword = model.artistKeyword else { return }
                onArtist(keyword)
            } label: {
                Text(model.current?.artistLine ?? "")
                    .font(Typography.playerArtist)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
            }
            .buttonStyle(.plain)
            .disabled(model.artistKeyword == nil)
            .accessibilityIdentifier("player.artist")
        }
    }
}

private enum CoverMetrics {
    static let maxSide: CGFloat = 320
}
