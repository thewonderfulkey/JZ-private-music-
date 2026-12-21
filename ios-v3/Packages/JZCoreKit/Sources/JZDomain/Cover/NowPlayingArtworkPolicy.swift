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
        // 用 URL 相等比较：`PlaybackEngine` 用 `URL(string: coverURL)` 生成 item.artworkURL，
        // 本地导入旁车路径含空格/中文时会被百分号编码（如 `Download/Cover/歌手 - 歌名.jpg`），
        // 与原始 coverURL 字符串不等；两边都经 `URL(string:)` 归一后比较才不会误拒本地封面。
        // nil==nil（无封面曲）也算匹配；非 nil 必须同 URL。
        let expectedArtwork = current.coverURL.flatMap { URL(string: $0) }
        guard item.title == current.title,
              item.artist == current.artistLine,
              item.album == current.album,
              item.artworkURL == expectedArtwork else {
            return nil
        }
        return current
    }
}
