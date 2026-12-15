import Foundation
import JZCore

/// 网易首页 Banner 解析（S2）：只取 `data.blocks[]` 中 `blockCode == "HOMEPAGE_BANNER"` 的 `extInfo.banners[]`。
///
/// 口径（`work/m6-s2-netease-banner.md` §1.5；旧 `NeteaseDiscover.parseBanners` L144-160）：
/// - **只产出可用项**（无死入口）：`pic` 经 `ImagePolicy.upgradedURLString` 合法非空、`targetType == 1000`、
///   `targetId` 正向数字（Int/数字字符串；`"0"`/负数/非数字排除）；
/// - 标题：`typeTitle` 清洗后非空优先，否则 `mainTitle`；都缺 → `""`（展示层 `BannerRules.caption` 清洗，无障碍回退「推荐歌单」）；
/// - 无可用项 → `.unknown("netease-banner-empty")`（仓库仍会过一次 `BannerRules.usable`，幂等；空/失败 → 隐藏、不写缓存）；
/// - `code` 若存在必须 200，缺失接受；`data`/`blocks` 缺失或非数组 → 空失败。
public enum BannerParser {
    public static func parse(_ data: Data) -> Result<[BannerItem], AppFailure> {
        switch DiscoverJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            if let failure = DiscoverParse.optionalCodeFailure(root, label: "netease-banner") {
                return .failure(failure)
            }
            guard let payload = root["data"] as? [String: Any],
                  let blocks = NeteaseDiscoverParser.dictArray(payload["blocks"]) else {
                return .failure(.unknown("netease-banner-empty"))
            }
            var items: [BannerItem] = []
            for block in blocks where (block["blockCode"] as? String) == "HOMEPAGE_BANNER" {
                guard let ext = block["extInfo"] as? [String: Any],
                      let banners = NeteaseDiscoverParser.dictArray(ext["banners"]) else { continue }
                for raw in banners {
                    guard let imageURL = ImagePolicy.upgradedURLString(DiscoverJSON.text(raw["pic"])),
                          !imageURL.isEmpty else { continue }
                    guard let targetType = DiscoverJSON.number(raw["targetType"]),
                          targetType == 1000 else { continue }
                    guard let playlistID = NeteaseDiscoverParser.positiveID(raw["targetId"]) else { continue }
                    let title = DiscoverText.firstNonEmpty([
                        DiscoverJSON.text(raw["typeTitle"]),
                        DiscoverJSON.text(raw["mainTitle"]),
                    ]) ?? ""
                    items.append(BannerItem(imageURL: imageURL, title: title, playlistID: playlistID))
                }
            }
            guard !items.isEmpty else { return .failure(.unknown("netease-banner-empty")) }
            return .success(items)
        }
    }
}
