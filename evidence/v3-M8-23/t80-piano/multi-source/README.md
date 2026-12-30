# T80 续做 · 多源 5 个公开钢琴歌单 + 换一批（2026-12-30）

## 1 范围

- **5 个公开助眠/轻柔钢琴歌单**（全部 `curated=true`，人工精选，A1 匿名只读 200）：
  - 网易 `12543759330`《【纯音乐】钢琴治愈助眠》（最小切片已有，先前 `../summary.json` 已证 200 / trackCount 168）
  - 网易 `9390820200`《助眠欧美钢琴 | 流行舒缓节拍伴你入睡》（本会话新探测 200 / trackCount 40）
  - QQ `7796524496`《舒缓助眠｜带您进入梦乡的钢琴曲》（先前 `../summary.json` 已证 200 / payload 30 首）
  - QQ `6995718306`《钢琴纯音：工作后的解压良药》（本会话新探测 200 / payload 33 首）
  - 酷狗 `8873779`《「安静时光」舒缓钢琴曲畅享愉悦心情》（本会话新探测 200 / 26 首）
- **多源刷新**：`SleepPianoCatalogStore` 按源顺序串行取数（每源 1 次 `fetchPublicDraft`，不并发、不重试）；
  每源过滤后按「第 N 首轮询交错 + TrackID / `IdentityEngine` 录音身份去重」合并、截断 200。
  `SleepPianoSnapshot.sourceID` 改存源配置指纹（`SleepPianoCatalog.fingerprint`）——TTL 内源配置增删也会失效重拉（旧单源快照升级即重拉）。
  部分源失败跳过该源仍用成功源刷新；全部失败/过滤后为空保留旧快照并冷却 1h；任一源 403/429 立即中止本轮并冷却；
  本地 busy/取消整轮中止且不冷却。
- **换一批**：`SleepPianoPolicies.batchSize = 60`；`SleepPianoQueue.nextBatch` 在当前队列顺序内跳到下一批开头、批末回开头；
  池不足两批退化为下一首、单曲/空池无操作；**不重新请求歌单**（只对新当前/下一首各取流 1 次，与跳过同口径）。
  UI：钢琴分类状态行与钢琴弹层各增「换一批」按钮（`sleep.piano.nextBatch` / `sleep.piano.sheetNextBatch`）。
- **明确不做**（按需求文档 §3.3/§7）：下载/内嵌/写标签/离线整曲缓存；自定义组合含钢琴、锁屏下一首不在需求文档，本轮未做、待老板另行拍板。

## 2 只读探测（请求预算与红线）

- 方法：`probe_sources.py`，3 个新候选各 1 次匿名 GET、顺序、间隔 1.5s、不重试、不带 Cookie/token；遇 401/403/429/5xx 立即停止后续目标。
- `probe_kugou_info.py`：酷狗同一目标第 2 次（也是最后一次）GET `special/info`（适配器会先调它；确认不是 403/429）。
- 结果（`summary.json` / `info-summary.json`，原始响应 `raw-*.json`）：

| 目标 | HTTP | 名称/规模 | 备注 |
|---|---|---|---|
| 网易 `9390820200` | 200 | 助眠欧美钢琴 \| 流行舒缓节拍伴你入睡；trackCount 40，payload 10 + trackIds 40 | `code=200` |
| QQ `6995718306` | 200 | 钢琴纯音：工作后的解压良药；payload 33 首 | `code=0` |
| 酷狗 `8873779` | 200 | 26 首（`data.info`）；`status=1` | 第 2 次 `special/info` 也 200 / 26 首 |

本会话外部请求共 4 次（3 个新目标各 1 次 + 酷狗同目标 info 第 2 次）；均 200，未触发停止条件。

## 3 落码与本地判据

- 代码提交：`f8b0ce0f`（`feat(v3-M8-23): T80 助眠钢琴多源 5 歌单 + 换一批（池内轮换不联网）`）。
- 允许改：`JZCore/SleepPianoRules.swift`、`JZCore/Policies/{SleepPianoPolicies,SleepCopy}.swift`、`JZDomain/Sleep/{SleepPianoModels,SleepPianoCatalogStore,SleepEngine+Piano,SleepPorts}.swift`、`JZMusicUI/Features/Sleep/{SleepModel,SleepPianoSheet,SleepPianoTile}.swift`、测试、`tools/dev/test_baseline.txt`。
- 未动：旧线 `ios/`、`android/`、`desktop/`；搜索/身份/取流/播放/混音/白噪音/用户库；未 `git add -A`。
- 定向测试：`swift test --filter SleepPiano` → **26 tests / 0 failures**（日志见 `local-core.log` 与本次运行记录）。
- 全量本地：`verify.sh --core-only` → **1942 / 0 failures**（基线 1933 → 1942，+9）；`verify.sh --gates-only` → **66 / 66**（33 闸 + 33 考试 + pbxproj + 旧线冻结）。日志 `local-core.log`。
- 新增测试：
  - `SleepPianoRulesTests`：`merge` 轮询交错 + 同录音跨平台去重；截断 200；`nextBatch` 批跳/回绕/单批退化/单曲空池。
  - `SleepPianoCatalogStoreTests`：目录 3–5 源、唯一 id、链接可被唯一 `PlaylistLinkRules` 识别；源配置指纹失效重拉；403/429 立即停后续源；busy 不冷却；部分源失败保留成功源；TTL 内不联网；失败冷却。
  - `SleepPianoEngineTests`：换一批跳到下一批开头、只读本地快照（`refreshCalls` 不增）、只对新的当前+下一首取流、白噪音继续。

