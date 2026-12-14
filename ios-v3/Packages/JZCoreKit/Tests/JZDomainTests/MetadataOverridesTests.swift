import Foundation
import XCTest
@testable import JZCore
@testable import JZDomain

private func overrideTrack(title: String = "晴天", artists: [String] = ["周杰伦"],
                           album: String = "叶惠美", duration: TimeInterval = 240,
                           coverURL: String? = nil) -> DisplayedTrack {
    DisplayedTrack(id: TrackID(platform: "qq", raw: "song-1"),
                   title: title, artists: artists, album: album,
                   duration: duration, coverURL: coverURL, platform: .qq)
}

final class MetadataOverridesTests: XCTestCase {
    func testManualEditUpdatesTrackAndLocksChangedFields() {
        let track = overrideTrack()
        guard let result = MetadataOverrides.applyingManualEdit(
            to: track, meta: nil, title: "新歌名", artist: "周杰伦", album: "新专辑",
            coverChanged: false, lyricsChanged: false) else {
            return XCTFail("有效手填编辑不该被拒")
        }

        XCTAssertEqual(result.track.title, "新歌名")
        XCTAssertEqual(result.track.artists, ["周杰伦"])
        XCTAssertEqual(result.track.album, "新专辑")
        XCTAssertEqual(result.track.id, track.id)
        XCTAssertEqual(result.track.platform, track.platform)
        XCTAssertEqual(Set(result.meta.locked), Set([MetadataField.title.rawValue,
                                                     MetadataField.album.rawValue]))
    }

    func testManualEditRejectsEmptyTitle() {
        let track = overrideTrack()
        XCTAssertNil(MetadataOverrides.applyingManualEdit(
            to: track, meta: nil, title: "", artist: "周杰伦", album: "叶惠美",
            coverChanged: false, lyricsChanged: false))
        XCTAssertNil(MetadataOverrides.applyingManualEdit(
            to: track, meta: nil, title: "   ", artist: "周杰伦", album: "叶惠美",
            coverChanged: false, lyricsChanged: false))
    }

    func testManualEditKeepsExistingLocks() {
        let track = overrideTrack()
        let existing = TrackMeta(locked: [MetadataField.artist.rawValue])
        guard let result = MetadataOverrides.applyingManualEdit(
            to: track, meta: existing, title: "新歌名", artist: "周杰伦", album: "叶惠美",
            coverChanged: false, lyricsChanged: false) else {
            return XCTFail("有效手填编辑不该被拒")
        }

        XCTAssertEqual(Set(result.meta.locked), Set([MetadataField.artist.rawValue,
                                                     MetadataField.title.rawValue]))
    }

    func testManualEditDoesNotLockUnchangedFields() {
        let track = overrideTrack()
        guard let result = MetadataOverrides.applyingManualEdit(
            to: track, meta: nil, title: track.title, artist: "周杰伦", album: track.album,
            coverChanged: false, lyricsChanged: false) else {
            return XCTFail("有效手填编辑不该被拒")
        }

        XCTAssertTrue(result.meta.locked.isEmpty)
    }

    func testManualEditLocksCoverAndLyricsWhenChanged() {
        let track = overrideTrack()
        guard let result = MetadataOverrides.applyingManualEdit(
            to: track, meta: nil, title: track.title, artist: "周杰伦", album: track.album,
            coverChanged: true, lyricsChanged: true) else {
            return XCTFail("有效手填编辑不该被拒")
        }

        XCTAssertEqual(Set(result.meta.locked), Set([MetadataField.cover.rawValue,
                                                     MetadataField.lyrics.rawValue]))
    }

    func testManualEditSplitsArtistLine() {
        let track = overrideTrack()
        guard let result = MetadataOverrides.applyingManualEdit(
            to: track, meta: nil, title: track.title, artist: "歌手A/歌手B", album: track.album,
            coverChanged: false, lyricsChanged: false) else {
            return XCTFail("有效手填编辑不该被拒")
        }

        XCTAssertEqual(result.track.artists, ["歌手A", "歌手B"])
        XCTAssertEqual(result.track.artists.joined(separator: "/"), "歌手A/歌手B")
    }

