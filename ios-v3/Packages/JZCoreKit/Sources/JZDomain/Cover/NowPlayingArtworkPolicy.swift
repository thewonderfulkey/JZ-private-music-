import Foundation
import JZCore

/// 锁屏/控制中心封面的身份闸（M8-6 真机回访修）：`NowPlayingCenter` 的 artwork provider 收到的是
/// 系统当前 Now Playing 项（音乐或助眠）；只有**确实是当前音乐曲**的项才允许用 `playback.currentItem`
/// 的封面去解析。助眠模式写入 `title="助眠模式"`、`artworkURL=nil`，此时音乐只是被暂停、`currentItem`
/// 仍保留；若 provider 忽略传入 `item` 就会把暂停那首歌的封面贴到助眠锁屏上（串图）。
///
/// 口径：title/artist/album/artworkURL 四元组全部与当前音乐项一致才命中；任一不一致（含助眠项）→ nil，
/// 锁屏只显示标题、不加载任何音乐封面。纯函数、可单测；provider 只是调用它。
public enum NowPlayingArtworkPolicy {
    public static func musicTrack(for item: NowPlayingItem,
                                  current: DisplayedTrack?) -> DisplayedTrack? {
        guard let current else { return nil }
        let expectedArtwork = current.coverURL
        let itemArtwork = item.artworkURL?.absoluteString
        guard item.title == current.title,
              item.artist == current.artistLine,
              item.album == current.album,
              itemArtwork == expectedArtwork else {
            return nil
        }
        return current
    }
}
