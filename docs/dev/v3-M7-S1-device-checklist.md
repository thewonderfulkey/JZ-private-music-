# M7 片 1 真机走查清单（识曲：单按钮 / 双通道 / 结果卡 / 其它版本 / 历史 / 权限 / 离线）

> 状态：**v1.0 真机前定稿（2026-12-16；待机主接手机，真机轮次由下一段会话执行）**。本清单是「真机前停止线」交付物：把**必须真机**的判据（`docs/dev/v3-M7-plan.md` §1 S1-14、§6 草案）拆成可直接照跑的轮次、场景、快照与机器判据；`tools/dev/evidence_v3.py` 的 `device/recognize` entry 逐项核本清单 §5 的 checks。**真机执行结果回填 §8**。
> 目标：按 `docs/dev/v3-M7-plan.md` §0.1 R1–R16、§1 S1-1~S1-14，用一台真机把识曲全链逐条取证（FR-REC-001~011、FR-PLAY-014、FR-SET-005、FR-FAV-006、NFR-PRIV-002、E7、D-01/D-04/D-16/D-24）。
> 真机：iPhone 15（iOS 27.2.1）；被验包 = S1 最终代码`099da8fb`（CI run #66）的 CI 未签名包（`evidence/v3-M7/ipa/JZ-Music-v2.5.0-099da8f-r66-ios-unsigned.ipa`；**版本仍 2.5.0 (1)**），全能签签名后安装（保留旧数据）。
> 设备操作串行：全部 `--lease lead-mtc`；同一时间只跑一个 `mtc_runner`；每轮先 `device_kill_app.py`（同时清诊断内存 ring，防止上一轮事件串进本轮）。
> **证据目录**：`evidence/v3-M7/device/recognize/<轮>/`（下表轮次名即目录名）。`manifest.json` 的 `criteria` 含 `device/recognize`（`--device-slices recognize` 只收本片，不混 S2/M6 旧证据）。
> **时间链**：代码 commit/push → CI 四 job 绿 → 取包签名装真机 → 跑轮次；**所有轮次/快照/报告/diff 的 `captured_at` 必须 ≥ 被验代码 `git.commit_time`**。`device_recognize_entry` 把全部 `captured_at` 的最早时间挂到 `log_mtime`，由 `evidence_v3.main()` 的时间顺序铁律强制（早于 commit → 整条 `device/recognize` 判红）；`manifest` 里同时输出 `first_captured_at` / `last_captured_at` 供裁判核对。证据提交在代码之后。
> **真机 vs 模拟器分工**：真机按本清单（真实麦克风/真实双通道/真实权限/系统设置/飞行模式/外放声源）；**Demo 场景变量**（`JZ_RECOGNIZE_SCENARIO` = `ok/clip/cover/singer/nomatch/channelfail/noperm/quiet/single`、`JZ_RECOGNIZE_TICK_MS`、`JZ_RECOGNIZE_SINGLE_CHANNEL=1`、`JZ_RECOGNIZE_RESET_HISTORY=1`，兼容旧名 `JZ_RECOGNIZE`）**只对 DEBUG + `JZ_DEMO=1` 生效，真机 Release 包不认** → 全部自动轮（r1..r8）用外部声源真实识曲，不能靠场景变量造结果；上述场景由 `UITests/RecognizeUITests.swift`（12 条）与 `swift test` 覆盖，作为真机的互补证据（见 §6、`judge-v3.md`）。
> **请求预算（红线）**：整个真机片 ≤10 次完整识别尝试（会发外部通道请求的尝试），顺序执行、不并发、不重试；遇 429/403/验证码/风控立即停并如实记录（不换方法重试）。详见 §0.5。

## 0 准备（真机阶段；USB 在线）

### 0.1 取包 / 签名 / 装包 / 基线快照

```powershell
# 0) 取 S1 最终包（CI 四 job 全绿）→ 签名 → 安装（保留旧数据）
py -3.14 tools/dev/ci_fetch_v3.py --sha 099da8fb --round v3-M7 --require-success
py -3.14 tools/dev/qn_sign.py pipeline "evidence/v3-M7/ipa/<ipa 文件名>" --out build/signed

# 1) 杀 App（确保无内存诊断残留）→ pre 基线快照
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/pre/snapshot.json
```

**pre 基线必须满足**（不满足先清/记录后重拍；`pre_baseline` 会核）：
- `settings.values.recognizeSeconds == 12`、`appearance == "system"`；
- `recognize_history.count == 0`（`titles == []`；`present` 可 false 或 true-with-[]）；
- `search_history.count == 0`、`recent_plays.count == 0`；
- `favorites.titles` 非空（M6 S2 收尾后应为 `["你比从前快乐"]`；记录实际值，cleaup 对齐）；
- `legacy.downloads_sha256` 非空、`legacy.file_counts["Download/Music"]` 记录实际值（旧版数据不动）；
- `audio_files.present == false`、`unexpected == []`、`recording_only_in_known == []`、`scan_errors == []`；
- `caches.discover.present == false`、`caches.images.present == false`、`caches.url_cache.present == false`（若 M6 收尾后仍有缓存：先跑 `device_discover_evidence.py --clean-cache` 再重拍 pre）。
- 基线非 0（例如上次走查残留了识曲历史/最近/搜索）：**先清**（设置→数据 清空、恢复 12 秒/跟随系统），再拍 `pre`；不要带着脏基线开跑。

> 工具只是只读；清理/复原只走 App 设置页（`M7_REC_CLEANUP.json`）与 `device_discover_evidence.py --clean-cache`（只删发现页测试缓存）。

**真机首跑发现（2026-12-16；已回填场景/工具，均不改产品代码）**：
1. **自动续播会污染「最近播放=0」**：App 启动会按 `Documents/Data/PlaybackSnapshot.json` 自动续播；清空「最近播放」后若后台切歌，会把新歌再写进 `RecentPlays.json`（首跑 pre 曾因此 recent=1「于是」）。→ `M7_REC_CLEANUP.json` 启动后先点 MiniPlayer 暂停 `(0.772,0.855)`（`cleanup-pause-playback`）再清数据；pre/post 快照前 `device_kill_app.py`。实测重跑 cleanup 25/25 PASS、pre recent=0。
2. **旧版 v2 遗留缓存不是识曲录音**：容器内 `/Library/Caches/Heartbeat`（6 个，mtime 2026-12-12）与 `/Library/Caches/SleepSounds`（3 个，mtime 2026-11-25）是旧版心动/助眠缓存，早于 v3 识曲代码，原先会被 `audio_files.unexpected` 误收。→ `device_recognize_evidence.py` 把这两个目录加入 `known_audio`（单列计数、仍查录音专属扩展名）并跳过递归；`unexpected` 其余口径不变（`pre/r1/...` 仍要求 `unexpected==[]`、`recording_only_in_known==[]`、`scan_errors==[]`）；`--selftest` 15→17 PASS 覆盖该归类。
3. **`device_recognize_evidence.py` 默认图标差分区收紧**：PROBE 实测暂停/播放图标位于 `x≈0.756–0.786,y≈0.848–0.868`；旧宽松区 `0.76,0.84,0.87,0.92` 的 `changed_ratio=0.0184 < 0.02` 会误红。→ 默认区改为 `0.756,0.846,0.790,0.874`（PROBE 播放→暂停实测 ratio 0.182；r7 用同一区域）。
4. **`Scene` 滚动/OCR 口径校正**：`scroll_to 识曲历史` 后原场景再向下拖会把页面甩回顶部（r6b/cleanup 首跑红）→ 去掉该多余下拉；`scroll_to 聆听时长` 后原额外上滑同理会甩过 → 去掉（tap 12 秒 仍可用）；「其他版本」两行标题需上滑两次后取 `x≥0.12` 的括号版本名（`(铃声版)`/`(伴奏)`），因 OCR 会把「晴天」与括号版本拆成两个框；`_norm` 统一全/半角括号，便于 MiniPlayer/播放页/队列对照。
5. **诊断页会被 `lyrics.outcome` 大条目顶到屏外**：r1 播放「晴天」后，`播放诊断` 顶部是整段歌词序列化的 `lyrics.outcome`，`recognize.*` 在下方。→ r1/r5 在期望 `recognize.*` 前加 `scroll_to "recognize."`；r1 重跑 28/28 PASS。
6. **R1 首跑时序**：`tap_text_optional "允许"` 在无系统弹窗时白等 4s，加 `sleep 2200` 把 `r1-listening` 检查推到 tap 后约 9s（已进「正在辨认」）→ 改为 `allow-mic timeout 0.8s`、前后 sleep 0.4s/0.6s；`r1-listening` 检查落在 tap 后约 3s。`r1-allow-mic` 记录「允许未出现」：**首次弹窗未观测（装包前已授权）**，如实登记。

### 0.2 外部声源（必须；本机播放不能当声源）

FR-REC-002/R3 要求**采集前暂停本机播放**，所以不能用本机放歌当声源。准备：
- 另一台设备 / 蓝牙音箱，放在手机 **1 米内、外放**（手机不戴耳机、音量正常，不用开到最大）；
- 准备 **2–3 首常见中文歌**（各平台多有 Live/翻唱版本，保证「其他版本」区出现）：主歌如周杰伦《晴天》；第 2 首（r6a 用）《稻香》或《七里香》（**歌名前 6 字与历史已有条目不同**）；另备 1 首作 r2 备选（若当轮无其他版本）；
- 点击麦克风前外部声源**已在播放**（r1/r2/r6a/dark）；**r5 例外**：先点麦克风，约 **3 秒后**再在外部设备起播（让 6s 早问酷狗未命中 → 录满 20s → 酷狗+网易都请求）；
- r3a 用**非音乐声**：外放一段说话声/播客/白噪声（中等音量，1 米内）——**不要纯安静**（纯安静会落「几乎没听到声音」= r3b，不是「这次没听出来」）；r3b 暂停外部声源并用手掌**完全盖住**手机底部麦克风。
- 声源设备/音量/实际播放歌曲每次记进 §8（识别结果不写死歌名，只要求结果卡=播放页=队列当前项一致）。
- **本次实际外放**（2026-12-16）：PC 本机 Realtek 扬声器（系统音量 80%），手机与 PC 同桌面 USB 连接；《晴天》《稻香》用 `Download_backup` 原曲从 15s 起的 90s 片段（循环），r3a 用 50s 白噪声；PC 扬声器输出已用 Realtek 麦克风回录 4s 验证（mean -28.2dB / peak -0.5dB）。脚本 `work/m7_audio_play.py` / `work/m7_audio_runner.py`（r5 由 `[PASS] r5-tap-mic` 触发 +3.2s 起播，见 §0.5）。

### 0.3 勿扰 / 通知 / 静音

- 开**勿扰模式**、关通知横幅（短信/微信横幅会混进 OCR，M6 曾误判）；录屏期间保持。
- 手机侧边静音开关不影响识曲采集（走麦克风）；手机外放音量用于「再播一首正常出声」的听感判断，保持中等。

### 0.4 权限与首次弹窗

- 装包后**首次**点麦克风 → 系统弹「允许 JZ 音乐访问麦克风？」：r1 的 `tap_text_optional "允许"` 会点掉它并截图 `m7-r1-02-permission-or-listening.png`（弹窗出现时即首次弹窗记录；未出现说明装包前已授权 → §8 如实记「首次弹窗未观测」）。
- **r1–r3 都假设权限已授予**；r4 才做「系统设置关麦克风 → 无权限引导 → 去设置 → 开启 → 回 App 可识别」。不要在 r1 之前先关权限/先点麦克风（否则 r1 会落无权限态）。
- 系统设置路径：设置 → JZ 音乐 → 麦克风（`去设置` 打开的是 App 专属设置页，页面标题「JZ 音乐」、行「麦克风」；自动轮只断言可见「麦克风」+ 截图）。
- 系统权限弹窗/系统设置页属系统 UI，HID 不稳：r4 的完整链路与 r3c 离线由**机主录屏**（§2）；自动轮只做 USB 在线时可控的部分。

### 0.5 请求预算（整个真机片；顺序、不并发、不重试）

**口径**：一次**完整识别尝试** = 点麦克风后录入 ≥6s（触发 6s 早问酷狗；未命中则录满并请求酷狗+网易，单次最多 2 个外部 POST）。取消型（r7×3、r4 自动无权限）与遮麦型（r3b，预期 `tooQuiet` 在通道前失败）不计入完整尝试，但取消型必须在 **6s 前** 取消/离开。

| 轮次 | 完整识别尝试 | 外部通道请求（上限） | 说明 |
|---|---|---|---|
| probe | 1 | ≤2（早命中则 ≤1） | 校准结果卡/其它版本/播放键；外部声源已播 |
| r1 | 1 | ≤1（早命中只酷狗） | 早命中轮；若未早命中/无其他版本可换歌重试 **1 次**（+1 尝试，+≤2 请求） |
| r2 | 1 | ≤2 | 若当轮无「其他版本」→ 换备选歌重试 **1 次**（+1 尝试，+≤2 请求） |
| r3a | 1 | 2 | 非音乐声；满 12s→两通道 |
| r3b | 0 | 0 | 遮麦/极小声；预期 `tooQuiet` 不请求（若现场仍有声→+1 尝试） |
| r3c | 1 | 2（离线失败） | 飞行模式；请求必失败，0 成功请求 |
| r4 | 1（机主录屏内） | ≤2 | 自动轮无权限 0 请求；录屏里开启权限后识别 1 次 |
| r5 | 1 | 2 | 20s 档、早问未中→酷狗+网易各 1 |
| r6a | 1 | ≤2 | 第 2 首不同的歌 |
| r7 | 0 | 0 | 3 次点麦克风均在 ~1.5–2s 取消/离开/开播放页（<6s，不发早问） |
| r8 | 0 | 0 | 只回归/深色/四模式 |
| cleanup/post | 0 | 0 | 复原 |
| 可选 dark | 1（若做） | ≤2 | 深色结果卡/其他版本/历史；不做记 `skipped` |
| 可选 d16 | 1（若做，另包） | ≤1 酷狗 + 1 失败 | **需要另一个去掉指纹资产的降级包**；普通 S1 包做不了，默认 `skipped` |

- 计划：**完整识别尝试 8 次**（probe、r1、r2、r3a、r3c、r4、r5、r6a；r3b 通常 0）+ 重试余量 2 次（r1/r2 各至多 1）= **≤10**；外部请求 ≤ ~18（含离线失败 2 次）≤ 20。
- 若 r2 触发备选歌重试且 r1 也重试过（合计 2 次）：仍 ≤10（8+2）；若再需第 3 次 → **停**，如实记录并报主 Agent 决定下一窗口（不静默重试）。
- 每次重试原因/次数记进 §8；**遇 429/403/验证码/风控立即停、写 ISSUE、不换方法重试**。

### 0.6 需要机主/老板配合的事（3 件）

1. **外部声源**：另一台设备/音箱 1 米内播放（见 §0.2）；r5 需按提示晚约 3 秒起播；r3a 放非音乐声；r3b 暂停并遮麦。
2. **录屏 2 段（必选）**：r3c 离线（飞行模式 → 识曲 → 无权限/通道失败 → 关飞行）与 r4 权限（关麦克风 → 无权限文案/去设置 → 系统设置开启 → 回 App 识别成功）；可选 D-16 不录。
3. **勿扰/通知**：开勿扰、关横幅；装包后首次点麦克风时允许权限（或确认已授权，记录首次弹窗是否观测到）。
4. **r3b 遮麦（2026-12-17 补充）**：手机平放到桌面/抽屉，用布或纸盖住底部麦克风（**不要用手握着遮，免得手碰屏幕**）；自动轮开始后到结束**不要点手机**（实测：runner 跑 r3b 期间点「再听一次」/舞台会让状态被冲乱，诊断页步骤全红；见 §8.7）。

## 1 轮次总表（必选 + 可选）

> 目录 = `evidence/v3-M7/device/recognize/<目录>/`；`--case` = 场景名；每个自动轮结束都拍 `snapshot.json`（见 §3）。**最小结果条数 = 场景里带 `id` 的判据步骤数（`mtc_runner` 每条都写进 `manifest.results`；evidence 要求 `verdict=PASS`、无 `ok=false`、条数 ≥ 下限）**。
> 识别结果不写死歌名：`remember_var` 记住结果卡标题/歌手/其他版本行，再用 `expect_var` 到 MiniPlayer/播放页/队列跟随核对；OCR 只认**屏幕可见文字**（a11y label 不可 OCR）。

