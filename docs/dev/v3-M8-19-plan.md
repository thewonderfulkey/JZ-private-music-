# v3-M8-19 计划（2026-12-28，头部收缩移植到发现榜单/收藏 + 导入选择器卡顿验证）

> 基线：`fix/m811` @ `b0b786e0`（M8-18 已交付；手机装 r30 = 2.5.18 (21)）。
> 来源：老板 2026-12-28 19:15 录屏（`tools/notify/inbox/12-28_191532_1071060883.mov.mov`，67s）+ 对话两条要求：
> ① 下载 tab 头部收缩「这一套东西」移植到其他合适歌曲列表（酷我热歌/网易热歌/B站榜等，自行找全）；
> ② 导入本地歌曲全选时仍停在系统选择器 4–10 秒，问有没有办法提前关掉/后台继续/不等这么久。
> 导入口径（本轮 ask_user_question）：**先真机验证 asCopy:false（就地打开）对外部文件是否可用**；
> 达到预期就继续，没达到预期**停下再商讨**；未批准 A 方案（App 内直导）落码。
> 需求：`docs/requirements/2026-12-28-列表头部收缩移植与导入卡顿验证.md`（R1–R7）。

## 0 历史查重（0-B / 0-C）

| 症状/需求 | 历史命中 | 归类 | 差异/复用 |
|---|---|---|---|
| 下载 tab 头部收缩移植到其他歌曲列表 | KB-0035（240pt + ease-out + 每帧只重算头部；r28→r30 17.4→40.4Hz 实测）、KB-0034（T50/T51 头部口径 / 连续子曲线 / AX 两态唯一）、KB-0016（overlay GeometryReader）、KB-0001（List 内 withAnimation 不驱动 scaleEffect）；提交 `d597d183`（T52 共享前身） | **同类扩展**（同一策略/状态直接复用到发现 hero 与收藏页） | 复用 `DownloadHeaderScrollPolicy`；把 `DownloadHeaderScrollState`/`DownloadsScrollCollapseObserver` 提为共享 `HeaderScrollCollapseState`/`HeaderScrollCollapseObserver`；新增共享 `HeaderCollapseTextBlock`（实测展开高度 → 紧凑高度连续插值 + 两态交叉淡变）；不另写策略/不补帧/不加 withAnimation |
| 导入全选停在系统选择器、不回调/无反馈 | KB-0012（asCopy:true C 方案；asCopy:false/.folder 本机 App 内文件不回调）、KB-0026（2026-12-28 17:16/17:17 asCopy 690 等待；空白 sheet）、KB-0034（T49 入口反转）、KB-0035（T53 已补等待态/取消/连续进度） | **旧问题同类变体**（T53 已补 App 侧状态，但系统复制阶段在选择器盖住时仍无法显示；App 无法提前关选择器） | 复用 `ImportEngine`/`LocalImportSourceLive` 同一条链（`acquire` 已支持 security-scoped URL）；本轮只做 asCopy:false 外部文件验证（diag 分支），不落产品口径；不恢复第二套导入引擎 |
| 历史闸为何没拦 | G36 T52 只钉下载页；发现列表/收藏页没有头部收缩锚点 | — | T54 增加 G36 锚点 + 红绿考试（共享状态/观察器/文字块、发现骨架只驱动 hero、各 hero/收藏页 collapse 与 AX 唯一） |

开工查 KB：`kb.py search 顶部 图标 收缩` → KB-0034/KB-0035/KB-0026/KB-0028/KB-0014/KB-0020/KB-0030/KB-0007；`kb.py search 导入 选择器` → KB-0026/KB-0012/KB-0034/KB-0011/KB-0021/KB-0023/KB-0029/KB-0008/KB-0030/KB-0033；`kb.py search asCopy:false` → KB-0012/KB-0026。已读 KB-0035、KB-0034、KB-0012、KB-0026 关键节。

## 1 允许改 / 不许动 / 影响面

