import Foundation
import JZCore

/// 手填编辑 / 锁定 / 自动匹配合并的唯一规则（FR-LIB-003）。
///
/// 锁定字段名用 `MetadataField.rawValue`，存在既有 `TrackMeta.locked`；
/// 不新建模型，也不在调用点各写一份「谁覆盖谁」。
public enum MetadataOverrides {
    /// 手填编辑：更新展示字段，把这次改过的字段并入 `meta.locked`。
    ///
    /// 歌名必填：空标题直接拒绝。只锁「改过」的字段（值没变的字段继续跟自动匹配）。
    public static func applyingManualEdit(to track: DisplayedTrack, meta: TrackMeta?,
                                          title: String, artist: String, album: String,
                                          coverChanged: Bool, lyricsChanged: Bool)
        -> (track: DisplayedTrack, meta: TrackMeta)? {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return nil }
        let trimmedArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAlbum = album.trimmingCharacters(in: .whitespacesAndNewlines)
        let currentArtistLine = LocalArtistLine.joined(track.artists)

        var updated = meta ?? TrackMeta()
        var locked = updated.locked
        func lock(_ field: MetadataField) {
            guard !locked.contains(field.rawValue) else { return }
            locked.append(field.rawValue)
        }
        if trimmedTitle != track.title { lock(.title) }
        if trimmedArtist != currentArtistLine { lock(.artist) }
        if trimmedAlbum != track.album { lock(.album) }
        if coverChanged { lock(.cover) }
        if lyricsChanged { lock(.lyrics) }
        updated.locked = locked

        let edited = DisplayedTrack(id: track.id,
                                    title: trimmedTitle,
                                    artists: LocalArtistLine.split(trimmedArtist),
                                    album: trimmedAlbum,
                                    duration: track.duration,
                                    coverURL: track.coverURL,
                                    platform: track.platform)
        return (edited, updated)
    }

    /// 自动匹配结果合并：`locked` 里的字段不许被覆盖，未锁字段用匹配到的值。
    ///
    /// 匹配结果里空着的字段不覆盖记录侧（自动匹配没找到这项时，列表不倒退）。
    /// 记录身份（`id` / `platform`）永远保持原值。
    public static func merging(_ matched: DisplayedTrack, into track: DisplayedTrack,
                               meta: TrackMeta?) -> (track: DisplayedTrack, meta: TrackMeta) {
        let locked = Set(meta?.locked ?? [])
        func isLocked(_ field: MetadataField) -> Bool { locked.contains(field.rawValue) }

        let title = (!isLocked(.title) && hasValue(matched.title)) ? matched.title : track.title
        let artistLine = LocalArtistLine.joined(matched.artists)
        let artists = (!isLocked(.artist) && hasValue(artistLine)) ? matched.artists : track.artists
        let album = (!isLocked(.album) && hasValue(matched.album)) ? matched.album : track.album
        let coverURL = (!isLocked(.cover) && matched.coverURL != nil) ? matched.coverURL : track.coverURL
        let duration = (!isLocked(.duration) && matched.duration > 0) ? matched.duration : track.duration

        let merged = DisplayedTrack(id: track.id,
                                    title: title,
                                    artists: artists,
                                    album: album,
                                    duration: duration,
                                    coverURL: coverURL,
                                    platform: track.platform)
        return (merged, meta ?? TrackMeta())
    }

    /// 解锁单字段（用户点「恢复自动」）；其它锁定字段保持不变。
    public static func unlocking(_ field: MetadataField, in meta: TrackMeta?) -> TrackMeta {
        var updated = meta ?? TrackMeta()
        updated.locked = updated.locked.filter { $0 != field.rawValue }
        return updated
    }

    private static func hasValue(_ text: String) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
