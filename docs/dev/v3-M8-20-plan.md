# v3-M8-20 计划（2026-12-28 夜，下载页搜索交互对齐收藏页；最终交付版本 2.5.20 (23)）

> 基线：`fix/m811` @ `1637fe5c`（M8-19；r35 = 2.5.19 (22) 候选未发群/未 Release）。
> 老板原话（2026-12-28 23:34）：「我的收藏是很完美的！在图标进行缩放的时候无论我什么时候点击搜索都很顺畅，但是下载tab我在点击搜索的时候会给我卡一下，且不会显示图标，我想要让下载tab在进行搜索操作的时候和在我的收藏tab进行搜索时变得一样，很顺畅，点击搜索后不用隐藏图标，直接搜即可」
> 群录屏：`tools/notify/inbox/12-28_233349_1125733595.mov.mov`（30.77s）。需求：`docs/requirements/2026-12-28-下载页搜索交互对齐收藏页.md`。
> 说明：本计划与 `docs/dev/v3-M8-19-plan.md` §6（发群 / GitHub main / README 重写 / Release）合并交付——最终包改为 **r36 = 2.5.20 (23)**，r32/r35 作废不发布；GitHub Release 改发 `v2.5.20`（仅 r36 IPA）。

## 0 历史查重（0-B / 0-C）

| 症状/需求 | 历史命中 | 归类 | 差异/复用 |
|---|---|---|---|
| 下载页点搜索时头图/图标消失、卡一下 | `docs/requirements/2026-12-23-播放歌词与界面反馈修复.md` §1.1 #6（M8-7 口径：聚焦时折叠页头；提交 `cd641e66`）、`013bac30`（回车收键盘恢复页头）、`a830952c`（离开页放弃焦点）；`KB-0034`（下载页头部布局）、`KB-0035`（头部滚动顺滑） | **旧口径被体验推翻**（不是旧 bug 复发） | M8-7 折叠页头是为键盘遮挡做的取舍；现按老板要求对齐收藏页（始终保留头部）。修法=删掉 `DownloadHeaderContainer` 的 `if !focus.wrappedValue` 条件（结构上让焦点变化不再卸载头部）；补 G36 锚点/红例 + DownloadsUITests，锁住口径。 |
| 收藏页搜索顺滑（对照） | `FavoritesScreen.swift` `FavoritesHeaderContainer` 始终渲染大标题/头图卡/按钮行/搜索框，无 focus 条件 | 对照基准 | 不改收藏页；只让下载页与它同构 |
| 历史闸为何没拦 | G36 只钉「头部有 DownloadHeader/DownloadActionBar/DownloadSearchRow」（T49/T51），没有钉「不得按焦点隐藏」 | 新口径缺闸 | 新增 G36 T60 锚点 + 红例；UI 新用例；旧 M8-7 需求文档加 SUPERSEDED 指引 |

开工查 KB：`python tools/dev/kb.py search 搜索 聚焦 头图` → KB-0034/KB-0025/KB-0026/KB-0008；`kb.py search 下载页 搜索` → KB-0026/KB-0034/KB-0035；已读 KB-0034、KB-0035 关键节。

## 1 允许改 / 不许动 / 影响面

- **允许改**：`ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadsScreen.swift`（删除 `if !focus.wrappedValue` 条件 + 注释）、`DownloadHeader.swift`（仅注释）、`ios-v3/UITests/DownloadsUITests.swift`（新增 `testSearchKeepsHeaderBannerAndActionBarLikeFavorites`）、`tools/gates/g36_m8_10_contracts.py` + `_test.py`、`ios-v3/App/Version.xcconfig`（2.5.19/22 → 2.5.20/23）、`docs/requirements/2026-12-28-下载页搜索交互对齐收藏页.md`、旧需求 `2026-12-23-播放歌词与界面反馈修复.md`（仅加 superseded 指引）、本计划、`CHANGELOG.md`、`README.md`/`docs/**`（仓库展示与最终版本号）、`docs/dev/HANDOFF.md`、`docs/knowledge/**`、`evidence/v3-M8-19/**`（round1 修正/交付记录）、`evidence/v3-M8-20/**`（本轮证据）。
- **不许动**：`FavoritesScreen.swift`、`HeaderScrollCollapse.swift`、`DownloadHeaderScrollPolicy`、`ImportSheet`/`LocalLibraryModel`/`DocumentPickerLive`、播放/搜索/网络/音频/导入引擎、旧线 `ios/`、`android/`、`desktop/`、用户设备数据（680 首库等）。
- **影响面**：只有下载页头部在搜索聚焦时的渲染（1 个条件移除）；共享状态/观察器/文字块无行为变化；收藏页/发现页零改动。