- **允许改**：
  - 新增 `JZMusicUI/.../Discover/Shared/HeaderScrollCollapse.swift`（共享状态/观察器/文字块）；`DiscoverListScaffold.swift`（hero builder + 状态 + observer）；`DiscoverListControls.swift`（`DiscoverListTitleHeader` collapse + 紧凑行 + 紧凑尺寸常量）；
  - 发现榜单/详情：`ChartSongsScreen.swift`、`NewSongsScreen.swift`、`BiliChartScreen.swift`、`PlaylistDetailScreen.swift`、`NeteasePlaylistDetailScreen.swift`、`ArtistDetailScreen.swift`、`PlaylistDetailHero.swift`、`ArtistDetailHero.swift`；
  - 收藏页 `FavoritesScreen.swift`（大标题 + 头图卡片收缩）；`Library/MyPlaylists/ImportedPlaylistDetailScreen.swift`（ImportedPlaylistHero 收缩）；
  - `DownloadsScreen.swift`（仅把状态/observer 换成共享类型，行为/布局不变）；
  - 测试/闸：`UITests/DiscoverUITests.swift`（新增 `testChartHeaderCollapsesWithScroll`）、`tools/gates/g36_m8_10_contracts.py` + `_test.py`；
  - 版本/文档/证据：`Version.xcconfig`、需求/本计划、`CHANGELOG.md`、`docs/dev/HANDOFF.md`、`docs/knowledge/**`、`evidence/v3-M8-19/**`。
- **不许动**：旧线 `ios/`；导入产品入口/选择器参数（`asCopy:true`）——验证只在另开 diag 分支；`ImportEngine`/`LocalDedupe`/`IdentityEngine`/`LocalImportSourceLive`；`DocumentPickerLive` 产品版本；行组件 `SongRow`/`DownloadRow`；播放/搜索/网络引擎；用户 680 首库与 `Download_backup` 备份（已按授权删除）；发现首页/歌单广场/歌手大全/搜索页/最近播放头部。
- **影响面**：`HeaderScrollCollapseState/Observer` 被下载页、发现骨架（8 个页面）、收藏页共用（只改共享基础设施，不改变下载行为）；`DiscoverListScaffold` 的 `hero` 参数由 `Hero` 变为 `@escaping (CGFloat) -> Hero`（7 个调用点已同步）；`DiscoverListTitleHeader`/Hero 组件新增可选 `collapse` 参数（默认 0 保持兼容）。跨 3 个区域（Download/Discover/Library），UI 影响：DiscoverUITests / DownloadsUITests / FavoritesUITests（+ImportMetadata/FavoritesScrollMemory 映射名当前不存在，dispatch 明确给存在类）。

## 2 任务台账（唯一真源）

