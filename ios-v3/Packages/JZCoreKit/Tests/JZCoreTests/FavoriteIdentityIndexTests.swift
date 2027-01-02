import XCTest
@testable import JZCore

/// T126（M8-26）：收藏「心形」身份查询索引——列表热路径先歌名核心分桶、命中才做完整身份比较；
/// 判定仍只委托唯一 `IdentityEngine.sameRecordingExactTitle`（T124 两类身份不另起一套规则）。
final class FavoriteIdentityIndexTests: XCTestCase {
    private func track(_ raw: String,
                       _ title: String,
                       _ artists: [String],
                       album: String,
                       duration: TimeInterval = 245,
                       platform: MusicPlatform = .qq) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: raw), title: title,
                       artists: artists, album: album, duration: duration,
                       coverURL: nil, platform: platform)
    }

    private var studio: RecordingRef {
        RecordingRef(title: "LilaS", artists: ["SawanoHiroyuki[nZk]", "Honoka Takahashi"],
                     album: "LilaS", duration: 246.3)
    }

    /// 收藏里是网易写法（Honoka Takahashi），列表行是 QQ 写法（たかはしほのか）→ 同一首，心形必须亮。
    func testMatchesSameRecordingAcrossArtistAliases() {
        let index = FavoriteIdentityIndex(refs: [studio])
        let qqRow = track("1", "LilaS", ["SawanoHiroyuki[nZk]", "たかはしほのか"], album: "LilaS", duration: 245)
        XCTAssertTrue(index.matches(qqRow), "同名同录音的跨语言歌手别名必须命中收藏")
    }

    /// 同名同歌手但现场专辑版本不同 → 不是同一首（T124 第二类），心形不能亮。
    func testRejectsLiveAlbumVersionOfSameTitle() {
        let index = FavoriteIdentityIndex(refs: [studio])
        let liveRow = track("2", "LilaS", ["SawanoHiroyuki[nZk]", "たかはしほのか"],
                            album: "SawanoHiroyuki Billboard Live 2023", duration: 246)
        XCTAssertFalse(index.matches(liveRow), "现场版不能命中录音室版的收藏")
    }

    /// 同名但不同歌手 → 不命中（共享企划名不等于同一演唱者）。
    func testRejectsDifferentSingerSameTitle() {
        let index = FavoriteIdentityIndex(refs: [studio])
        let other = track("3", "LilaS", ["SawanoHiroyuki[nZk]", "瑞葵(mizuki)"], album: "LilaS", duration: 246)
        XCTAssertFalse(index.matches(other), "同名不同歌手不能被当成同一首")
    }

    /// 同名核心一致但括号里是伴奏版本 → 版本类不同，不命中。
    func testRejectsInstrumentalVersion() {
        let index = FavoriteIdentityIndex(refs: [studio])
        let inst = track("4", "LilaS (Instrumental)", ["SawanoHiroyuki[nZk]", "Honoka Takahashi"],
                         album: "LilaS", duration: 246.3)
        XCTAssertFalse(index.matches(inst))
    }

    /// 没有收藏时任何行都不命中。
    func testEmptyIndexMatchesNothing() {
        let index = FavoriteIdentityIndex()
        XCTAssertTrue(index.isEmpty)
        XCTAssertFalse(index.matches(track("5", "晴天", ["周杰伦"], album: "叶惠美", duration: 269)))
    }

    /// 记忆按 TrackID + 元数据指纹：同一 TrackID 的歌名被改写（元数据编辑）后必须重新判定，
    /// 不能把旧结果当成新曲目的心形状态（结果永远等于身份引擎现算）。
    func testMemoInvalidatesWhenTrackMetadataChanges() {
        let index = FavoriteIdentityIndex(refs: [studio])
        let before = track("6", "LilaS", ["SawanoHiroyuki[nZk]", "Honoka Takahashi"], album: "LilaS", duration: 246.3)
        XCTAssertTrue(index.matches(before))
        let edited = track("6", "晴天", ["周杰伦"], album: "叶惠美", duration: 269)
        XCTAssertFalse(index.matches(edited), "同一 TrackID 改写元数据后不能沿用旧记忆")
        XCTAssertTrue(index.matches(before), "改回原元数据仍按身份引擎判定为同一首")
    }

    /// 索引判定与身份引擎逐条一致（不产生第二套判定规则）。
    func testMatchesAgreesWithIdentityEngine() {
        let refs = [
            studio,
            RecordingRef(title: "晴天", artists: ["周杰伦"], album: "叶惠美", duration: 269),
        ]
        let index = FavoriteIdentityIndex(refs: refs)
        let samples = [
            track("a", "LilaS", ["SawanoHiroyuki[nZk]", "たかはしほのか"], album: "LilaS", duration: 245),
            track("b", "LilaS", ["SawanoHiroyuki[nZk]", "たかはしほのか"],
                  album: "SawanoHiroyuki Billboard Live 2023", duration: 246),
            track("c", "晴天", ["周杰伦"], album: "叶惠美", duration: 269),
            track("d", "晴天", ["周杰伦"], album: "叶惠美 (Live)", duration: 300),
            track("e", "LilaS", ["SawanoHiroyuki[nZk]", "瑞葵(mizuki)"], album: "LilaS", duration: 246),
        ]
        for sample in samples {
            let expected = refs.contains { IdentityEngine.sameRecordingExactTitle($0, sample.recordingRef) }
            XCTAssertEqual(index.matches(sample), expected, "索引结果必须等于身份引擎现算：\(sample.title)")
        }
    }
}
