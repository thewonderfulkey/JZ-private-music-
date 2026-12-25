#if DEBUG
import Foundation
import JZCore
import JZDomain

/// M8-10 发现页演示夹具（拆分自 `DemoDiscover.swift`，保持该文件 ≤600 行 G06）：
/// 歌手搜索（歌手大全模糊搜索 / 播放页歌手点击）与 `周杰伦` 演示歌手；只在 `JZ_DEMO=1` 使用。
extension DemoDiscoverSource {
    func artistSearch(keyword: String, limit: Int) async -> Result<[ArtistSummary], AppFailure> {
        let call = "artistSearch:\(keyword):\(limit)"
        if let failure = await gate(section: "artists", call: call) {
            return .failure(failure)
        }
        return .success(DemoDiscoverFixtures.artistSearch(keyword: keyword, limit: limit))
    }
}

extension DemoDiscoverFixtures {
    /// `周杰伦`（别名 Jay Chou）：用于歌手搜索、播放页歌手弹层与模糊搜索演示。
    static let featuredArtist = ArtistSummary(id: "demo-artist-jay",
                                              name: "周杰伦",
                                              alias: "Jay Chou",
                                              avatarURL: nil,
                                              fans: 100_000,
                                              songCount: 3,
                                              albumCount: 1)

    static func artistSearch(keyword: String, limit: Int) -> [ArtistSummary] {
        var pool = [featuredArtist]
        pool.append(contentsOf: artistPage(category: DiscoverArtistDirectory.allCategoryID,
                                           prefix: "", page: 1).items)
        pool.append(contentsOf: artistPage(category: DiscoverArtistDirectory.allCategoryID,
                                           prefix: "", page: 2).items)
        return DiscoverArtistSearchRank.rank(pool, query: keyword, limit: limit)
    }

    static func featuredArtistName(forID artistID: String) -> String? {
        artistID == featuredArtist.id ? featuredArtist.name : nil
    }

    static func featuredArtistSongs(artistID: String, page: Int) -> ArtistSongPage? {
        guard artistID == featuredArtist.id else { return nil }
        let names = ["晴天", "稻香", "七里香"]
        guard page <= 1 else { return ArtistSongPage(total: names.count, items: []) }
        let items = names.enumerated().map { index, name in
            makeTrack(platform: .kuwo,
                      id: "demo-artist-jay-\(index + 1)",
                      title: name,
                      artists: [featuredArtist.name],
                      album: "Demo 专辑 \(index + 1)",
                      duration: trackLength,
                      coverURL: nil)
        }
        return ArtistSongPage(total: names.count, items: items)
    }
}
#endif
