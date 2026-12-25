# KB-0018 · 重写后最常见的回归：旧能力未迁移 / 旧口径被改坏（先对照冻结旧线 `ios/` 与历史查重）

- **类型**：method
- **领域**：排查方法 / 重写迁移 / 历史对照
- **关键词**：旧版好看, 旧版有, 新版本没了, 旧能力未迁移, 旧口径改坏, 重写回归, 对照旧版, 旧线 ios, 冻结, 历史查重, rankProfiles, 播放页歌手, 定位, 队列音波, 歌手筛选, 粉丝数, 0 粉丝, 老板说旧版
- **状态**：active
- **首次发现**：2026-12-25（M8-10 / M8-11 多轮反复命中）
- **来源**：`docs/dev/v3-M8-10-plan.md` §0 历史查重表（T3/T4/T5/T6/T7/T8/T10/T12…）；`docs/dev/v3-M8-9-plan.md` 第 46 行（本地歌词 = 同类变体：旧能力未迁移）；`docs/dev/v3-M8-11-plan.md` §0 历史查重；`AGENTS.md` §0-B、旧线冻结闸 `tools/dev/check_ios_frozen.sh`
- **关联**：`docs/dev/SESSION-LESSONS.md`；旧线 `ios/`（只读）

## 现象（用户可观察）

- 老板频繁说：“旧版这个页面样式好看”“旧版有定位”“旧版有队列音波”“旧版有本地歌词”“旧版搜索结果干净、不显示 0 粉丝”“旧版下载页有定位”“旧版播放页歌手页是完整歌手页”……；
- 这些不是新需求，绝大多数是**重写时旧能力没迁移**或**旧口径被改坏**（如同名模糊全保留、假 0 粉丝、旧版 `rankProfiles` 只留最佳分、旧版 `TapFlashBand` 只给歌曲行、旧版 `LocateNowPlayingButton`、旧版 `QueuePlayingBars`）。
- 相反，偶尔是真正的需求变更/追加（如 2026-12-25 歌词白底口径两次变化：先“手动固定居中”，再“自动无白底”）。

## 取证（怎么确认为真）

- `v3-M8-10-plan.md` 历史查重表逐项列出“旧版实现/旧版口径/本轮差异”：T3 网易 30 张（旧版 `NeteaseDiscover.playlists(limit:30 offset:0)`）、T4 播放页歌手（旧版 `NowPlayingView.openCurrentArtist`）、T5 键盘、T6 歌手搜索（旧版 `ArtistFeed.search`+`rankProfiles`）、T7 队列音波（旧版 `QueuePlayingBars`）、T10 导入入口（旧版设置入口）、T12 下载歌手筛选（旧版 `DownloadHeader.artistBar`）；
- `v3-M8-9-plan.md` 第 46 行：本地歌词 → 旧线 `DownloadManager.localLyrics` + `AudioPlayer` 本地优先；归类 = 同类变体（旧能力未迁移）；
- `v3-M8-11-plan.md` §0：本轮 8 条反馈逐条查重（T1 亮带范围过宽 = 同类变体；T2 旧 `ArtistPickerSheet`；T3 旧 `LocateNowPlayingButton`；T4 旧 `rankProfiles`；T5 旧歌手页；T6 需求变更；T7 旧 Tap 手势；T8 发现标题）；
- 旧线 `ios/` 在 CI 有冻结闸（`check_ios_frozen.sh`），只读对照。

## 根因（为什么）

- 重写（v3）为了结构干净重写了模块，但**旧版经过用户长期使用验证的交互/算法/口径**被漏掉或简化；
- 新实现常常带着“v3 注释说不用/没有”的错误假设（如“歌手搜索不做”“网易无 total 不分页”“下载页无定位”）；
- 没有先对照旧版就按新想法实现 → 用户一眼看出“不是旧版那样”。

## 有效解法（现在怎么做）

1. **报障/反馈先查历史同型**（AGENTS §0-B）：查 `docs/knowledge/`（`kb.py search`）→ `CHANGELOG.md`、`SESSION-LESSONS.md`、`v3-M*-plan.md`、`requirements/`、`evidence/`、旧线 `ios/`、`git log -S/--grep`；
2. **归类三选一并写清**：旧问题复发 / 同类变体 / 新问题；列出旧版本/日期/证据/旧修复/旧闸；
3. 若旧版有且老板没说要改掉 → 按旧能力/旧口径迁移（复刻交互/算法，不带回旧架构）；
4. 若老板要改口径（如歌词白底）→ 在需求/计划里写“追加/变更”+ 对照旧版差异，按新口径实现并立闸；
5. 旧线 `ios/` 只读，CI 有冻结闸；照抄交互/算法，不把旧架构带回来。

## 防再犯（闸 / 结构约束）

- `AGENTS.md` §0-B（先查历史同型，查无也要写已查范围）+ 本卡 + KB-0007；
- 计划文档的 §0「历史查重」表（每轮必写，查无也要写）；
- 旧线冻结闸 `tools/dev/check_ios_frozen.sh`（+ 自检）保证旧线只读；
- 交付/裁判：README 必须逐条对照用户反馈写“旧版是什么/现在是什么/证据”。

## 检索提示（下次遇到什么先看这张）

- “旧版这样/旧版有/旧版更好看/怎么重写后没了/是不是以前修过/和旧版不一样/参考重构前版本”。
- 开始任何反馈排查前：先 `python tools/dev/kb.py search <关键词>`、再看 `v3-M*-plan.md` 历史查重表和旧线 `ios/` 的同型实现，最后才决定是迁移旧能力还是改口径。
