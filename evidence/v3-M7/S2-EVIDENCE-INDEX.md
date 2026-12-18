# M7 片 2（心动模式）证据索引（2026-12-18 真机段定稿）

> 状态：**已交付（2026-12-18；判据全过 + 裁判 PASS）**——真机 **22 runs** 全 PASS、`manifest.json` 8 criteria 全 ok、`device/heartbeat` 53 checks 全 true（`unverified` 4 条：h5 gap/歌名、h5 诊断环、h7 窗口重置偏差、h4b 48h 重置偏差）；独立裁判三轮盲审：第一轮 FAIL（3 阻断：h4b 事件链/48h 口径未登记、h7 重置未登记、文档先写裁判 PASS）→ 第二轮 FAIL（仅 5 条文档一致性）→ **第三轮 PASS（MUST_FIX 无）**（`judge-s2.md`）。本文件只覆盖 S2；**不动 S1 证据**（`S1-EVIDENCE-INDEX.md`、`judge-s1*.md` 属 S1）。
> 被验代码：**`0ce2b1c2`**（分支 `v3/m5-library`；`9ee0b97e` S2 代码 + `0ce2b1c2` 仅 CI 截图导出；CI run `#71` 四 job 全绿；commit_time 2026-12-18 00:37:12 +0800）。被验 commit 后 `git diff --name-only 0ce2b1c2..HEAD -- ios-v3/ ios/` 为空（真机段证据/工具/文档提交只在 `tools/dev/`、`docs/`、`evidence/`）。
> 判据：`docs/dev/v3-M7-plan.md` §0.2 T1–T11、§1.1 S2-1~S2-14、§8；真机清单 `docs/dev/v3-M7-S2-device-checklist.md` v1.1（§8 真机回填）；判决标准 `tools/dev/judge-v3.md`「M7 片 2 心动」段；裁判请求 `judge-s2-request.md`；裁判 `judge-s2.md`；追溯 `docs/requirements/FR-TRACE.md` M7 片 2 段。
> 真机证据目录：`evidence/v3-M7/device/heartbeat/{pre,h7_cold,prep,h4,h1,h2,h3,h5,h6,h8,cleanup,post,manual}/`；g25 日志 `evidence/v3-M7/g25-heartbeat-drill.log`；成品 `manifest.json`。

## 0 一页状态

| 项 | 状态 | 证据 |
|---|---|---|
| 本机 `verify.sh` | 全绿：21 闸 + 21 考试；`swift test` **1093 / 0 failures**（基线 933→1093，0 skip）；pbxproj 114 对象 / 3 target | `evidence/v3-M7/{local-verify,gates,swift-test}.txt`（被验 commit `0ce2b1c2` 后生成） |
| G25 闸 + 考试 + 变异演练 | 真实仓库 0 命中；考试 56 红 + 29 绿 + 3 环境全过；演练 M1–M4 预期红 | `evidence/v3-M7/g25-heartbeat-drill.log` |
| CI | **run #71 四 job 全绿**（id `50103250900`，head `0ce2b1c2`）：gates / logic 1093/0 / simulator **UI 95 tests / 0 failures / 0 skipped / TEST SUCCEEDED**（4686s；`HeartbeatUITests` 8 + `SettingsUITests` 11）/ ipa（`JZ-Music-v2.5.0-0ce2b1c-r71-ios-unsigned.ipa` 4,511,112 B；sha256 `1A18D838…C9E286`） | `ci/run.json`、`ci/jobs.json`、`simulator/build/v3-uitest.log`、`ipa/` |
| 真机 `device/heartbeat` | **ok=true；53 checks 全 true；runs 22 个全 PASS；issues=[]；unverified 4 条；device/heartbeat 截图 864 张（manifest 顶层 screenshots 3031 张含旧 S1/M6 与失败 attempt 等 2167 张非本片）；first_captured_at=2026-12-18T13:48:51+08:00 ≥ commit_time=2026-12-18T00:37:12+08:00；last_captured_at=2026-12-18T20:46:34+08:00** | `manifest.json` |
| 真机录屏 | `manual/H6.mov`（15,447,245 B；sha256 `a4b6f66b3d479f6d85b912d541ad75110f46a604793b271142eed5d63f190933`；= `h6/gap-report.json.video_sha256`） | 文件 + `h6/gap-report.json` |
| 真机缺口（unverified，4 条） | ① h5 gap ≤2s / 锁屏歌名 OCR（iPhone 锁屏停录；老板选 B）；② h5 诊断环 picks/fallback/coldstart（锁屏 47 分钟后进程重启清空；老板选 A）；③ h7 冷启动窗口（真机重置偏差，老板 13:59:44 选 A）；④ h4b 旧爱池 48h 新鲜度（真机重置偏差，老板 14:48:05 选 A） | `manifest.json` 的 `unverified`、checklist §8.4 |
| 独立裁判 | `judge-s2.md`：**PASS（MUST_FIX 无）**（三轮：attempt1 FAIL 3 阻断 → attempt2 FAIL 仅文档一致性 → 第三轮 PASS） | `judge-s2.md`、`judge-s2-attempt1-FAIL.md`、`judge-s2-attempt2-FAIL.md` |
| 真机口径变更/发现（不改产品） | 16 条（含 3 条为裁判第一轮 MUST_FIX 后补充：h7 重置授权、h4b 重置授权、eligible 纪元修复）：h7 seed 单曲队列、pre 事件、h3 状态口径、h5 不录屏、h5 去 diag、诊断复制文本、坐标/输入、h6 临时删《演员》下载、H6 OCR 容错、H6 diag 不杀进程、h8 playback.mode 口径、legacy Music 计数口径、cleanup 顺序/坐标、h7 窗口重置（老板 13:59:44 选 A）、h4b 48h 重置（老板 14:48:05 选 A）、eligible 纪元修复 | checklist §8.3 |

