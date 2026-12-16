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

### 0.2 外部声源（必须；本机播放不能当声源）

FR-REC-002/R3 要求**采集前暂停本机播放**，所以不能用本机放歌当声源。准备：
- 另一台设备 / 蓝牙音箱，放在手机 **1 米内、外放**（手机不戴耳机、音量正常，不用开到最大）；
- 准备 **2–3 首常见中文歌**（各平台多有 Live/翻唱版本，保证「其他版本」区出现）：主歌如周杰伦《晴天》；第 2 首（r6a 用）《稻香》或《七里香》（**歌名前 6 字与历史已有条目不同**）；另备 1 首作 r2 备选（若当轮无其他版本）；
- 点击麦克风前外部声源**已在播放**（r1/r2/r6a/dark）；**r5 例外**：先点麦克风，约 **3 秒后**再在外部设备起播（让 6s 早问酷狗未命中 → 录满 20s → 酷狗+网易都请求）；
- r3a 用**非音乐声**：外放一段说话声/播客/白噪声（中等音量，1 米内）——**不要纯安静**（纯安静会落「几乎没听到声音」= r3b，不是「这次没听出来」）；r3b 暂停外部声源并用手掌**完全盖住**手机底部麦克风。
- 声源设备/音量/实际播放歌曲每次记进 §8（识别结果不写死歌名，只要求结果卡=播放页=队列当前项一致）。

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
| 3b | `r3b_silent` | 自动（遮麦） | **几乎没听到声音**：暂停外部声源，手掌完全遮住底部麦克风/极小声→点麦克风→录满 12s 后校验 `peak < 0.008` → `几乎没听到声音` + `再试一次`；无结果卡/无播放键；历史不增、无录音、**0 通道请求** | 外部声源停；安静环境；遮麦 | `M7_REC_R3B.json` | **11 条**（≥10）：`r3b-tab`/`r3b-idle-copy`/`r3b-listening`/`r3b-silent`/`r3b-retry-visible`/`r3b-detail`/`r3b-no-result-title`/`r3b-no-evidence`/`r3b-no-play`/`r3b-no-channelfail`/`r3b-no-nomatch` | `r3b_silent/snapshot.json`：历史 == r2、数据不变、无意外音频；5 张截图 | `tooQuiet` 在录满后判定（引擎在 `stopCapture` 后检查 `peak`）；遮麦不彻底（仍录到外放声）会走识别 → 按实际记录并重新遮严重试一次；若落「这次没听出来」说明录到了环境声 → 换更安静处/遮严 |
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
  --region 0.76,0.84,0.87,0.92 --note "MiniPlayer 播放/暂停图标区：播放中→采集暂停（暂停图标→播放图标）"
py -3.14 tools/dev/device_recognize_evidence.py --ui-diff-json evidence/v3-M7/device/recognize/r7/mini-toggle-resume.json `
  --shot-a evidence/v3-M7/device/recognize/r7/m7-r7-04-listening-paused.png `
  --shot-b evidence/v3-M7/device/recognize/r7/m7-r7-10-playing-again.png `
  --region 0.76,0.84,0.87,0.92 --note "MiniPlayer 图标区：采集取消后→再播（播放图标→暂停图标）"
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
| r7 图标区 region | `--region 0.76,0.84,0.87,0.92`（阈值 0.02；默认值） | r7 两份 ui-diff | 看 `m7-r7-02-playing.png`/`-04-listening-paused.png`；只圈 MiniPlayer 右边播放/暂停按钮（**别包含顶部进度条/最右下一首**，进度条在动会污染差分）；`changed_ratio` 应远大于 0.02；若图标位置随机型/布局偏 → 按截图回填 region |
| 队列行区域 | `expect_var region [0.0, 0.16, 1.0, 0.92]` | r2/r6a | 队列 sheet 列表在 header 下方；全屏 OCR 也会命中 |
| `r5` 数据/识曲设置滚动 | `scroll_to 聆听时长` 后小滑 `0.66→0.52` | r5/r8/cleanup | 防止「聆听时长」贴底导致分段控件在屏外 |
| 诊断页条数/行高 | 全屏 OCR `recognize.*`；必要时 `region [0.0, 0.15, 1.0, 0.80]` | r1/r5/d16 | 诊断条目等宽小字；整屏 OCR 应可读；若漏字 → 对 `m7-r5-09-diagnostics.png` 加 region 放大重跑该 expect（或看截图人工核对，但 `r5-diag-*` 不降级） |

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
| 17 | `r3_silent_copy` | r3b：`r3b-silent`（`几乎没听到声音`）、`r3b-retry-visible`（`再试一次`）、`r3b-detail`、`r3b-no-result-title`、`r3b-no-evidence`、`r3b-no-play`、`r3b-no-channelfail`、`r3b-no-nomatch` | — | 太小声文案 + 可重试 + 无结果/无播放键（S1-2/9） |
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

## 8 真机执行结果与新增发现（待下一段回填）

> 回填内容：实际执行顺序/跳过项、每条判据证据（`manifest.device/recognize.checks` 计数：计划 38 含 probe；若做 dark/d16 → 40）、实际歌名/通道/徽标、早命中/双通道现象与延迟、`r1`/`r2` 重试次数与原因、请求预算实际消耗（完整识别次数/通道请求数）、`probe/NOTES.md` 坐标回填、首弹窗是否观测、`r7` 图标差分 `changed_ratio`、快照关键值（pre/r1/r6a/r6b/post 的历史、搜索、收藏、旧版、音频扫描）、发现与判据更正（不改口径才叫更正）、诚实缺口最终清单。
