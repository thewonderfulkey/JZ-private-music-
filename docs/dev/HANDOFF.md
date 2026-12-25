# HANDOFF · v3-M8-10 / 2.5.7 (10)（2026-12-25，最终产品 `32ca5b53`）

> 状态：**产品/CI/IPA/最终包真机均完成；最终 UI targeted #25 ALL 56 / 56 tests / 0 failures / TEST SUCCEEDED；独立裁判 PASS（0 MUST_FIX）；docs/evidence/manifest 待提交。** 旧候选 `d5c01080` / 2.5.7 (9) / r6 **已作废，旧包和旧真机证据只作历史**。UI targeted #20 的失败（43/56、4 failures、120 分钟 job 超时）保留为历史，不被覆盖。
> 分支：`v3/m5-library`；本地分支 `final/m810-v10`；最终产品提交/最终 CI head `32ca5b53`；基线 `0a70771f`。CI-only 祖先：`d3f3481e`（UI runner → `macos-15-intel`）、`4ae77d23`（UI job timeout 120→240）。
> 本会话 goal：**无**（未创建；无需 pause/断旧 goal）。老板 15:13 选择先收完 Private_music，本会话继续完成收尾。未经同意未改 DSH 配置。

## 0 一句话状态

本轮目标：M8-10 的 T1–T15 交互整改收尾。当前完成度：**T1–T15 全部完成**；T4 最终包真机未重走，其他未穷举项如实登记；最终产品/最终 UI/最终包/最终包真机/审计/身份/证据均已闭环；独立裁判已 PASS（0 MUST_FIX）；只剩 verdict 回填、manifest 与 docs/evidence 提交。

## 1 本轮目标与非目标

- 要做什么：按需求 T1–T15 完成点击亮带、歌单广场排序/网易分页、播放页歌手弹层、全局点外收键盘、歌手大全模糊搜索、队列亮带/音波、歌词白底、纸色、导入入口迁移、发现标题、下载歌手筛选、搜索清词/自动键盘、任务化交接；最终包 2.5.7 (10) 出包、审计、真机定向验证、证据包、独立裁判。
- 明确不做：不改旧线 `ios/`；不改证书/签名；不删除用户内容；不并发请求外部目标；不做范围外的搜索/取流/播放内核重构；**未经批准不改 DSH 配置**。本轮不实现 DSH 自动交接运行时（老板先收包）。

## 2 任务台账（T1–T15，逐项）

| 状态 | 任务 | 改动/验证/证据 | 风险/未验 |
|---|---|---|---|
| 完成 | T1 全 App 点击亮带 | `JZPressSurface` 背景测量高度 + 普通 overlay（`ButtonStyles.swift`）；G36；最终 UI 56；最终包 v10 歌单广场分段录屏 frame-055；`device/v10/recordings/` | 真机只重走排序分段，全模块未逐按钮按住 |
| 完成 | T2 歌单广场热门/最新 | `DiscoverSortSegmentedControl`；DiscoverUITests；最终包 v10 24/25 截图 | 无 |
| 完成 | T3 网易歌单分页 | 100/页 + offset + total + 缓存 v2；Core/Repository/DiscoverUITests；最终包真机滑到「已显示全部 675 张」（26/29） | 探针 total=676/真机 675（服务端 1 张波动） |
| 完成 | T4 播放页歌手弹层 | `PlayerArtistSheet` 单查/多歌手/未收录回退搜索；Core + SystemSurfaceUITests 2；最终 UI 56 | **最终包真机未重走**（当前曲来自识曲队列，无 artistKeyword）；旧 9 单歌手历史 + 最终 UI 覆盖 |
| 完成 | T5 全局点键盘外收 | `JZKeyboardDismissTapInstaller`；SearchFocusUITests；最终包 v10 点最近搜索 Marshmello 键盘收起+搜索执行（19/21） | 无 |
| 完成 | T6 歌手大全模糊搜索 | `ArtistDirectoryModel`/`ArtistSearchRules`；Core + UI alias；最终包真机 `jay`→JAY 周杰伦（04/05） | ICU/生僻字/多音字未穷举 |
| 完成 | T7 队列整行亮带+音波 | 全宽行 + `QueuePlayingBars`；G36/PlayerUITests；最终包 v10 暂停符/正在播放/两帧 crop diff（09/10） | 整行按下亮带未在最终包真机按住 |
| 完成 | T8 歌词当前行白底 | `LyricsList`/`LyricLineRow` 白底常显；PlayerUITests；最终包 v10 当前行高亮（08） | 4s 回位/Reduce Motion 未在最终包真机逐帧 |
| 完成 | T9 浅色纸底 | `AppearanceTheme.light.background`/LaunchScreen/LaunchPaper `#F4EFE5`；G30/G36；最终包真机 paper-color-sample | 无 |
| 完成 | T10 导入歌单迁发现侧栏 | `DiscoverRoute.playlistImport` + sidebar entry；设置移除；SleepUITests 3/SettingsUITests；最终包真机侧栏/导入页（01/02） | 无 |
| 完成 | T11 发现标题 | 衬线「发现」+ `DISCOVER` eyebrow + 细线；G12/G36/DiscoverUITests；最终包真机 00-launch | 无 |
| 完成 | T12 下载歌手筛选 | 紧凑入口 + `DownloadArtistPickerSheet` 搜索/全部/分组；Core/DownloadsUITests；最终包真机 15/16/17 | 选中/清除未在最终包真机改变状态 |
| 完成 | T13 搜索重进清词 | `openSearch()`→`prepareInput(nil)`；SearchFocusUITests；最终包 v10 输入 demo 重进为空（18/20） | 无 |
| 完成 | T14 搜索自动键盘 | 无初词自动 focus；SearchFocusUITests；最终包 v10 进入/重进自动键盘（19/20） | 无 |
| 完成 | T15 任务化交接 | plan T1–T15、`HANDOFF-TEMPLATE.md`、skill §13.1、AGENTS 0-A；本 HANDOFF/README/manifest | DSH 运行时自动交接未做（需老板批准） |

