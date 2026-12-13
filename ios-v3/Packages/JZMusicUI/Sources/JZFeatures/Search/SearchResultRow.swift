import SwiftUI
import JZCore
import JZUI

public struct SearchResultRow: View {
    private let row: DisplayedTrack
    private let action: () -> Void

    public init(row: DisplayedTrack, action: @escaping () -> Void) {
        self.row = row
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.m) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(row.title)
                        .font(Typography.body)
                        .foregroundStyle(Palette.primaryText)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: Spacing.s)
                Text(durationText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
            }
            .contentShape(Rectangle())
            .padding(.vertical, Spacing.xs)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("search.result.row")
    }

    private var subtitle: String {
        let album = row.album.isEmpty ? "" : " · " + row.album
        return row.artistLine + album + " · " + SearchModel.shortName(row.platform)
    }

    private var durationText: String {
        guard row.duration > 0 else { return "--:--" }
        let total = Int(row.duration.rounded())
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
