import SwiftUI
import JZCore
import JZUI

public struct SearchResultRow: View {
    private let row: DisplayedTrack
    private let isFavorite: Bool
    private let favoriteIdentifier: String?
    private let onToggleFavorite: (() -> Void)?
    private let artworkURL: String?
    private let action: () -> Void

    public init(row: DisplayedTrack,
                isFavorite: Bool = false,
                favoriteIdentifier: String? = nil,
                onToggleFavorite: (() -> Void)? = nil,
                artworkURL: String? = nil,
                action: @escaping () -> Void) {
        self.row = row
        self.isFavorite = isFavorite
        self.favoriteIdentifier = favoriteIdentifier
        self.onToggleFavorite = onToggleFavorite
        self.artworkURL = artworkURL
        self.action = action
    }

    public var body: some View {
        SongRow(track: row,
                identifier: "search.result.row",
                isFavorite: isFavorite,
                favoriteIdentifier: favoriteIdentifier,
                onToggleFavorite: onToggleFavorite,
                onTap: action,
                artworkURL: artworkURL)
    }
}