| 顺序 | 轮次目录 | 形式 | 目的 / FR | 前置 | 场景 | 机器判据（manifest 结果 id / OCR） | 快照 / 报告 / 截图 | 诚实限制 |
|---|---|---|---|---|---|---|---|---|
| 0 | `pre` | 快照 | 基线：历史 0 / 最近 0 / 搜索 0 / 12 秒 / system / 收藏+旧版记录 / 无意外音频 | 在线；App 已杀 | — | —（§0.1 基线；`pre_baseline`、`pre_no_audio_files`） | `pre/snapshot.json` | 基线非 0 先清；旧版数据不动 |
| 0.5 | `probe`（可选；推荐） | 自动（校准） | 校准：Tab/舞台麦克风坐标、结果卡标题·歌手·播放键区域、其他版本行区域、播放诊断/设置/数据页；**不写判据** | 在线；**外部声源已播放**（probe 会做 1 次识别以截结果卡） | `M7_REC_PROBE.json` | 只截图 + 7 条操作记录（`probe-tab-recognize`/`probe-open-diag`/…；无 expect 判据）；点位/区域记 `probe/NOTES.md` | `probe/snapshot.json`（probe 写入历史后拍，供 r1 去重解释）；14 张截图 `m7-probe-01..14-*.png` | 可选轮；不做时 `optional_rounds.skipped` 含 `probe`，r1 用 §4 的保守区域、r1 截图后再校准 r2..r6 |
| 1 | `r1` | 自动 + 外部声源（已播） | **早命中成功链**：进识曲→点麦克风（首次弹窗允许）→聆听→结果卡（标题/歌手/识别依据/徽标/其他版本）→点「播放这首歌」→MiniPlayer/播放页同源；历史+1；诊断页 `recognize.channel.kugou` + `recognize.early.kugou`（早命中→无 netease） | 权限已授予（或首次弹窗由 `r1-allow-mic` 点允许）；外部声源已播主歌 | `M7_REC_R1.json` | **27 条**（≥24）：`r1-tab`/`r1-title`/`r1-idle-copy`/`r1-allow-mic`/`r1-listening`/`r1-result-title`/`r1-result-evidence`/`r1-result-versions`/`r1-early-hit`/`r1-play-visible`/`r1-no-nomatch`/`r1-no-channelfail`/`r1-no-silent`/`r1-remember-title`/`r1-remember-artist`/`r1-tap-play`/`r1-mini-title`/`r1-mini-artist`/`r1-player-open`/`r1-player-title`/`r1-player-artist`/`r1-tab-settings`/`r1-scroll-diag`/`r1-open-diag`/`r1-diag-kugou`/`r1-diag-early`/`r1-diag-no-netease` | `r1/snapshot.json`：历史 ≥1（首条=主结果；probe 已写过则允许去重=1）、搜索/收藏/旧版不变、无意外音频；11 张截图（idle/权限或聆听/聆听/中途/结果/结果稳定/MiniPlayer/播放页/回结果/诊断） | 识别结果由官方序/曲库决定，不写死歌名；徽标只在有平台证据时出现（截图人工核对，不硬判必有）；早命中/无其他版本失败时换备选歌重试至多 1 次（旧 manifest 改名 `manifest-attempt1.json` 留档）；若 r1 未早命中 → `r1-early-hit`/`r1-diag-no-netease` 红，按 §0.5 处理 |
| 2 | `r2` | 自动 + 外部声源（已播） | **队列链**：结果卡记标题/歌手→点「播放这首歌」→MiniPlayer→播放页标题/歌手=卡片→`播放列表`：`来自识曲`、首行=主、当前=主（高亮/喇叭截图）；返回结果→`其他版本`：记第 1/第 2 个其他版本行→点第 2 行→MiniPlayer/播放页/队列=`其他版本`整列、当前=所点、首行=第 1 个其他版本 | 外部声源已播（同主歌）；权限已授予；r1 已建立历史 | `M7_REC_R2.json` | **28 条**（≥24）：`r2-tab`/`r2-idle-copy`/`r2-listening`/`r2-result-title`/`r2-result-evidence`/`r2-no-nomatch`/`r2-no-channelfail`/`r2-remember-title`/`r2-remember-artist`/`r2-tap-play`/`r2-mini-primary`/`r2-player-open`/`r2-player-title`/`r2-player-artist`/`r2-open-queue`/`r2-queue-origin`/`r2-queue-primary`/`r2-close-queue`/`r2-scroll-others`/`r2-other-section`/`r2-remember-other-first`/`r2-remember-other-second`/`r2-mini-other`/`r2-alt-player-title`/`r2-alt-open-queue`/`r2-alt-queue-origin`/`r2-alt-queue-current`/`r2-alt-queue-first` | `r2/snapshot.json`：历史与 r1 相等（同曲去重）或 +1（不同曲）、收藏/搜索/旧版不变、无意外音频；16 张截图（含 `m7-r2-08-queue-primary.png`、`-08b-queue-primary-bottom.png`、`-14-queue-others.png`、`-14b-queue-others-bottom.png`） | 队列行数 = 1+其他版本数、首末行：**OCR 不数行**，由截图人工核对 + UI 用例/单测钉（`testMainPlayQueuesMainPlusOtherVersions`/`testOtherVersionRowQueuesOtherVersions`）；当前项高亮/喇叭图标不可 OCR → 以「播放页标题=卡片标题=队列首行」+ 截图为准。**当轮无其他版本**：首跑会红在 `r2-other-section` → 旧 manifest 改名 `manifest-attempt1.json`，换备选歌重跑一次（记录）；仍无 → 停并登记，不硬造 |
| 3a | `r3a_nomatch` | 自动 + 非音乐声 | **没听出来**（独立态）：非音乐声→录满 12s→`这次没听出来` + `再听一次` + 提示「确认声源还在放」；无结果卡/无播放键/无失败态文案；历史不增、无录音 | 外部声源改放**说话声/白噪声**（中等音量、1 米内；不纯安静） | `M7_REC_R3A.json` | **11 条**（≥10）：`r3a-tab`/`r3a-idle-copy`/`r3a-listening`/`r3a-no-match`/`r3a-retry-visible`/`r3a-detail`/`r3a-no-result-title`/`r3a-no-evidence`/`r3a-no-play`/`r3a-no-channelfail`/`r3a-no-silent` | `r3a_nomatch/snapshot.json`：历史 == r2、收藏/搜索/旧版不变、无意外音频；6 张截图 | 不点「再听一次」（避免多消耗请求）；重试恢复由 UI `testNoMatchShowsRetry` + r4 手动链路覆盖。纯安静会落 tooQuiet（→ r3b 文案）；若现场非音乐声被某通道识别/失败 → 记录实际并换声源重试一次 |
| 3b | `r3b_silent` | 自动（遮麦） | **几乎没听到声音**：暂停外部声源，手机平放、用布/纸盖住底部麦克风（或极小声；**别用手握着遮、别碰屏幕**）→点麦克风→录满 12s 后 `RecognizeSilenceRule` 判静音（200ms 窗 AC-RMS ≥0.010 的有效时长 <1s；首尾各裁 0.5s）→ `几乎没听到声音` + `再试一次`；无结果卡/无播放键；历史不增、无录音、**0 通道请求**（6s 早问前同一判据，静音则 `recognize.early.kugou:skip-silent`、继续录满） | 外部声源停；安静环境；遮麦；**自动轮期间不要点手机** | `M7_REC_R3B.json` | **20 条**（≥10；含诊断页 9 步）：`r3b-tab`/`r3b-idle-copy`/`r3b-listening`/`r3b-silent`/`r3b-retry-visible`/`r3b-detail`/`r3b-no-result-title`/`r3b-no-evidence`/`r3b-no-play`/`r3b-no-channelfail`/`r3b-no-nomatch`/`r3b-diag-tab-settings`/`r3b-diag-scroll`/`r3b-diag-open`/`r3b-diag-scroll-events`/`r3b-diag-capture`/`r3b-diag-early`/`r3b-diag-skip-silent`/`r3b-diag-no-kugou`/`r3b-diag-no-netease` | `r3b_silent/snapshot.json`：历史 == r2、数据不变、无意外音频；6 张截图（含 `m7-r3b-06-diagnostics.png`） | `tooQuiet` 在 6s 早问前与录满后都判（`RecognizeSilenceRule`；`0.008` 全域 peak 旧判据已删；**2026-12-17 二次标定：阈值 0.004→0.010**，见 §8.7）；诊断页记 `recognize.capture:peak=…,rms=…,active=…,wmed=…,wmax=…,act0.004=…,act0.010=…,act0.020=…`，6s 早问前另记 `recognize.capture.early:…` 供标定；遮麦不彻底（仍录到外放声）会走识别 → 按实际记录并重新遮严重试一次；若落「这次没听出来」说明录到了环境声 → 换更安静处/遮严 |
| 3c | `r3c_offline` | **机主手动录屏**（飞行模式） | **通道失败**：飞行模式→识曲→点麦克风→录满 12s→`识别没成功` + 原因（`酷狗通道：…；网易通道：…`）+ `再试一次`；无假结果/无播放键；历史不增、无录音 | USB 在线拍 `before` 不必；飞行模式一开断 USB（M6 实测）；机主录屏 | 无 mtc 场景（手动录屏；见 §2.1） | **手动 manifest 10 条**（≥8）：`manual.video` + `manual.expect:识别没成功`/`酷狗通道`/`网易通道`/`检查网络`/`再试一次` + `manual.forbid:听出来了`/`识别依据`/`其他版本`/`播放这首歌` | `r3c_offline/manual-report.json`（`ok=true`）、`r3c_offline/manifest.json`、`r3c_offline/frames/*.png`；恢复 USB 后拍 `r3c_offline/snapshot.json`：历史 == r2、数据不变、无意外音频 | 离线整机失败；单通道定向失败真机难触发 → UI `testChannelFailureShowsReason`/`testNeteaseUnavailableDegradesToKugou` + 单测；原因文案按 `FailureCopy`（离线通常 `网络不可用，等网恢复后重试`；断言用 `酷狗通道`/`网易通道`/`检查网络` 保稳，实际原因看截图/报告）；开飞行后等 10 秒再操作；录屏前不要在线打开 App |
| 4 | `r4` | 自动（无权限）+ **机主录屏**（开启后恢复） | **无权限引导 + 去设置**：系统设置关麦克风→点麦克风→`需要麦克风权限` + 引导（「设置 → JZ 音乐 → 麦克风」）+ 可见 `去设置` + `再试一次`；点 `去设置`→系统设置页（可见 `麦克风`）；**开启→回 App→再点→识别成功**（机主录屏） | 机主先在 设置→JZ 音乐→麦克风 **关**；外部声源已播（录屏恢复段用） | `M7_REC_R4.json` + 手动录屏（§2.2） | **自动 10 条**（≥9）：`r4-tab`/`r4-idle-copy`/`r4-permission-title`/`r4-open-settings-visible`/`r4-retry-visible`/`r4-permission-detail`/`r4-not-listening`/`r4-no-result`/`r4-tap-open-settings`/`r4-system-settings-mic`；**手动报告 9 条**：expect `需要麦克风权限`/`去设置`/`麦克风`/`听出来了`/`识别依据` + forbid `识别没成功`/`这次没听出来`/`几乎没听到声音` | `r4/manifest.json`（自动）、`r4/manual-report.json`（机主录屏）、`r4/manual-manifest.json`（可选留档）、`r4/frames/*.png`、`r4/snapshot.json`：历史 ∈ {r2, r2+1}、收藏/搜索/旧版不变、无意外音频；5 张自动截图 | 「去设置」打开的是 App 专属系统设置页；系统 UI HID 不稳 → 引导/跳转由自动轮，**开启→回 App 可识别**由机主录屏（`再试一次`/点舞台→结果）；首次弹窗在 r1 记录；若首次弹窗未观测到 → §8 如实记；手动录屏 expect 里 `麦克风` 同时命中引导文案与系统设置行 |
| 5 | `r5` | 自动 + **外部声源晚 3 秒起播** | **时长消费 + 满时长双通道**：设置→识曲→`20 秒`→回识曲：右上 `听 20 秒`、倒计时 20；先点麦克风 → 约 3 秒后外部声源起播 → 6s 早问未命中 → 录满 20s → 酷狗+网易均请求 → 结果；恢复 12 秒（`听 12 秒`） | 外部声源**先暂停**、待命；操作者见 `[PASS] r5:r5-tap-mic` 后约 3 秒起播；在线 | `M7_REC_R5.json` | **24 条**（≥21）：`r5-tab-settings`/`r5-scroll-recognize`/`r5-settings-recognize`/`r5-tap-20`/`r5-tab-recognize`/`r5-duration-label`/`r5-idle-copy`/`r5-listening`/`r5-result-evidence`/`r5-result-title`/`r5-no-early`/`r5-no-nomatch`/`r5-no-channelfail`/`r5-remember-title`/`r5-tab-settings-2`/`r5-scroll-diag`/`r5-open-diag`/`r5-diag-early`/`r5-diag-kugou`/`r5-diag-netease`/`r5-scroll-recognize-restore`/`r5-tap-12`/`r5-tab-recognize-2`/`r5-restored-12` | `r5/snapshot.json`：`settings.recognizeSeconds == 12`（已恢复）、历史 ∈ {r4, r4+1}、收藏/搜索/旧版不变、无意外音频；13 张截图（含 `m7-r5-03-recognize-20.png`、`-04-listening-2s.png`、`-06-capture-end.png`、`-08-result.png`、`-09-diagnostics.png`、`-12-recognize-restored.png`） | 倒计时 20 的机器判据 = `听 20 秒` 按钮 + `正在聆听` + 截图（起始 20/进度环人工核对；精确秒数由 `RecognizePoliciesTests`/`RecognizeEngineTests` 钉）；早问/12s 窗的精确秒数也由单测钉，真机只验现象（`早命中` 不出现 + 两条通道都有请求）；若 3 秒延迟仍早命中（无 `recognize.channel.netease`）→ 加大延迟到 4–5 秒重试一次（记录实际延迟）；若结果无 `其他版本` 不要求 |
| 6a | `r6a_history` | 自动 + 外部声源（**第 2 首歌**） | **历史写入/首条=最新/点第 2 条=历史整列**：进识曲见 `最近识过` 非空，先记「历史第 1 条」旧标题 `oldtitle`→识别第 2 首不同歌→结果→滚到底：历史首条=新结果 `newtitle`、第 2 条=旧第 1 条 `oldtitle`→`tap_row` 点第 2 条历史行→MiniPlayer/播放页=`oldtitle`→`播放列表`：`来自识曲`、首行=`newtitle`（最新在前）、当前=`oldtitle` | 外部声源换成**不在历史现有标题里**的第 2 首；跑前先拍 `r6a_history/before.json`；权限已授予 | `M7_REC_R6A.json` | **19 条**（≥16）：`r6a-tab`/`r6a-history-section-before`/`r6a-history-not-empty`/`r6a-remember-old-first`/`r6a-listening`/`r6a-result-title`/`r6a-result-evidence`/`r6a-no-nomatch`/`r6a-no-channelfail`/`r6a-remember-title`/`r6a-history-section`/`r6a-history-first`/`r6a-tap-history-second`/`r6a-mini-history`/`r6a-player-history`/`r6a-open-queue`/`r6a-queue-origin`/`r6a-queue-first`/`r6a-queue-current` | `r6a_history/before.json`（跑前）、`r6a_history/snapshot.json`（跑后）：`count == before.count + 1` 且 ≥2、`titles[0]`=新结果、收藏/搜索/旧版不变、无意外音频；10 张截图（`m7-r6a-07-history.png` 为滚到底的历史行；`-10-queue.png` 为历史整列队列） | 同曲不会增条数（TrackID 去重）→ 必须换**不同歌**；若 `count` 未 +1（选歌重复/结果变体）→ 换一首歌重跑一次（记录，计入预算）；**点第 2 条 = 旧历史第 1 条**（新增后行序 `[new, old0, …]`）→ 用 `oldtitle` 变量校验 MiniPlayer/播放页/队列当前；滚动用 3 次固定大滑到底（不依赖 `scroll_to` 落点），`tap_row` 区域行序 `[最近识过, 第1条, 第2条]` → `index=2`；行序/区域以 `m7-r6a-07-history.png` 校准（TBD） |
| 6b | `r6b_clear` | 自动 | **设置清空 → 0 首 + 识曲页空态**：设置→数据：`识曲历史 N 首`（截图；N 由 r6a 快照对齐）→ 该行 `清空` → 确认弹层 `清空 N 首识曲历史？`→`确认清空`→ `0 首`；回识曲：`最近识过` + `第一次用？` + 3 条提示；历史 0 | 在线；r6a 已建 ≥2 条历史 | `M7_REC_R6B.json` | **15 条**（≥12）：`r6b-tab-settings`/`r6b-scroll-data`/`r6b-settings-data`/`r6b-count-unit`/`r6b-tap-clear-recognize`/`r6b-confirm-visible`/`r6b-confirm-title`/`r6b-tap-confirm`/`r6b-zero`/`r6b-still-listed`/`r6b-tab-recognize`/`r6b-history-section`/`r6b-history-empty-title`/`r6b-history-tip`/`r6b-no-result` | `r6b_clear/snapshot.json`：`recognize_history.count == 0`（`titles == []`；`present` 可为 true-with-[]）、收藏/搜索/旧版不变、无意外音频；5 张截图 | 清理只动识曲历史（`清空` 用 `near: 识曲历史` 避开搜索/最近行）；`N 首` 数字 OCR 不稳 → 快照为准、截图核对；清空后 `0 首` 用 region 限定在数据区（最近播放 >0 首，不会撞） |
| 7 | `r7` | 自动 | **采集前暂停本机播放 / 离开自动停 / 恢复后可再播**：收藏页点歌起播→MiniPlayer 显示暂停图标→进识曲点麦克风→本机播放暂停（MiniPlayer 变播放图标；截图 + 图标区差分）→ ①再点舞台取消→回 idle、无结果/无转圈；②再点麦克风→切收藏 Tab 离开→回识曲 idle、无结果；③再点麦克风→点 MiniPlayer 开播放页→回识曲 idle、无结果；→ 回收藏点歌→再播一首正常出声（MiniPlayer 变回暂停图标 + 截图） | 在线；收藏非空；外部声源暂停（避免干扰，此轮不识别） | `M7_REC_R7.json` | **27 条**（≥22）：`r7-tab-favorites`/`r7-favorites-title`/`r7-remember-song`/`r7-mini-before`/`r7-tab-recognize`/`r7-idle-copy`/`r7-mini-idle`/`r7-listening-1`/`r7-mini-listening`/`r7-cancelled-idle`/`r7-cancel-no-listening`/`r7-cancel-no-resolving`/`r7-cancel-no-result`/`r7-listening-2`/`r7-tap-leave-fav`/`r7-leave-idle`/`r7-leave-no-listening`/`r7-leave-no-resolving`/`r7-leave-no-result`/`r7-listening-3`/`r7-player-open`/`r7-player-return-idle`/`r7-player-return-no-listening`/`r7-player-return-no-result`/`r7-tab-favorites-2`/`r7-mini-again`；**+ 2 份 ui-diff**：`r7/mini-toggle-pause.json`、`r7/mini-toggle-resume.json`（`ok=true, changed=true`） | `r7/snapshot.json`：`recognize_history.count == 0`（与 r6b 一致）、收藏/搜索/旧版不变、无意外音频；11 张截图（含 `m7-r7-02-playing.png`、`-04-listening-paused.png`、`-05-cancelled.png`、`-07-back-idle.png`、`-09-back-from-player.png`、`-10-playing-again.png`） | 播放/暂停是**图标态**（OCR 认不出；a11y label「暂停/播放」不可 OCR）→ 图标区像素差分（`--ui-diff-json`，区域 `0.74,0.82,0.90,0.94` TBD 校准）+ 截图人工核对；「正常出声」以「MiniPlayer 标题/图标回到播放态 + 截图」为证（听感由操作者确认）；3 次点麦克风都在 ~1.5–2s 取消/离开（<6s，0 通道请求）；`leave()` 只取消进行中，不清已出结果；打开播放页后返回，识曲页在 idle |
| 8 | `r8` | 自动 | **深色可读 + 五 Tab + 收藏/播放页/设置冒烟 + 播放器四模式 + 无旧占位**：五 Tab 逐个可达（发现/收藏/下载/识曲/设置）；识曲页 idle/空态 `点一下麦克风`/`最近识过`/`第一次用`；无 `M0 骨架`/`更多入口陆续搬进来`；设置→`深色`→识曲页截图（idle/`听 12 秒`/`最近识过`/`第一次用`）；恢复 `跟随系统`；收藏点歌→播放页：`播放列表` + 四模式循环 `列表循环→随机播放→心动模式→单曲循环→列表循环`；返回收藏；设置：`聆听时长`+`12 秒`、数据 `识曲历史 0 首` | 在线；r7 已恢复播放；收藏非空；历史 0（r6b 清空） | `M7_REC_R8.json` | **38 条**（≥32）：`r8-tab-discover`/`r8-tab-favorites`/`r8-favorites`/`r8-favorites-playall`/`r8-tab-downloads`/`r8-downloads-tab`/`r8-tab-recognize`/`r8-recognize-idle`/`r8-history-section`/`r8-history-empty`/`r8-no-m0`/`r8-no-placeholder`/`r8-tab-settings`/`r8-dark-select`/`r8-tab-recognize-2`/`r8-dark-idle`/`r8-dark-history`/`r8-dark-duration`/`r8-dark-empty`/`r8-tab-settings-2`/`r8-restore-appearance`/`r8-tab-favorites-2`/`r8-remember-song`/`r8-mini`/`r8-player-open`/`r8-mode-1`/`r8-mode-2`/`r8-mode-3`/`r8-mode-4`/`r8-mode-restored`/`r8-back-favorites`/`r8-tab-settings-3`/`r8-scroll-recognize`/`r8-settings-recognize`/`r8-settings-12`/`r8-scroll-data`/`r8-settings-data`/`r8-settings-zero` | `r8/snapshot.json`：`appearance == "system"`、`recognizeSeconds == 12`、`recognize_history.count == 0`、收藏/搜索/旧版不变、无意外音频；12 张截图（含 `m7-r8-04-recognize-light.png`、`-06-recognize-dark.png`、`-09-player.png`、`-10-player-modes.png`、`-12-settings-data.png`） | 深色只验识曲 idle/空态可读 + 截图；结果卡/其他版本/历史深色由可选 `dark` 轮或 UI `testDarkAppearance*`（若有）/模拟器截图互补；四模式起始=默认 `列表循环`（`SettingsPolicies.defaultPlayMode="listLoop"`）；若现场起始模式非列表循环 → 按实际顺序调整 `r8-mode-*` 期望（四模式必须全部出现）；D-16 真机删资产**不做**（`d16` 可选轮 `skipped`）→ UI `testNeteaseUnavailableDegradesToKugou` + 单测覆盖；`JZ_RECOGNIZE_*` 只模拟器（Release 不认） |
| 9 | `cleanup` | 自动 + clean-cache | **复原**：外观 `跟随系统`；设置→`清空播放缓存`→确认；识曲 `12 秒`；设置→数据：清空识曲历史/最近播放/搜索历史（各 `清空`→`确认清空`）→ `0 条`/`0 首`；回识曲：`点一下麦克风`+`第一次用`；清发现页测试缓存；回 home | 在线；r8 结束 | `M7_REC_CLEANUP.json` | **25 条**（≥20）：`cleanup-tab-settings`/`cleanup-appearance-system`/`cleanup-scroll-playback-cache`/`cleanup-tap-clear-cache`/`cleanup-confirm-cache-visible`/`cleanup-confirm-cache`/`cleanup-scroll-recognize`/`cleanup-tap-12`/`cleanup-expect-12`/`cleanup-scroll-data`/`cleanup-settings-data`/`cleanup-tap-clear-recognize`/`cleanup-confirm-recognize-visible`/`cleanup-confirm-recognize`/`cleanup-tap-clear-recent`/`cleanup-confirm-recent-visible`/`cleanup-confirm-recent`/`cleanup-tap-clear-search`/`cleanup-confirm-search-visible`/`cleanup-confirm-search`/`cleanup-zero-search`/`cleanup-zero-tracks`/`cleanup-tab-recognize`/`cleanup-recognize-idle`/`cleanup-history-empty` | `cleanup/manifest.json`；`cleanup/clean-cache.json`（`ok=true`）；5 张截图 | 只删本次测试产生物（识曲历史/最近/搜索/播放缓存/发现页缓存）；**不动旧版 688 首、`downloads.json`、收藏**；`清空` 用 `near` 锚定行名；若 `pre` 基线非 0（理论上已清）按 §0.1 处理 |
| 10 | `post` | 快照 | 复原后与 pre 对照 | cleanup 后 `device_kill_app.py` | — | `cleanup_post_equal_pre`（历史 0、12 秒、system、收藏/旧版/搜索/最近==pre、无意外音频、缓存空、clean-cache ok） | `post/snapshot.json` | 若与 pre 有差异（例如 pre 非 0）→ 记录实际；不把差异说成通过 |
| 可选 | `dark` | 自动 + 外部声源 | 深色下**结果卡/其他版本/历史**可读（补 r8 只有 idle/空态） | 在线；外部声源已播；建议在 r6a 后、r6b 前或 r8 后执行（历史里有条目时截图更全） | `M7_REC_DARK.json` | **12 条**（≥10）：`dark-tab-settings`/`dark-select`/`dark-tab-recognize`/`dark-idle`/`dark-listening`/`dark-result-evidence`/`dark-result-title`/`dark-result-versions`/`dark-no-nomatch`/`dark-no-channelfail`/`dark-tab-settings-2`/`dark-restore-appearance` | `dark/snapshot.json`（`appearance == "system"`、收藏/搜索/旧版不变、无意外音频）；9 张截图 | 可选；**消耗 1 次完整识别**（计入预算，见 §0.5）；不做 → `optional_rounds.skipped` 含 `dark`，深色结果卡仅由模拟器/UI 覆盖并登记 |
| 可选 | `d16` | 自动 + **降级包** | D-16 单通道降级：**去掉指纹资产/WKWebView 桥不可用**的包→识别仍出结果（酷狗）→诊断 `recognize.channel.kugou` + `recognize.channel.netease`（failure）+ `recognize.fingerprint`（missing） | 需另出**降级包**（无 wasm 资产）；普通 S1 包不能跑；外部声源已播 | `M7_REC_D16.json` | **14 条**（≥12）：`d16-tab`/`d16-idle-copy`/`d16-listening`/`d16-result-title`/`d16-result-evidence`/`d16-play-visible`/`d16-no-channelfail`/`d16-no-nomatch`/`d16-tab-settings`/`d16-scroll-diag`/`d16-open-diag`/`d16-diag-kugou`/`d16-diag-netease`/`d16-diag-fingerprint` | `d16/snapshot.json`：历史 ≥1、收藏/搜索/旧版不变、无意外音频；8 张截图 | **默认不做（skipped）**：需第二个无 wasm 的包（超出本片出包范围）；由本机单测 `testNeteaseDownStillUsesKugou`/`testNoFingerprintAssetFailsNeteaseChannel` + UI `testNeteaseUnavailableDegradesToKugou`（`JZ_RECOGNIZE_SINGLE_CHANNEL=1` / `single` 场景）覆盖；真机删资产演练登记缺口（V1 前/M9 补） |

