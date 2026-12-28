# 功能裁判请求（v3-M8-19，最终候选 r32 = 2.5.19 / 22）

> ⚠ 历史 round1 请求（M8-19 r32 候选）；round1 判决 FAIL 已归档为 `verdict-*-round1.json`。
> 修正后的最终候选（r36 = 2.5.20 (23) / 6f58b89c）裁判请求见 `evidence/v3-M8-20/judge/judge-request-evidence.md` / `judge-request-functional.md`，最终 manifest 见 `evidence/v3-M8-20/manifest.json`。


> 你是**功能裁判**（站在老板的角度找反例；只读，不改产品/证据，只写你的判决文件）。
> 规范见 `tools/dev/judge-v3.md` §功能裁判。判据只来自**需求文档与老板原话/发布群录屏**，不采用产出方自写的实现判据。
> 本轮：老板 2026-12-28 19:15 录屏 + 要求「把下载 tab 顶部图标丝滑变小这一套移植到其他合适歌曲列表（酷我热歌/网易热歌/Bili 榜单等）」；导入卡顿要求先真机验证 asCopy:false 外部文件，失败即停下商讨。21:30 老板选 B（保持现状，不改导入）。
> 需求：`docs/requirements/2026-12-28-列表头部收缩移植与导入卡顿验证.md`；证据：`evidence/v3-M8-19/README.md`；计划：`docs/dev/v3-M8-19-plan.md`。
> 产品提交 `e9faaa70`（2.5.19 / 22，r32）；测试-only 修复 `734a7128`（40→80pt）+ `6f5a9552`（等真实数据行、位置阈值按实测上限改 10pt、artist 先等歌手墙、UI runner 支持 Class/testMethod），产品代码零改动。UI #62 只重跑指定 2 个方法：2/0 通过；其余 Discover 13 条 + Downloads 14 + Favorites 3 在 #60/#61 已通过且测试代码未改。

## 用户路径与必须核对的点

先复述用户路径，再逐环找反例：

1. **T54 头部收缩**（R1–R5）
   - 发现榜单（酷我热歌/网易热歌/B 站/最新单曲）、歌单/歌手/已导入歌单、收藏页是否用同一套共享状态/观察器/文字块；有没有第二套策略/阈值/定时器/withAnimation？
   - 真机 r32 截图是否真的证明：展开→中间态→紧凑单行→回顶恢复；B 站 tabs/期数 pill/操作/搜索框保持可用；收藏页大标题与 96→28 心形头图；下载页回归。
   - 结构是否真的只重算头部（`DownloadsScreen`/`DiscoverListScaffold`/`FavoritesScreen` body 不读 collapse）；G36 T54 锚点 + 13 条红例是否覆盖漏移植/退回整页重算/退回旧状态类型；UI 中间态断言与 #61 通过。
   - **诚实缺口**：歌手页、已导入歌单、最新单曲未拍真机（共享代码 + 闸 + UI 套件覆盖）。这是否只是验证缺口（assistant 可接受为 residual）还是必须补真机？如果认为必须补验，写 must_fix 并说明影响。
2. **T55 导入验证**（R6–R7）
   - r33 diag（asCopy:false）外部文件 46s 无 callback → 取消 → 未导入提示的日志/截图是否真实；对照 r32（asCopy:true）同一文件同秒 callback、跳过重复 1 首、records 680；是否如实报告失败、没有落码 A / 没有改导入入口/选择器；外部测试文件已删除、设备装回 r32。
   - 老板选 B 是否有记录（需求 §6 / plan / HANDOFF）。
3. **回归与数据**
   - `DownloadsUITests` 14 条、`FavoritesUITests` 3 条在 ui #60 已 14/0、3/0；`DiscoverUITests` 新增用例与 artist 搜索用例在 #62 精确子集 2/0 通过（#60/#61 的失败均为测试断言/等待问题，产品码未改）；verify-fast #64 gates/logic/adapters 全绿；r32 安装 + 真机截图；用户 680 首库与 `Download_backup` 删除授权/结果是否一致。
   - 是否改动了不允许改的东西（`DocumentPickerLive` 产品分支、`ImportEngine`/`LocalDedupe`/`IdentityEngine`、播放/搜索/网络引擎、旧线 `ios/`）。
4. **判据来源**：是否只来自用户原话/可观察结果？有没有把已知产品问题（asCopy:true 大文件等待、iOS 17、歌手页未拍、逐帧未量测、UI 未全量）写成已验？
5. **仓库展示**（辅助）：`README.md` 的架构/功能/质量数字是否与代码/证据一致；是否把 iOS 重构版讲清楚；是否错误宣称 iPad/Android/Windows 已更新。

如认为存在必须修的问题写 `must_fix`；仅记录性说明写 `notes`。

## 输出

只写 `evidence/v3-M8-19/judge/verdict-functional.json`（UTF-8 JSON）：

```json
{"role":"functional","round":"v3-M8-19","verdict":"PASS|FAIL","must_fix":["..."],"criteria":{"R1":"PASS|FAIL|未验","R2":"...","R3":"...","R4":"...","R5":"...","R6":"...","R7":"..."},"notes":["..."]}
```

并在最终回答里原样给出该 JSON。不要修改其它文件。
