import SwiftUI
import UIKit









struct RemoteArtwork: View {

    let url: String
    var size: CGFloat
    var radius: CGFloat = Tokens.Radius.card
    var circular = false

    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Tokens.Palette.paperElevated
                    Image(systemName: "music.note")
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(clipShape)
        .task(id: url) {
            guard !url.isEmpty, let parsed = URL(string: url) else { return }
            let loaded = await CoverImageCache.shared.image(for: parsed)
            guard !Task.isCancelled else { return }
            image = loaded
        }
    }

    private var clipShape: AnyShape {
        circular
            ? AnyShape(Circle())
            : AnyShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}




struct RemoteSquareArtwork: View {

    let url: String
    var radius: CGFloat = Tokens.Radius.card

    @State private var image: UIImage?

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                Group {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        ZStack {
                            Tokens.Palette.paperElevated
                            Image(systemName: "music.note")
                                .font(.footnote)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .task(id: url) {
                guard !url.isEmpty, let parsed = URL(string: url) else { return }
                let loaded = await CoverImageCache.shared.image(for: parsed)
                guard !Task.isCancelled else { return }
                image = loaded
            }
    }
}


struct PlaylistCoverCard: View {

    let summary: KuwoPlaylist.Summary
    var width: CGFloat = 132

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            RemoteArtwork(url: summary.cover, size: width)
                .overlay(alignment: .bottomLeading) { PlayCountBadge(count: summary.playCount) }
            Text(summary.name)
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .frame(width: width, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(summary.name)，\(summary.songCount) 首，\(CountFormat.short(summary.playCount))播放")
        .accessibilityIdentifier("playlist-card")
        .accessibilityHint("打开歌单")
    }
}



struct NeteasePlaylistCard: View {

    let brief: NeteasePlaylistBrief
    var width: CGFloat = 132

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            RemoteArtwork(url: brief.cover ?? "", size: width)
            Text(brief.name)
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(brief.trackCount > 0 ? "\(brief.trackCount) 首" : "网易歌单")
                .font(.caption)
                .foregroundStyle(.tertiary)
            Spacer(minLength: 0)
        }
        .frame(width: width, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(brief.name)，\(brief.trackCount) 首")
        .accessibilityHint("打开歌单")
    }
}


struct NeteasePlaylistCardSkeleton: View {

    var width: CGFloat = 132

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                .fill(Tokens.Palette.paperElevated)
                .frame(width: width, height: width)
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Tokens.Palette.paperElevated)
                .frame(width: width * 0.7, height: 12)
            Spacer(minLength: 0)
        }
        .frame(width: width, alignment: .leading)
        .accessibilityHidden(true)
    }
}



struct PlaylistGridCard: View {

    let summary: KuwoPlaylist.Summary

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            RemoteSquareArtwork(url: summary.cover)
                .overlay(alignment: .bottomLeading) { PlayCountBadge(count: summary.playCount) }
            Text(summary.name)
                .font(.footnote.weight(.medium))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(meta)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(summary.name)，\(summary.songCount) 首，\(CountFormat.short(summary.playCount))播放，\(summary.creator)")
        .accessibilityHint("打开歌单")
    }

    private var meta: String {
        summary.creator.isEmpty ? "\(summary.songCount) 首" : "\(summary.songCount) 首 · \(summary.creator)"
    }
}


struct NeteasePlaylistGridCard: View {

    let brief: NeteasePlaylistBrief

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            RemoteSquareArtwork(url: brief.cover ?? "")
            Text(brief.name)
                .font(.footnote.weight(.medium))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(brief.trackCount > 0 ? "\(brief.trackCount) 首" : "网易歌单")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(brief.name)，\(brief.trackCount) 首")
        .accessibilityHint("打开歌单")
    }
}


struct PlayCountBadge: View {

    let count: Int

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "headphones")
                .font(.system(size: 9, weight: .semibold))
            Text(CountFormat.short(count))
                .font(.caption2.weight(.medium))
                .monospacedDigit()
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.black.opacity(0.42)))
        .padding(Tokens.Spacing.xs)
        .accessibilityHidden(true)
    }
}




struct ArtistCircleCell: View {

    let artist: KuwoArtist.Artist
    var size: CGFloat = 64

    var body: some View {
        VStack(spacing: 0) {
            avatar(size: size)
            Text(artist.name)
                .font(.caption.weight(.medium))
                .lineLimit(1)
                .padding(.top, 6)
            Text(CountFormat.short(artist.fans))
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .padding(.top, 1)
        }
        .frame(width: size)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(artist.name)，\(CountFormat.short(artist.fans))粉丝")
        .accessibilityHint("打开歌手页")
    }

    @ViewBuilder
    private func avatar(size: CGFloat) -> some View {
        if artist.picURL.isEmpty {
            ZStack {
                Circle().fill(Tokens.Palette.paperElevated)
                Text(artist.initial)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .frame(width: size, height: size)
        } else {
            RemoteArtwork(url: artist.picURL, size: size, circular: true)
        }
    }
}


struct ArtistGridCell: View {

    let artist: KuwoArtist.Artist
    var avatarSize: CGFloat = 88

    var subtitle: String? = nil

    var body: some View {
        VStack(spacing: 0) {
            if artist.picURL.isEmpty {
                ZStack {
                    Circle().fill(Tokens.Palette.paperElevated)
                    Text(artist.initial)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(width: avatarSize, height: avatarSize)
            } else {
                RemoteArtwork(url: artist.picURL, size: avatarSize, circular: true)
            }
            Text(artist.name)
                .font(.footnote.weight(.medium))
                .lineLimit(1)
                .padding(.top, Tokens.Spacing.xs)
            Text(subtitle ?? CountFormat.short(artist.fans))
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .padding(.top, 1)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(subtitle.map { "\(artist.name)，\($0)" }
                            ?? "\(artist.name)，\(CountFormat.short(artist.fans))粉丝")
        .accessibilityHint("打开歌手页")
    }
}




struct SquareSkeletonRow: View {

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Spacing.s) {
            ForEach(0..<3, id: \.self) { _ in
                VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
                    RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                        .frame(width: 132, height: 132)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.primary.opacity(0.06))
                        .frame(width: 110, height: 12)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .accessibilityHidden(true)
    }
}


struct ArtistSkeletonRow: View {

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Spacing.xs) {
            ForEach(0..<5, id: \.self) { _ in
                VStack(spacing: 0) {
                    Circle()
                        .fill(Color.primary.opacity(0.06))
                        .frame(width: 64, height: 64)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.primary.opacity(0.06))
                        .frame(width: 40, height: 10)
                        .padding(.top, 8)
                }
                .frame(width: 64)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .accessibilityHidden(true)
    }
}


struct FilterPill: View {

    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Tokens.Palette.paper : Color.secondary)
                .padding(.horizontal, Tokens.Spacing.s)
                .frame(minHeight: 32)
                .background(
                    Capsule().fill(isSelected ? Color.primary.opacity(0.9) : Tokens.Palette.paperElevated)
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
