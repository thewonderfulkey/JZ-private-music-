import XCTest
import Foundation
import JZCore
@testable import JZDomain

/// 锁屏封面身份闸（M8-6 真机回访）：助眠项不得借用暂停中的音乐封面。
final class NowPlayingArtworkPolicyTests: XCTestCase {
    private let music = DisplayedTrack(
        id: TrackID(platform: MusicPlatform.kuwo.rawValue, raw: "1"),
        title: "晴天", artists: ["周杰伦"], album: "叶惠美", duration: 269,
        coverURL: "https://y.gtimg.cn/music/photo_new/T002R300x300M000good.jpg",
        platform: .kuwo)

    private func musicItem() -> NowPlayingItem {
        NowPlayingItem(title: music.title, artist: music.artistLine, album: music.album,
                       duration: 269, position: 0, isPlaying: false,
                       artworkURL: URL(string: music.coverURL!))
    }

    func testMusicItemMatchesCurrentTrack() {
        XCTAssertEqual(NowPlayingArtworkPolicy.musicTrack(for: musicItem(), current: music), music)
    }

    func testSleepItemNeverBorrowsPausedMusicCover() {
        // 助眠写入 title="助眠模式"、artworkURL=nil；即使音乐只是暂停、currentItem 仍在，也不得串封面。
        let sleep = NowPlayingItem(title: "助眠模式", artist: "JZ 音乐", album: "助眠模式",
                                   duration: 0, position: 0, isPlaying: true, artworkURL: nil)
        XCTAssertNil(NowPlayingArtworkPolicy.musicTrack(for: sleep, current: music))
    }

    func testLocalSidecarWithSpacesAndCJKMatchesAfterURLNormalization() {
        // 本地导入内嵌封面：PlaybackEngine 用 URL(string: coverURL) 生成 item.artworkURL（会百分号编码），
        // 原始 coverURL 含空格/中文；必须 URL 归一后比较，不能原串比（否则本地封面锁屏会掉）。
        for raw in ["Download/Cover/歌手 - 歌名.jpg",
                    "file:///var/mobile/Containers/Data/Application/ABC/Documents/Download/Cover/歌手 - 歌名.jpg"] {
            let track = DisplayedTrack(
                id: TrackID(platform: MusicPlatform.local.rawValue, raw: raw),
                title: "本地歌", artists: ["本地歌手"], album: "本地专辑", duration: 200,
                coverURL: raw, platform: .local)
            let item = NowPlayingItem(title: track.title, artist: track.artistLine, album: track.album,
                                      duration: 200, position: 0, isPlaying: true,
                                      artworkURL: URL(string: raw))
            XCTAssertEqual(NowPlayingArtworkPolicy.musicTrack(for: item, current: track), track,
                           "本地旁车封面（空格/CJK/文件 URL）应命中：\(raw)")
        }
    }

    func testMismatchedArtworkOrMetadataIsRejected() {
        var wrongArtwork = musicItem()
        wrongArtwork = NowPlayingItem(title: wrongArtwork.title, artist: wrongArtwork.artist,
                                      album: wrongArtwork.album, duration: wrongArtwork.duration,
                                      position: 0, isPlaying: false,
                                      artworkURL: URL(string: "https://example.com/other.jpg"))
        XCTAssertNil(NowPlayingArtworkPolicy.musicTrack(for: wrongArtwork, current: music),
                     "封面身份不一致不得用当前音乐封面")
        var wrongArtist = musicItem()
        wrongArtist = NowPlayingItem(title: wrongArtist.title, artist: "别的歌手",
                                     album: wrongArtist.album, duration: wrongArtist.duration,
                                     position: 0, isPlaying: false,
                                     artworkURL: wrongArtist.artworkURL)
        XCTAssertNil(NowPlayingArtworkPolicy.musicTrack(for: wrongArtist, current: music))
        XCTAssertNil(NowPlayingArtworkPolicy.musicTrack(for: musicItem(), current: nil))
    }
}
