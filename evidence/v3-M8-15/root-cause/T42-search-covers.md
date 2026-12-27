# T42 根因：搜索行缺封面——酷我搜索解析丢弃专辑封面字段 + 兜底预算耗尽

- 来源：老板 2026-12-27 11:07 反馈「搜索数据已经清洗过了，为什么还是有些没有封面」；发布群录屏 12-27 10:54 搜索「镇魂街」段（约 2:20–3:27）。
- 录屏帧（`.tmp-m815/frames/`，`f135/f139/f143/f147` 等）：缺封面的行基本都是**酷我**行（例：「魂-《镇魂街 第四季》…」「也许再见 (男声版)」「【镇魂街-主题曲】守护」「相依-《镇魂街 第四…》」「圆圈-《镇魂街 第四…》」「等待 (镇魂街 OP)」…），QQ / 网易 / 酷狗行多数有封面；部分酷我行有封面（兜底成功），说明是“部分行没图”。

## 取证

1. **解析器把封面字段丢了**：`ios-v3/Packages/JZCoreKit/Sources/JZDomain/Search/Parsing/KuwoSearchParser.swift`（修复前）
   `coverURL: nil` 写死。
2. **真实夹具里有封面字段**：`ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/Fixtures/Search/kuwo_search.json`
   20 条里 `web_albumpic_short` 9 条非空（形如 `120/s4s57/5/3594322917.jpg`）；`MVPIC` 1 条（wmvpic 横图/影视截图，禁用）；
   `web_artistpic_short` 19 条（歌手头像，不能当封面）。
3. **基址只读验证**（单次 HEAD，2026-12-27）：
   `https://img2.kuwo.cn/star/albumcover/120/s4s57/5/3594322917.jpg` → **200 image/jpeg 8,476 B**；
   与 `docs/api/笒音2.0.1-API逆向对照.md` 的专辑图形态 `img2.kuwo.cn/star/albumcover/{path}` 一致。
4. **兜底预算**：`CoverPolicy` 每首最多 2 腿、20 次/分、60 次/启动；`TrackArtwork` 在没有 coverURL 时逐行调 `CoverResolver`。
   一次搜索四平台各 20 条（80 行），酷我缺图行只能靠外部搜索补（每首 1–2 次），长列表会耗尽每分钟/每启动预算 → 后面的行留在占位。

## 根因

- 酷我搜索响应本有专辑封面字段 `web_albumpic_short`，解析器直接丢弃 → 这些行全部退化为“靠封面兜底引擎”；
- 兜底引擎预算是为滚动风暴设的少量补图，不是给整页搜索结果逐行补图 → 行越多、越靠后越没封面。
- （不是“数据清洗把封面去掉了”；是解析时没把这个字段拿起来，也没有利用同一次搜索结果里其它平台同曲已有的封面。）

## 有效解法（T42，已落码，提交 3841c608）

1. **解析**：`KuwoSearchParser.albumCoverURL(web_albumpic_short)`：
   `albumCoverBase = "https://img2.kuwo.cn/star/albumcover/"` + 原样相对路径（去首尾 `/`）；空/非法 → nil；
   **不用** `MVPIC`（wmvpic）、`web_artistpic_short`（头像）。
2. **同结果集跨源回填（零额外请求）**：`SearchCoverBackfill.covers(songs:alternates:)`——候选池 = 本次保留行 + alternates；
   只补自身无可用远程封面的行；只取 `platform != song.platform` 的候选；身份/版本/歌手/时长闸复用唯一
   `CoverMatch.pickFirstCoverURL`；产出 `displayCoverURLs` 展示映射，不改 `DisplayedTrack`、不写记录。
3. **唯一落点 + UI 接线**：`SearchMerge`/`SearchOutcome.displayCoverURLs` → `SearchModel.displayCovers`（apply/loadMore/clear）→
   `SearchScreen` → `SearchResultRow(artworkURL:)` → `SongRow(artworkURL:)` → `TrackArtwork(fallbackURL:)`。
4. 不动 `CoverPolicy` 预算（先靠 1+2 收口缺口；预算问题另评估）。
5. 闸/测试：G36 R15/T42 锚点 + 红例；`SearchParsingTests.testKuwoParsesAlbumCoverFromWebAlbumpicShort`（9/20、基址、第 9 条精确 URL、无 wmvpic/starheads）；`SearchCoverBackfillTests`（跨源可补/同源不补/Live/歌手错/时长差拒绝/不改原 track/alternates 入池）。

## 验证（r24 真机，2026-12-27）

- 本地 Core **1807/0**（含夹具断言 9/20 + 回填用例）；CI verify-fast **#48**（`ci/`）；UI targeted #44。
- 真机 r24 搜索「镇魂街」（`device/r24-t42-03-results.png`）：结果头 `QQ 20 · 网易 20 · 酷我 20 · 酷狗 20`；
  首屏此前 r22 录屏里无封面的酷我行「魂-《镇魂街 第四季》」「也许再见 (男声版)」「【镇魂街-主题曲】守护」
  均已有封面；向下滚动 4 屏 `device/r24-t42-04-scroll1.png` … `r24-t42-07-scroll4.png`，
  包括酷我「忠魂守誓」「孙斩天 MST」「笑笑·慈谕心垣」「紧张」等行均显示封面，无大面积空白封面行。
