import Foundation
import JZCore

public enum QQSearchParser {
    public static func parse(_ data: Data) -> Result<[SearchCandidate], AppFailure> {
        switch SearchJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            if let code = root["code"] as? Int, code != 0 { return .failure(.platformUnavailable(.qq)) }
            guard let list = SearchJSON.nested(root, ["data", "song", "list"]) as? [[String: Any]] else {
                return .failure(.decodeFailed)
            }
            var out: [SearchCandidate] = []
            for item in list {
                guard let title = item["songname"] as? String, !title.isEmpty,
                      let mid = item["songmid"] as? String, !mid.isEmpty else { continue }
                let artists = ArtistText.sanitizedArray(
                    (item["singer"] as? [[String: Any]] ?? [])
                        .compactMap { $0["name"] as? String })
                let albumMid = item["albummid"] as? String ?? ""
                let cover = albumMid.isEmpty
                    ? nil
                    : "https://y.gtimg.cn/music/photo_new/T002R300x300M000" + albumMid + ".jpg"
                out.append(SearchCandidate(
                    platform: .qq,
                    platformID: mid,
                    title: SearchText.decodeEntities(title),
                    artists: artists,
                    album: SearchText.decodeEntities(item["albumname"] as? String ?? ""),
                    duration: TimeInterval(item["interval"] as? Int ?? 0),
                    coverURL: cover,
                    platformRank: out.count,
                    platformScore: nil))
            }
            return out.isEmpty ? .failure(.decodeFailed) : .success(out)
        }
    }
}