> `evidence_v3` 的 `device/recognize` 必选轮最小结果条数：r1 24 / r2 24 / r3a_nomatch 10 / r3b_silent 10 / r3c_offline 8 / r4 9 / r5 21 / r6a_history 16 / r6b_clear 12 / r7 22 / r8 32 / cleanup 20；可选轮 probe 6 / dark 10 / d16 12（`probe`、`dark`、`d16` 未做则进 `optional_rounds.skipped`）。
> **场景 `--case`**：`M7_REC_PROBE`、`M7_REC_R1`、`M7_REC_R2`、`M7_REC_R3A`、`M7_REC_R3B`、`M7_REC_R4`、`M7_REC_R5`、`M7_REC_R6A`、`M7_REC_R6B`、`M7_REC_R7`、`M7_REC_R8`、`M7_REC_CLEANUP`、`M7_REC_DARK`、`M7_REC_D16`（共 14 个场景，268 个唯一 id；`r3c_offline` 为手动录屏、无 mtc 场景）。
> **截图下限**：`device/recognize/**` 下 PNG ≥ 50（计划 65+；含手动轮 `frames/`）。
> **对照文件口径**：r1/r2/r6a 的「结果卡 ↔ 播放页 ↔ 队列」对照直接由 manifest 的 `remember_var` + `expect_var` 结果承载（不另写卡片对照 JSON；同一个变量在三处 `expect_var` 命中即同源）；独立文件只有：`r7/mini-toggle-{pause,resume}.json`（`--ui-diff-json`）、`r3c_offline/manual-report.json` + `manifest.json`、`r4/manual-report.json`、`cleanup/clean-cache.json`、各轮 `snapshot.json`（pre/…/post）与 `r6a_history/before.json`。
> **首跑校准顺序**：probe 截图（`m7-probe-05/06-*` 结果卡、`m7-probe-07-result-others`、`m7-probe-08-result-history`）→ 回填 §4 的标题/歌手/其他版本第 1/2 行/播放键区域 → r1（同时验证早命中与结果卡）→ 用 r1 的播放页截图（`m7-r1-08-player.png`）校准 `r2-open-queue`/`r8` 模式按钮坐标与 `r7` 图标区 → r2/r6a。校准只改坐标/region，不改判据口径。

## 2 手动轮（机主录屏 / 系统 UI）

> 关键词必须与下表一致（`evidence_v3.device_recognize_entry` 的 `R3C_EXPECTS`/`R3C_FORBIDS`/`R4_MANUAL_EXPECTS`/`R4_MANUAL_FORBIDS` 逐条检查）；改关键词必须同步 `evidence_v3.py` 与本表。
> `discover_manual_verify.py` 名字带 discover 但 CLI 通用：`--video --outdir --report-json --manifest-json --case --expect/--forbid`；抽帧默认 1.5s/帧、最多 90 帧；产出 `frames/*.png`、`manual-report.json`、`manifest.json`。

### 2.1 r3c 离线（飞行模式 → 通道失败；必选，机主录屏）

1. **Agent（USB 在线）**：确认权限已授予、App 已杀（`device_kill_app.py`）；**不要在线打开 App**；通知机主开始。
2. **机主**：开飞行模式 → **等 10 秒** → 开始录屏 → 冷启 App → 等 8 秒 → 点底部 `识曲` → 点舞台麦克风（屏幕中央）→ 等它自己走完（约 20–25 秒：聆听→辨认→`识别没成功`）→ 停在失败页 **3 秒**（让原因/重试按钮入帧）→ 停止录屏 → 关飞行 → 录屏发群（存 `evidence/v3-M7/device/recognize/manual/R3C.mov`）。全程不点重试、不切页。
3. **Agent（USB 恢复在线后）**：
   ```powershell
   py -3.14 tools/dev/discover_manual_verify.py `
     --video evidence/v3-M7/device/recognize/manual/R3C.mov `
     --outdir evidence/v3-M7/device/recognize/r3c_offline `
     --report-json evidence/v3-M7/device/recognize/r3c_offline/manual-report.json `
     --manifest-json evidence/v3-M7/device/recognize/r3c_offline/manifest.json `
     --case M7_REC_R3C `
     --expect 识别没成功 --expect 酷狗通道 --expect 网易通道 --expect 检查网络 --expect 再试一次 `
     --forbid 听出来了 --forbid 识别依据 --forbid 其他版本 --forbid 播放这首歌
   py -3.14 tools/dev/device_kill_app.py
   py -3.14 tools/dev/device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/r3c_offline/snapshot.json
   ```
   - 期望（真实离线）：状态标题 `识别没成功`；说明为 `酷狗通道：…；网易通道：…。检查网络后再试一次。`（离线的通道原因通常为 `网络不可用，等网恢复后重试`；实际原因看帧/报告）；按钮 `再试一次`；**无** `听出来了`/`识别依据`/`其他版本`/`播放这首歌`（无假结果、无假播放键）；不卡在「正在辨认」。
   - `evidence_v3` 检查：`r3_offline_failure_copy`、`r3_no_fake_result`、`r3_data_unchanged`（`r3c/snapshot.json` 历史 == r2、数据不变、无意外音频）。
   - 若录屏缺关键帧/未停在失败页：重录一次（不消耗识别预算之外的请求——离线请求本就失败；仍只做 1 次）；若现场原因文案非预期，**以实际为准**：不要改禁词；`check` 只要求 `酷狗通道`/`网易通道`/`检查网络` 与失败标题/重试；实际原因写 §8。

### 2.2 r4 权限（关麦克风 → 无权限引导 → 去设置 → 开启 → 回 App 可识别；必选，机主录屏）

> 分两段：(a) **自动轮** `M7_REC_R4` 在权限关时验引导文案/去设置/系统设置页；(b) **机主录屏**验「开启→回 App→再点→识别成功」（含无权限文案/去设置/系统设置/开启全链）。

1. **机主**：设置 → JZ 音乐 → 麦克风 **关闭**；外部声源就绪（播放主歌）。
2. **Agent（USB 在线）**：
   ```powershell
   py -3.14 tools/dev/device_kill_app.py
   py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/recognize/r4 `
     --case M7_REC_R4 --lease lead-mtc --steps tools/dev/scenarios/mtc/M7_REC_R4.json
   ```
   - 期望：`需要麦克风权限` + 引导文案（含「设置」「麦克风」）+ 可见 `去设置` + `再试一次`；不进入聆听、无结果；点 `去设置` 后跳到 App 专属系统设置页，可见 `麦克风`。自动轮结束会回 home（系统设置页截图已在 `m7-r4-03/04-*.png`）。
3. **机主**（录屏，一段录完）：回到 App → 从识曲失败页开始录屏（或先回桌面再开始）→ 在识曲页看到 `需要麦克风权限` / `去设置` → 点 `去设置` → 系统设置页点开 `麦克风` → 返回 App → 点 `再试一次`（或舞台）→ 聆听 → `听出来了` + `识别依据` → 停 2 秒 → 停止录屏 → 发群（存 `evidence/v3-M7/device/recognize/manual/R4.mov`）。**若录屏是从点 `去设置` 开始**，需保证能录到后续识别成功；若没录到 `需要麦克风权限` 帧 → 重新关权限再录一次（不消耗额外识别；成功识别至多 1 次）。
4. **Agent**：
   ```powershell
   py -3.14 tools/dev/discover_manual_verify.py `
     --video evidence/v3-M7/device/recognize/manual/R4.mov `
     --outdir evidence/v3-M7/device/recognize/r4 `
     --report-json evidence/v3-M7/device/recognize/r4/manual-report.json `
     --manifest-json evidence/v3-M7/device/recognize/r4/manual-manifest.json `
     --case M7_REC_R4 `
     --expect 需要麦克风权限 --expect 去设置 --expect 麦克风 --expect 听出来了 --expect 识别依据 `
     --forbid 识别没成功 --forbid 这次没听出来 --forbid 几乎没听到声音
   py -3.14 tools/dev/device_kill_app.py
   py -3.14 tools/dev/device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/r4/snapshot.json
   ```
   - 期望：录屏里同时出现无权限引导（`需要麦克风权限`/`去设置`/`麦克风`）与开启后的成功结果（`听出来了`/`识别依据`）；不出现通道失败/没听出来/太小声文案（外部声源稳定、正常音量）。
   - `evidence_v3` 检查：`r4_permission_guidance`、`r4_manual_recovered`、`r4_data_unchanged`（历史 ∈ {r2, r2+1}、数据不变、无意外音频）。
   - 首次弹窗：若装包后 r1 已记录（`m7-r1-02-permission-or-listening.png` 有弹窗）→ §8 记「首次弹窗已记录」；否则如实记「首次弹窗未观测（装包前已授权/重装）」。

## 3 自动轮命令（每轮落地）

> 通用：每轮先 `device_kill_app.py`（清诊断 ring + 冷启）；外部声源按 §1「前置」准备；`--lease lead-mtc` 串行；每轮结束拍 `snapshot.json`。**r1 前建议先跑 probe（外部声源已播）**；probe 后把结果卡/其他版本/播放键区域回填到 r1..r6a 的 `remember_var` region 与坐标（§4）。

```powershell
# ── 0) 基线快照（§0.1） ────────────────────────────────────────────────────────
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/pre/snapshot.json

# ── 0.5) PROBE（可选；外部声源已播；只截图/校准，不写 expect 判据） ─────────────
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/recognize/probe `
  --case M7_REC_PROBE --lease lead-mtc --steps tools/dev/scenarios/mtc/M7_REC_PROBE.json
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/probe/snapshot.json
# 校准：看 probe 截图 + `py -3.14 tools/dev/mtc_probe.py ocr --shot <png>` 找：
#   结果卡标题/歌手 y 带、播放键位置、其他版本第 1/2 行 y、播放页模式按钮坐标、收藏第 1 行 y；
#   把坐标/region 回填到 M7_REC_R1..R8 对应步骤的 "note"/region（§4 TBD 表）。

# ── 1) R1（早命中成功链；外部声源已播主歌） ─────────────────────────────────────
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/recognize/r1 `
  --case M7_REC_R1 --lease lead-mtc --steps tools/dev/scenarios/mtc/M7_REC_R1.json
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/r1/snapshot.json

# ── 2) R2（主结果队列 + 其他版本队列；外部声源已播） ───────────────────────────
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/recognize/r2 `
  --case M7_REC_R2 --lease lead-mtc --steps tools/dev/scenarios/mtc/M7_REC_R2.json
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/r2/snapshot.json

# ── 3a) R3A（非音乐声→没听出来；外部声源放说话声/白噪声 中等音量） ──────────────
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/recognize/r3a_nomatch `
  --case M7_REC_R3A --lease lead-mtc --steps tools/dev/scenarios/mtc/M7_REC_R3A.json
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/r3a_nomatch/snapshot.json