## 3 最终验证快照

- 本地（最终工作树）：**32 闸 + 32 考 64/64**，`local-gates-final.log`；最终 verify-fast #25：**gates / logic 1717/0 / adapters 14/0 + 假绿自检**。
- 最终 UI targeted：**#25 / run `51758996249`，head `32ca5b53`，ALL 56，attempt 1，56 tests / 0 failures / `TEST SUCCEEDED`**（测试 5802.87s，job 240 分钟）；日志 `ci/ui-targeted-final-*`、`ui-targeted-final.log`。
- 最终 IPA：`ios-v3-ipa` **#7 / run `51759029680`，head `32ca5b53`，BUILD SUCCEEDED，artifact `17837883420`**；最终包 `evidence/v3-M8-10/ipa/out/JZ-Music-v2.5.7-32ca5b5-r7-ios-unsigned.ipa`，6,808,516 B，sha256 `dd5e82459100c67b219eef58b537bd79b140ee3c09cf2cf1e3b58a5d8bf2537b`。
- 审计/身份：audit **16/16**（`ipa/ipa-audit-final-local.json` + CI audit）；主二进制 **22,718,896 B / `d68c3b5228fbeac236cbf104278acff9b3ceb5d2643a2351c9b33e8931981d32`** 与旧 r6 `e48b8aca…`、M8-9 r5 `ded792d7…` 不同；签名身份未变。
- 最终包真机：已安装 **2.5.7 (10)**，`Installation succeed`；数据 Music/Cover 680、Lyrics 662、Records 680、backup 690 / **27,376,735,176 B** 装前/装后/最终一致；定向 T1/T2/T3/T5/T6/T7/T8/T9/T10/T11/T12/T13/T14，T4 未重走；证据 `device/v10/README.md`。手机在线（16:41 重连，17:11 安装）。
- 最终 UI 前 13 条预检 #26 / `51762482190`（Sleep/Splash/SystemSurface/Tuning）13/0；仅辅助，最终以 UI #25 为准。
- 旧候选：UI #20 / `51728757657` 43/56、4 failures、120 分钟超时；#21 诊断、#22 Heartbeat/Recognize、#23 Recognize、#24 Discover；根因/修复见 README §1。旧 2.5.7 (9) r6 与旧真机 `device/online/` 均为历史。

## 4 当前分支 / 未提交 / 手机