| ID | 任务 | 状态 | 改动文件 | 验证/证据 | 风险 |
|---|---|---|---|---|---|
| T54a | 需求/口径/计划；历史查重；允许改/不许动/影响面；判据 R1–R7 | 完成 | 需求文档、本计划 | 老板 19:15 原话；KB-0035/KB-0034/KB-0012/KB-0026 | — |
| T54b | 共享滚动收缩：`HeaderScrollCollapseState`（@Observable，走 `DownloadHeaderScrollPolicy.progress`）+ `HeaderScrollCollapseObserver`（iOS 18+ onScrollGeometryChange）+ `HeaderCollapseTextBlock`（onGeometryChange 实测展开高度、两态交叉淡变、AX 隐藏切层）；`DownloadsScreen` 切到共享类型（行为不变） | 完成 | `Discover/Shared/HeaderScrollCollapse.swift`、`Download/DownloadsScreen.swift` | G36 锚点 + 考试；CI verify-fast #62（78bd535d）gates/logic/adapters success（T54 版本编译前） | `onGeometryChange` iOS 16+ 签名/Xcode 16 编译需 CI 复验 |
| T54c | 发现列表骨架/标题/hero：`DiscoverListScaffold` hero builder + 状态 + observer（列表不读 collapse）；`DiscoverListTitleHeader` 收缩+紧凑行；`PlaylistDetailHero` 112→28；`ArtistDetailHero` 88→28；`ImportedPlaylistHero` 96→28；B 站只缩标题保留 tabs/期数；各页面把 collapse 传入 hero | 完成（真机 + CI） | 上述 7 个 screen + 3 个 hero + controls/scaffold | CI fast-ipa/ui-targeted（编译修复后重跑中）；G36 T54 锚点+考试本地通过 | 首页未改；iOS 17 无 onScrollGeometryChange 保持展开（residual） |
| T54d | 收藏页：`FavoritesHeaderContainer` + `FavoritesBanner`（大标题按行高压缩、96→28 心形头图、两态文字交叉淡变）；按钮行/搜索框固定；列表加 observer；紧凑态保留唯一 `screen.favorites`（两态 AX，`1637fe5c`） | 完成（真机 + CI） | `Library/FavoritesScreen.swift` | 同上；G36 T54 锚点+考试；`FavoritesUITests.testFavoritesHeaderKeepsPageIdentifierWhenCollapsed`（第 4 条） | 功能裁判发现收起后 `screen.favorites` 消失 → 修复并补闸/用例；r32 候选作废，新包见 §6 |
| T54e | 闸与考试：G36 T52 改为共享 `HeaderScrollCollapseState/Observer` 锚点；新增 T54 锚点（共享文字块、骨架只驱动 hero、各 hero/screen/收藏页/紧凑态 screen.favorites）与 **15 条 R15/T54 红例**（含收藏页收起后丢 `screen.favorites` 1 条）；同步 fake 源 | 完成 | `tools/gates/g36_m8_10_contracts.py`、`_test.py` | 本地 G36 gate + 考试全过（`local/g36-after-axfix.log`）；全量 gates 66/66（`local/gates-1637fe5c.log`） | — |
| T54f | UI 用例：`DiscoverUITests.testChartHeaderCollapsesWithScroll`（慢滚标题仍在+搜索框上移；继续滚到紧凑仍存在、搜索框可点；回顶恢复） | 完成（UI #62 2/0） | `UITests/DiscoverUITests.swift` | 历史 #60 32/1、#61 15/2（测试断言/等待问题）→ `734a7128` + `6f5a9552` 测试-only 修复（等数据行、阈值按实测上限 10pt）→ CI ui-targeted **#62**（run 52314798763，2 个方法）**2/0 / TEST SUCCEEDED**；`DiscoverUITests.swift` + `run_ui_tests.sh`/`ui_plan.py` Class/testMethod 精确子集 | 未重新跑整类 15 条；其余 13 条在 #60/#61 已通过且测试代码未改 |
| T54g | 版本/CI/真机：`Version.xcconfig` 2.5.18 (21) → 2.5.19 (22)；push `78bd535d`；verify-fast #62 success；fast-ipa #31/ui-targeted #59 编译失败（FavoritesScreen:257 ambiguous font）→ 修 `e9faaa70` 重派；取 IPA/签名安装；真机验证头部收缩 + 回归 | 完成（产品/真机）；UI #62 精确子集 2/0 | `Version.xcconfig`、`evidence/v3-M8-19/**` | verify-fast **#64**（run 52296952314，head e9faaa70）success；fast-ipa **#32**（run 52292655187）success → r32 2.5.19 (22) IPA 6,958,857 B sha `6410dbf0…` main 23,068,096 B `78bfb7fb…`；ui-targeted **#60**（run 52292667128，scope Discover/Downloads/Favorites）= **32 tests / 1 failure**：Downloads 14/0、Favorites 3/0、Discover 15 条中仅新增 `testChartHeaderCollapsesWithScroll` 失败（line 139 首段 40pt 慢拖在模拟器位移不足搜索框上移 <5pt）→ 该测试首段慢拖 40→80pt（commit `734a7128`，产品代码未改）；重跑 ui-targeted（scope DiscoverUITests）与 verify-fast 已派发（结果见 `ci/`）；r32 真机装（20:42:10）并截图验证：酷我热歌展开→40pt→紧凑→回顶（`r32-chart-*.png`）、B 站、酷我歌单、收藏页、下载回归（`r32-*.png`） | Artist 页等真机未拍；UI #60/#61 测试失败已由 734a7128/6f5a9552 修复，UI #62 精确子集 2/0；r32 真机截图见 evidence/v3-M8-19/device；r35（1637fe5c）仅候选未发布，被 r36/2.5.20 (23) 取代（见 v3-M8-20-plan，T60） |
| T55e | 老板口径：保持现状 B（导入不改；A 不落码）；同轮授权删除手机下载备份 `Documents/Download_backup` 释放空间 | 完成 | 无产品改动；证据 `evidence/v3-M8-19/device/delete-backup.log`、`Downloads-after-delete.json` | 删除前：`Data/Downloads.json` 680 条全部 `Download/Music/…`，Download/Music 680 个文件（`delete-backup.log`：localPath prefixes {'Download/Music/': 680}）；`Download_backup` 备份已授权删除；**备份原始文件数/大小未在本证据包留档（不引用未证数字）**；删除后：backup 不存在、Music 680、records 680、Download 目录仍 Music/Cover/Lyrics；`Downloads-after-delete.json` payload 680 条 | — |
| T55a | 导入卡顿取证：19:15 录屏逐帧 + 设备 `import.log` 时间线（picker.presented→callback 10s；点打开→回调 4–6s；回调后 acquire 2s + import 15s）；确认 App 侧无法提前关系统选择器/显示复制进度；历史 asCopy:false 只在 App 内文件测过 | 完成 | 本计划/需求、证据 `evidence/v3-M8-19/device/` | 录屏 `evidence/v3-M8-19/device/12-28_191532_1071060883.mov.mov`；`import-log-1915.txt` + `import-log-1915-timeline.txt`；关键帧 `recording-frames/` | — |
| T55b | 询问老板口径（A 内页直导 / B 保持 / C 验证），老板要求先真机验证 asCopy:false 外部文件；若失败停下商讨 | 完成（已确认验证方向） | 需求文档 §3 | ask_user_question 记录 | 未批准 A 落码 |
| T55c | 真机验证 asCopy:false 外部文件：另开 `diag/asCopy-inplace` 分支（`5f535d15`，2.5.20/23，仅改 asCopy:false）+ fast-ipa #33 success → r33 IPA；外部文件放 `蛋蛋不语` Documents（`jz-probe-song.mp3`=用户库内已有曲 3.6MB，HouseArrest 写入）；r32(asCopy:true) 对照同一文件 → callback 1、跳过重复 1 首、records 680（`import-log-tail.txt`：presented 12:21:42Z → callback 12:24:37Z；点击“打开”的时刻未留档，不能称“同秒”）；r33(asCopy:false) → 打开后 46s 无 callback、选择器停住 → 下滑取消（dismissed/cancelled）→ 已取消提示；清理外部文件、装回 r32 | 完成（**失败：asCopy:false 外部也不回调**） | diag 分支 `DocumentPickerLive.swift`（不合并）；证据 `evidence/v3-M8-19/diag/**` | 基线：`device/import-baseline-asCopyTrue/`（截图 + log tail）；diag：`diag/import-log-r33-diag-tail.txt`（13:09:07 presented asCopy=false → 13:11:36 dismissed/cancelled，无 callback）、`d2-picker.png`/`d4-probe.png`/`d5-selected.png`/`d6-after-open-04.png`/`d7-after-open-2s.png`/`d8-after-dismiss.png`、`install-r33-diag.log`、`reinstall-r32-after-diag.log` | **老板 21:30 选 B 保持现状（见 T55e / 需求 §6）；失败即停，不落产品改动** |
| T55d | KB/证据/收尾：KB-0035 追加 T54 共享化；KB-0012 追加 19:15 录屏 + asCopy:false 外部验证失败 + 老板选 B 保持现状 + 备份删除；证据包/CHANGELOG/HANDOFF | 完成 | `docs/knowledge/**`、证据、CHANGELOG、HANDOFF | `kb.py check` 35 张通过；`evidence/v3-M8-19/**`；`ci/ui-targeted-60*` + logs | UI #62（2 方法 2/0）+ 新最终包 UI #63（FavoritesUITests 4 条）已回填后收尾 |

