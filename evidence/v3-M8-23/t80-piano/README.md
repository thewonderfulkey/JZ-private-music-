# T80 A1 · 公开助眠钢琴歌单只读可达性探测（2026-12-30 00:24）

- 方法：`probe_public_playlists.py`，**每平台 1 次匿名 GET、顺序、不并发、不重试、不带 Cookie/token**；遇到 401/403/429/5xx 会停止后续平台。本次共 2 次外部请求。
- 结果（`summary.json`，原始响应 `raw-netease.json` / `raw-qq.json`）：

| 平台 | 歌单 | HTTP | 备注 |
|---|---|---|---|
| 网易 | `12543759330`《【纯音乐】钢琴治愈助眠》 | 200 | `trackCount=168`；v6 详情 payload 只带 10 首 tracks + trackIds（完整曲目需按现有引擎补 `song/detail` 批量请求，本次未做） |
| QQ | `7796524496`《舒缓助眠｜带您进入梦乡的钢琴曲》 | 200 | payload 30 首（`code=0`）；无登录可读 |

- 结论：A1「公开歌单无登录/无 token 可被现有公开歌单端点读取」在网易、QQ 两个候选上成立（HTTP 200、返回歌单元数据/曲目）；未登录、未绕过任何风控，未触发 403/429。
- 注意：
  - 只是**可达性**探测，不等于最终初始歌单名单（还需人工筛选“助眠/轻柔、不越听越嗨”的 3–5 个源；本次没有对 QQ 曲目字段做完整解析，`songname` 在原始 JSON 的字段名需按现有 QQ 适配器核对）。
  - 后续实现 T80 的 TTL 刷新必须复用唯一 `PlaylistImportEngine`（引擎自身会做分页/批量详情的既有请求），不能扩大成本地刷全量或绕过风控。

---

# T80 助眠钢琴最小切片 · 实现与验证证据（2026-12-30）

## 1 范围（已完成的最小切片）

- `SleepCategoryID.piano` + 助眠页「钢琴」分类（9 分类；静态环境音仍 84 条不变）。
- 1 个公开源：网易 `12543759330`《【纯音乐】钢琴治愈助眠》（配置在 `SleepPianoCatalog.sources`，`curated=true`）；复用时唯一 `PlaylistImportEngine` 四平台适配器（新增只读 `fetchPublicDraft`，不写用户 `Data/ImportedPlaylists.json`）。
- `SleepPianoCatalogStore`：`Data/SleepPiano.json` 快照、TTL 24h、过期刷新、失败/空/过滤后为空保留旧快照、失败冷却 1h（busy/取消不冷却）；进助眠页/切到钢琴/首次点开触发。
- 纯规则：`SleepPianoRules`（时长 45s–12min、负关键词整词/子串、去重、精选源信任主题）、`SleepPianoQueue`（顺序/随机、不单曲循环、末尾 `advance()==false` 停钢琴层）。
- 引擎（唯一 `SleepEngine` 内独立钢琴层）：与白噪音同公式的等响度 trim/单层音量/30s 淡出/定时/保留态/暂停恢复/让位；`SleepPianoPlayerLive`（AVPlayer，非循环，播完/失败事件）。
- 只缓存当前/下一首：只对当前+下一首调用唯一 `StreamEngine.resolve`（预取结果复用避免重复请求）；不下载、不进下载库、不写标签。
- UI：同款助眠卡/迷你滑杆/音量弹层（无下载入口）、当前曲/下一首/顺序随机/位置、混音条摘要含钢琴；`钢琴`分类隐藏整类下载；钢琴打开时隐藏保存组合（避免存出缺钢琴的组合）。
- 明确不做：3–5 个源、换一批、自定义组合包含钢琴、下载/内嵌/写标签、离线整首缓存库、锁屏下一首。

## 2 提交

