# KB-0031 · 搜索行缺封面：酷我搜索解析丢弃专辑封面字段 + 兜底预算耗尽；修法=解析字段 + 同结果集跨源回填

- **类型**：bug
- **领域**：搜索 / 封面 / 解析 / 一套引擎
- **关键词**：没有封面, 缺封面, 空白封面, 搜索封面, 酷我封面, web_albumpic_short, albumcover, img2.kuwo.cn, 封面兜底, CoverResolver, CoverPolicy, 预算, 20 次/分, 60 次/启动, SearchCoverBackfill, displayCoverURLs, MVPIC, wmvpic, web_artistpic_short
- **状态**：active
- **首次发现**：2026-12-27
- **关联**：`JZDomain/Search/Parsing/KuwoSearchParser.swift`、`JZDomain/Search/SearchCoverBackfill.swift`、`JZCore/Policies/CoverPolicies.swift`、`JZMusicUI/.../Search/{SearchModel,SearchScreen,SearchResultRow}.swift`、G36 R15/T42、KB-0008

## 现象

- 老板 2026-12-27 11:07 反馈：搜索页「数据已经清洗过了，为什么还是有些没有封面」；录屏（搜索「镇魂街」）里缺封面的行基本都是**酷我**行，QQ/网易/酷狗多数有封面。

## 取证

- `KuwoSearchParser.parse`（修复前）固定 `coverURL: nil`。
- 真实夹具 `ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/Fixtures/Search/kuwo_search.json`：20 条中 `web_albumpic_short` 9 条非空（形如 `120/s4s57/5/3594322917.jpg`），`MVPIC` 1 条，`web_artistpic_short` 19 条。
- 单次只读 HEAD：`https://img2.kuwo.cn/star/albumcover/120/s4s57/5/3594322917.jpg` → 200 image/jpeg 8,476 B（确认基址与相对路径规则）。
- 旧结论（CHANGELOG v2.4.120）：酷我 `wmvpic` 全是 324×182 影视截图/字幕卡，不能当封面；`web_artistpic_short` 是歌手头像。
- `CoverPolicy`（修复前）：每首最多 2 腿、20 次/分、60 次/启动；`TrackArtwork` 在 `coverURL` 为空时逐行调 `CoverResolver`。一次搜索四平台各 20 条，长列表里酷我缺图行会排队耗尽预算。

## 根因

- 酷我搜索响应里**本来有专辑封面字段**，解析器直接丢弃 `web_albumpic_short`，导致这些行只能走全局封面兜底（每个外部查询都耗预算）。
- 兜底引擎的全局预算是为“滚动/循环风暴”设的，不适合给整页搜索结果逐行补图；行越多、越往下越没封面。

## 有效解法

1. **解析**：`KuwoSearchParser.albumCoverURL(web_albumpic_short)` → `albumCoverBase = "https://img2.kuwo.cn/star/albumcover/"` + 原样相对路径（不再额外加尺寸段）；空/非法 → nil。**不用** `MVPIC`（横图/影视截图）、`web_artistpic_short`（歌手头像）。
2. **同结果集跨源回填**（零额外请求）：`SearchCoverBackfill.covers(songs:alternates:)`，候选池 = 本次搜索保留行 + alternates；只给自身没有可用远程封面的行补；只取 `platform != song.platform` 的候选；判定复用唯一身份闸 `CoverMatch.pickFirstCoverURL`（URL 形状/版本/歌手/标题证据/4s 时长；拒 similar/albumDuration）。产出 `displayCoverURLs: [TrackID: String]`（展示映射），**不改 `DisplayedTrack`**、不写收藏/最近/下载记录。
3. **UI 接线**：`SearchMerge`/`SearchOutcome.displayCoverURLs` → `SearchModel.displayCovers`（apply/loadMore/clear 同步）→ `SearchScreen` → `SearchResultRow(artworkURL:)` → `SongRow(artworkURL:)` → `TrackArtwork(fallbackURL:)`。
4. 本轮不调大变兜底预算：先靠 1+2 把缺口降下来；如仍缺再按“唯一缺口 × 实测腿数”评估（别忘了 `CoverResolver` 预算耗尽却写瞬态失败会把“没查”锁 5 分钟）。

## 防再犯

- 单测：`SearchParsingTests.testKuwoParsesAlbumCoverFromWebAlbumpicShort`（9/20、基址、第 9 条精确 URL、无 wmvpic/starheads、空→nil）；`SearchCoverBackfillTests`（跨源可补、同源不补、Live/歌手错/时长差拒绝、已有封面不覆盖、不改原 track、alternates 入池）。
- G36 R15/T42 锚点（`web_albumpic_short`、`albumCoverBase`、`CoverMatch.pickFirstCoverURL`、`$0.platform != song.platform`、`displayCoverURLs`、`model.displayCovers[row.id]`、`artworkURL: artworkURL`）+ 红例（重新丢弃封面字段、改用 MVPIC、搜索页不传展示封面、回填不过身份闸）。
- 检索提示：「搜索结果缺封面/酷我行没图/封面兜底不够用/清洗后仍缺」→ 先看这张卡；新来源先查响应里有没有封面字段，别只怪兜底预算。