## 1 交付物（逐项）

| 交付物 | 路径 | 内容/数 |
|---|---|---|
| 真机清单 v1.1 | `docs/dev/v3-M7-S2-device-checklist.md` | §8 真机回填（轮次/校正 16 条/缺口/证据包/交接）；§5 checks 表更新为 53 项；§7 交付状态 |
| mtc 场景 | `tools/dev/scenarios/mtc/M7_HB_*.json` | 24 个（含本次新增续跑 `M7_HB_CLEANUP_CONT.json`）；`H6_DIAG` 改 `keep_existing` + 守卫；`CLEANUP` 修坐标/顺序 |
| 取证工具 | `tools/dev/device_heartbeat_evidence.py` | `--snapshot-json`、`--diag-text-json --diag-text`（精确文本）、`--diag-ocr-json --shots`、`--gap-json --video`、`--selftest`（29 PASS） |
| 设备脚本 | `tools/dev/phone_driver.py` | `launch` 支持 `keep_existing`（→ `--no-kill-existing`；诊断环在内存，重启即清） |
| evidence entry | `tools/dev/evidence_v3.py` | `device_heartbeat_entry`（**53 checks**，真机后去 h5 三项 + 口径修正）+ `--device-slices heartbeat`；S1/M6 entry 未动 |
| entry 自测 | `tools/dev/m7_s2_evidence_selftest.py` | 62 PASS（合成夹具全绿、坏例必红、main() 合成 manifest、真实仓库既有 entry 回归） |
| 本索引 | `evidence/v3-M7/S2-EVIDENCE-INDEX.md` | 本文件（定稿） |
| 裁判请求 / 裁判 | `evidence/v3-M7/judge-s2-request.md`、`judge-s2-attempt1-FAIL.md`、`judge-s2-attempt2-FAIL.md`、`judge-s2.md` | 请求已回填真机事实（含 4 条 unverified 与重置披露）；三轮盲审最终 PASS（MUST_FIX 无） |
| 成品 manifest | `evidence/v3-M7/manifest.json` | `--code-sha 0ce2b1c2 --device-slices heartbeat --ci-run-json ci/run.json --ci-jobs-json ci/jobs.json`；8 criteria 全 ok |

## 2 真机轮次与证据对照（2026-12-18 实测）

