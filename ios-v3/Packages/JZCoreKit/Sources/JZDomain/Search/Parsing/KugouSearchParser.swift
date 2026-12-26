import Foundation
import JZCore

public enum KugouSearchParser {
    public static func parse(_ data: Data) -> Result<[SearchCandidate], AppFailure> {
        switch SearchJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            if let status = root["status"] as? Int, status != 1 {
                return .failure(.platformUnavailable(.kugou))
            }
            guard let list = SearchJSON.nested(root, ["data", "info"]) as? [[String: Any]] else {
                return .failure(.decodeFailed)
            }
            var out: [SearchCandidate] = []
            for item in list {
                guard let title = item["songname"] as? String, !title.isEmpty,
                      let hash = item["hash"] as? String, !hash.isEmpty else { continue }
                let artists = ArtistText.split(rawJoined: item["singername"] as? String ?? "")
                let cover = coverURL(from: item["trans_param"] as? [String: Any])
                out.append(SearchCandidate(
                    platform: .kugou,
                    platformID: hash,
                    title: SearchText.decodeEntities(title),
                    artists: artists,
                    album: SearchText.decodeEntities(item["album_name"] as? String ?? ""),
                    duration: TimeInterval(item["duration"] as? Int ?? 0),
                    coverURL: cover,
                    platformRank: out.count,
                    platformScore: nil))
            }
            return out.isEmpty ? .failure(.decodeFailed) : .success(out)
        }
    }

    private static func coverURL(from trans: [String: Any]?) -> String? {
        guard let union = trans?["union_cover"] as? String, !union.isEmpty else { return nil }
        let sized = union.replacingOccurrences(of: "{size}", with: "500")
        let insecurePrefix = "http:" + "//"
        if sized.hasPrefix(insecurePrefix) {
            return "https:" + "//" + sized.dropFirst(insecurePrefix.count)
        }
        return sized
    }
}