- 代码/测试：`1d30f273`（最小切片主体）→ `5f3dee52`（busy/取消不冷却 + 钢琴打开隐藏保存组合；最终代码 head）。
- 本地判据：`verify.sh --core-only` **1910 / 0 failures**（基线 1892 → 1910，+18：`SleepPianoRulesTests` 6、`SleepPianoCatalogStoreTests` 4、`SleepPianoEngineTests` 7、`PlaylistImportEngineTests` 1）；`verify.sh --gates-only` **66/66**（33 闸 + 33 场考试；G01/G06/G23/G26 等）。日志：`local-core.log`；gates 日志见 CI `verify-fast-88-job-gates-*.txt`。
- KB：新增 **KB-0044**（`docs/knowledge/paths/KB-0044-sleep-piano-playlist-layer.md`；`python tools/dev/kb.py check` 通过，44 张）；`docs/dev/v3-M8-23-plan.md` §17。

## 3 CI（最终代码 head 5f3dee52）

- verify-fast **#88**（run id `52675277988`）**success**：gates 66/66 + logic **1910/0**（基线 1910）+ adapters **47/0**（基线 47）。证据：`evidence/v3-M8-23/ci/verify-fast-88-*`。
- fast-ipa **#45**（run id `52675282332`）**success**：`evidence/v3-M8-23/ipa/JZ-Music-v2.5.22-5f3dee5-r45-ios-unsigned.ipa`（7,331,763 B，sha256 `766bee4f…`，`audit-fast-ipa-45.json` 通过）。证据：`evidence/v3-M8-23/ci/fast-ipa-45-*`。
- ui-targeted **#88**（run id `52675286642`）**success**：`SleepUITests` **3 tests / 0 failures / TEST SUCCEEDED**（`testSidebarEntryOpensSleepWithoutPlaceholder` 153.013s、`testSidebarImportEntryOpensImportPlaylistScreen` 105.831s、`testThreeLayersMixBarAndPerLayerVolume` 108.239s；`evidence/v3-M8-23/ci/ui-targeted-88-*`）。

## 4 真机（iPhone 15 / iOS 27.2.1；最终包 r45 = 5f3dee52）

- 安装：r45 全能签签名 + pymobiledevice3 安装（`device/install-r45-sign.log`，12:16:02 `Installation succeed`）；首轮功能验证用 r44（1d30f273，12:03:50 安装，`device/install-r44-sign.log`）。
- 歌单刷新与缓存回退：
  - 首轮（r44）首次进助眠页，`prefetch(.piano)` 经唯一 `PlaylistImportEngine.fetchPublicDraft` 拉取网易精选源 → `Documents/Data/SleepPiano.json` 生成（40,049 B，**167 首**，`sourceID=netease-12543759330`，`tracks[0..2]=toki/opus/aqua`；证据 `device/sleep-piano-after-prefetch.json`）。
  - r45 重装后启动并进入助眠页，`SleepPiano.json` mtime 保持 `12:06:42` 不变（TTL 24h 内不联网、复用本地快照）；点钢琴后立即显示 `toki — hideyuki hashimoto`（`1/167`），见 `device/r45-piano-playing.png`。
- UI（r45）：钢琴分类胶囊/同款卡/迷你滑杆/下一首/顺序/位置/混音条摘要与现有助眠一致（`device/r45-piano-playing.png`、`device/r44-piano-category.png`）；无下载入口（钢琴分类下菜单无整类下载）。
- 与白噪音叠加（r45）：钢琴播放中打开「雨 → 大雨」，混音条显示 **「正在播放（2）大雨 + 助眠钢琴」**（`device/r45-piano-plus-rain.png`）；两者同时处于播放态。
- 系统音频取证（r44 同代码路径；`audio/`）：
  - 钢琴单独 8s：RMS **0.113**，频谱质心 745 Hz，>4k 能量比 **0.0**（`piano-only.*`）。
  - 大雨单独 8s：RMS **0.039**，质心 2218 Hz，>4k 能量比 **0.1735**（`rain-only.*`）。
  - 钢琴+大雨同时 8s：RMS **0.090**，>4k 能量比 **0.0222 > 0**（含大雨高频噪声特征，同时处于两层的混音输出）；`both.*`、`features.json`。
  - 还录了「两层→点掉大雨→钢琴继续」的 12s 连续流（`transition-both-to-piano.*`、`transition.analysis.json`）。