| 轮次（目录） | 场景 | 机主 | 结果 | 真机实际 |
|---|---|---|---|---|
| `pre` | — | 清数据确认 | 快照 | 1 收藏 `你比从前快乐` / 0 下载 / 0 搜索 / 0 最近 / 0 事件 / listLoop / 1/3 / 12 秒 / system；旧版 688 首 / sha `cd482791…` / Music 688 |
| `h7_cold`（+`prep/`） | `M7_HB_H7A`→`M7_HB_H7` | 清数据确认 | 7/7 + 33/33 | E0=0；热榜 p1 慌啥子嘛（热歌榜第1名）、p2 你有没有真的爱过我（热歌榜第 2名）；p4 三暝三日（因为你常听吴宗宪）、p5 又是冷冷的寒冬（因为你常听阿图表妹）；picks_total=6（hot 3 / recall 3）；coldstart on 3 / off 4；无 fallback |
| `prep/p1..p6` | `M7_HB_PREP1..6` | 可选协助 | 8/13/8/8/13/11 | 收藏 5（十年/江南/光年之外/晴天/你比从前快乐）、下载 3（晴天/十年/演员）、搜索 6 全带日期、eligible old **5 首 5 歌手**（十年/江南/光年之外/晴天/演员；6 − 已播《你比从前快乐》）、recent 6、events 18 |
| `h4/b` | `M7_HB_H4B` | — | 41/41 | oldShare=0.6；picks_total=7；前 6 已播 channel recall,oldLove,recall,oldLove,oldLove,recall → oldLove=3（第 1 首 recall）；理由条 OCR 6 条（因为你常听…/你下载过…）；无 fallback |
| `h4/a` | `M7_HB_H4A` | — | 38/38 | oldShare=0.0；picks_total=8；前 6 全 recall（oldLove=0）；无 fallback |
| `h1` + `h1/relaunch` | `M7_HB_H1` → kill → `M7_HB_H1_RELAUNCH` | — | 34/34 + 5/5 | picks_total=8；前 6 6 首位不重复、无连续 3 同歌手；理由 OCR：你常听周杰伦×2 / 为你探索×3 / 你常听薛之谦；relaunch 心动/理由条/播放页 ok，relaunch 后列表循环 |
| `h2` | `M7_HB_H2` | — | 29/29 | fav0=十年；up1=`Try (Kung Fu Panda 3 Official …)`；prev=你比从前快乐；index=4；队列=收藏 5 + up1（origin=favorites，只追加） |
| `h3` + `restart` + `restore` + `restart2` | `M7_HB_H3` → `H3_RESTART` → `H3_RESTORE` → `H3_RESTART2` | — | 27/27 + 6/6 + 5/5 + 6/6 | t0=你比从前快乐、t1=轨迹、t2=珊瑚海；u0=葡萄成熟时、u1=我好像在哪见过你；disliked songs 3（轨迹/你比从前快乐/葡萄成熟时）、artists 3（吴宗宪/周杰伦/陈奕迅）；计数 3→3（重启）→0（恢复）→0（重启）；t2 未被 ✕ 打断 |
| `h5`（`setup` + 锁屏连听） | `M7_HB_H5_SETUP` → 锁屏连听 | 锁屏（不录屏） | setup 11/11；h5 无 manifest（状态证据） | 锁屏约 47 分钟；events +11（completed 11；11 个不同 TrackID、10 个标题，珊瑚海 kugou/kuwo 各一）；队列 5→16 只追加；recent 26→26（按 TrackID 去重/封顶）；判据硬判前 6 个互异 TrackID + recent 覆盖前 6 新事件标题；解锁后诊断环为空（进程重启，老板选 A：h5_diag 未验） |
| `h6`（`setup`/`diag`/`manual`） | `M7_HB_H6_SETUP` → 机主飞行+录屏（下一首×2 + 等末首自然播完）→ `M7_HB_H6_DIAG` | 飞行+录屏 | 17/17 + 7/7 | media 4 文件；up1=窗外、up2=屋顶；队列 5→7；录屏 419.7s/210 帧：expect 全中（提示 35 帧、心动模式 208 帧）、forbid 0；gap ok（3 段 344.8s、2 gap 1.4s/1.1s）；diag picks_total=2（recall×2）、fallback end=1；结束 index=6/7、position=duration=322.66s；events +3（十年[切歌] + 窗外 + 屋顶[completed]；三暝三日 completed 已在 before event 85） |
| `h8` | `M7_HB_H8` | — | 31/31 | 22 判据全过；暂停 position=40.755；playMode=listLoop、oldShare=0、appearance=system；收藏 5、下载 3、识曲 0 |
| `cleanup` + `post` | `M7_HB_CLEANUP`（首跑失败已归档）→ `M7_HB_CLEANUP_CONT` → clean-cache → 快照 | 清数据确认 | 36/36（续跑） | 收藏=1（你比从前快乐）、下载 0、搜索/最近/识曲 0；外观 system、滑杆 0.35、listLoop、recognizeSeconds=12；events 89（≥pre+10）；旧版 sha/记录数/Cover/Lyrics 回 pre（Music=688）；media/discover/images/url 缓存空；clean-cache ok（removed 73） |

> 合计 **22 个 runs**（h7_cold/prep、h7_cold、prep p1..p6、h4/b、h4/a、h1、h1/relaunch、h2、h3、h3/restart、h3/restore、h3/restart2、h5/setup、h6/setup、h6/diag、h8、cleanup）、**53 项 checks**、8 criteria；与 checklist §5 一一对应。

