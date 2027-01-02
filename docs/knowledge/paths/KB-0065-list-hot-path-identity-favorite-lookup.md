# KB-0065 · 列表心形热路径不得逐行做完整身份判定（切 Tab 卡顿）：FavoriteIdentityIndex 先歌名分桶 + 记忆

- **类型**：rule
- **领域**：列表性能 / 收藏心形 / 身份判定 / 下载 Tab（T126）
- **关键词**：切 tab 卡顿, 下载 tab 更卡, 首屏补行, 心形慢, isFavorite, FavoriteIdentityIndex, recordingRef, classifyVersion, 逐行身份, 热度路径, r73, T126, T124
- **状态**：active
- **首次发现**：2027-01-02 15:0x（老板 r73 录屏：「最新包 2.5.28 切换到 tab 页更卡了」）
- **关联**：KB-0062（下载 Tab 首屏分页）、KB-0063（身份两类问题）、KB-0064（修复前先定范围）；`ios-v3/Packages/JZCoreKit/Sources/JZCore/FavoriteIdentityIndex.swift`；G38 锚点、G36 R16

## 现象（用户可观察）

- 老板 2027-01-02 14:5x 交付群录屏（文件 `01-02_145157_2737431689.mov`，65.4s，540×1168，sha256 `c570ae80…62c2`）：装 r73（2.5.28 (35)）后**切到下载 Tab 比原来更卡**。
- 逐帧取证：发现 → 下载（首次进入下载 Tab）过渡帧停在「发现 + 下载」叠加态 0.27s（3.50s–3.77s 帧差仅 0.01），随后直接跳到完成态；不是 0.26s 的平滑交叉淡变。下载列表补行期间滚动也有掉帧。

## 取证

- 录屏抽帧与帧差：`.tmp-m826/r73-frames/`、`.tmp-m826/r73-fine/fine_0_6.jpg`、`fine_tab_3_4.jpg`（3.50/3.53…3.73 同一帧，3.77 才切完）。
- 代码：T124（0c2c60e2）把 `FavoriteModel.isFavorite(_ track:)` 改成每行都构造 `track.recordingRef`（初始化即 `IdentityEngine.classifyVersion`，扫歌名+专辑）→ `identityKey` → `sameRecordingExactTitle`；改前是 `state.contains(id)`（O(1)）。列表每个 screen 的每一行、每次 body 求值都会调用它。
- T123 首屏补行（8→80，每拍 +4，共 18 拍）让 `DownloadsScreen` body 连算 18 次，每次重新构造最多 80 行；`listContent` 里又多次读 `sortedVisibleItems`（每次 `displayOrdered` = 排序 683 首 + 分组）。
- WSL 微基准（release，`.tmp-m826/perf`，输入 683 首 + 21 条收藏，见 `evidence/v3-M8-26/t126/perf-*.log`）：
  - 逐行 `recordingRef`+`identityKey`+收藏比较：8→80 共 792 次 ≈ **45–47 ms**；改前便宜路径 ≈ **0.03 ms**。
  - 一个 body 里 6 次 `displayOrdered(683)` ≈ **6.4–7.0 ms**；只算 1 次 ≈ **1.1–1.3 ms**。
  - 修复后 `FavoriteIdentityIndex`（歌名核心分桶 + TrackID/元数据记忆）同样 792 次 ≈ **0.44 ms**。
- 归类（KB-0064）：**一类问题**——不是某一屏/某一首歌，而是「视图 body 里按行做完整身份计算 + body 反复重算」这个结构会被任意长列表、任意切 Tab、任意补行放大。

## 根因

1. **把身份引擎放进逐行热路径**：`FavoriteModel.isFavorite(track)` 每次都要 `RecordingRef`（`classifyVersion` 扫标题+专辑）与 `identityKey`；收藏里没有同名歌时这些计算全白做。T124 之前是 `Set.contains(id)`，T124 后变成每行 ~60–200 µs。
2. **body 重算放大**：T123 首屏补行 18 拍 + 每行 `onAppear` 懒挂载的批量 state 变化，都在主线程触发整页 body；`DownloadsScreen.listContent` 每拍还重复算 5–6 次 `displayOrdered`（每次重排 683 首并分组）。
3. 结果：切下载 Tab 时主线程被连续占住，过渡动画冻结 ~0.27s → 老板体感「更卡了」。这是 T123/T124 都是主线程同步计算造成的回归，不是网络/磁盘。

## 有效解法

1. **`FavoriteIdentityIndex`（JZCore）**：按 `IdentityEngine.identityKey(title:)`（便宜）先分桶；只有桶命中才构造 `RecordingRef` 并调用唯一的 `IdentityEngine.sameRecordingExactTitle` 做最终判定。同一 TrackID + 元数据指纹（title/artists/album/duration）记忆结果；收藏变化时 `FavoriteModel.rebuildFavoriteIndex()` 整个重建索引。
2. **`FavoriteModel`**：`isFavorite(track)` = `state.contains(id)` 快路径，否则 `favoriteIndex.matches(track)`；不在 FavoriteModel 里逐行构造 `RecordingRef` / 自算 identityKey。
3. **`DownloadsScreen`**：`listContent` 每次 body 只算一次 `ordered = sortedVisibleItems`、`paged`、`sections`、`hasMore`（不再 5–6 次 `displayOrdered`）；`scheduleFill` 只用分页常量做前置闸，`fillStep` 按完整筛选结果算一次目标。
4. **闸/测试**：`FavoriteIdentityIndexTests` 7 条（别名命中/现场专辑不命中/不同歌手/伴奏版本/空索引/元数据改写记忆失效/与身份引擎逐条一致）；G38 增锚点（必须歌名分桶、必须走 sameRecordingExactTitle、FavoriteModel 禁 recordingRef/identityKey）与红例；G36 R16 增「listContent 每次只算一次完整排序/分组」锚点/红例。

## 防再犯

- G38：收藏心形必须走 `FavoriteIdentityIndex`，`FavoriteModel` 出现 `track.recordingRef` 或 `IdentityEngine.identityKey` 即红；索引里必须保留歌名核心分桶 + `sameRecordingExactTitle`。
- G36 R16：`DownloadsScreen.listContent` 出现 >1 次 `sortedVisibleItems` 即红（补行 18 拍会放大）。
- `FavoriteIdentityIndexTests` 固定正反例与记忆失效；性能微基准与 r73 录屏帧差留在 `evidence/v3-M8-26/t126/`。

## 无效/错误尝试

- **只把首屏补行 +4 放缓/减少拍数**：改变旧版口径（每拍 +4 补到 80），且治不了逐行身份计算，其他列表（搜索/收藏/发现）仍慢。
- **给下载页/收藏页单独加 if 特判跳过心形**：制造第二套收藏口径（违反一套引擎），且搜索/发现仍逐行做身份。
- **只在 FavoriteModel 里加延迟/节流**：症状掩盖，切 Tab 仍冻结。

## 检索提示

- 「切下载 tab 卡 / 切 tab 更卡 / 收藏心形慢 / isFavorite 性能 / 列表逐行身份 / 首屏补行 / 下载 Tab 过渡冻结」→ 先看这张。
- 相关：KB-0062（下载首屏分页）、KB-0063（身份两类问题）、KB-0064（实例 vs 一类）、KB-0008（一套引擎）。