## 3 验收判据（用户可观察）

见需求 §4 R1–R7。

## 4 测试计划（内环只跑受影响项）

- 本地：G36 gate + exam（已过）；`run_all.py` 全量（待复跑）；`check_pbxproj_v3.py`/旧线冻结/kb check（已过）。
- CI：verify-fast（gates/logic/adapters）；fast-ipa（编译 + 版本/嵌入闸）；ui-targeted（scope: DiscoverUITests DownloadsUITests FavoritesUITests）。
- 真机：安装 2.5.19 签名包 → 发现页酷我热歌/网易热歌/B 站榜/歌单/歌手页慢滑（录屏或逐帧截图）验证标题/封面收缩与搜索/按钮可用；收藏页同款；下载 tab 回归（原有 14 条 UI 用例 + 真机滚动无回归）。
- 导入验证：见 T55c；不改变产品入口。

## 5 KB 判定

- 开工查：KB-0035/KB-0034/KB-0012/KB-0026 命中并已读。
- **KB 本轮：已更新 KB-0035（T54 共享化：`HeaderScrollCollapseState/Observer` + `HeaderCollapseTextBlock` 实测高度 → 发现榜单/详情 8 页 + 收藏页）、KB-0012（T55：19:15 录屏/`import.log` 时间线 + r33 diag 真机实测 asCopy:false 外部文件也不回调，停下等 A/B）；`kb.py check` 35 张通过。**
  - **口径分清**：以上为产品实现轮（T54/T55）的 KB。**2026-12-28 交付/仓库展示收尾阶段**（发群 / README 重写 / Release）KB 判定：**未更新**（纯文档 / 发布整理，无新增根因 / 口径 / 修法；复用 KB-0035 / KB-0012 / KB-0026；`kb.py check` 仍 35 张通过）——不是“整个 M8-19 没更新 KB”。