## 3 失败尝试与归档（保留，不删）

| 归档目录（`evidence/v3-M7/device/`） | 原因 |
|---|---|
| `h7_cold-attempt1-chart-seed` | 原场景整列热榜起播 → T4 已在队列硬排除冲突；改单曲收藏 seed |
| `prep-p1-attempt1-hid-cjk`、`prep-p5-attempt1-cellular` | 拼音输入法/CJK 注入失败；改拼音候选 |
| `h4b-attempt1-diag-miss`、`h4b-attempt2-wrong-start-mode` | 诊断漏抓/起始模式错 |
| `h4a-attempt1-scroll-gap` | 滚动后「搜索历史」未滚到 |
| `h2-attempt1-before-h3-replay`、`h3-attempt1-coord-miss` | 坐标/回放前置 |
| `h5-setup-attempt1-user-killed`、`h5-setup-attempt2-before-method-change`、`h5-diag-attempt1-empty-ring` | 机主杀 App；方法变更；锁屏后诊断环空（老板选 A → 去 h5_diag） |
| `h6-attempt1-download-continued` | 飞行后仍播下载歌《演员》（无 fallback；老板批 A 临时删《演员》） |
| `h6-setup-attempt2-up2-ocr` | up2 标题 OCR 未读到（重做 setup） |
| `h6-attempt3-diag-restarted-by-launch` | 诊断场景 launch 默认强杀 App → 诊断环清空；修复 keep_existing + 重录 |
| `cleanup-attempt1-scroll-and-swipe-coords` | 下载行 y 过期 + 清缓存后 scroll_to 只会向下 |
| `h8-prep-restore`（`device/` 下） | 补回《演员》下载（prep6 重跑）留档 |

## 4 真机后发现与缺口

- 详见 `docs/dev/v3-M7-S2-device-checklist.md` §8.3（16 条发现/判据校正）与 §8.4（诚实缺口）；judge 请求 §3 口径。
- `manifest.json` 的 `unverified` **四条**：h5 gap/歌名；h5 诊断环；h7 冷启动窗口（真机重置偏差，老板批准）；h4b 旧爱池 48h 新鲜度（真机重置偏差，老板批准）。
- 其余缺口（导入歌单、旧心动迁移、搜索历史日期回填、播放事件近似、首曲理由、曲终接续 gap、锁屏副标题、默认 1/3 比例、不感兴趣 ×0.15、fallback 其他分支、probe/dark 跳过）见 checklist §6/§8.4 与计划 §8.6。

- **h7 冷启动窗口依赖老板批准的状态重置**（会话记录 2026-12-18 13:59:44 owner 选 A：改单曲收藏 seed、不改产品；用 App 界面恢复/取消收藏、清最近/搜索、模式回列表循环；并授权删一次 v3 `Data/HeartbeatState.json` 主+.bak）→ 最终 `h7_cold/before.json`（events=0/recent=1/favorites=0）是重置后单窗口；旧 attempt（events 6/recent 7/chart 26 首）归档 `h7_cold-attempt1-chart-seed/`；写入 `manifest.unverified`「h7 冷启动窗口（真机重置偏差，老板批准）」。
- **h4b 旧爱池 48h 新鲜度被老板批准的重置覆盖**（会话记录 14:48:05 owner 选 A：清 v3 HeartbeatState 主+.bak 后重跑 h4b；attempt1 events 26 → 重跑后 events 17 自 06:49:37Z 起；其中 events[0..1]=聊表心意、events[2..11]=梦中的婚礼 来自中间失败中试 `h4b-attempt2-wrong-start-mode` 与自动续播，仅 events[12..16] 为主轮 picks；这些曲目不在收藏∪下载池，不影响 oldLove=3/6）→ attempt1 已播的 十年/晴天/演员 重入 oldLove 池 → `h4b_old_love_three` 的 oldLove=3/6 属「重置后旧爱池」口径，**不作为 48h 干净窗口背书**；旧 attempt 归档 `h4b-attempt1-diag-miss/`；写入 `manifest.unverified`「h4b 旧爱池 48h 新鲜度（真机重置偏差，老板批准）」。
- **证据侧 eligible 预检修正**：`_hb_eligible_old_candidates` 曾把 `started_at_epoch`（Cocoa 纪元 2001 起）当 Unix 用 → prep eligible 误含 06:09 播过的《你比从前快乐》（6 首）；改用 ISO `started_at` 后 = 十年/江南/光年之外/晴天/演员（5 首 5 歌手；`prep_old_pool` 仍 true）；manifest 已重生成。