# ── 3b) R3B（遮麦/极小声→几乎没听到声音；停外部声源、安静、遮严） ──────────────
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/recognize/r3b_silent `
  --case M7_REC_R3B --lease lead-mtc --steps tools/dev/scenarios/mtc/M7_REC_R3B.json
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/r3b_silent/snapshot.json

# ── 3c) R3C（离线；机主录屏；命令见 §2.1） ─────────────────────────────────────

# ── 4) R4（无权限引导自动 + 开启后可识别录屏；命令见 §2.2） ──────────────────────

# ── 5) R5（20s 档 / 外部声源晚 3s 起播 / 双通道；恢复 12 秒） ───────────────────
#   运行前：外部声源暂停待命；看到 runner 打印 `[PASS] r5-tap-mic` 后约 3 秒起播。
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/recognize/r5 `
  --case M7_REC_R5 --lease lead-mtc --steps tools/dev/scenarios/mtc/M7_REC_R5.json
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/r5/snapshot.json

# ── 6a) R6A（第 2 首不同的歌；历史 +1 / 点第 2 条=历史整列） ────────────────────
#   外部声源换成不在历史现有标题里的第 2 首歌（先看 r5/snapshot.json 的 titles）。
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/r6a_history/before.json
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/recognize/r6a_history `
  --case M7_REC_R6A --lease lead-mtc --steps tools/dev/scenarios/mtc/M7_REC_R6A.json
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/r6a_history/snapshot.json

# ── 6b) R6B（设置清空识曲历史 → 0 首 + 识曲页空态） ────────────────────────────
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/recognize/r6b_clear `
  --case M7_REC_R6B --lease lead-mtc --steps tools/dev/scenarios/mtc/M7_REC_R6B.json
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/r6b_clear/snapshot.json

# ── 7) R7（播放中进识曲自动暂停 / 取消·切 Tab·开播放页自动停 / 恢复后可再播） ──
#   外部声源暂停（避免干扰）；r7 点 3 次麦克风都很快取消，不发通道请求。
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/recognize/r7 `
  --case M7_REC_R7 --lease lead-mtc --steps tools/dev/scenarios/mtc/M7_REC_R7.json
# 图标区差分（OCR 认不出播放/暂停图标；区域 TBD：先用 r7 截图 PROBE 校准）
py -3.14 tools/dev/device_recognize_evidence.py --ui-diff-json evidence/v3-M7/device/recognize/r7/mini-toggle-pause.json `
  --shot-a evidence/v3-M7/device/recognize/r7/m7-r7-02-playing.png `
  --shot-b evidence/v3-M7/device/recognize/r7/m7-r7-04-listening-paused.png `
  --region 0.756,0.846,0.790,0.874 --note "MiniPlayer 播放/暂停图标区：播放中→采集暂停（暂停图标→播放图标）"
py -3.14 tools/dev/device_recognize_evidence.py --ui-diff-json evidence/v3-M7/device/recognize/r7/mini-toggle-resume.json `
  --shot-a evidence/v3-M7/device/recognize/r7/m7-r7-04-listening-paused.png `
  --shot-b evidence/v3-M7/device/recognize/r7/m7-r7-10-playing-again.png `
  --region 0.756,0.846,0.790,0.874 --note "MiniPlayer 图标区：采集取消后→再播（播放图标→暂停图标）"
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/r7/snapshot.json

# ── 8) R8（深色/五 Tab/收藏·播放页·设置冒烟/四模式/无旧占位） ───────────────────
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/recognize/r8 `
  --case M7_REC_R8 --lease lead-mtc --steps tools/dev/scenarios/mtc/M7_REC_R8.json
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/r8/snapshot.json

# ── 可选 DARK（深色结果卡/其他版本/历史；+1 次完整识别，计入预算） ───────────────
#   外部声源已播；建议在 r6a 之后或 r8 之后执行。
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/recognize/dark `
  --case M7_REC_DARK --lease lead-mtc --steps tools/dev/scenarios/mtc/M7_REC_DARK.json
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/dark/snapshot.json

# ── 可选 D16（需另出无指纹资产的降级包；默认跳过登记缺口） ─────────────────────
# py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/recognize/d16 `
#   --case M7_REC_D16 --lease lead-mtc --steps tools/dev/scenarios/mtc/M7_REC_D16.json
# py -3.14 tools/dev/device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/d16/snapshot.json

# ── 9) CLEANUP + 清发现页缓存 + POST 快照 ──────────────────────────────────────
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/recognize/cleanup `
  --case M7_REC_CLEANUP --lease lead-mtc --steps tools/dev/scenarios/mtc/M7_REC_CLEANUP.json
py -3.14 tools/dev/device_discover_evidence.py --clean-cache `
  --report-json evidence/v3-M7/device/recognize/cleanup/clean-cache.json
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/post/snapshot.json
```

**生成 manifest 与自测（真机证据全部落盘后）**：

```powershell
# 1) 证据自测（合成夹具；不碰真机/不写 evidence）
py -3.14 tools/dev/m7_evidence_selftest.py
# 2) 生成 manifest（--code-sha = 被验代码 commit；--device-slices recognize 只收本片）
py -3.14 tools/dev/evidence_v3.py --round v3-M7 --code-sha 099da8fb `
  --ci-run-json evidence/v3-M7/ci/run.json --ci-jobs-json evidence/v3-M7/ci/jobs.json `
  --device-slices recognize