- 产品提交：`final/m810-v10` 和 `origin/v3/m5-library` 均为 `32ca5b53`；**最终 UI #25 已跑完，之后可以安全提交 docs/evidence（[skip ci]），不会再取消测试**。
- 未提交（最终收尾）：`docs/dev/HANDOFF.md`、`docs/dev/v3-M8-10-plan.md`、`docs/requirements/FR-TRACE.md`、`CHANGELOG.md`、`evidence/v3-M8-10/README.md`、`evidence/v3-M8-10/**`、待写入 `evidence/v3-M8-10/judge/**`、`manifest.json`。仓库有历史 untracked 杂物，**禁止 `git add -A`**。
- 手机：USB iPhone15,4 / iOS 27.2.1，UDID `00008120-0014286E36C2601E`；全能签 `http://192.168.2.246:8080`；最终包 2.5.7 (10) 已装；当前已暂停在播放页；内容数据未改。
- 未推 docs/evidence；产品树不变即可复用最终包/最终 UI/真机证据。

## 5 已验证据 / 判据

- 本地：32 闸 + 32 考 64/64（`local-gates-final.log`）；最终 verify-fast #25 gates/logic 1717/0/adapters 14/0。
- CI：UI #25 56/0；IPA #7；verify-fast #25；预检 #26 13/0；旧失败/诊断 run 日志齐全。
- 真机：`device/v10/README.md`；T1–T14 例外见上；数据/版本/签名一致。
- 独立裁判：**PASS（0 MUST_FIX）**；上轮 2 项证据/文档 MUST_FIX 已独立复核闭合；报告 `judge/judge-m8-10.md`、`verdict.json`。

## 6 允许改 / 未动 / 风险

- 允许改：本轮 M8-10 产品代码（`ButtonStyles.swift`、`DemoDiscover.swift` DEBUG 夹具、`DiscoverUITests.swift`、`RecognizeUITests.swift`、`Version.xcconfig`）、CI-only workflow（已提交）、docs/evidence。
- 未动：旧线 `ios/`、证书/签名、用户内容数据（下载/收藏/歌单/导入歌单/backup）、搜索/取流/身份/播放队列内核、DSH 配置。
- 风险（每条建议）：① 最终包真机是定向不是穷举，T4 未重走/全模块亮带未逐按钮 → 需要补时按 `device/v10/README.md` §3 补，不拿模拟器冒充；② T3 676/675 服务端 1 张波动 → 按服务端 total/页尾，不改分页；③ T6 ICU 生僻字 → 遇到名字补 Core 样例；④ 测试慢窗口/tick/240 分钟是 Intel 时序韧性，断言未放宽 → 未来 runner 变化仍看真实加载/首值断言；⑤ 旧候选/旧真机作废 → 只交付 2.5.7 (10) r7；⑥ DSH 自动交接仍未实现 → 需老板同意后另做运行时插件，不改配置前不动。

## 7 新会话第一件事（如需接手）

1. 读本 HANDOFF + `evidence/v3-M8-10/README.md` + `docs/dev/v3-M8-10-plan.md`，确认产品/UI/IPA/真机已最终（head `32ca5b53`），不要重出包/改产品。
2. 本轮只剩：回填 verdict（已完成）→ docs/evidence 提交（[skip ci]，仅明确路径）→ 提交后生成 HEAD 版 product-tree-check → manifest → 最终交付。独立裁判已 PASS，不要重复产品裁判。
3. 若裁判提出 MUST_FIX，按最小闭合方式处理；任何产品代码变更都必须重新走 UI/IPA/真机对应门，不得直接改写最终包证据。

## 8 旧会话 goal 状态

- goal：无（未创建）；无需 pause。当前会话是唯一活跃会话。产品/证据收尾完成后直接交付；不要因本轮再开第二个会话。

## 9 DSH 自动交接（未实施）

- 老板 15:12 追问“对话又压缩了，又没有自动触发新开对话”；15:13 选择先收完本包。DSH 现在没有跨会话自动 handoff；AGENTS/skill 是提示词层，`ceo_new_session` 仍是模型主动调用。
- 方案（未实施、未改 DSH）：profile 级插件在 compaction 阈值前用 guard 阻止继续干活，强制结构化 HANDOFF；校验后 pause/解除旧 goal，在同一个 workspace `session.create({workspaceId})` 建新会话并发承接指令；幂等/单写锁/失败兜底。需老板明确批准后才改 DSH 配置/装插件。
