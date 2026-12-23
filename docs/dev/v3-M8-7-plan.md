# M8-7 真机反馈 11 条修复计划（2026-12-23）

> 分支 `v3/m5-library`；基线 `c17c8602`（M8-6 r116 / v2.5.3 build 5）；目标候选 r117+。
> 需求单：`docs/requirements/2026-12-23-播放歌词与界面反馈修复.md`；真机清单：`docs/dev/v3-M8-7-device-checklist.md`。
> **状态：真机 11 条已逐条通过（2026-12-23 04:39–05:35，iPhone 15；证据 `evidence/v3-M8-7/device/README.md`）；本地 gates 29+29 绿、WSL swift test 1688/0 + 适配器 14/0。最终代码 `013bac30`（v2.5.4 build 6；含 CI 两条修复）。CI：**run #127（attempt 2）四绿**（gates / logic / simulator 150 UI 0 失败 0 跳过 / ipa）；最终包 `evidence/v3-M8-7/ipa-r127/JZ-Music-v2.5.4-013bac3-r127-ios-unsigned.ipa`（6,651,335 B，sha256 `738e182e…`，audit 16/16）。run #126 曾 148/150（2 条布局/键盘断言失败）→ `013bac30` 修；#127 attempt 1 的 simulator 为 runner 容量取消（非测试失败）→ 只重跑 simulator。独立裁判第三轮 `evidence/v3-M8-7/judge/judge-m8-7-r127.md` 待写；PASS 后发最终包到 IPA 发布群。**

## 0 本轮目标与边界

**目标**：按老板 12-23 的 11 条反馈修复：导入全选、全局点击反馈、搜索联想展开、进度条小菊花、三榜横线、下载页对齐旧版、歌单广场切换、播放 seek 三者同步、歌词交互、切歌立即暂停、B 站去往期；全部在真机上验证后出唯一最终包。

**允许改**：`ios-v3/**`（Player 内核/UI、Discover、Search、Download/Import、JZUI 行壳、App 接线现有文件）、`ios-v3/UITests/**`、`tools/gates/**`（仅随本轮契约同步）、`docs/**`、`evidence/**`。
**不许动**：旧版 `ios/`（冻结只读）；搜索/取流/身份/封面/播放队列口径；旧数据文件；新增模块/设置项；临时特判或定时器补丁。
**影响面**：播放内核（PlaybackReducer/PlaybackEngine）→ 所有起播/切歌/seek 路径（含锁屏远程、心动、自动推进）；Player 播放页 → 歌词/进度；Discover → 首页三榜、歌单广场、B 站整页；Search → 联想；Download → 下载页与导入 sheet/导入引擎/平台选择器；全局行反馈壳 → 各列表行。

## 1 分组与负责人

| 组 | 条目 | 文件范围（互不重叠） |
|---|---|---|
| A 播放内核 | 8、10 | `JZCore/Playback*.swift`、`JZDomain/Playback/PlaybackEngine.swift`、对应测试 |
| B 播放页 UI | 4、9、2（播放页行） | `JZFeatures/Player/**`、JZCore visitor 常量 |
| C 发现 | 5、7、11、2（发现行） | `JZFeatures/Discover/**`、Discover copy、g33 同步 |
| D 搜索 | 3、2（搜索联想行） | `JZFeatures/Search/**` |
| E 下载页 | 6 | `DownloadsScreen/DownloadHeader/DownloadRow`、下载 UI 用例 |
| F 导入 | 1、2（导入行） | `ImportSheet/LocalLibraryModel/ImportEngine*/DocumentPickerLive/LocalLibraryLive` |

## 2 判据

- **V1** 真机：下载 → 导入 → 选择文件 → Files 全选 → 回调/进度/报告/库计数可见变化，全部未认领文件成功入库，无「转圈无下文」；App 内已有音乐全选 >200 首不截断。
- **V2** 真机：收藏页点歌曲行出现整行亮带；发现首页三榜、搜索联想行同款亮带；按钮/卡片为缩放压暗。
- **V3** 真机：搜索输入后联想面板从搜索框下沿向下展开（不是从屏幕顶部滑入）。
- **V4** 真机：切歌加载新歌时进度条下方无迷你菊花（中央键有菊花）。
- **V5** 真机：首页三榜歌曲行之间无横线。
- **V6** 真机：下载页滚动时大标题折叠、页头随列表滚走；搜索/筛选/编辑/导入/未解决仍可用。
- **V7** 真机：歌单广场来源/排序切换为旧版分段/胶囊样式，内容按方向左右滑动；Reduce Motion 不动画。
- **V8** 真机：播放中多次拖进度条（快进/快退/跨段）：进度条、歌词高亮/滚动、音频三者一致；无回跳。
- **V9** 真机：歌词空白单击回封面；滚动到非当前行出现强调+时间、再点才 seek；误触不跳进度；自动跟随/回当前可用。
- **V10** 真机：播放中点另一首/上一首/下一首：旧歌立刻停，不出现旧歌与新歌重叠。
- **V11** 真机：B 站整页只有期数 pill，无「往期」按钮。
- **闸**：`python tools/gates/run_all.py` 全绿；JZCoreKit 新增测试 0 失败；CI 四绿；IPA 身份/版本复核；证据包 + 裁判 PASS。

## 3 当前状态行

- 2026-12-23 00:15：需求单/计划落盘；6 组并行落码中。
- 2026-12-23 05:35：真机 11 条逐条通过；06:00 证据/裁判第二轮（条件 PASS，M1/M2 闭合）。
- 2026-12-23 20:06：`013bac30` 修 CI simulator 2 条（下载搜索回车收键盘/空下载页 List 头）。
- 2026-12-23 23:35：**run #127 四绿**；最终包 r127 入库 `evidence/v3-M8-7/ipa-r127/`。
- 2026-12-24 00:14：裁判第三轮 **PASS**；最终包已发 IPA 发布群（文件消息 `om_x100b7d8b78645cacb107b5574191c46`，回读 sha256 一致）。
- 下一轮：三环流程改造（WORKFLOW.md / workflow 拆分 / metrics / 测试分层）。