```
- 生成后 **冻结 `evidence/v3-M7/`**（送判期间不再重跑/改文件）；`manifest.criteria[id=device/recognize].ok` 必须 `true` 且 `checks` 全 true、`issues=[]`；`first_captured_at` / `last_captured_at` ≥ `git.commit_time`。
- 若某轮红：先看 `device/recognize` 的 `issues` 与 `checks`（哪条 false）→ 校正坐标/补拍/按 §1 重试规则重跑该轮（注意预算）→ 重跑 selftest → 重新生成 manifest。**不要改判据口径迁就现场**；现场确实做不到的 → 如实写 §8 与缺口，让裁判判。

## 4 标识 / 可见文案 / 坐标 TBD 表（真机 PROBE 后回填）

> 真机 OCR 只认**屏幕可见文字**；a11y 标识只供 UI 用例/对照，**不能 OCR**。文案唯一源：`ios-v3/Packages/JZCoreKit/Sources/JZCore/RecognizeCopy.swift` / `FailureCopy.swift`（已落盘；如与计划 §2.3 有出入，以代码为准——见 §4.3 差异表）。

### 4.1 标识符（最终，来自 `JZFeatures/Recognize/*` 与 `RootShellView`）

| 区域 | 标识符 | 可见文案（真机 OCR 用） |
|---|---|---|
| 识曲页 | `screen.recognize`（staticText「识曲」）、`recognize.mic`（a11y「开始听歌识曲」/「取消识曲」）、`recognize.stage.state`（value: idle/listening/resolving/result/noMatch/failed）、`recognize.countdown`（聆听时数字）、`recognize.duration.menu`、`recognize.duration.12/15/20` | `识曲`、右上 `听 N 秒`、`点一下麦克风，开始听`、`手机外放，或靠近正在外放的音箱；戴耳机时麦克风听不到` |
| 状态区 | `recognize.status.title`、`recognize.status.detail`、失败态 `recognize.failure.text`、`recognize.retry`、`recognize.openSettings` | idle `点一下麦克风，开始听`；聆听 `正在聆听…` + `还能听 N 秒 · 再点一下可取消 · 手机外放，别锁屏/别切走`；辨认 `正在辨认…` + `比对曲库中`；结果 `听出来了`；没听出来 `这次没听出来` + `确认声源还在放、手机是外放（没戴耳机）、音量别太小。` + `再听一次`；无权限 `需要麦克风权限` + `到「设置 → JZ 音乐 → 麦克风」里打开再试。` + `去设置` + `再试一次`；太小声 `几乎没听到声音` + 同上提示 + `再试一次`；通道失败 `识别没成功` + `酷狗通道：…；网易通道：…。检查网络后再试一次。` + `再试一次` |
| 结果卡 | `recognize.result.card`、`recognize.result.title`、`recognize.result.artist`、`recognize.result.album`、`recognize.result.badge`、`recognize.result.evidence`、`recognize.result.play`、`recognize.result.noplay`、`recognize.result.hint` | 标题/徽标（`原唱`/`原唱(Live)`/`翻唱`/`片段`/`版本`，有平台证据才出现）/歌手/专辑；`识别依据：酷狗 · 听到《…》… · 时长 269s · 早命中`（早命中才有末段）；播放键 `播放这首歌`；无过闸 `找不到同一版本，试试其他版本`（无播放键） |
| 其他版本 | `recognize.other.section`、`recognize.other.count`、`recognize.other.row.N`、`recognize.other.badge.N` | `其他版本`、`N 个`；行：标题 / `歌手 · 专辑` / 时长 `mm:ss`（+ 有证据才有的徽标） |
| 最近识过 | `recognize.history.section`、`recognize.history.row.N`、`recognize.history.empty` | `最近识过`；空态 `第一次用？` + `· 外放不用开到最大，正常音量就够` / `· 一米内，别用手挡住麦克风` / `· 环境太吵就换个地方` |
| 设置页 | `screen.settings`、`settings.section.appearance/play/playbackCache/recognize/data`、`settings.appearance.<mode>`、`settings.recognize.<N>`、`settings.data.recognizeCount/clearRecognize`、`settings.playbackCache.clear`、`settings.diagnostics` | `外观`（`跟随系统`/`浅色`/`深色`）、`播放缓存`/`清空播放缓存`、`识曲`/`聆听时长`/`12 秒` `15 秒` `20 秒`、`数据`/`搜索历史`/`最近播放`/`识曲历史`（`N 条`/`N 首` + `清空`）、`确认清空`、`播放诊断`（诊断页：`播放诊断`、`记录最近 200 条…`、`记录条数 N 条`、`最近记录（新的在上）`；每条 `HH:mm:ss [level] recognize.…`） |
| 收藏/播放页/队列 | `screen.favorites`、`favorites.row`、`player.mini`、`player.mini.toggle`（a11y「暂停/播放」）、`player.title`、`player.artist`、`player.showQueue`、`sheet.queue`、`sheet.queue.row.N`、`player.mode`（a11y「播放模式：…」）、`player.close` | `我喜欢的音乐`、`播放全部`、`随机`、`定位`；播放页 `播放列表`、顶部模式文字 `列表循环`/`随机播放`/`心动模式`/`单曲循环`；队列 `播放列表` + `来自识曲` + `关闭` |
| Tab | `tab.discover`/`tab.favorites`/`tab.recognize`/`tab.downloads`/`tab.settings`（`AppTab.title`） | `发现`、`收藏`、`识曲`、`下载`、`设置`（底部 `[0.0,0.88,1.0,1.0]`） |

### 4.2 坐标 / 区域 TBD（PROBE / 首轮截图后回填；场景里带 `note: TBD` 的步骤）

| 项 | 当前占位 | 用在哪 | 校准方法 |
|---|---|---|---|
| 识曲舞台中心（麦克风） | `tap (0.5, 0.33)` | 所有轮次点麦克风/取消 | 舞台高 236pt、整块可点（`RecognizeStage` Button 包住整块）；PROBE 截图确认；误差容忍大 |
| 结果卡标题 y 带 | `remember_var region [0.27, 0.53, 0.97, 0.575]` | r1/r2/r5/r6a 记 `rectitle`/`newtitle` | 用 probe/r1 结果截图 + `mtc_probe.py ocr` 找标题行的 y；**只取标题行**（别把歌手/徽标混进左端） |
| 结果卡歌手 y 带 | `remember_var region [0.27, 0.568, 0.97, 0.615]` | r1/r2 记 `recartist` | 同上，取歌手行 |
| 其他版本第 1/2 行 y 带 | `[0.04, 0.55, 0.96, 0.63]` / `[0.04, 0.63, 0.96, 0.71]`；点第 2 行 `(0.30, 0.67)` | r2 记 `otherfirst`/`otherrow`、点第 2 行 | 看 `m7-r2-10-others.png`；`scroll_to 其他版本` 后的行位置回填 |
| 收藏第 1 行 y 带 + 坐标 | region `[0.03, 0.21, 0.72, 0.30]`；`tap (0.30, 0.24)` | r7/r8 记 `favsong` + 点行起播 | 看 `m7-r7-01-favorites.png`（r7 首跑若 `r7-remember-song` 失败：按截图回填后重跑；r7 无识别、重跑不耗请求） |
| 最近识过：idle 旧首条 / 底部第 2 行 | idle `remember_var region [0.03, 0.58, 0.72, 0.66]` 记 `oldtitle`；滚到底后 `tap_row region [0.03, 0.55, 0.97, 0.90], index=2`（行序 `[最近识过, 第1条, 第2条]`） | r6a 记旧第 1 条 + 点第 2 条历史行 | 看 `m7-probe-14-recognize-with-history.png`（idle 历史位置）与 `m7-r6a-07-history.png`（底部历史行）；若 `r6a-remember-old-first` 记成「最近识过」→ 把 region 上移/下调避开标题行 |
| 播放页模式按钮坐标 | `tap (0.14, 0.86)` | r8 四模式循环 | 看 `m7-r1-08-player.png`；控制行在底部「播放列表」按钮上方 |
| 播放页/诊断/导航返回 | `(0.107, 0.104)`（播放页收起，M6 实测）；`(0.08, 0.09)`（导航栏左上返回） | r1/r2/r7/r8/r5 | 截图校准；若播放页收起用 `(0.107,0.104)` 不稳，改 `tap_text` 不可行（图标）→ 坐标微调 |
| MiniPlayer 区域 | `expect_var region [0.0, 0.80, 0.80, 0.96]`；打开播放页 `tap (0.30, 0.84)` | r1/r2/r6a/r7/r8 | M6 D14b 实测 0.30,0.84；MiniPlayer 在 Tab 栏上方 |
| r7 图标区 region | `--region 0.756,0.846,0.790,0.874`（阈值 0.02；工具默认值已收紧） | r7 两份 ui-diff | 看 `m7-r7-02-playing.png`/`-04-listening-paused.png`；只圈 MiniPlayer 右边播放/暂停按钮（**别包含顶部进度条/最右下一首**，进度条在动会污染差分）；`changed_ratio` 应远大于 0.02；若图标位置随机型/布局偏 → 按截图回填 region |
| 队列行区域 | `expect_var region [0.0, 0.16, 1.0, 0.92]` | r2/r6a | 队列 sheet 列表在 header 下方；全屏 OCR 也会命中 |
| `r5` 数据/识曲设置滚动 | `scroll_to 聆听时长` 后小滑 `0.66→0.52` | r5/r8/cleanup | 防止「聆听时长」贴底导致分段控件在屏外 |
| 诊断页条数/行高 | 全屏 OCR `recognize.*`；必要时 `region [0.0, 0.15, 1.0, 0.80]` | r1/r5/d16 | 诊断条目等宽小字；整屏 OCR 应可读；若漏字 → 对 `m7-r5-09-diagnostics.png` 加 region 放大重跑该 expect（或看截图人工核对，但 `r5-diag-*` 不降级） |

### 4.2.1 真机 PROBE / 首跑实测定标（2026-12-16；坐标均为 1179×2556 归一化中心）

| 项 | 实测 | 落地 |
|---|---|---|
| 识曲舞台（麦克风） | 整块中心 `(0.5,0.33)` 可点；PROBE 进入聆听，r1/r3a 同 | 维持 |
| 结果卡标题 / 歌手 | 标题「晴天」`y=0.5456,x=0.340`；歌手「周杰伦」`y=0.5753`；专辑「叶惠美」`y=0.5974`；「原唱」徽标 `x=0.456,y=0.549` | r1/r2/r5/r6a 原 region（`[0.27,0.53,0.97,0.575]` / `[0.27,0.568,0.97,0.615]`）实测取到 `晴天` / `周杰伦`（`_rows_in` 按 y 分行，徽标/专辑不抢 `rows[0]`） |
| 其他版本（两轮上滑 `0.74→0.42`，各 380ms/20 步） | 标题「其他版本」`y=0.236`；第 1 行标题 `y=0.279`（`(铃声版)`），第 2 行 `y=0.340`（`(伴奏)`），第 3 行 `y=0.402`（`(Live)`）；副标题比标题低约 0.024 | r2 去掉 `scroll_to`，固定两次上滑；`otherfirst` region `[0.12,0.255,0.60,0.305]`→`(铃声版)`，`otherrow` `[0.12,0.315,0.60,0.365]`→`(伴奏)`；`tap_row` 点第 2 行标题（`x≈0.176,y≈0.339`）；`_norm` 统一全/半角括号，使 `(伴奏)` 可在 MiniPlayer/播放页/队列命中 |
| 收藏第 1 行 / MiniPlayer | 行标题「你比从前快乐」`y=0.247`；点 `(0.30,0.247)` 起播；MiniPlayer 标题 `y=0.845`；点 `(0.30,0.845)` 开播放页；暂停/播放图标 `x≈0.765–0.778,y≈0.855` | r7/r8 原坐标可用；r7 图标差分区改为 `0.756,0.846,0.790,0.874`（PROBE 播放→暂停 ratio 0.182） |
| 播放页模式按钮 | 循环图标中心 `(0.225,0.860)`；原估 `(0.14,0.86)` 点空（4 次都停在「列表循环」）；`(0.225,0.86)` 实测 `列表循环→随机播放→心动模式→单曲循环→列表循环` | r8 4 处 tap 改 `(0.225,0.86)`；模式文本在顶部居中 `y=0.105`，region `[0.2,0.05,0.8,0.16]` 命中 |
| 播放页收起 / 诊断返回 | 收起 `(0.107,0.104)` 实测回到结果页；诊断返回 `(0.08,0.09)` 实测回设置 | 维持 |
| 诊断页 | `播放诊断` 入口 `y≈0.39`；进入后若此前播过歌，顶部是 `lyrics.outcome` 大条目（整段歌词），`recognize.*` 在下方；`scroll_to "recognize."` 后 `recognize.channel.kugou:ok=5`/`recognize.early.kugou:hit=5` 可 OCR | r1/r5 在诊断期望前加 `scroll_to "recognize."` + 截图；实测 r1 命中 |
| 最近识过（idle 1 条） | 标题 `y=0.555`；第 1 条标题「晴天」`y=0.597`，歌手 `y=0.621` | r6a `oldtitle` region `[0.03,0.58,0.72,0.66]`→`晴天` |
| 最近识过（结果页滚到底，1 条） | 标题 `y=0.705`；第 1 条标题 `y=0.747`、歌手 `y=0.770`；MiniPlayer 标题 `y=0.845` | 推断 2 条时滚到底：标题≈0.643、第 1 条≈0.685、第 2 条（旧首条）≈0.747；r6a `tap_row` region `[0.03,0.715,0.72,0.775]` 取第 2 条标题（避开第 1 条副标题与 MiniPlayer）；若现场布局偏移，按 `m7-r6a-07-history.png` 校正 |
| 时长/数据设置滚动 | `scroll_to 聆听时长` 后可 `tap_text "12 秒"`（cleanup 实测 `12 秒 @y=0.604`）；`scroll_to 识曲历史` 直接可见数据三行，**不要再向下拖**（会甩回顶部） | r5/r8/cleanup 去掉多余上滑；r6b/cleanup 去掉 `scroll_to 识曲历史` 后的下拉 |

### 4.3 标识/文案与计划 §2.3 的差异（以实际代码为准；真机 OCR 用右侧实际值）

| 项 | 计划 §2.3 | 实际代码（`RecognizeCopy`/`FailureCopy`/UI） | 处理 |
|---|---|---|---|
| 无权限标题 | 计划举例「没有麦克风权限」 | `需要麦克风权限`（`FailureCopy.recognizeNoPermissionTitle`） | 场景/报告/证据统一用 `需要麦克风权限` |
| 无权限详情 | 计划「设置 → JZ 音乐 → 麦克风」引导 | `到「设置 → JZ 音乐 → 麦克风」里打开再试。` | 同上（含「设置」「麦克风」） |
| 无权限重试按钮 | 计划「再听一次」 | `再试一次`（failed 态统一；`noMatch` 才是 `再听一次`） | 场景用 `再试一次` |
| 通道失败文案 | 计划「通道失败（可看原因）」 | 标题 `识别没成功`；详情 `酷狗通道：…；网易通道：…。检查网络后再试一次。`；按钮 `再试一次` | 场景/手动 expect 用 `识别没成功`/`酷狗通道`/`网易通道`/`检查网络`/`再试一次` |
| 播放键文案 | 计划「播放」 | `播放这首歌`（`RecognizeCopy.playAccessibility`，既是可见文案也是 a11y） | 场景 `tap_text 播放这首歌`、`expect_text 播放这首歌` |
| 结果卡无播放键提示 | 计划「找不到同一版本，试试其他版本」 | 一致（`RecognizeCopy.noPlayableHint`） | — |
| 徽标 `原唱(Live)` | 计划含 | 一致（`badgeOriginalLive`）；另有 `翻唱 · 原唱：…`（当前不触发） | 徽标不硬判必有（无证据不标） |
| 舞台状态容器 | 计划 `recognize.stage` | 实际 `recognize.stage.state`（value=phase；`recognize.mic` 是按钮，a11y label 开始/取消） | 场景只 OCR 可见文案；坐标点舞台 |
| 其它 | 计划 `recognize.failure.text` 等 | 一致（`FailureCopy` 文案；`noMatch` 的说明用 `recognize.status.detail`，`failed` 用 `recognize.failure.text`） | — |

## 5 checks 对照表（`device_recognize_entry`；38 项含 probe；+dark/d16 各 1 项）

> 判定：`ok = not issues and all(checks.values())`；`issues` 与 `checks` 分开（`audio_files.present`/`recognize_history.present` 用显式布尔，不靠 dict 真值）。`min` = 该轮 `manifest.results` 条数下限；所有 `results[].ok` 必须为 true、`verdict == "PASS"`。`r/w` = 可写（走查产生）/"只读"。

| # | check | 轮次 / manifest 结果 id | 快照 / 报告 / diff 字段 | 说明（对应判据） |
|---|---|---|---|---|
| 1 | `pre_baseline` | — | `pre/snapshot.json`：`recognize_history.count==0`、`settings.values.recognizeSeconds==12`、`appearance=="system"`、`settings.present==true`、`favorites.titles!=[]`、`legacy.downloads_sha256` 非空、`search_history.count==0`、`recent_plays.count==0` | 基线干净（S1-7/9/10 前置） |
| 2 | `pre_no_audio_files` | — | `pre.audio_files`：`present==false`、`unexpected==[]`、`unexpected_count==0`、`recording_only_in_known==[]`、`scan_errors==[]` | 录音不落盘基线（S1-2/R12） |
| 3 | `r1_result_card` | r1：`r1-result-title`、`r1-result-evidence`、`r1-result-versions`、`r1-play-visible`、`r1-remember-title`、`r1-remember-artist`、`r1-no-nomatch`、`r1-no-channelfail`、`r1-no-silent` | — | 结果卡齐全：`听出来了`/`识别依据`/`其他版本`/`播放这首歌`/标题/歌手；无失败态（S1-4/5） |
| 4 | `r1_playback_consistent` | r1：`r1-tap-play`、`r1-mini-title`、`r1-mini-artist`、`r1-player-open`、`r1-player-title`、`r1-player-artist` | — | 点播放→MiniPlayer→播放页 标题/歌手=卡片（同源；S1-5/R6） |
| 5 | `r1_early_hit` | r1：`r1-early-hit`（结果证据含 `早命中`）、`r1-diag-early`（`recognize.early.kugou`） | — | 早命中提前收工（S1-3/R1；`<12s` 现象） |
| 6 | `r1_diag_kugou` | r1：`r1-diag-kugou`（`recognize.channel.kugou`）、`r1-diag-no-netease`（无 `recognize.channel.netease`） | — | 早命中轮只酷狗请求（R1 口径；诊断页 OCR） |
| 7 | `r1_history_added` | r1：`r1-remember-title` | `r1.recognize_history`：`count>=1`、`count ∈ {probe.count, probe.count+1}`、`titles[0]` 匹配 OCR 主标题；`pre.recognize_history.count==0` | 成功结果写历史、最新在前；probe 先写过则允许同曲去重（S1-7/R10） |
| 8 | `r1_no_audio_files` | — | `r1.audio_files` 清洁 + 相对 `pre.unexpected` 无新增 | 采集/识别全程无录音文件（S1-2/R12） |
| 9 | `r1_search_history_unchanged` | — | `r1.search_history`：`count` 与 `keywords` == pre | E7 不写搜索历史（S1-8） |
| 10 | `r1_data_unchanged` | — | `r1.favorites.titles` == pre、`r1.legacy` == pre | 收藏/旧版未动（相邻面） |
| 11 | `r2_queue_origin` | r2：`r2-tap-play`、`r2-mini-primary`、`r2-open-queue`、`r2-queue-origin`（`来自识曲`）、`r2-queue-primary` | — | 主结果播放：队列来源=来自识曲、首行/当前=主（S1-6/R9） |
| 12 | `r2_current_is_primary` | r2：`r2-player-open`、`r2-player-title`、`r2-player-artist`、`r2-queue-primary`、`r2-mini-primary` | — | 当前=主：播放页/队列/MiniPlayer=卡片（S1-5/6/R6） |
| 13 | `r2_alternatives_queue` | r2：`r2-other-section`、`r2-remember-other-first`、`r2-remember-other-second`、`r2-mini-other`、`r2-alt-player-title`、`r2-alt-open-queue`、`r2-alt-queue-origin`、`r2-alt-queue-current`、`r2-alt-queue-first` | — | 点第 2 个其他版本→队列=其他版本整列、当前=所点、首行=第 1 个其他版本（S1-6/R8/R9） |
| 14 | `r2_history_sane` | — | `r2.recognize_history.count ∈ {r1.count, r1.count+1}`、`r1.titles[0] ∈ r2.titles` | 同曲去重/异曲 +1（R10 去重说明） |
| 15 | `r2_data_unchanged` | — | `r2.favorites`/`search_history`/`legacy` == pre，`r2.audio_files` 清洁 | 收藏/搜索/旧版未动、无录音（E7/R12） |
| 16 | `r3_no_match_no_play` | r3a：`r3a-no-match`（`这次没听出来`）、`r3a-retry-visible`（`再听一次`）、`r3a-detail`（`确认声源还在放`）、`r3a-no-result-title`、`r3a-no-evidence`、`r3a-no-play`、`r3a-no-channelfail`、`r3a-no-silent` | — | 没听出来=独立态、可重试、无结果卡/无播放键（S1-4/9/R4） |
| 17 | `r3_silent_copy` | r3b：`r3b-silent`（`几乎没听到声音`）、`r3b-retry-visible`（`再试一次`）、`r3b-detail`、`r3b-no-result-title`、`r3b-no-evidence`、`r3b-no-play`、`r3b-no-channelfail`、`r3b-no-nomatch`、`r3b-diag-capture`（`recognize.capture`）、`r3b-diag-early`（`recognize.early.kugou`）、`r3b-diag-skip-silent`（`skip-silent`）、`r3b-diag-no-kugou`/`r3b-diag-no-netease`（无 `recognize.channel.*`） | — | 太小声文案 + 可重试 + 无结果/无播放键 + 静音 0 通道请求/诊断（S1-2/9） |
| 18 | `r3_no_fake_result` | r3a/r3b 的 no-result/no-evidence/no-play；r3c：`manual.forbid:听出来了`、`识别依据`、`其他版本`、`播放这首歌` | — | 三类失败/无匹配都无假结果、无假播放键（S1-4/S1-9） |
| 19 | `r3_offline_failure_copy` | r3c（手动 manifest）：`manual.expect:识别没成功`/`酷狗通道`/`网易通道`/`检查网络`/`再试一次` + `manual.forbid:*`；`r3c/manual-report.json`：`ok==true`、expect 命中、forbid 0 命中 | `r3c/snapshot.json`：`recognize_history.count == r2.count` | 离线通道失败：标题+原因（两通道）+重试、无卡死（S1-3/9/R4） |
| 20 | `r3_data_unchanged` | — | `r3a/r3b/r3c`：`recognize_history.count == r2.count`、`favorites`/`search_history`/`legacy` == pre、`audio_files` 清洁 | 失败/无匹配不写历史、无录音（R10/R12） |
| 21 | `r4_permission_guidance` | r4（自动）：`r4-tab`、`r4-idle-copy`、`r4-permission-title`（`需要麦克风权限`）、`r4-open-settings-visible`（`去设置`）、`r4-retry-visible`（`再试一次`）、`r4-permission-detail`（`麦克风`）、`r4-not-listening`、`r4-no-result`、`r4-tap-open-settings`、`r4-system-settings-mic`（`麦克风`） | `r4/manual-report.json`：`ok==true`、`expect` 含 `需要麦克风权限`/`去设置`/`麦克风` | 无权限文案 + 可见「去设置」+ 跳系统设置（S1-2/9/R4/R16） |
| 22 | `r4_manual_recovered` | — | `r4/manual-report.json`：`ok==true`、expect `听出来了`/`识别依据` 命中、forbid `识别没成功`/`这次没听出来`/`几乎没听到声音` 0 命中 | 开启权限→回 App→识别成功（机主录屏；R16） |
| 23 | `r4_data_unchanged` | — | `r4`：`favorites`/`search_history`/`legacy` == pre、`audio_files` 清洁、`recognize_history.count ∈ {r2.count, r2.count+1}` | 权限轮不污染数据（去重或 +1） |
| 24 | `r5_countdown_20` | r5：`r5-settings-recognize`（`聆听时长`）、`r5-tap-20`（`20 秒`）、`r5-idle-copy`、`r5-duration-label`（`听 20 秒`）、`r5-listening`（`正在聆听`） | — | 设置 20 秒→识曲页/倒计时 20（S1-9；截图 `m7-r5-03-recognize-20.png`/`-04-listening-2s.png`） |
| 25 | `r5_dual_channels` | r5：`r5-result-title`、`r5-result-evidence`、`r5-no-early`（无`早命中`）、`r5-no-nomatch`、`r5-no-channelfail`、`r5-remember-title`、`r5-diag-early`（`recognize.early.kugou`）、`r5-diag-kugou`、`r5-diag-netease` | — | 满 20s、早问未中→酷狗+网易都请求→结果（S1-3/R1；D-REC-DUAL） |
| 26 | `r5_duration_restored` | r5：`r5-tap-12`（`12 秒`）、`r5-restored-12`（`听 12 秒`） | `r5.settings.values.recognizeSeconds == 12` | 恢复 12 秒（不把现场留在 20 秒） |
| 27 | `r5_data_unchanged` | — | `r5`：`favorites`/`search_history`/`legacy` == pre、`audio_files` 清洁、`recognize_history.count ∈ {r4.count, r4.count+1}` | 搜索不增/收藏旧版不动/无录音 |
| 28 | `r6_history_tap_play` | r6a：`r6a-history-section-before`、`r6a-history-not-empty`、`r6a-remember-old-first`（idle 记旧第 1 条）、`r6a-result-title`、`r6a-result-evidence`、`r6a-remember-title`、`r6a-history-section`、`r6a-history-first`（首条=新结果）、`r6a-tap-history-second`（`tap_row` 点第 2 条）、`r6a-mini-history`（`oldtitle`）、`r6a-player-history`（`oldtitle`）、`r6a-open-queue`、`r6a-queue-origin`、`r6a-queue-first`（`newtitle`）、`r6a-queue-current`（`oldtitle`） | `r6a_history/before.json`：`count == r5.count`；`r6a_history/snapshot.json`：`count == before.count + 1` 且 `>=2`、`titles[0]` 匹配 `r6a-remember-title`、数据不变、音频清洁 | 历史 +1（换第 2 首）/首条=最新/点第 2 条（=旧第 1 条）→队列=历史整列、当前=所点（S1-6/7/R10） |
| 29 | `r6_history_cleared` | r6b：`r6b-tap-clear-recognize`、`r6b-confirm-title`（`首识曲历史`）、`r6b-tap-confirm`、`r6b-zero`（`0 首`）、`r6b-still-listed`、`r6b-history-section`（`最近识过`）、`r6b-history-empty-title`（`第一次用`）、`r6b-history-tip`（`外放不用开到最大`）、`r6b-no-result` | `r6b/snapshot.json`：`recognize_history.count == 0`、数据不变、音频清洁 | 设置清空→0 首 + 识曲页空态/3 条提示（S1-7/R10；FR-SET-007） |
| 30 | `r7_paused` | r7：`r7-favorites-title`、`r7-remember-song`、`r7-mini-before`、`r7-idle-copy`、`r7-mini-idle`、`r7-listening-1`、`r7-mini-listening` | `r7/mini-toggle-pause.json`：`ok==true`、`changed==true` | 播放中进识曲点麦克风→本机播放暂停（MiniPlayer 暂停→播放图标；S1-2/R3/FR-PLAY-014） |
| 31 | `r7_leave_stops` | r7：`r7-listening-1`、`r7-cancelled-idle`、`r7-cancel-no-listening`、`r7-cancel-no-resolving`、`r7-cancel-no-result`、`r7-listening-2`、`r7-tap-leave-fav`、`r7-leave-idle`、`r7-leave-no-listening`、`r7-leave-no-resolving`、`r7-leave-no-result`、`r7-listening-3`、`r7-player-open`、`r7-player-return-idle`、`r7-player-return-no-listening`、`r7-player-return-no-result` | `r7/snapshot.json`：`recognize_history.count == r6b.count (0)`、数据不变、音频清洁 | 取消/切 Tab/开播放页→自动停、无结果、不转圈、不写历史（S1-1/2/R3） |
| 32 | `r7_resumed` | r7：`r7-tab-favorites-2`、`r7-mini-again` | `r7/mini-toggle-resume.json`：`ok==true`、`changed==true` | 采集后可再播一首（会话恢复；S1-2/R13） |
| 33 | `r8_regression` | r8：34 个 id（五 Tab×5、收藏 2、下载 1、识曲 idle/历史/空态/无占位 5、深色 6、收藏+MiniPlayer 3、播放页+四模式 7、设置 5）见 §1 r8 行 | — | 深色识曲可读、五 Tab、收藏/播放页/设置冒烟、四模式仍在、无旧占位（S1-10/12） |
| 34 | `r8_data_unchanged` | — | `r8`：`favorites`/`search_history`/`legacy` == pre、`recognize_history.count == 0`、`recognizeSeconds == 12`、`appearance == "system"`、`audio_files` 清洁 | 回归轮不污染数据、外观/时长复原、无录音 |
| 35 | `cleanup_actions` | cleanup：15 个 id（外观/播放缓存/12 秒/清历史·最近·搜索/0 条/0 首/识曲空态）见 §1 cleanup 行 | — | cleanup 动作都成功（S1-13 收尾） |
| 36 | `cleanup_post_equal_pre` | — | `post`：`recognize_history.count==0`、`recognizeSeconds==12`、`appearance=="system"`、`favorites`/`legacy` == pre、`search_history`/`recent_plays` == pre（0）、`audio_files` 清洁且无新增；`cleanup/clean-cache.json.ok==true`；`post.caches.{discover,images,url_cache}.present==false` | 复原并与 pre 一致；清测试缓存（R10/R12） |
| 37 | `recognize_shots_present` | — | `device/recognize/**` 下 PNG ≥ 50（计划 65+） | 每轮关键状态有截图（证据完整性） |
| 38 | `probe_no_audio_files`（可选，仅 probe ran） | probe：7 个操作记录（无 expect） | `probe/snapshot.json`：`audio_files` 清洁 | probe 校准轮同样无录音（R12） |
| 39 | `dark_readable`（可选，仅 dark ran） | dark：`dark-select`、`dark-tab-recognize`、`dark-idle`、`dark-listening`、`dark-result-evidence`、`dark-result-title`、`dark-result-versions`、`dark-no-nomatch`、`dark-no-channelfail`、`dark-restore-appearance` | `dark/snapshot.json`：`appearance=="system"`、数据不变、音频清洁 | 深色结果卡/其他版本/历史可读（S1-10；可选） |
| 40 | `d16_single_channel_degraded`（可选，仅 d16 ran） | d16：`d16-tab`、`d16-listening`、`d16-result-title`、`d16-result-evidence`、`d16-play-visible`、`d16-no-channelfail`、`d16-no-nomatch`、`d16-diag-kugou`、`d16-diag-netease`、`d16-diag-fingerprint` | `d16/snapshot.json`：历史≥1、数据不变、音频清洁 | D-16 单通道降级（需降级包；默认 skipped → UI/单测覆盖 + 缺口） |

**`issues` 触发**：缺任一必选轮 `manifest.json` / 可选轮有目录无 manifest / verdict≠PASS / 条数<下限 / 任一 result `ok=false` / 缺必需快照·报告·diff·clean-cache / 必需文件缺 `captured_at` / probe 已做缺 `probe/snapshot.json` / 任一 check false / 截图 <50。`first_captured_at` 早于 code commit → `main()` 把 `ok=false` 并写 `missing_result_lines`。

## 6 诚实限制（预填；真机后回填实际）

1. **识别成功率不做统计门**：本片验收「链路正确 + 结果闸正确 + 可解释失败」，真机取证是若干次成功/失败场景样本，不是「10 次成功率」（需求 A2 的 10 次统计留 M9 矩阵或真机段按预算抽测；本片请求预算 ≤10 次完整识别，已用于场景覆盖）。
2. **识别结果动态**：官方顺序/曲库会变；不写死「必须某歌」。判据是「结果卡=播放页=队列当前项一致、点主/点其他版本/点历史行切歌正确 + 结果卡字段/来源/无假结果」；实际歌名/徽标/通道（酷狗/网易）记 §8。
3. **早命中/双通道请求口径**：6s 早问只问酷狗，命中即提前收工（网易不请求）；未早命中→录满→酷狗+网易并行。r1 强制「早命中 + 只有 `recognize.channel.kugou`（无 netease）」；r5 强制「早问未中（无`早命中`）+ 两条通道都有请求」；精确秒数（6s/12s/20s）由 `RecognizePoliciesTests`/`RecognizeEngineTests` 钉，真机只验现象 + 截图/截图时刻。
4. **网易 12s 窗**：`fingerprintWindowSeconds=12`、`minimumNeteaseCaptureSeconds=11` 由单测钉；真机只验「20s 档晚 3s 起播→网易有请求/有结果或无结果」的现象。
5. **离线轮断 USB**：飞行模式一开 USB 断（M6 实测）→ r3c 由机主手动录屏 + `discover_manual_verify.py`；自动轮只能 USB 在线跑。开飞行后等 10 秒再开 App；录屏前不要在线打开 App。
6. **权限/系统设置**：系统弹窗/系统设置页属系统 UI，HID 不稳 → r4 自动轮只验无权限文案/去设置/系统设置页 `麦克风`；「开启→回 App→识别成功」由机主录屏；首次弹窗只在 r1 首次点麦克风时记录（若装包前已授权 → 如实记「首次弹窗未观测」）。
7. **D-16 真机删资产未做**：`d16` 可选轮需另一个无 wasm 资产的降级包（超出本片出包范围）→ 默认 `optional_rounds.skipped` 含 `d16`；由本机单测（网易资产缺失/编码失败→酷狗单通道照常出结果）+ UI `testNeteaseUnavailableDegradesToKugou`（`JZ_RECOGNIZE_SINGLE_CHANNEL=1`/`single` 场景）+ `gates` G24 覆盖；真机删资产演练登记缺口（V1 前/M9 补）。`afp.wasm` 无授权保留风险按 D-16 登记。
8. **其它版本搜索行无平台原唱证据**：v3 搜索适配器未接网易 `originCoverType`/酷狗 `trans_param.is_original` 继承 → 搜索补进来的其他版本行默认不标「原唱」（无证据不标）；主结果/候选行按通道 `is_original` 标注。FR-REC-007「其它版本原唱继承」登记缺口（`v3-M7-plan.md` §3-1）。
9. **录音不落盘**：用 `device_recognize_evidence.py --snapshot-json` 的 `audio_files` 扫描证明：扫描 `/Documents`、`/tmp`、`/Library/Caches`（排除已知合法音频目录：下载/导入/旧版音乐/导入暂存/播放缓存 `Library/Caches/Media`），`unexpected` 必须空、`recording_only_in_known` 必须空、`scan_errors` 必须空；`pre`/`r1`/`r3a-c`/`r4`/`r5`/`r6a`/`r6b`/`r7`/`r8`/`post` 全比对。`Library/Caches/Media` 会因播放增长（是播放缓存、不是录音；已知合法目录，单列 `known_audio.playback_cache_media` 供核对）。注意：**若 `/tmp` 或 `/Library/Caches` 在 HouseArrest 下不可读，`scan_errors` 会如实记录并使 `pre_no_audio_files` 红**（不静默放行）→ 先排查 AFC 路径（不是放宽判据）。
10. **诊断是内存 ring（200 条）**：杀 App 即清。诊断页必须在**结果/失败出现后、杀 App 前**立即看（各轮场景已按此排）；ring 含 200 条，单轮事件远少于上限，不受截断影响。
11. **队列行数/当前项**：OCR 不数行、认不出当前项高亮/喇叭图标；「行数=1+其他版本数、首末行」由截图人工核对 + UI（`sheet.queue.row.*` 精确断言）+ 单测钉；当前项以「播放页标题=卡片标题=队列首行 + 截图高亮/喇叭」为证。
12. **r7 播放/暂停态**：图标态不可 OCR → `--ui-diff-json` 图标区像素差分（`changed=true`）+ 截图人工核对；「正常出声」以 MiniPlayer 标题/图标回到播放态 + 操作者听感为准；`PlaybackEngineTests`/`FavoritesUITests` 钉播放语义。
13. **深色**：r8 只验识曲 idle/空态可读；结果卡/其他版本/历史深色由可选 `dark` 轮（`skipped` 时仅模拟器/UI 覆盖）；AX/VoiceOver 全量留 M9。
14. **r4 录屏 expect `麦克风`** 同时命中引导文案与系统设置行；实际开门路径以截图为准。**r3c expect 不写 `网络不可用`**（保稳：只用 `识别没成功`/`酷狗通道`/`网易通道`/`检查网络`/`再试一次`）；实际原因（多为 `网络不可用，等网恢复后重试`）看帧/报告并记 §8。
15. **`r1_result_card` 不硬判徽标必有**：徽标只在平台证据（酷狗 `is_original` 等）出现；无证据不标（FR-REC-007）。截图人工核对：若出现则记实际值（`原唱`/`原唱(Live)`/`翻唱`/`片段`/`版本`）。
16. **`r3a` 用非音乐声**（说话声/白噪声）：纯安静会落 `几乎没听到声音`（r3b 态）；若现场非音乐声被某通道判出结果/判成通道失败 → 如实记录并换声源重试一次；仍不行 → 停、登记（不硬改判据）。
17. **r2 无其他版本**：换备选歌至多重试 1 次；仍无 → 停并登记（`r2_alternatives_queue` 红/缺口如实写，不硬造）；`r2` 的 `其他版本` 行条数/首末行以截图 + UI 钉。
18. **`probe` 消费 1 次识别**：若想省请求：跳过 probe（`skipped`），r1 用 §4 保守区域、r1 截图后回填 r2..r6a 区域；代价是多一次校准回跑风险。默认推荐跑 probe。
19. **本机/模拟器互补范围**：`RecognizeUITests`（12 条）+ `swift test` 覆盖：clip 不当主结果、翻唱不抢原唱、同名不同歌手不自动播、无匹配/通道失败/无权限/太小声文案、D-16 单通道降级、其它版本/历史队列、倒计时与取消/切 Tab 自动停、听 N 秒菜单；真机不重复穷举这些分支。
20. **App Intents「听歌识曲」自动开录**（FR-SYS-004）= M8，本片不接；心动/助眠（S2/S3）与三 owner `AudioSessionArbiter` 不在片 1；`JZ_RECOGNIZE_*` 只对 DEBUG+`JZ_DEMO` 生效，Release 包不认（真机自动轮必须真实识曲）。**其它版本搜索行无原唱**、**D-16 真机未删资产**、**识别成功率不做统计门** 为已登记缺口。

## 7 真机前状态（2026-12-16；待下一段回填实测数字）

- [x] `docs/dev/v3-M7-S1-device-checklist.md` **v1.0 真机前定稿**（轮次/场景/check↔字段表/手动轮命令/TBD 表/诚实限制；坐标 TBD 待 PROBE 回填）。
- [x] 场景 JSON：`M7_REC_PROBE/R1/R2/R3A/R3B/R4/R5/R6A/R6B/R7/R8/CLEANUP/DARK/D16` 共 14 个；全部 `json.load` 通过、**268 个 id 全局唯一**；每个轮次的判据 id 与 `evidence_v3` 一一对应（selftest 直接从场景生成 manifest 验证）。
- [x] `tools/dev/device_recognize_evidence.py`：`--snapshot-json`（settings/recognize_history/search/favorites/recent/legacy/audio_files/caches）、`--audio-scan-json`、`--ui-diff-json`、`--selftest`（15 项全 PASS）；只读（listdir/stat/pull）。
- [x] `tools/dev/evidence_v3.py`：新增 `device_recognize_entry` + `main()` append 切片（`--device-slices recognize`）与 **G24 变异演练可选 criteria**（G23 之后、device 切片之前，仅 append；`criteria[2]` 回填不受影响）；既有 entry 未改；`m7_evidence_selftest.py` **33 PASS + 1 SKIP（真实 v3-M7 尚未落盘）**：合成 38 checks 全 true（可选 dark+d16 → 40）；18 个坏例全红；`main()` 合成 manifest ok（criteria = 4 固定 + uitest + g24 + device，`criteria[2]` 仍 swift-test、executed=900）；时间链早于 commit → 红；真实 `g24-recognize-drill.log` ok；真实 M6 S1 39 checks / S2 77 checks 仍 ok。
- [x] `tools/dev/device_recognize_evidence.py --selftest`：**15 PASS**（信封/显式 present/损坏/拉取失败不静默/音频 diff/UI 区域差分/尺寸不一致）。
- [x] **本机判据（实测，2026-12-16）**：`bash tools/dev/verify.sh` = **20 道闸 + 20 场考试**；`swift test` = **917 / 0 failures**、0 skip；`test_baseline.txt` `min_tests=917`；`check_pbxproj_v3.py` 通过（**108 对象 / 3 target**）；G24 + G24 考试（62 红 + 12 绿 + 3 环境）；`g24-recognize-drill.log`（HEAD=`099da8fb`，mtime 15:28；`✔ M1`…`✔ M4` + `✅ G24 变异演练通过`，153.0s）→ `evidence_v3.main()` 已按文件存在追加该可选 criteria，selftest 真仓库校验 ok。
- [x] **CI 四 job**：run #66（https://github.com/thewonderfulkey/JZ-private-music-/actions/runs/49774895469）；gates/logic/ipa success；simulator 首次排队 15 分钟被 GitHub 取消（未开始）→ `rerun-failed-jobs` 后 success；**UI 86 tests / 0 failures / 0 skipped / TEST SUCCEEDED**（既有 74 + `RecognizeUITests` 12 全过）；logic success（本机 `swift-test.txt` 实测 `Executed 917 / 0 failures`）；IPA `JZ-Music-v2.5.0-099da8f-r66-ios-unsigned.ipa`（4,149,913B；**IPA 预检**：三资产在 `Payload/JZMusicHelper.app/` 根、sha256 与源码一致；Info.plist 2.5.0(1)/麦克风文案/audio 后台/文件共享齐全）；识曲 6 张截图 `simulator/evidence-v3-shots/recognize/{listening,result,versions,no-match,no-permission,history}.png`（+ 既有 player/discover；workflow `recognize_wanted` 生效）。
- [ ] 真机：按 §0–§3 执行；`evidence/v3-M7/device/recognize/**` 落盘；`py -3.14 tools/dev/m7_evidence_selftest.py` 绿（真实 v3-M7 项）；`evidence_v3.py --round v3-M7 --code-sha 099da8fb --device-slices recognize` 生成 `manifest.json` → `device/recognize` ok=true、38/40 checks 全 true、`first_captured_at ≥ commit_time`；冻结证据 → `S1-EVIDENCE-INDEX.md` / `judge-s1-request.md` → 独立裁判 → `judge-s1.md`。

## 8 真机执行结果与新增发现（2026-12-16；sweep 完成；仅 r3b 判红=软件缺陷，其余全部 PASS）

### 8.1 已跑轮次（按实际执行顺序；被验产品代码 `099da8fb` 未改）

| 轮次 | 结果 | 关键事实 / 证据 |
|---|---|---|
| 装包 | ✅ | CI #66 未签名包 `JZ-Music-v2.5.0-099da8f-r66-ios-unsigned.ipa`（4,149,913B）→ 全能签局域网签名 `build/signed/JZ 音乐_2.5.0_20261216204511.ipa`（4,280,485B）→ `apps install` 成功；旧数据保留（旧版 `downloads.json` sha `cd4827913fb8…`、`Download/Music` 689 文件、收藏 `["你比从前快乐"]`） |
| pre | ✅ | `13:07:39Z`：recognize 0 / search 0 / recent 0 / 12 秒 / system / 收藏 `你比从前快乐` / legacy `cd4827…` / 缓存全空 / `audio_files.present=false`、`unexpected=[]`；`known_audio` 单列旧版 `Heartbeat` 6、`SleepSounds` 3、`playback_cache_media` 0、`download_music` 689。基线清理用 `M7_REC_CLEANUP`（含 `cleanup-pause-playback`）在临时目录跑 25/25 PASS 后清发现页缓存再拍。 |
| probe | ✅ 7/7 | 外部声源 = PC Realtek 扬声器（80%）循环播放《晴天》（15s 起 90s 片段）；识别 **晴天 / 周杰伦 / 叶惠美 / 原唱**；识别依据含「早命中」；诊断 `recognize.channel.kugou:ok=5`、`recognize.early.kugou:hit=5`、`recognize.resolve:main=1,others=10`，**无 netease**；历史 1（晴天）；「其他版本」10 个（铃声版/伴奏/Live/清柚/史詩版/吴雨霏/舟子/R&B版/抖音Remix/张信哲）；14 张截图；`probe_snapshot` 历史 1、audio clean。 |
| r1 | ✅ 28/28（第 2 跑） | **attempt1**（24/27，留档 `r1/attempt1/`）：`r1-listening` 因 `allow-mic` 白等 4s + sleep 2.2s 被推到 tap+9s（已进「正在辨认」）；`r1-diag-*` 被 `lyrics.outcome` 大条目顶到屏外。→ 改场景时序（allow 0.8s、0.4s/0.6s）并加 `scroll_to "recognize."`。**attempt2**：`r1-listening` PASS；结果 `听出来了`/`识别依据`/早命中/`其他版本`/`播放这首歌`；`rectitle=晴天`、`recartist=周杰伦`；播放后 MiniPlayer=播放页=`晴天/周杰伦`；诊断 `recognize.channel.kugou:ok=5`、`recognize.early.kugou:hit=5`、无 netease；历史 1；`r1-allow-mic` 记「允许未出现」→ **首次弹窗未观测（装包前已授权）**；audio clean。 |
| r2 | ✅ 29/29（第 3 跑） | **attempt1**（24/28，留档 `r2/attempt1/`）：两次固定上滑甩过头 + 括号版本名被 `expect_var` 截断。→ `scroll_to "其他版本" target_y=0.24±0.025`、`otherfirst=(铃声版)`/`otherrow=(伴奏)`、`expect_var` 加 `keep_suffix`。**attempt2**（28/29，留档 `r2/attempt2/`）：仅 `r2-alt-player-title` 全屏 OCR 把「晴天 (伴奏)」吞右括号（截图/队列/MiniPlayer 都正确）。→ 给该步补标题区 `region [0.20,0.50,0.85,0.62]`。**第 3 跑前清空识曲历史**（0 请求，恢复 `[晴天]` 状态）；**attempt3：29/29 PASS**；`otherfirst=(铃声版)`、`otherrow=(伴奏)`；主结果→MiniPlayer/播放页/队列首行+当前=主；点第 2 个其他版本（`tap_row` `(伴奏)` @0.181,0.336）→ MiniPlayer `晴天 (伴奏)`、播放页 `晴天 (伴奏)`、队列当前 `晴天 (伴奏)`、队列首行 `(铃声版)`；历史 1；search 0；收藏/旧版不变；audio clean。 |
| r3a | ✅ 11/11 | 白噪声（50s 循环，amplitude 0.35）外放；`这次没听出来` + `再听一次` + `确认声源还在放`；无结果卡/无播放键/无通道失败/无太小声；历史仍 1（晴天）；search 0；收藏/旧版不变；audio clean；6 张截图。 |
| r3b | ❌ 真机失败（4 次；软件问题） | 第 1 次 21:43 环境 VLF 污染（历史写入 VLF；已清历史 + 重跑 r2 恢复）；第 2/3/4 次均落「这次没听出来」（`noMatch`）而非「几乎没听到声音」。第 4 次：预暂停本机（a11y 确认 paused）、媒体音量 0、勿扰、PC 静音、手机放关闭抽屉+毛巾；PC 麦克风全程回录 mean -60.0dB / max -35.2dB；仍 `noMatch`（peak ≥ 0.008 → 走通道 → 无候选；历史保持 `[晴天]`、audio clean）。详见 `evidence/v3-M7/device/recognize/r3b_silent/FINDING-too-quiet.md` 与 §8.5。 |
| r3c_offline | ✅ 手动录屏（手动 expect 全中） | 录屏 `manual/R3C.mov`（12-16 22:35，12,225,084B，86.2s）→ 58 帧；`识别没成功`/`酷狗通道`/`网易通道`/`检查网络`/`再试一次` 各 7 帧全中，forbid 0；实际原因 = `酷狗通道：网络不可用，等网恢复后重试；网易通道：网络不可用，等网恢复后重试。`；无假结果/无播放键/无假播放；`r3c_offline/snapshot.json` 历史 1 `[晴天]`、search 0、收藏/旧版不变、audio clean。1 次尝试（预算 12/15）。 |
| r4 | ✅ 自动 10/10 + 手动 expect 全中 | 自动轮 `M7_REC_R4`（机主先关 设置→JZ 音乐→麦克风）：`需要麦克风权限`+`去设置`+`再试一次`+详情，不进入聆听/无结果；点 `去设置` → 系统设置页「JZ 音乐」/「麦克风」（截图 `m7-r4-01..04`）。机主录屏 `manual/R4.mov`（22:46，5,560,871B，51.1s）→ 35 帧：`需要麦克风权限`/`去设置`/`麦克风`/`听出来了`/`识别依据` 全中，forbid 0（无 识别没成功/这次没听出来/几乎没听到声音）；结果帧 晴天/原唱/周杰伦/叶惠美，识别依据 `酷狗·早命中`。`r4/snapshot.json` 历史 1（同曲去重）`[晴天]`、search 0、收藏/旧版不变、audio clean。1 次尝试（预算 13/15）。 |
| r5 | ✅ 25/25 | 设置 20 秒 → 识曲 `听 20 秒`；`[PASS] r5-tap-mic` 后 3.2s PC 外放《晴天》→ 6s 早问未中：诊断 `recognize.early.kugou:miss`、`recognize.channel.kugou:ok=3`、`recognize.channel.netease:ok=3`；结果 `听出来了`/无`早命中`；恢复 12 秒；`r5/snapshot.json` `recognizeSeconds=12`、历史 1 `[晴天]`、search 0、收藏/旧版不变、audio clean。1 次尝试（预算 14/15）。 |
| r6a | ✅ 19/19（第 2 跑） | **attempt1**（17/19，留档 `r6a_history/attempt1/`）：识别《稻香》成功、历史 `[晴天]→[稻香,晴天]`（+1），但固定 region 的 `tap_row` 点到了「最近识过」标题（实际起播第 1 条稻香），`r6a-mini-history`/`r6a-player-history` 红——判为**场景点击落点**问题（点第 2 条历史行对照：MiniPlayer 切「晴天」）。→ 给 `mtc_runner` 加 `tap_var`（按记住的 `oldtitle` 精确匹配行），`M7_REC_R6A.json` 改用它；**attempt2**（批准 16 后）：`oldtitle=稻香`、识别《七里香》、`tap_var` 点中「稻香」@(0.078,0.759)；MiniPlayer/播放页=稻香；队列=历史整列（`来自识曲`、首行=七里香）；历史 `[七里香,稻香,晴天]`（before 2 → after 3，+1）；search 0、收藏/旧版不变、audio clean。预算 +2（attempt1+2，合计 16/16）。 |
| r6b_clear | ✅ 15/15 | 设置→数据 `识曲历史` 清空→`确认清空`（弹层 `清空 3 首识曲历史？`）→ `0 首`；回识曲空态 `第一次用？`+3 条提示；`r6b_clear/snapshot.json` 历史 0、search 0、收藏/旧版不变、audio clean。0 次尝试。 |
| r7 | ✅ 27/27 + 2 diff | 收藏《你比从前快乐》起播→进识曲点麦克风→本机播放暂停（`mini-toggle-pause` changed_ratio 0.182）；取消/切 Tab/开播放页三次都在 ~2s 内回 idle、无结果；回收藏再播（`mini-toggle-resume` 0.182）；`r7/snapshot.json` 历史 0、search 0、收藏/旧版不变、audio clean。0 次尝试（均 <6s 取消）。 |
| r8 | ✅ 38/38（第 2 跑） | **attempt1**（37/38，留档 `r8/attempt1/`）：`r8-settings-recognize` 红——`scroll_to 聆听时长` 的 OCR 看到 y=0.23，但设置长页惯性继续滚，1.3s 后截屏已到播放缓存区（场景时序，不是产品）；→ 该 `scroll_to` 改 `target_y=0.5,tol=0.08`。**attempt2**：五 Tab、深色/跟随系统、无旧占位、播放页四模式 `列表循环→随机播放→心动模式→单曲循环→列表循环`、设置 `聆听时长 12 秒`、数据 `识曲历史 0 首`；`r8/snapshot.json` appearance system、12 秒、历史 0、search 0、收藏/旧版不变、audio clean。0 次尝试。 |
| cleanup | ✅ 25/25 | `cleanup-pause-playback`→设置：跟随系统、清空播放缓存（确认）、识曲 12 秒、清空识曲历史/最近播放/搜索历史（各确认）→ `0 首`/`0 条`；回识曲空态；`device_discover_evidence.py --clean-cache` → `cleanup/clean-cache.json` ok=true。0 次尝试。 |
| post | ✅ | `post/snapshot.json` 与 `pre` 一致：appearance system、recognizeSeconds 12、识曲历史 0、搜索 0、最近 0、收藏 `["你比从前快乐"]`、legacy sha `cd4827…`、文件数 `{Download/Music:689, Download/Cover:688, Download/Lyrics:671}`、`audio_files.present=false`、unexpected/recording_only_in_known/scan_errors 全空、发现页/图片/URL 缓存全空。 |

**请求预算（实际，最终）**：完整识别尝试 **16/16** = probe 1、r1 2、r2 3（含 2 次场景/OCR 校正重跑 + 1 次清历史后恢复）、r3a 1、r3b 4（1 次环境污染 + 3 次 noMatch；均发了通道请求）、r3c 1、r4 1、r5 1、r6a 2（attempt1 误靶 + attempt2）。`dark`/`d16` 不做（skipped）。老板批准 14 → 15 →（r6a 误靶后）16。**全部剩余轮次已跑完，0 次新增识别请求；不再外发。**

### 8.2 当前停点（真机 sweep 完成；下一步=修 r3b 的新 build 轮次）

> **2026-12-17 更新**：新 build `2391140b` 的自动轮与 r3b 二次标定见 §8.7；**当前停点以 §8.7 为准**（本节是旧 build `099da8fb` 的收尾记录）。

- 真机 sweep 已跑完（除可选 `dark`/`d16` skipped）：`pre → probe → r1(第2跑) → r2(第3跑) → r3a → r3b(4 次，红) → r3c(手动) → r4(自动+手动) → r5 → r6a(第2跑) → r6b → r7 → r8(第2跑) → cleanup → post`；预算 16/16 用尽。
- **本 build（099da8fb）不能绿交付**：唯一产品缺陷 = r3b `tooQuiet` 不可达（§8.5）；其余轮次全 PASS、`post == pre`、无录音、无假结果、搜索/收藏/旧版未动。
- **未生成最终 manifest/未送裁判**：`m7_evidence_selftest.py` 合成测试全 PASS（真实 v3-M7 入口预期红：r3b 轮非 PASS + `r3_silent_copy`；另有 `r6_history_tap_play` —— r6a 当前 `before.json` count=2（attempt1 副产物）≠ r5 count=1，属本 build 证据链副作用，行级判据 attempt2 19/19 全绿；新 build 重跑可恢复干净链）。`evidence/v3-M7/manifest.json` 尚未生成/未冻结，等修复后的新 build 重跑。
- **下一轮（新 build）**：`tooQuiet` 修复已落码（见 §8.6：`RecognizeSilenceRule` + 6s 静音不发请求 + 诊断 + 单测；本机 `swift test` 927/0、20 闸 + 20 考试全绿）→ 待 commit/push/CI/新包 → **按时间链规矩（所有真机证据 `captured_at ≥ code commit_time`），新代码 commit 后本 build 全部真机证据失效，需在新包上重跑整套真机轮次（含 r3c/r4 手动录屏；预计至少 16 次识别尝试，需老板另批预算）** → manifest → 独立裁判。
- 本 build 真机阶段**未改产品代码**；只改取证工具/场景：`mtc_runner.tap_var`（+ `m7_evidence_selftest.RECORDING_TYPES` 纳入 `tap_var`）、`M7_REC_R6A.json`（tap_row→tap_var）、`M7_REC_R8.json`（scroll_to 改 `target_y=0.5,tol=0.08`）；更早的校正见 §8.3。

### 8.3 真机发现 / 判据校正（均不改产品代码，已同步 §0.1/§4.2.1）

1. 自动续播污染 recent → cleanup 加暂停；pre/post 前杀 App。
2. 旧版 `Heartbeat`/`SleepSounds` 缓存被 `audio_files` 误收 → 归类 `known_audio`；`unexpected` 口径不变。
3. `r7` 图标差分默认区过宽（ratio 0.0184 < 0.02）→ 收紧到 `0.756,0.846,0.790,0.874`（PROBE ratio 0.182）。
4. 场景滚动/OCR：去掉 r6b/cleanup 的 `scroll_to 识曲历史` 后下拉与 r5/r8/cleanup 的额外上滑；r2 改用 `target_y` 精确定位；`_norm` 统一全/半角括号；`expect_var` 支持 `keep_suffix`（默认行为不变）。
5. 诊断页 `lyrics.outcome` 顶屏 → r1/r5 加 `scroll_to "recognize."`。
6. R1 时序：allow-mic 由 4s→0.8s、前后 sleep 缩短；首次弹窗未观测（装包前已授权）。
7. 系统当前为深色（`跟随系统` 渲染为深色）；浅色结果卡/其他版本/历史有模拟器 6 张截图互补；r8 的「深色」显式选择与「跟随系统」设备上同为深色外观——未另切系统浅色（避免新增手工项），登记在诚实限制。
8. **r3b 场景改「预暂停、不 launch」**：实测 App 启动会按 `PlaybackSnapshot` 自动续播，且 `launch` 会把已暂停的播放重新拉起（a11y 从「播放, 按钮」变回「暂停, 按钮」）；故 `M7_REC_R3B.json` 去掉开头 `launch + sleep 8000`，改为外部先启动并暂停本机、a11y 确认 `播放, 按钮` 后从识曲 Tab 开始。该改动只影响 r3b 场景（判据 id 不变）；第 4 次实测通过该方式排除了本机播放。
9. **r6a 点击落点漂移（场景问题，非产品）**：滚到底后固定 region（0.715–0.775）落在「最近识过」标题而非第 2 条历史行 → 起播第 1 条（稻香），2 条红。**对照**：无识别请求下直接点「晴天」行，MiniPlayer 立即切「晴天」，确认点行=历史整列起播有效。→ 新增 `tap_var` 步骤（按记住的 `oldtitle` 精确匹配行、按 y 取 index），`M7_REC_R6A.json` 改用它；`m7_evidence_selftest.RECORDING_TYPES` 纳入 `tap_var`；实跑点到「稻香」行并起播。
10. **r8 设置页 `scroll_to` 惯性**：`scroll_to 聆听时长` OCR 命中（y=0.23）后长页惯性继续滚，1.3s 后截屏变成播放缓存区 → 场景时序问题。→ `target_y=0.5`、`tol=0.08` 慢速短拖固定；重跑 38/38。
11. **r5 外部声源晚 3.2s**：`m7_audio_runner.py --trigger r5-tap-mic --delay 3.2`，实测 `recognize.early.kugou:miss`、酷狗/网易均请求（ok=3/ok=3），无「早命中」。
12. **r3c/r4 录屏解析**：`manual/R3C.mov`（58 帧）与 `manual/R4.mov`（35 帧）由 `discover_manual_verify.py` 抽帧，报告 `ok=true`；实际失败原因/结果帧按 §8.1 记录。
13. **r6a attempt1 副作用（证据链）**：attempt1 成功识别《稻香》使历史从 1 变 2，attempt2 的 `before.json` count=2 ≠ r5 count=1 → `evidence_v3` 的 `r6_history_tap_play` 在本 build 红；功能判据（history +1、点第 2 条=整列、队列/当前）在 attempt2 全绿。**未改证据判据**；等新 build 重跑恢复干净链（`r6a_history/attempt1/` 留档）。

### 8.4 诚实缺口（截至 23:20）

- **r3b 真机失败（软件问题；已落码修复，待新 build 复测）**：`tooQuiet`（几乎没听到声音）在真机安静房间/遮麦下无法触发；4 次尝试均未通过。修复见 §8.6；**本片不能以当前 `099da8fb` 包全绿交付，修后需新 build 整套真机重跑。**
- **本 build 证据链**：`r6a_history/before.json` count=2（r6a attempt1 副产物）≠ r5 count=1 → `r6_history_tap_play` 证据检查红；行级判据 attempt2 19/19 全绿。未改证据判据；新 build 重跑恢复。最终 manifest 未生成/未冻结。
- 首次麦克风权限弹窗**未观测**（装包前已授权；r4 只覆盖「关闭→去设置→开启」）。
- 识别成功率不做统计门；本片为链路/闸/可解释失败取证。
- 未做 `dark`（预算）与 `d16`（需降级包）；`dark` 缺省登记 skipped；深色结果卡/其他版本/历史仅模拟器覆盖。
- 系统深色导致 r8 无「浅色→深色」对照（模拟器浅色互补）；r8 idle/空态深色已截图。
- 未做：最终证据包/独立裁判（等修复后新 build 重跑）。
- r1/r2/r6a/r8 attempt 留档在各自 `attempt*/`；r3b 4 次留档（其中第 3 次截图被第 4 次覆盖）。

### 8.5 r3b 真机失败：`tooQuiet` 不可达（软件缺陷；已修，见 §8.6）

- **现象**：安静房间 + 遮麦/抽屉毛巾 + 预暂停本机 + 媒体音量 0 + 勿扰 + PC 静音，r3b 仍显示「这次没听出来 / 确认声源还在放…音量别太小」，而不是「几乎没听到声音 / 再试一次」。
- **代码事实**：`RecognizeAudioCaptureLive` 对整段采集取 `peak = max(|sample|)`；`RecognizeEngine` 仅当 `final.peak < RecognizePolicies.silencePeakThreshold`（`0.008`，约 -41.9dBFS）才 `tooQuiet`；否则送两通道，无候选 → `noMatch`。
- **证据**：第 4 次（22:19）本机已暂停（a11y 确认）、媒体 0、勿扰、PC 音量为 0、抽屉+毛巾；PC 麦克风 100s 回录 `mean -60.0dB / max -35.2dB`（单次瞬态已高于 -41.9dB 阈值）→ 仍 `noMatch`；历史保持 `[晴天]`、audio clean、无假结果。第 2/3 次亦为 `noMatch`；第 1 次为环境 VLF 污染（识别成 `VLF / DeeJay Rave`，后清历史重跑 r2 恢复）。
- **推断**：全局 peak 对单次瞬态（引擎启停 click、布/抽屉摩擦、环境单响、底噪/AGC、本机暂停尾音）过于敏感；`tooQuiet` 在真实安静房间事实上不可达，静音场景却给出「音量别太小/确认声源还在放」的误导文案。模拟器 `quiet` 用合成 PCM（peak 0.001）掩盖了该问题。
- **建议修复（下一轮，未在真机阶段改码）**：改用稳健能量判据（忽略首尾瞬态 + RMS/超阈帧占比，或合理抬高阈值并实测标定）；诊断记录 `capture peak/rms`；单测补「安静+单次瞬态→tooQuiet」「小音量语音→不误判」；重建/CI/出包后重跑 r3b 及受影响证据。
- **留档**：`evidence/v3-M7/device/recognize/r3b_silent/{manifest.json,m7-r3b-*.png,run.log,snapshot.json,room-monitor.txt,FINDING-too-quiet.md}`；`attempt1-polluted/`、`attempt2-nomatch/`；第 3 次截图被第 4 次覆盖（见 FINDING）。

### 8.6 r3b 修复（2026-12-16；代码已落码，待新 build 真机复测）

- **判据**（JZCore `RecognizeSilenceRule`，`Sources/JZCore/RecognizeSilence.swift`）：200ms 窗去直流 AC-RMS；窗 RMS ≥ `silenceWindowRMSThreshold=0.004`（-48dBFS，旧安卓实测线）记有效窗；首尾各裁 `silenceEdgeTrimSeconds=0.5`；有效窗累计（按窗数）< `silenceMinimumActiveSeconds=1` → tooQuiet。**删除** `silencePeakThreshold=0.008` 单一 peak 判据（一次瞬态不再解锁通道）。整段 AC-RMS / 有效时长供诊断。
- **6s 早问门卫**：`RecognizeEngine` 在 6s 用同一判据；静音 → `recognize.early.kugou:skip-silent`、不请求、继续录满（晚起播声源仍能在满时长那轮识别；r3b 静音真正 **0 通道请求**——旧实现 6s 必发 1 次酷狗请求）。录满后记 `recognize.capture:peak=…,rms=…,active=…`（内存 ring，不落盘）再判 tooQuiet。
- **测试**：新增 `RecognizeSilenceTests`（8 条：静音/单次瞬态/首尾瞬态/持续小音量/阈值边界/直流/过短/3s 有声）；`RecognizeEngineTests` 改 `testTooQuietFailsAndThresholdBoundaryPasses`（静音 0 请求 + 边界走通道）、增 `testSingleClickDoesNotUnlockChannels`、`testQuietEarlySnapshotSkipsAskButAudibleFullStillQueriesBoth`；测试夹具 PCM 改为交替 AC 方波（旧常量字节是直流，AC-RMS=0）。`testRecognizePoliciesNormalizeAndConstants` 断言新策略值。**本机 `swift test` 927 / 0 failures（基线 917→927，0 skip）；20 闸 + 20 考试全绿（含 G24）**。
- **影响面**：只动识曲静音判定与 6s 早问是否发请求；采集/通道/结果闸/UI/文案/其它模块未动；demo `quiet`（PCM 幅度 16/32768）仍判太小声。
- **提交/CI（2026-12-17 00:40）**：产品修复 `2391140b`；工具校准 `14377c35`、`e8f7ffa3`（tap_var / r8 target_y / r3b 诊断页 expect）；`local-verify/gates/swift-test`（927/0、20 闸+20 考试）与 G24 演练（HEAD=`2391140b`，169.5s）已按新 commit 重生成；CI #67（head=`2391140b`）gates/logic/ipa success，simulator UI 测试运行中（已知慢 ~65-80min）。
- **待**：CI simulator 绿 → 取新包签名 → **新包整套真机轮次（含 r3c/r4 手动录屏；需老板新批预算）** → manifest → 独立裁判。旧 `r3b_silent/` 第 4 次留档已复制到 `attempt4-nomatch/` 再重跑；r3b 场景已加诊断页 5 条 expect（`r3b-diag-capture`/`r3b-diag-early`/`r3b-diag-skip-silent`/`r3b-diag-no-kugou`/`r3b-diag-no-netease`）→ 新 build 真机直接证明「静音 0 通道请求 + capture 统计入诊断」。

### 8.7 r3b 二次标定与修复（2026-12-17；被验代码 `efc6607c`）

**2391140b 真机自动轮（2026-12-17 01:33–01:45）**：新包 `JZ 音乐_2.5.0_20261217013314.ipa`（CI #67 未签名包签名）装好、基线干净（`pre`：识曲历史 0/搜索 0/最近 0/12 秒/system/收藏 `你比从前快乐`/旧版未变/音频干净）；自动轮 **r1 28/28**（早命中 `晴天/周杰伦`、仅酷狗、历史 `[晴天]`）、**r2 29/29**（主结果/其它版本队列）、**r3a 11/11**（白噪声→`这次没听出来`）全 PASS；完整识别 3 次。

**r3b 两次尝试（均落「这次没听出来」；软件阈值仍偏低）**：
- attempt1（11:01–11:03，安静房间、**未遮麦**）：`这次没听出来`；诊断 `recognize.capture:peak=0.0196,rms=0.0052,active=11.63`，`recognize.early.kugou:miss`、`recognize.channel.kugou:ok=0`、`recognize.channel.netease:ok=0`。**安静底噪 rms 0.0052（-45.7dBFS）本身高于旧门槛 0.004（-48dBFS）** → 12 秒里 11.63s 被当成「有声音」→ 6s 早问 + 满时长双通道都发出去 → 无候选 → noMatch。旧安卓的 -48dB 线不能直接套到这台 iPhone。留档 `recognize-2391140b/r3b_silent/attempt1-nocover/`（20 张 probe + m7-r3b 截图 + manifest + `snapshot.json`：历史仍 `[晴天]`、搜索 0、最近 3、音频干净）。
- attempt2（11:13–11:15，**遮麦**）：结果同样 `这次没听出来`；诊断页没打开。**真因不是滚动惯性**：`M7_REC_R3B_probe_*.png` 逐张显示 11:13:53 / 11:14:00 / 11:14:18 三次在 runner 没点舞台的情况下自行进入「正在聆听」（`probe_08` 还能听 12 秒 → `probe_10` 3 秒 → `probe_11` 结果页 → `probe_12` 还能听 11 秒 → `probe_13` 11:14:14 设置页 → `probe_14` 11:14:19 又回聆听页）——自动轮期间手机被反复点按（对应老板同时也在试「再听一次」/「多次明明没放音乐却显示听不出来」），把状态冲乱：`tap_text 播放诊断` 抓到的已是聆听页 → 失败；随后 `scroll_to "recognize."` 在设置页空滚 10 屏 → 截图落在数据区。**因此 r3b 场景 JSON 不改**：`播放诊断` 本来就在设置首屏 y=0.39（r1 与 attempt1 同样命中并成功打开），改成 `target_y=0.5` 在页顶反而拖不动；改的是操作要求（§0.6-4：手机平放、布/纸盖麦、自动轮期间不要点手机）。留档 `recognize-2391140b/r3b_silent/`（`run.log`、`room-monitor.txt`：PC 回录 85s mean -51.8dB / max -17.4dB；attempt2 未拍 snapshot）。

**二次标定修复（2026-12-17）**：
- **阈值**：`RecognizePolicies.silenceWindowRMSThreshold` `0.004 → 0.010`（约 -40dBFS；高于安静底噪 0.0052 约 2×，低于正常外放/说话 0.02~0.25）。200ms 窗 AC-RMS、首尾各裁 0.5s 不变；有效时长改为**按样本数累计**（等价 1s，不再用窗数凑）。
- **诊断标定行**：`recognize.capture:`（录满）与新增 `recognize.capture.early:`（6s 早问前）都记 `peak=…,rms=…,active=…,wmed=…,wmax=…,act0.004=…,act0.010=…,act0.020=…`（探针门槛在 `RecognizePolicies.silenceCalibrationThresholds`，只用于诊断、不参与判定）；全部字段进内存 ring、不落盘。下次真机直接看 `wmed/wmax` 与各 `act*` 落在哪两档之间；早问画像让 r1/r2（早命中）也能读到真实外放数字。
- **单测（判据先红 → 绿）**：`RecognizeSilenceTests` 9→13（新增：安静底噪+0.02 级瞬态仍太小声[复刻 r3b 实测画像]、2s 小音量人声不误判、窗口分布/多门槛分离、诊断字段固定且自包含；阈值断言改 0.010）；`RecognizeEngineTests` +1（`testQuietRoomCalibrationProfileSkipsChannelsAndRecordsDistribution`：0.0052 底噪 → 6s/12s 均静音、0 通道请求、两套画像 `act0.004=11.00`/`act0.010=0.00`）；`testEarlyKugouHitStopsAtSixSecondsAndSkipsNetease`/`testTooQuietFailsAndThresholdBoundaryPasses` 补早问/满时长画像断言；`RecognizeRulesTests` 钉 `silenceCalibrationThresholds`。基线 927→933。
- **影响面**：只动识曲静音判定与诊断；采集/通道/结果闸/队列/历史/UI/文案/其它模块未动；demo `quiet`（幅度 16/32768≈0.0005）仍判太小声、`normal`（0.25）仍可识别；r3b 场景 JSON 未改（20 条判据不变）。
- **工具校准（不改产品代码）**：`32fc03b3`——`M7_REC_R5.json` 的 `m7-r5-09-scroll-diag-events` 由 `scroll_to "recognize."` 改为 `scroll_to "recognize.early.kugou"` + `target_y=0.60,tol=0.08`：诊断行加长后（`capture` 3 行 + `capture.early` 3 行）6s 早问行被顶到屏外，原 `scroll_to "recognize."` 在首屏即命中不再滚动；判据 id/条数不变。
- **提交/CI（2026-12-17）**：产品 commit **`efc6607c`**（branch `v3/m5-library`，12:21:37+08:00）；本机证据按新 commit 重生成：`local-verify.txt` 12:27（`swift test` 933/0、基线 933、20 闸 + 20 考试、判据全过）、`gates.txt` 12:30（40 项 159.2s + pbxproj 108 对象/3 target）、`swift-test.txt` 12:27、`g24-recognize-drill.log` 12:32（HEAD=`efc6607c`，116.6s，M1–M4 预期红 +「G24 变异演练通过」）；**CI #68**（run id 49975067562，head=`efc6607c`）：**四 job 全 success**（gates / logic / simulator / ipa；simulator 13:37 完成）；UI **86 tests / 0 failures / 0 skipped / TEST SUCCEEDED**（3628.0s）；IPA `JZ-Music-v2.5.0-efc6607-r68-ios-unsigned.ipa`（4,162,462B，2.5.0(1)）已取回 `evidence/v3-M7/ipa/`；6 张识曲截图在 `simulator/evidence-v3-shots/recognize/`；`manifest-pre-device.json` 的 6 criteria + ci 全绿。
- **新 build 真机（2026-12-17 21:26 起；进行中，回填见下）**：装包 `build/signed/JZ 音乐_2.5.0_20261217212639.ipa`（4,294,145B，来自 `JZ-Music-v2.5.0-efc6607-r68-ios-unsigned.ipa`）→ 旧数据保留；基线脏（rec=1/recent=3/三处缓存）→ 按 §0.1 走 App 内 `M7_REC_CLEANUP` 临时轮（25/25）+ `--clean-cache` → 重拍 **pre**（`21:29:40`）：rec 0 / search 0 / recent 0 / 12 秒 / system / 收藏 `你比从前快乐` / 旧版 `cd4827…` / 音频 `present=false,unexpected=0,scan_errors=0` / 三处缓存 false。
  - **自动轮（全部 PASS）**：`r1 28/28`（`21:46`，早命中 晴天/周杰伦、仅酷狗 `ok=5`、无 netease、`recognize.early.kugou:hit=5`、历史 `[晴天]`、音频干净、`r1-allow-mic` 未出现→首弹窗仍未观测）；`r2 29/29`（`21:54`，早命中、主结果/其它版本队列、`otherrow=(加速挑战版)`、历史仍 1）；`r3a 11/11`（`21:58`，白噪声→`这次没听出来`+`再听一次`、历史仍 1、`recent=4`、音频干净）。
  - **r3b（遮麦静音；核心判据）**：attempt1 19/20——核心行为全对（`几乎没听到声音`、`recognize.capture:peak=0.0144,rms=0.0035,…`、`recognize.early.kugou:skip-`），唯 `r3b-diag-skip-silent` 因 OCR 把 `skip-`/`silent` 折成两行没匹配到；修 `mtc_runner.expect_text` 加跨行拼接匹配（`17514fe6`，工具、不改产品）→ attempt2 **20/20 PASS**（`22:06`）：诊断 `recognize.capture:peak=0.0146,rms=0.0036,active=0.00,wmed=0.0037,wmax=0.0044,act0.004=2.54,act0.010=0.00,act0.020=0.00`；`recognize.capture.early:peak=0.0144,rms=0.0034,active=0.00,wmed=0.0034,wmax=0.0045,act0.004=0.57,act0.010=0.00,act0.020=0.00`；`recognize.early.kugou:skip-silent`；**无 `recognize.channel.*`（0 通道请求）**；历史仍 `[晴天]`、音频干净。**关键**：遮麦静音在旧线 0.004 下 `act0.004=2.54s`（>1s → 旧判据仍会当「有声」），新线 0.010 下 `act0.010=0.00` → 正确判太小声——二次标定命中问题根因。attempt1 归档 `r3b_silent/attempt1-ocrwrap/`；r3b 两跑均 0 通道请求、不耗识别预算。
  - **运行环境波折（均非产品，已归档重试）**：① **电脑系统音量中途被调低**（初 22%；设 80% 后实测 0.80→0.68→0.16→0.24 掉档，0.35/0.50 稳定；r1 首跑在 22% 下 6s 早问判太小声→走满 12s 双通道，`r1-early-hit`/`r1-diag-no-netease` 2 条红，归档 `r1/attempt1-lowvol/`；r3a 首跑在 ~26% 下白噪声被判 `几乎没听到声音`，归档 `r3a_nomatch/attempt1-lowvol/`；固定 50% 后 r3a 重跑绿，volwatch 100s 稳定 0.500）；② **r1 第二跑 USB 隧道瞬断**（PC→手机隧道 21:38 断，手机 ~1 分钟后自连；App 实际已早命中出结果，runner 崩），归档 `r1/attempt2-usbdrop/` 后重跑。
  - **标定实测（新诊断行）**：r1 首跑（PC 22%、晴天满 12s）`recognize.capture:peak=0.0466,rms=0.0093,active=4.34,wmed=0.0096,wmax=0.0111,act0.004=11.34,act0.010=4.34,act0.020=0.00`——即 22% 音量下外放仅比安静底噪 0.0052 高约 1.8×；r1 第三跑（PC ~26%，6s）`recognize.capture.early:peak=0.0540,rms=0.010…`（截图截断）已过 6s 门（早命中）；r2（45%）、r3a（50%）正常。**结论**：0.010 对「安静底噪 0.0052」与「≥45% 外放」有分离；外放音量低于 ~30% 会落进 0.010 边缘（属环境音量，不是判据错误）→ 外放须保持 ≥50%。
  - **预算**：完整识别 **6/12**（r1×3 含 2 次环境重试、r2 1、r3a×2 含 1 次音量重试）；通道请求 8 次（r1 首跑 2、r1 二跑 1、r1 三跑 1、r2 1、r3a 首跑 0、r3a 二跑 3）。
  - **r3c（离线通道失败，机主录屏）**：录屏 `manual/R3C.mov`（`12-17_220939_2293380746.mov`，10,530,604B，49.4s，33 帧）→ `discover_manual_verify.py`：`识别没成功`/`酷狗通道`/`网易通道`/`检查网络`/`再试一次` 各命中 4 帧（`t0435/0450/0465/0480`），forbid 0；帧内实际原因：`酷狗通道：网络不可用，等网恢复后重试；网易通道：网络不可用，等网恢复后重试。检查网络后再试一次。`（`t0420` 正在辨认 → `t0435` 失败页）；无假结果/无假播放键；`r3c_offline/snapshot.json`（`22:14:09`）历史仍 `[晴天]`、搜索 0、收藏/旧版未变、音频干净。计 1 次完整识别（离线请求失败）→ 累计 **7/12**。录屏里出现一次「要信任此电脑吗？」（飞行模式/重连时系统弹窗，与产品无关）。
  - **r4 自动轮（无权限）**：attempt1 9/10——`r4-system-settings-mic` 红：点「去设置」后系统设置偶发落在「App」列表页（`App/默认 App/管理iPhone上的默认App`）；归档 `r4/attempt1-settings-applist/` 后重跑 **10/10 PASS**（`22:18`：`需要麦克风权限`+`去设置`+`再试一次`+引导文案，不聆听/无结果；点「去设置」→ 系统设置 JZ 音乐页可见「麦克风」`@(0.2578,0.2733)`）；系统设置深链偶发落 App 列表=系统 UI 波动，非产品逻辑（`SystemSettingsOpeningLive` 仅 `UIApplication.openSettingsURLString`）。0 次识别。
  - **r4 机主录屏**：`manual/R4.mov`（`12-17_222043_4049514811.mov`，5,876,362B，53.0s，36 帧）→ `discover_manual_verify.py`：`需要麦克风权限` 14 帧、`去设置` 14 帧、`麦克风` 22 帧、`听出来了` 4 帧、`识别依据` 4 帧；forbid `识别没成功`/`这次没听出来`/`几乎没听到声音` 全 0；`r4/snapshot.json`（`22:22:56`）历史仍 `[晴天]`、搜索 0、收藏/旧版未变、音频干净。计 1 次完整识别 → 累计 **8/12**。
  - **余下自动轮（全部 PASS）**：`r5 25/25`（`22:25`：设置 20 秒→`听 20 秒`→晚 3.2s 起播→`recognize.early.kugou:miss`→酷狗 `ok=5`+网易 `ok=3` 双通道→结果→恢复 12 秒；诊断滚动 `target_y=0.60` 命中 `recognize.early.kugou`@0.64）；`r6a 19/19`（`22:29`：换《稻香》→历史 `[稻香, 晴天]`（before 1→after 2）、点第 2 条「晴天」→ MiniPlayer/播放页=晴天、队列=历史整列 `来自识曲` 首行=稻香/当前=晴天）；`r6b 15/15`（`22:30`：清空识曲历史→`0 首`+空态）；`r7 27/27`（`22:32`：播放中进识曲自动暂停、取消/切 Tab/开播放页三路回 idle、再播成功；2 份 ui-diff 均 `changed=true, ratio=0.182292, region=0.756,0.846,0.79,0.874`）；`r8 38/38`（`22:35`：五 Tab/深色跟随系统/四模式/设置 12 秒/识曲历史 0 首）；`cleanup 25/25`（`22:37`）+ `clean-cache`；`post` 与 `pre` 全等（rec 0/search 0/recent 0/12 秒/system/收藏 `你比从前快乐`/旧版 `cd4827…`/音频 `false/0/0`/缓存全空）。`probe`/`dark`/`d16` skipped（`optional_rounds.ran=[]`）。r5 1 + r6a 1 = 2 → 累计 **10/12**（r4 已在上一行计入 8/12；r1 的 `attempt2-usbdrop` 计入 r1×3）。
  - **证据包（`manifest.json` `generated_at=2026-12-17T14:37:56+00:00`=22:37:56+08，mtime 22:37:58）**：**7 criteria**（6 预设备 + `device/recognize`）+ ci **全绿**；`device/recognize` `ok=true, issues=[]`、**37 checks 全 true**（probe skipped）、12 轮 runs 全 PASS（r1 28/28、r2 29/29、r3a 11/11、r3b 20/20、r3c 10/10、r4 10/10、r5 25/25、r6a 19/19、r6b 15/15、r7 27/27、r8 38/38、cleanup 25/25）、`first_captured_at=2026-12-17T21:29:40+08:00` > commit `12:21:37`、`last_captured_at=22:37:49`、device shots 542；`m7_evidence_selftest.py` 全 PASS（`real-v3-m7-entry-ok` checks=37）；旧 build 归档 `recognize-099da8fb/`、`recognize-2391140b/` 未进入本 manifest 的 `runs`/`checks`（`--device-slices recognize` 只读 `device/recognize`）；顶层 `screenshots` 仅盘点（含旧 build 828 张 + attempt 109 张）。**预算**：完整识别 **10/12**（r1×3 含 `attempt2-usbdrop` 计入、r2 1、r3a×2、r3c 1、r4 1、r5 1、r6a 1；r3b 0、r6b/r7/r8/cleanup 0）；通道请求尝试约 15（含 r3c 离线失败 3 次；成功外发约 12）。**独立裁判（2026-12-17）**：`judge-s1.md` **VERDICT: PASS**（无阻断项；7 条非阻断文档/口径建议已回填，见 `judge-s1.md` 末尾）。**交付状态：判据全过 + 裁判 PASS**。
  - **回填要点（裁判非阻断项）**：criteria 计数统一 **7 条**（6 预设备 + `device/recognize`）+ ci；完整识别预算统一 **10/12**（r1×3 含 `attempt2-usbdrop` 计入，App 实际已早命中出结果；r2 1、r3a×2、r3c 1、r4 1、r5 1、r6a 1）；截图口径：旧 build 与 attempt **未进入 `runs`/`checks`**，顶层 `screenshots` 仅盘点（含旧 build 828 张 + attempt 109 张）；manifest 生成时间以实际 `2026-12-17T22:37:56+08:00`（mtime 22:37:58）为准；`manifest.git.changed_files` 是仓库文件清单（非 diff 集）。
  - **补登记的缺口/观察项**：① 0.010 边界（外放 <~30% 落边缘；r1 首跑 PC 22% 实测 `rms=0.0093,wmed=0.0096,act0.010=4.34`，须外放 ≥50%，见 §8.7 标定实测与 plan §3-13）；② `Info.plist`「不上传」文案与协议事实冲突（未改，需老板拍板；plan §3-10 / FR-TRACE 缺口）；③ `m7-r6a-07-history.png` 其它版本行歌手名字面转义 `周杰伦\u0026林俊杰`（非本片判据；登记后续修复，plan §3-14）；④ G24 考试分项「62 红+12 绿+3 环境」当前仅 `✅ PASS` 落日志，可用 `python3 tools/gates/g24_recognize_second_source_test.py` 复现（本轮冻结后未补日志，留作后续证据增强）；⑤ r7 差分工具值 525/0.182292 与裁判独立复算 563/0.195486 口径略异（均 ≫0.02，结论一致；`mini-toggle-*.json` 未写 diff 算法，后续可在工具里注明）。


