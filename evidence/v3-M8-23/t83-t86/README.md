# v3-M8-23 T83–T88 · 真机反馈修复证据（2026-12-30）

> 范围：老板 12:41–12:43 真机反馈 6 项（T83 标签居中、T84 标签自动丰富参考四平台、T85 播放模式默认列表循环+记忆、T86 助眠钢琴列表循环、T87 播放暂无音源自动恢复、T88 标签更多+技术标签补位）。
> 产品代码 head：`2cadc002`（fix/m811，已 push）；最终候选 r49（2.5.22 (29)）；本轮未升版本、未发 Release/飞书群、未做双裁判。

## 1 提交链（fix/m811）

| 提交 | 内容 | 包 |
|---|---|---|
| `0d023309` | T83–T86 标签居中+五类配色+四平台自动标签+播放模式单一真值+钢琴列表循环 | — |
| `5f3c73ca` | 拆分曲风胶囊表达式过编译 + 模式恢复单测 + T83–T86 需求/KB/计划 | r47 |
| `9062eae4` | T87 标签补全让位播放解析 + 解析瞬态自动重试；T88 技术标签补位 | r48 |
| `2cadc002` | 拆 `PlaybackEngine+ResolveRetry.swift` 过 G06 | r49 |

r49 IPA：`JZ-Music-v2.5.22-2cadc00-r49-ios-unsigned.ipa`，7,362,763 B，sha256 `ed18e053ab7d2f19cb737656788e0cb504f3e3149cae44646638c2fac75bb9fd`（签名包已装真机 iPhone 15，安装日志 `device/install-r49-sign.log`）。

## 2 逐项实现与真机验证

- **T83 标签居中**：`JZUI/FlowLayout.swift` 加 `RowAlignment`（默认 leading，保持搜索历史不变）；`CoverPane.swift` 标签行传 `.center`。真机 r48 截图实测标签行中心 vs 画面中心：BESTie 589.0 vs 589.5（Δ=-0.5px）、海阔天空 588.0 vs 589.5（Δ=-1.5px）；`device/measure-bestie.json`、`device/measure-hkt.json` 均 `pass:true`；截图 `device/r48-player-5tags-kbps.jpg`、`device/r48-player-fresh-resolve-5tags.jpg`，旧对照 `device/before-r45-player-left-tags.jpg`。
- **T84 标签自动丰富**：`JZCore/GenrePlatformTags.swift`（QQ genre/language/time_public、酷狗 language、网易 publishTime/tags + 核心覆盖）、`GenreStore` 多来源合并（`externalSources`，新增 `GenreSource.qq/.kugou/.netease`）、`PlatformGenreLookups`（复用 SearchEndpoints/四平台解析器/IdentityEngine；403/429 不重试）、`AppContainer+Genre`（Last.fm→iTunes→QQ→酷狗→网易）、`GenreModel` 来源展示、`CoverPane` 五类配色。真机 r47/r48：BESTie 自动 `舞曲/韩语/2010年代`（QQ），海阔天空 `粤语流行/1990年代/流行/粤语`（iTunes+QQ）；`device/GenreStore-after-r48.json`、`device/GenreStore-before-r48.json`、r47/r48 截图。
- **T85 播放模式默认列表循环+记忆**：修 `PlaybackReducer.restore` 用旧快照 `mode` 覆盖 `SettingsStore.playMode` 的双真值（模式单一真值）。真机 r48：listLoop→tap 变 shuffle→杀进程重启仍 shuffle→3 taps 回 listLoop→重启仍 listLoop；r49 安装后仍 listLoop；`device/t85-play-mode.json`。
- **T86 助眠钢琴列表循环**：`SleepPianoQueue.next/advance` 回绕，只有手动停/定时/失败/空队列停；真机 r47 临时 2 首快照：toki 1/2→opus 2/2→toki 1/2 仍播放（测后恢复 167 首）；`device/t86-piano-1of2.jpg`、`device/t86-piano-2of2.jpg`、`device/t86-piano-loop-1of2.jpg`、`device/SleepPiano.backup.json`。
- **T87 播放暂无音源**：根因=T84 曲风外部补全在切歌瞬间与取流抢网络 + 解析阶段 noSource 无自动重试；修=`GenreModel` 等 `playing/paused` 才外部补全 + `PlaybackEngine` 解析瞬态 1 次 800ms 自动重试（403/429/离线/取消/身份拒绝不重试）。真机 r47 复现失败 → r48 清掉该曲 GenreStore/Media cache 后 fresh resolve 1s 成功（qq.luoyue，无重试页）；诊断 `device/diagnostics-r47-failure-then-retry.txt`、`device/diagnostics-r48-fresh-resolve.txt`。自动重试分支由单测覆盖，真机未强制触发。
- **T88 标签更多+技术标签补位**：`PlayerTechnicalFacts.swift`（容器/码率/平台/品质/已下载，与 SourceSheet 共用）；内容标签不足 5 时补技术标签，不写假值、不新增请求。真机 r48 BESTie 5 标签含 `MP3/320 kbps`，海阔天空 5 标签；r49 仍 5 标签；截图 `device/r48-player-5tags-kbps.jpg`、`device/r48-player-fresh-resolve-5tags.jpg`、`device/r49-player-5tags.jpg`。

## 3 本地判据

- Core：`verify.sh --core-only` **1920 / 0 failures**（基线 1910 → 1920；新增 4 条解析重试 + 模式恢复单测）；日志 `build/verify-logic.log`。
- adapters：`verify.sh --adapters-only` **52 / 0 failures**（基线 47 → 52）；日志 `build/adapter-tests.log`。
- 静态闸：CI verify-fast #92 gates **66/66** 绿；本地最终拆分后单独 G06 通过（本地全量 gates 最终日志未单独收集，以 CI #92 为准）。

## 4 CI（产品 head `2cadc002`）

- verify-fast **#92 success**（run `52696051309`）：gates 66/66 + logic **1920/0** + adapters **52/0**；证据 `../ci/verify-fast-92-run.json`、`../ci/verify-fast-92-jobs.json`、`../ci/verify-fast-92-job-*.txt`。
- fast-ipa **#49 success**（run `52696055092`）：r49 IPA 构建/audit 通过；证据 `../ci/fast-ipa-49-run.json`、`../ci/fast-ipa-49-jobs.json`、`../ci/fast-ipa-49-job-fast-ipa-*.txt`。
- 历史：verify-fast #91（`9062eae4`）gates 失败 G06（PlaybackEngine 459 行）→ 拆 `PlaybackEngine+ResolveRetry.swift` 后 #92 绿；fast-ipa #48（`9062eae4`）success 用于 T87/T88 真机。

## 5 未验 / 边界

- 自动重试真机未强制触发（引擎/策略单测覆盖）；UI 回归（PlayerUITests）本轮未跑。
- 酷我公开搜索无逐曲标签字段、`musicInfo` 需登录（按红线未绕过）→ 酷我不做逐曲标签。
- 标签是平台字段子集，情绪/乐器只有 Last.fm（无 key 零请求）；当前用技术标签补到 5 个，不猜。
- 未升版本号/未改 CHANGELOG/未发 Release/未发飞书群/未做双裁判（本轮无 Release 交付）。
- **KB**：新增 KB-0045（T83/T84）、KB-0046（T85）、KB-0047（T87）；更新 KB-0043/0044/0032；`python tools/dev/kb.py check` 47 张通过。
