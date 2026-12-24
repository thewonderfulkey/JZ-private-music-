# v3-M8-8 证据（2026-12-24 · 5 条真机反馈 + 4 条拍板）

## 0 目标与口径

来源：IPA 交付群 12-24 07:07 录屏（`tools/notify/inbox/12-24_070716_1544148407.mov.mov`）+ 老板 5 条反馈；老板经管家拍板 4 条口径（见 `docs/requirements/2026-12-24-歌词同步与歌曲行统一修复.md`）。

- 代码：分支 `v3/m5-library`，HEAD `d69986b3ece53385837171798418e0a7444439e1`（主体 `88e97568` + 手势收尾 `d69986b3`）。
- 基线：`013bac3`（v2.5.4 build 6，r127）。
- 版本：v2.5.5 build 7（`ios-v3/App/Version.xcconfig` 单一源）。

## 1 机器判据

| 判据 | 结果 | 证据 |
|---|---|---|
| 静态闸 + 考试 | 30 道闸 + 30 场考试全绿 | 本地 `python tools/gates/run_all.py`（131.1s）；CI verify-fast run #9 gates success |
| Core/Domain | **1690 / 0 failures**（基线 1690） | 本地 WSL `bash tools/dev/verify.sh --core-only`；`build/verify-logic.log`；CI verify-fast run #9 logic success |
| 适配器 | **14 / 0** + 假绿自检 | 本地 WSL `bash tools/dev/verify.sh --adapters-only`；CI verify-fast run #9 adapters success |
| verify-fast | run #9 三 job 全 success（gates / logic / adapters） | `ci/verify-fast-run.json` / `ci/verify-fast-jobs.json` / `ci/logs/verify-fast/` |
| UI（后一笔收尾改动） | run #4 success：Heartbeat/Player/Tuning 6 条 0 失败 | `ci/logs/ui-targeted-push-r4/`；`ci/ui-targeted-push-r4-*.json` |
| UI（主改动受影响子集） | **run #5 success：8 类 / 30 条 0 失败**（Discover 11 / Downloads 6 / Favorites 3 / Heartbeat 1 / Player 4 / Recognize 2 / SearchFocus 2 / Tuning 1，1301.7s） | `ci/logs/ui-targeted-dispatch-r5/`；`ci/ui-targeted-dispatch-r5-*.json` |
| IPA | run #4 success（v2.5.5 build 7） | `ci/ipa-run.json` / `ci/ipa-jobs.json` / `ci/logs/ipa/` |
| IPA 包审计 | 16/16 通过（版本/嵌入/URL scheme/Widget/无 App Group） | `ipa/build/ipa-audit.json`、`ipa/ipa-audit-local.json` |
| 二进制身份 | 主二进制与 v2.5.4 及 releases 所有历史包均不同：新 `bd527222e518cd78` vs 上版 `2d6cc12d5683038b`（22,092,080 B） | `tools/ios/check_ipa_identity.py --new ... --against evidence/v3-M8-7/ipa-r127/*.ipa` |

## 2 最终包

- 文件：`evidence/v3-M8-8/ipa/out/JZ-Music-v2.5.5-d69986b-r4-ios-unsigned.ipa`
- 大小：**6,661,253 B**
- SHA-256：**d4c7ab79d624bf1b8f89c8455cf1d7f7f670df1b8b10d344357e84172bcaaa44**
- 构建：GitHub Actions `ios-v3-ipa` run #4，head `d69986b3`。
- 状态：**已发送到「音乐软件开发」群（2026-12-24 10:09:51）**：文件消息 `om_x100b7df3a02290a8b10b8466dadf0f0` + 说明卡 `om_x100b7df3a036d480b348b53b5e8e73c`；回读 inbox 文件 6,661,253 B、sha256 `d4c7ab79…bcaaa44` 与本地一致。
- 裁判：`judge/judge-m8-8.md` **PASS（无 MUST_FIX）**（独立重跑 30+30 闸、1690/0 Core、IPA 审计/二进制身份）。

## 3 验收对照（对应需求单）

