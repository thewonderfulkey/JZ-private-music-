# KB-0013 · 网易歌单真分页：limit=100 + offset + total 翻页 + 缓存 v2

- **类型**：rule
- **领域**：发现 / 歌单广场 / 网络分页
- **关键词**：网易歌单, 歌单广场, 只有30张, 只显示30, 分页, 翻页, offset, total, limit 100, 115 张, 675, 676, 缓存 v2, neteasePlaylists, PlaylistSquarePage, loadMore, 到底, 重试
- **状态**：active
- **首次发现**：2026-12-25（M8-10 / v2.5.7）
- **来源**：`CHANGELOG.md` v2.5.7；`docs/dev/v3-M8-10-plan.md` 历史查重 T3 + 状态；`tools/gates/g36_m8_10_contracts.py` R3；`evidence/v3-M8-10/api/netease-playlist-probe.txt`；`evidence/v3-M8-10/README.md`
- **关联**：commit `32ca5b53`；G36 R3；UI `DiscoverUITests.testNeteaseSquareLoadsAllPages`；Core/Repository `testNeteaseSquarePageTwoUsesOffsetAndCachesPerPage`

## 现象（用户可观察）

- 歌单广场切到网易：只显示 30 张就到头（旧版 `NeteaseDiscover.playlists(limit:30 offset:0)` 的 30 上限被带进重写；v3 注释写“无 total / 不分页”）；
- 老板要求翻页到底（真实总数），不要 30 张假“全部”；要有加载更多/到底/进度/失败重试。
- 实测服务端：`total=676`、`limit=100`、`offset` 可用；最终真机显示全部 675（服务端 1 张波动）。

## 取证（怎么确认为真）

- 探针：`evidence/v3-M8-10/api/netease-playlist-probe.txt`（total=676、limit=100、offset 可用）；
- 代码：端口 `neteasePlaylists(limit: Int, offset: Int)`；适配器把 offset 传给接口；解析器读接口 `total`（不再固定成 items.count）；仓库 `page→offset` 翻页 + 缓存 v2；
- UI：`DiscoverUITests.testNeteaseSquareLoadsAllPages`（115 张演示库自动加载完）；真机已显示全部 675。

## 根因（为什么）

- 沿用旧版固定 limit=30/不翻页的假设；v3 实现注释直接断言“无 total/不分页”，没有先实测接口；
- 把 `items.count` 当 total，导致分页永远以为到底；缓存键不带分页版本造成旧缓存污染。

## 有效解法（现在怎么做）

- 端口/adapter/仓库/解析器全链路支持分页：`limit=100`、`offset=(page-1)*100`、解析 `total`、`PlaylistSquarePage(total:items:)`；
- `NeteasePlaylistSquareModel` 按 total 自动翻页、去重、进度/到底/失败重试（`loadMore`/`retryLoadMore`）；
- 缓存升 `v2`（`square-netease-v2-p*`）；
- 文案不把 30 当全部（`DiscoverCopy.squareNeteaseProgress`）；不再写“网易无 total”。

## 防再犯（闸 / 结构约束）

- G36 R3：端口签名/端点 offset/adapter 传 offset/仓库 page→offset/解析 total/模型 loadMore/缓存 v2/文案；forbid `netease-square-page-unsupported`；考试变异必红；
- 测试：`testNeteaseSquareLoadsAllPages`（UI，G36 TEST_NAMES 必含）、`testNeteaseSquarePageTwoUsesOffsetAndCachesPerPage`、`testNeteaseSquareProgressCopyDoesNotPretend30IsAll`。

## 检索提示（下次遇到什么先看这张）

- “歌单广场只有 30 张 / 网易歌单不翻页 / 显示的数量不对 / 到底了其实还有 / 缓存旧数据”。
- 任何“接口限制/不分页”的结论：先实测接口（total/limit/offset）再写代码，不要沿用旧注释/旧假设。
- 服务端 total 可能波动（676 vs 675）：判据按“能翻到全部/不截断/去重”写，不把具体总数硬编码死。