- 下一首（r45）：点「下一首」→ 当前曲变 `opus — 坂本龍一`、位置 `2/167`，大雨层继续播放（`device/r45-piano-next.png`）。
- 只缓存当前/下一首：
  - 起播前 `Library/Caches/Media` 100 个文件；起播（toki）+ 预取下一首（opus）后仍 100 个文件，但新增恰为 **`netease_28679443.mp3/.json`（toki）** 与 **`netease_500014.mp3/.json`（opus）**，旧 LRU 淘汰 2 首（`device/media-cache-before.txt` / `media-cache-after-first.txt` 对比；两文件 stat 4.2MB/10.6MB）。
  - 下一首到 opus 后缓存文件数仍 100（仅当前/下一首进入，无整单缓存）；`SleepPiano.json` 167 首 ≠ 缓存 167 首。
- 未进下载库/未改用户文件：
  - `Downloads.json` 681 条不变、`Documents/Download/Music` 681 个文件不变；
  - `ImportedPlaylists.json` 前后 sha256 均为 `e434392d…`（`device/before-imported-sha.txt`；只读取数不写用户歌单）；
  - `GenreStore.json` 仍为 `{"payload":{},"savedAt":820292237.106356,"schema":1}`。
- 收尾：点混音条重置 → 两层层关闭（`device/r45-after-reset.png`）；App 已 force-kill；`SleepPiano.json` 为 T80 自身缓存，留在设备（非用户文件）。

## 5 逐条判据对照

| 判据（plan §17.3） | 结果 | 证据 |
|---|---|---|
| 1 钢琴分类胶囊 + 同款卡（无下载） | 通过 | `r44-piano-category.png` / `r45-piano-playing.png`；CI SleepUITests #88 3/0 通过 |
| 2 点击起播/当前曲/音量/下一首/顺序随机 | 通过（设备验证起播/当前曲/下一首；音量/顺序随机由引擎单测覆盖） | `r45-piano-playing.png` / `r45-piano-next.png`；`SleepPianoEngineTests` |
| 3 与白噪音叠加/共用音量淡出定时/retained | 通过（设备叠加+双路音频；音量/淡出/retained 由单测覆盖） | `r45-piano-plus-rain.png`、`audio/*`、`SleepPianoEngineTests` |
| 4 不单曲循环/播完停钢琴层/白噪音继续 | 通过（单测；设备以手动下一首 + 重置验证状态） | `SleepPianoEngineTests.testItemEndAdvancesAndStopsAtEndWhileWhiteNoiseContinues` |
| 5 失败回退/空/离线提示不拖垮白噪音 | 通过（单测覆盖 TTL/失败/冷却/离线） | `SleepPianoCatalogStoreTests` / `SleepPianoEngineTests.testPianoFailureShowsNoticeAndKeepsWhiteNoisePlaying` |
| 6 只缓存当前/下一首、不进下载库/不写标签 | 通过（设备缓存 diff + 下载库/用户文件 hash） | `device/media-cache-*.txt`、`before-imported-sha.txt`、§4 |
| 7 本地 Core + 静态闸 + 真机 | 通过（Core 1910/0，gates 66/66，CI verify-fast #88 + fast-ipa #45 + 真机 r45） | §2/§3/§4 |

## 6 未验 / 已知边界

- 播完末尾（167 首走完）在设备上未实走（需数小时）；由引擎单测（队列末尾停层、白噪音继续）覆盖。
- 定时 1 分钟 + 30s 淡出在设备上未另跑一轮（与音乐/白噪音共用同一 `SleepEngine` 定时/淡出状态机，既有 T78 真机定时证据 + 本轮单测 `testPianoAndNoiseShareVolumeFadeTimerAndRetainedResume` 覆盖）。
- 断网/歌单 403/429/空在设备上未断网重放（`SleepPianoCatalogStore` 单测覆盖：TTL 内不联网、过期刷新、失败/空保留旧快照且冷却不自动重试）。
- 只缓存当前/下一首的语义：钢琴本身只对当前+下一首发起 resolve/写缓存；共享 `MediaCacheLive` 仍按既有 LRU 保留旧条目（不额外建第二缓存）。
- 切片外（未做）：3–5 个歌单源、换一批、自定义组合包含钢琴、下载/内嵌/写标签、锁屏下一首、独立裁判（本轮无版本号/最终候选/Release）。
