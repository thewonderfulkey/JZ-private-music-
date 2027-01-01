import Foundation
import JZCore

/// T120：播放页多歌手弹层的头像兜底服务（老板 2027-01-02 截图 IMG_5492；旧版
/// `NowPlayingView.resolveArtist` → `KuwoArtist.fetchArtistSongCover` → `ArtistSearchRules.songCover` 口径）：
/// - 未收录/无头像的歌手：按歌手名走唯一搜索入口（`SearchServing`，不写搜索历史），
///   在搜到的歌里**只认确实挂了他名字的记录**；
/// - 先取只有他一人的 solo 记录那张专辑封面，其次他参与的合唱记录；
/// - 一条都不挂他 / 搜索失败 → nil（界面退当前播放歌曲封面，别贴别人的脸）。
///
/// 视图（Player 区域）不得直接依赖 `SearchServing`（G25 心动第二源闸），只依赖本端口。
public protocol ArtistCoverServing: Sendable {
    /// 按歌手名找挂名歌曲的专辑封面；不可用/没有挂名记录返回 nil。
    func coverURL(artistName: String) async -> String?
}

/// 唯一实现：搜索走 `SearchServing`（`recordHistory=false` 不污染用户搜索历史），封面挑选走
/// `ArtistSearchRules.songCover(from:artistName:)`。
public struct ArtistCoverLookup: ArtistCoverServing {
    private let search: any SearchServing

    public init(search: any SearchServing) {
        self.search = search
    }

    public func coverURL(artistName: String) async -> String? {
        let keyword = artistName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return nil }
        let outcome = await search.search(SearchRequest(text: keyword, scope: .all, page: 1,
                                                        recordHistory: false))
        let tracks = outcome.songs.map { song -> DisplayedTrack in
            guard CoverMatch.acceptableRemoteURL(song.coverURL) == nil,
                  let display = outcome.displayCoverURLs[song.id],
                  CoverMatch.acceptableRemoteURL(display) != nil else { return song }
            return DisplayedTrack(id: song.id, title: song.title, artists: song.artists,
                                  album: song.album, duration: song.duration,
                                  coverURL: display, platform: song.platform)
        }
        return ArtistSearchRules.songCover(from: tracks, artistName: keyword)
    }
}

extension ArtistSearchRules {
    /// 在歌曲搜索结果里挑该歌手的专辑封面（只认挂名记录；solo 优先于合唱）。
    public static func songCover(from tracks: [DisplayedTrack], artistName: String) -> String? {
        let target = fold(artistName)
        guard !target.isEmpty else { return nil }
        var fallback: String?
        for track in tracks {
            let names = uniqueNames(track.artists)
            guard names.contains(where: { fold($0) == target }) else { continue }
            guard let pic = CoverMatch.acceptableRemoteURL(track.coverURL) else { continue }
            if names.count == 1 { return pic }
            if fallback == nil { fallback = pic }
        }
        return fallback
    }
}
