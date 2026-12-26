import Foundation
import JZCore

public enum NeteaseSearchParser {
    public static func parse(_ data: Data) -> Result<[SearchCandidate], AppFailure> {
        switch SearchJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            if let code = root["code"] as? Int, code != 200 { return .failure(.platformUnavailable(.netease)) }
            guard let list = SearchJSON.nested(root, ["result", "songs"]) as? [[String: Any]] else {
                return .failure(.decodeFailed)
            }
            var out: [SearchCandidate] = []
            for item in list {
                guard let identifier = item["id"] as? Int, identifier > 0,
                      let title = item["name"] as? String, !title.isEmpty else { continue }
                let artists = ArtistText.sanitizedArray(
                    (item["artists"] as? [[String: Any]] ?? [])
                        .compactMap { $0["name"] as? String })
                let album = (item["album"] as? [String: Any])?["name"] as? String ?? ""
                let milliseconds = item["duration"] as? Int ?? 0
                out.append(SearchCandidate(
                    platform: .netease,
                    platformID: String(identifier),
                    title: SearchText.decodeEntities(title),
                    artists: artists,
                    album: SearchText.decodeEntities(album),
                    duration: TimeInterval(milliseconds) / 1000,
                    coverURL: nil,
                    platformRank: out.count,
                    platformScore: nil))
            }
            return out.isEmpty ? .failure(.decodeFailed) : .success(out)
        }
    }
}
