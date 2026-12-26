# KB-0005 · 下载歌手筛选性能：打开时一次预建索引，输入只做字符串比较

- **类型**：solution
- **领域**：下载 / 歌手筛选弹层 / 性能
- **关键词**：下载歌手筛选, 歌手弹层, 卡顿, 很卡, ICU, 归一化, 拼音, 每次按键, 预建索引, artistFilterIndex, filterArtistIndex, DownloadArtistPickerSheet, 样式丑, medium, 行点击
- **状态**：active
- **首次发现**：2026-12-25
- **关联**：`85f76164`、`dd0d5046`；`JZCore/DownloadQueries.swift`；`JZFeatures/Download/DownloadArtistPickerSheet.swift`；闸 G36 R11；单测 `testArtistFilterIndexMatchesLegacyFilterAndSortsByCount`、`testFilterArtistsUsesFuzzyNameEngine`；证据 `evidence/v3-M8-11/device/final/49-final-picker-open.png`、`50-final-picker-jay.png`、`51-final-picker-zhoujielun.png`、`52-final-dl-filtered.png`、`final_picker_row.mp4`

## 现象（用户可观察）

- 下载 Tab → 歌手筛选：逻辑（点歌手→弹层搜索/筛选）对，但**每按一个键都卡**；样式丑（默认 medium 高度 + 圆头像/首字母 + 长胶囊）；行点击还套了歌曲行的扩散亮带（非歌曲行不该用）。
- 修复后：`49-final-picker-open.png`：`.large` 弹层、标题「筛选歌手」+ 摘要「393 位歌手 · 共 680 首」、固定搜索框（常驻清空按钮）、段头「按曲数排序」、简洁行（名字 + 曲数 + 选中勾）、行普通按压（无扩散亮带）。

## 取证（怎么确认为真）

- 代码根因定位：旧 `filterArtists(names, query:)` 在 `body` 每次重新计算，对每个歌手名反复做 ICU 归一化（`directFold` + 拼音 + 繁简 + 全角）。
- 真机：弹层输入 `zhoujielun` 只出周杰伦相关 3 位、输入 `jay` 匹配 0 位（空态），输入过程无卡顿；选周杰伦 → 下载页 77 首 + 筛选胶囊更新（`52-final-dl-filtered.png`）。
- 行点击：`final_picker_row.mp4` 抽帧/`analysis/picker_row_contact.png` 确认没有整行扩散亮带（普通按压后弹层收起）；G36 R1 forbid 下载弹层 `feedback: .diffuse`。

## 根因（为什么）

- 归一化是 ICU 级的重操作（全角/繁简/拼音转换）；把它放进“输入→过滤→渲染”的每次循环里，输入越快渲染越堵；歌手数越多越慢。
- 同一份归一化结果可以复用：名字/别名/拼音/首字母是稳定的，只跟下载列表版本有关，不跟查询有关。

## 有效解法（现在怎么做）

- `DownloadListQuery.artistFilterIndex(items)`：打开弹层时（及 `model.revision` 变化时，`.task(id: model.revision)`）**一次**构建 `[DownloadArtistFilterEntry]`（名字、曲数、预归一化 `ArtistSearchTarget`），按曲数降序、同数按名字排序；
- `filterArtistIndex(entries, query:)`：查询只归一化一次（`ArtistSearchRules.prepareQuery`），逐条 `matchScore(prepared)` 只做字符串比较；
- 保留 `filterArtists(names, query:)` 作为兼容入口，与索引版本共用同一 `ArtistSearchRules` 引擎，单测钉住两者同口径；
- 弹层视觉重做：`.large` detent、标题+摘要、搜索框常驻清空（占位不插入以免丢焦点）、段头（无查询「按曲数排序」，有查询「匹配 N 位歌手」）、简洁行；行用 `JZRowShell` 默认 `.standard`（普通按压），`delaysAction: false`（选中筛选立即生效）；选中写回 `model.selectedArtist`（单一真源）。

## 防再犯（闸 / 结构约束）

- G36 R11：
  - `need(DOWNLOAD_PICKER, (DownloadListQuery.artistFilterIndex, DownloadListQuery.filterArtistIndex, .task(id: model.revision)))`；
  - 考试：下载弹层回退逐键归一化（`filterArtists([...], query:)`）/ 不再过滤索引 / 行套 `feedback: .diffuse` 必红；
  - `need_raw` 保留 `downloads.artistPicker.search`、`downloads.artist.all`（UI 用例依赖）。
- Core 单测 `testArtistFilterIndexMatchesLegacyFilterAndSortsByCount`（对多种查询：索引过滤 == 名字列过滤，且按曲数排序）、`testFilterArtistsUsesFuzzyNameEngine`。
- UI `DownloadsUITests.testArtistFilterOpensSearchablePickerAndAppliesArtist`（beat → The Beatles → 选中 → 清除）。

## 追加/变更（2026-12-26，M8-12 T15：入口已删除）

- 老板 2026-12-26 反馈：下载页搜索框已能按歌名/歌手/专辑筛选，**按歌手筛选按钮直接删掉**。
- 现状：`DownloadArtistPickerSheet.swift` 已删除；`DownloadHeader` 去掉 `artistBar/onArtistFilter`；`DownloadsScreen` 去掉 `showsArtistPicker`/sheet；`DownloadModel` 去掉 `selectedArtist`/`artists`（`visibleItems` 传 `artist: nil`，搜索框承担筛选）。设置页保存位置等其它入口不受影响。
- 保留：`DownloadListQuery.artistFilterIndex/filterArtistIndex/filterArtists` 仍留在 Core（无入口调用，Core 单测 `testArtistFilterIndexMatchesLegacyFilterAndSortsByCount` 仍绿），不是第二真值源；若未来恢复歌手筛选入口，仍须走这套预归一化索引。
- 闸更新：G36 R11 改为**禁止**下载页恢复 `downloads.artistFilter`/`artistClear`/`DownloadArtistPickerSheet` 文件或引用，同时要求保留搜索框 `downloads.search`；UI 用例改为 `testSearchFiltersByArtistAndRemovedDownloadEntriesAreAbsent`（beat → Yesterday，不出现周杰伦；旧入口不存在）。

## 检索提示（下次遇到什么先看这张）

- “下载歌手筛选卡 / 输入延迟 / 每次按键重算 / 弹层样式丑 / 行点击有扩散亮带 / 筛选行不是普通按压”
- 任何“输入即过滤”的列表：把归一化/解析放到索引构建（打开时/数据 revision 变化时），输入阶段只做纯比较；排序口径与旧过滤保持一致要有单测钉住。