## 2 任务台账（全局台账 T60–T64）

| ID | 任务 | 状态 | 改动文件 | 验证/证据 |
|---|---|---|---|---|
| T60 | 需求/根因/历史查重/口径：下载页搜索聚焦保留头图与操作行（对齐收藏页）；旧 M8-7 #6 折叠口径 SUPERSEDED；版本 2.5.20 (23) | 完成 | 需求、本计划、旧需求注记 | 老板原话 + 录屏 `12-28_233349_1125733595.mov.mov`；源码 `DownloadsScreen.swift:450` |
| T61 | 代码 + 闸 + UI 用例：删 `if !focus.wrappedValue`；G36 T60 锚点+红例；`DownloadsUITests` 新用例；版本号 2.5.20/23 | 进行中 | DownloadsScreen.swift、DownloadHeader.swift(注释)、DownloadsUITests.swift、g36*.py、Version.xcconfig | 待本地 G36 考试 + 全量 gates；CI verify-fast / ui-targeted / fast-ipa |
| T62 | 出包与验证：CI verify-fast（新 head）、ui-targeted DownloadsUITests（含新用例）、fast-ipa r36（audit 16/16）；真机安装 r36，验证展开/中间/紧凑三态点搜索头部保持、图标不消失、过滤正常（截图/录屏） | 未开始 | — | 新 CI run + `evidence/v3-M8-20/` |
| T63 | 证据包 + 文档 + 双裁判：`evidence/v3-M8-20/`；README/QUICKSTART/RELEASE/CHANGELOG/plan/release-notes/lark-note 切 r36/2.5.20；归档 M8-19 round1 verdict 并更新 judge 请求；证据+功能双裁判 round2（含 M8-19 round1 全部 must_fix 闭合）；manifest | 未开始 | — | 见 evidence/v3-M8-20 与 v3-M8-19/judge |
| T64 | 最终交付：commit docs/evidence → push main → GitHub Release `v2.5.20`（只 r36 IPA）→ 发飞书群 → 最终复核 | 未开始 | — | delivery/*.json + 终核 |

## 3 验收判据

见需求 §3 R1–R4。

## 4 测试计划

- 本地：`python tools/gates/g36_m8_10_contracts_test.py` 考试；`python tools/gates/run_all.py` 全量 66/66；`kb.py check`。
- CI：verify-fast（gates/logic/adapters）；ui-targeted scope `DownloadsUITests`（含新用例）；fast-ipa（device Release → r36 IPA + audit 16/16）。
- 真机：iPhone 15 / iOS 27.2.1（USB `00008120-0014286E36C2601E`，全能签 `qn_sign.py pipeline` 签名安装）：
  1) 下载页展开态点搜索 → 大标题/头图卡/按钮行保留、键盘出现、输入过滤；2) 滚动到中间态点搜索 → 头部保持当前进度不跳；3) 滚动到紧凑态点搜索 → 紧凑摘要条保留、图标在；4) 收藏页对照；5) 既有滚动收缩/回顶/回车收键盘回归。截图/录屏归档 `evidence/v3-M8-20/device/`。

## 5 KB 判定

- 待收尾填写（口径变更：下载页搜索聚焦不再折叠头图/操作行，推翻 M8-7 #6；根因=条件渲染整块头部导致布局跳变/图标消失 → 预计更新/新增 KB 卡）。

## 6 交付与仓库重写（承接 M8-19 plan §6，最终数字以 r36 为准）

- 老板原话（M8-19）：① 把最新包发到飞书群；② 把最新重构版更新到 GitHub 仓库，内容全部重写、图文并茂展示重构架构与重要价值；③ 最新 Release 只发 IPA；先不管 Android/Windows，全部围绕最新 iOS 版本。
- 最终包 **r36 = 2.5.20 (23)**（待 fast-ipa 产出后回填文件名/SHA/主二进制/run）；Release tag **`v2.5.20`**，只含 iOS 未签名 IPA；GitHub main fast-forward 到最终 docs/evidence 提交（含上一轮 README/docs/images/v3 重写 + 本轮修复）。