## 4 CI

- verify-fast **#95 success**（run `52713467391`，head `f8b0ce0f`）：gates 66/66 + logic **1942/0**（基线 1942）+ adapters 52/0；run/jobs/log 归档 `ci/verify-fast-95/`。
- fast-ipa **#52 success**（run `52713471404`，head `f8b0ce0f`）：产物 `JZ-Music-v2.5.22-f8b0ce0-r52-ios-unsigned.ipa` **7,440,425 B**，sha256 `b22c2f70b8ef086dddfbcd9110e224e63775068e9e85bc18bcd3b1478c292f7f`；run/jobs/log 归档 `ci/fast-ipa-52/`。
- ui-targeted **#89**（scope `SleepUITests`，run `52713620110`）：结果见收尾记录/CI 归档。

## 5 真机（iPhone 15 / iOS 27.2.1；r52 已签名安装 16:48:05）

- **安装**：`qn_sign.py pipeline` 签名安装成功（`device/install-r52-sign.log`；签名包 `JZ 音乐_2.5.22_20261230164745.ipa` 7,646,186 B）。
- **升级即重拉 5 源快照**：进入助眠页后 16:48:26 `Documents/Data/SleepPiano.json` 更新（49,165 B）：
  - `sourceID = netease-12543759330,netease-9390820200,qq-7796524496,qq-6995718306,kugou-8873779`（源配置指纹）；
  - `sourceName` 为 5 个歌单名；`tracks` **200**（合并后达到上限）；平台分布 **netease 111 / qq 63 / kugou 26**；
  - 前 5 首按源轮询交错：`toki`（网易源1）→`Endless Love`（网易源2）→`Nocturne No. 2 in E-Flat Major…`（QQ 源1）→`深夜的思绪`（QQ 源2）→`花海 (纯音乐钢琴版)`（酷狗）——多源合并与轮询生效。完整快照 `device/sleep-piano-after-multisource.json`（脱敏摘要见 `device/device-summary-2026-12-30.json`）。
- **换一批（不重拉歌单）**：
  - 起播 `toki — hideyuki hashimoto`（`1/200`，`device/r52-piano-playing-1-of-200.png`）；
  - 点「换一批」→ `Waves That Sound Like You — BigRicePiano`（`61/200`，`device/r52-piano-nextbatch-61-of-200.png`）；`SleepPiano.json` mtime 仍为 16:48:26；Media 缓存（100 个文件，LRU 不变）新增恰为当前+下一首 `netease_1814460094.*` + `netease_1312097701.*`（`media-cache-before/after-first-nextbatch.txt`）；
  - 打开「雨 → 大雨」后混音条「正在播放（2）大雨 + 助眠钢琴」（`device/r52-piano-plus-rain.png`）；再点「换一批」→ `Before You Left — Yehezkel Raz`（`121/200`），混音条仍两层（`device/r52-piano-nextbatch-121-of-200-with-rain.png`）；`SleepPiano.json` mtime 仍不变；Media 缓存新增恰为 `netease_1408854372.*` + `netease_569688251.*`（`media-cache-after-second-nextbatch.txt`）。
  - 弹层截图 `device/r52-piano-sheet-with-nextbatch.png`：标题/当前/下一首/音量/下一首/换一批/播放模式/关层均可见、无溢出。
- **收尾**：关闭弹层 → 点混音条重置（两层关闭，`device/r52-after-reset.png`）→ force-kill（PID 61877/61875）。
- **数据安全**：`Downloads.json` 681 条、payload canon sha256 前后均为 `2179c0d8…`（仅信封 `savedAt` 被 App 重写）；`ImportedPlaylists.json` 文件 sha256 `e434392d…` 与旧证据一致；未下载、未写标签、未改用户歌单。
- **未验/边界**：
  - 源内容精选按需求只做元数据过滤（时长/负关键词/去重），未做音频分析；歌单若被平台改/删，依靠 TTL + 旧快照回退；
  - 未做自定义组合含钢琴、锁屏下一首（不在需求文档，待老板另行拍板）；
  - 全量 200 首末尾回绕/定时淡出仍由既有单测与上一轮 r40 定时真机证据覆盖（本轮只验多源与换一批）；UI-targeted 结果见收尾。