## 6 交付与仓库重写（2026-12-28 夜）

> 老板原话：① 把最新包发到飞书群；② 把最新重构版更新到 GitHub 仓库，内容全部重写，展示重构后的架构，图文并茂、展示全部重要有价值的内容；③ 最新 Release 只发 IPA；先不管 Android/Windows，全部围绕最新 iOS 版本更新。

| ID | 任务 | 状态 | 证据 / 说明 |
|---|---|---|---|
| T56 | 把最新包发到飞书群并复核 | 完成 | 最终包改为 **r36 = 2.5.20 (23)**（产品提交 `6f58b89c` + 测试-only `cab98faf`）；r32（R5 作废）、r35（被 M8-20 取代）不发群；已发群 r36：message_id `om_x100b7c1e0b11f8a0df5a63e214c37f6`，`lark_fetch_verified=True`（`evidence/v3-M8-20/delivery/lark-send.json`、`lark-fetch-after-send.txt`） |
| T57 | 最新重构版推 GitHub main + 重写仓库展示（README/入口文档/架构图文/真机拼图） | 完成 | README 全面重写；`docs/images/v3/`（banner light/dark、architecture SVG+PNG、gallery-1/2、playback-flow）；重写 `docs/ARCHITECTURE.md`、`docs/QUICKSTART.md`、`docs/RELEASE.md`、`docs/FAQ.md`，新增 `docs/README.md`；旧端文档标注历史存档；全部数字切到 2.5.20 (23)/r36/6f58b89c/verify #68/UI #64（13/15 通过）+ #67（2 条适配后 2/0）+ #63（4/0）/fast-ipa #36/audit 16/16；docs/evidence 提交 `6d0679ac` 已 push（fast-forward `f0c4fb49 → 6d0679ac`，origin/main 与 fix/m811 同点）；终态 docs-only 提交在其上 |
| T58 | GitHub Release `v2.5.20` 只上传 IPA + 更新仓库 About | 完成 | `evidence/v3-M8-20/scripts/publish_github_release.py`（已修硬编码 r32 sha 缺陷：版本读 Version.xcconfig、SHA 读实际 IPA）；Release 说明 `evidence/v3-M8-20/delivery/release-notes.md`；资产仅 `JZ-Music-v2.5.20-6f58b89-r36-ios-unsigned.ipa`；Release `v2.5.20`（id `501263904`，https://github.com/thewonderfulkey/JZ-private-music-/releases/tag/v2.5.20）已创建，唯一资产 `JZ-Music-v2.5.20-6f58b89-r36-ios-unsigned.ipa` 6,960,575 B / sha256 `7daea03b…`（脚本断言仅 1 资产）；About description 已更新；tag 指 `6d0679ac`；r32/r35 未传 |
| T59 | 证据包（CI/真机/本地闸/双裁判/manifest）+ CHANGELOG/HANDOFF 收尾 + KB 判定 | 完成 | `evidence/v3-M8-20/`（README/ci/local/device/ipa/scripts/judge/manifest）；round1 判决归档 `evidence/v3-M8-19/judge/verdict-*-round1.json`；round1 must_fix 全部修正（R5=1637fe5c、README §7、无证数字/同秒删除、KB 口径、T54 状态/红例 15）；最终双裁判 round2：功能 PASS（`verdict-functional-round2.json`）、证据 PASS（`verdict-evidence-round2.json`；首轮 FAIL 5 项/次轮 FAIL 2 项已修并保留 fail1/fail2）；manifest 134 files / 13 criteria；KB 更新 KB-0034/KB-0035/KB-0012（无新增卡） |
| T60 | 最终复核：GitHub main/Release、飞书群消息、README 图片与链接、无 Android/Windows Release 资产 | 完成 | 终核见 HANDOFF §5/终核记录：main=最终提交、Release 仅 1 IPA 且 size/sha 一致、About 更新、lark_fetch 复核 r36、check_readme_links 0 坏链；交付记录 `evidence/v3-M8-20/delivery/*.json` |