    func testMergingDoesNotOverrideLockedTitle() {
        let track = overrideTrack()
        guard let edited = MetadataOverrides.applyingManualEdit(
            to: track, meta: nil, title: "手填歌名", artist: "周杰伦", album: track.album,
            coverChanged: false, lyricsChanged: false) else {
            return XCTFail("有效手填编辑不该被拒")
        }
        XCTAssertEqual(Set(edited.meta.locked), Set([MetadataField.title.rawValue]))

        let matched = overrideTrack(title: "自动歌名", artists: ["自动歌手"], album: "自动专辑")
        let merged = MetadataOverrides.merging(matched, into: edited.track, meta: edited.meta)

        XCTAssertEqual(merged.track.title, "手填歌名")
        XCTAssertEqual(merged.track.artists, ["自动歌手"])
        XCTAssertEqual(merged.track.album, "自动专辑")
        XCTAssertEqual(merged.meta.locked, edited.meta.locked)
    }

    func testUnlockingFieldAllowsAutoMatchToOverride() {
        let track = overrideTrack()
        guard let edited = MetadataOverrides.applyingManualEdit(
            to: track, meta: nil, title: track.title, artist: "手填歌手", album: track.album,
            coverChanged: false, lyricsChanged: false) else {
            return XCTFail("有效手填编辑不该被拒")
        }
        let matched = overrideTrack(title: "自动歌名", artists: ["自动歌手"], album: "自动专辑")

        let kept = MetadataOverrides.merging(matched, into: edited.track, meta: edited.meta)
        XCTAssertEqual(kept.track.artists, ["手填歌手"])
        XCTAssertEqual(kept.track.title, "自动歌名")

        let unlocked = MetadataOverrides.unlocking(.artist, in: kept.meta)
        XCTAssertTrue(unlocked.locked.isEmpty)

        let overwritten = MetadataOverrides.merging(matched, into: kept.track, meta: unlocked)
        XCTAssertEqual(overwritten.track.artists, ["自动歌手"])
    }

    func testUnlockingOneFieldKeepsOtherLocks() {
        let meta = TrackMeta(locked: [MetadataField.title.rawValue, MetadataField.artist.rawValue])
        let unlocked = MetadataOverrides.unlocking(.title, in: meta)

        XCTAssertEqual(unlocked.locked, [MetadataField.artist.rawValue])
        XCTAssertTrue(MetadataOverrides.unlocking(.title, in: nil).locked.isEmpty)
    }

    func testMergeIntoNilMetaFillsEveryUnlockedField() {
        let track = overrideTrack(title: "旧歌名", artists: ["旧歌手"], album: "旧专辑",
                                  duration: 200, coverURL: nil)
        let matched = overrideTrack(title: "新歌名", artists: ["新歌手"], album: "新专辑",
                                    duration: 240, coverURL: "https://x/new.jpg")

        let merged = MetadataOverrides.merging(matched, into: track, meta: nil)

        XCTAssertEqual(merged.track.title, "新歌名")
        XCTAssertEqual(merged.track.artists, ["新歌手"])
        XCTAssertEqual(merged.track.album, "新专辑")
        XCTAssertEqual(merged.track.duration, 240)
        XCTAssertEqual(merged.track.coverURL, "https://x/new.jpg")
        XCTAssertEqual(merged.track.id, track.id)
        XCTAssertEqual(merged.track.platform, track.platform)
        XCTAssertTrue(merged.meta.locked.isEmpty)
    }

    func testMergeKeepsRecordWhenMatchedFieldIsEmpty() {
        let track = overrideTrack(title: "晴天", artists: ["周杰伦"], album: "叶惠美",
                                  duration: 240, coverURL: nil)
        let matched = overrideTrack(title: "   ", artists: [], album: "",
                                    duration: 0, coverURL: nil)

        let merged = MetadataOverrides.merging(matched, into: track, meta: nil)

        XCTAssertEqual(merged.track.title, "晴天")
        XCTAssertEqual(merged.track.artists, ["周杰伦"])
        XCTAssertEqual(merged.track.album, "叶惠美")
        XCTAssertEqual(merged.track.duration, 240)
        XCTAssertNil(merged.track.coverURL)
    }

    func testMergeKeepsLockedCover() {
        let track = overrideTrack(coverURL: "https://x/old.jpg")
        let matched = overrideTrack(coverURL: "https://x/new.jpg")
        let meta = TrackMeta(locked: [MetadataField.cover.rawValue])

        let merged = MetadataOverrides.merging(matched, into: track, meta: meta)

        XCTAssertEqual(merged.track.coverURL, "https://x/old.jpg")
        XCTAssertEqual(merged.meta.locked, meta.locked)
    }
}