| 问题 | 落码 | 检查 |
|---|---|---|
| 1 拖进度/歌曲/歌词/进度条对不上 | 单一 `PlaybackState.seekRevision`；`AudioPlayerPort.seek` 返回实际落点；`settleSeek(position:)` 写确认位置；在途 tick 一律忽略；`PlayerModel.displayPosition = scrubPreview ?? state.position`；拖动中歌词预览；`ignoreGesture` 处理 seek/歌词手势竞态，抬手后回当前 | G34 R1/R2；`PlaybackReducerTests` 新确认落点/旧 tick 不结算；`PlaybackEngineTests` 音频落点≠请求目标；`PlayerUITests.testProgressSeekResetsManualLyricBrowsing` |
| 2 歌词滚动动效（网易复刻） | `lyricAdvance` spring（0.28/1.0）；当前行字号槽位预留 + 缩放动画；中线向上下渐隐（0.50/0.50）；保留调参/两步选行/时间/回到当前 | G34 R2；`PlayerUITests.testLyricsLineSeekAndBackToCurrent`（run #4 通过） |
| 3 下载页 UI / 全局 SongRow | 下载行改 `SongRow`：52 封面/80 高/20 inset/整屏亮带/平台胶囊/时长/心形；完成行无「下载完成」/音质体积行；进行中/失败/文件丢失保留 footer；状态/音质体积进长按菜单+无障碍；清 List inset/分隔线；注入 FavoriteModel | G34 R3 + G33 R4/R5/R9；`DownloadsUITests`（run #5）。**完成行 80 高/无第三行目前由代码路径 + 结构闸证明，UI 用例未断言行高/无 footer** |
| 4 点击反馈全局统一 | 下载完成行/识曲其他版本与收藏页同一 `SongRow`/`JZRowShell`；其余行保持整行亮带/卡片 `.jzPress*` | G34 R3；`RecognizeUITests` 80 高（run #5）；G33 R10 |
| 5 歌单广场首次切源闪烁 | 三 lane（酷我热门/最新、网易）进页并发预载；请求态/已呈现态分离；只有落定（ready/empty/failed）才提交呈现并一次方向滑动；撤 `selectSort` 清空路径；Reduce Motion 无滑动（当前即时切换） | G34 R4；`DiscoverUITests` 首次切源/切排序保留内容两条（run #5） |

## 4 验证覆盖 / 未验 / 风险（如实记录）

- **UI run #5 已全绿（30/30，1301.7s）**：Discover 11、Downloads 6、Favorites 3、Heartbeat 1、Player 4、Recognize 2、SearchFocus 2、Tuning 1；其中 3 条为本轮新增（首次切源/首次切排序/拖进度复位）。

- **无真机**：本轮工作机未连接 iPhone（`pymobiledevice3 usbmux list` 为空）；没有 12-24 真机录屏。音频真实 seek 落点（AVPlayer 网络流/本地大文件）只在 FakeAudio + 单元测试层验证；真实设备体验与扬声器听感**未验**。建议：有真机时按 M8-7 清单 I8/I9 补一条带音频的拖动录屏再确认。
- **视觉手感**：歌词 spring/渐隐、下载行 80 高/亮带、广场首次转场均为代码 + 行为断言 + 模拟器 UI 用例（无截图 artifact）；未做逐帧人工观感确认。下载完成行无 footer/无第三行目前由代码路径 + G34/G33 结构闸证明，UI 用例未断言行高/无 footer。建议：下一次 ui-full 或真机走查对照网易录屏看一次动效。
- **裁判非阻断建议**（`judge/judge-m8-8.md` §1）：歌词逐字染色仍读 `state.position`（行选中/滚动已用 `displayPosition`）；Reduce Motion 实际是即时切换而非淡入；音频 seek 无超时兜底；被拒 seek 仍可能先退出手动浏览（正常 playing/paused 必接受）。
- **未跑全量 45 条 UI**：本轮按受影响子集跑（run #5 30 条 + run #4 6 条；run #5 已覆盖 Player 4 条）；未受影响的 15 条（Settings/Sleep/Splash/SystemSurface/JZMusicHelper）未重跑，按依赖未变复用。
- **音频 seek 0.4s 容差保留**：现在 UI 会用音频返回的真实落点，不再出现“UI 目标 = 音频位置”的假一致；但网络流 seek 仍可能比目标差最多 0.4s（原策略），歌词行会跟真实落点。若老板要求逐帧精准，可另收紧容差并评估速度。
- **手动浏览 4 秒自动回位**保留（上一轮老板确认的交互）；录屏后半段歌词脱离是手动滑动，不是 seek 复位失败。

## 5 复现命令

```bash
python tools/gates/run_all.py
bash tools/dev/verify.sh --core-only       # WSL: /home/zhou/swift/usr/bin
bash tools/dev/verify.sh --adapters-only
python tools/dev/audit_ipa_v3.py --ipa evidence/v3-M8-8/ipa/out/JZ-Music-v2.5.5-d69986b-r4-ios-unsigned.ipa \
  --out evidence/v3-M8-8/ipa/ipa-audit-local.json
python tools/ios/check_ipa_identity.py --new evidence/v3-M8-8/ipa/out/JZ-Music-v2.5.5-d69986b-r4-ios-unsigned.ipa \
  --against 'evidence/v3-M8-7/ipa-r127/*.ipa'
```
