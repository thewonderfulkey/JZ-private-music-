# v3-M8-7 真机走查记录（2026-12-23 04:39–05:35）

> 设备：iPhone 15（`iPhone15,4`，iOS 27.2.1，UDID `00008120-0014286E36C2601E`），App `com.jz.musichelper`。
> 本轮真机包：**r5 `be7fa76`**（04:39 装，`JZ-Music-v2.5.4-be7fa76-r5-ios-unsigned.ipa`，6,647,065 B，sha256 `779C3CF7…`）→ 真机发现 `asCopy:false` 的 didPick 不回调 → 恢复 `asCopy:true` + 离页弃焦点 → **r7 `a830952`**（05:24 装，`JZ-Music-v2.5.4-a830952-r7-ios-unsigned.ipa`，6,649,713 B）。两包产品代码的差异只有 `DocumentPickerLive`（asCopy）、`LocalImportCopy` 文案、`DownloadsScreen.onDisappear`；其余 11 条相关代码完全相同。**分工**：r5（04:39–05:13）产出 I2-Bili、I3、I5、I6 的结构/搜索聚焦折叠、I7、I8、I9、I10、I11；r7（05:24–05:35）复验/补拍 I1（App 内全选、选择器小批）、I2 收藏行、I4、I6 的 680 首与文案。
> 安装：`python tools/dev/qn_sign.py pipeline <ipa>`（全能签无线传输；r5/r7 安装日志 `install/qn-pipeline.log`、`install/qn-pipeline-a830952.log`）。
> **主工作流 IPA（run #125 的 ipa job 已成功；simulator 结果见 `ci/` 与 `simulator/`；06:47 安装）**：`JZ-Music-v2.5.4-27a17d5-r125-ios-unsigned.ipa`（6,649,752 B，sha256 `EA593C6F316010F69405AD2F3724048D72B2B53606C4F7DD6070AC1E2EBDC9BA`，audit 通过；版本 2.5.4 build 6）。安装日志 `install/qn-pipeline-r125-final.log`；安装后 smoke：`final-smoke/r125_01_launch.png`、`r125_02_downloads_680.png`、`r125_03_import_sheet_207.png`（680 首/207 待认领，数据保留，截图 06:47）。设备上先前还装过同代码的 fast r9 包（27a17d5，`ipa-fast/JZ-Music-v2.5.4-27a17d5-r9-ios-unsigned.ipa`，sha256 `77BA6ADD…`），smoke 见 `final-smoke/01..03_*.png`。
> **注（2026-12-23 23:35）**：r125 已过期（不含 `013bac30`）；最终包是 run #127 的 `JZ-Music-v2.5.4-013bac3-r127-ios-unsigned.ipa`（见 `../ipa-r127/README.md`）。下面 r125 的安装/smoke 记录是历史事实；`013bac30` 的两处修复只经 CI 模拟器验证，未上真机复测。
> 纪律：只写截图/容器 JSON/哈希/日志里真实看到的东西；没做的一律写「未验」。所有图片为手机原始分辨率（1179×2556）下采样预览。
> 证据目录总量约 140 MB（截图/录屏/日志；已去掉手机录屏原文件与 rtp/h265 中间文件）。

## 0 预置与安装后快照

| 时点 | Downloads.json | Download/Music | 说明 |
|---|---:|---:|---|
| 修前（`pre/data-snapshot.json`） | 199 | 887 | 688 首未认领；旧 `Documents/downloads.json` 688 条 |
| r7 安装后（`post-install/counts.json`；版本 2.5.4 build 6 由 `post-install/version.txt` 与 `install/qn-pipeline-a830952.log` 证明，counts 里没有版本字段） | 199 | 887 | 数据保留 |
| 导入全选后（`post-import/counts.json`） | **680** | 887 | 481 新认领 + 207 指纹重复（仍待认领）；`import.log` 见 §1 |
| 文件 | | | `import.log` 全量见 `import.log`（尾部 `post-import/import.log.tail.txt`、`t1_import/import.log.tail.txt`） |

## 1 I1 导入全选 887（App 内 688）—— ✅ 通过（App 内路径）

- 入口：下载 → 导入 → 「App 内已有音乐（688 首待认领）」→ 全选（已选 688 首）→ 认领所选 688 首。
- 过程：`i1b_after_tap_1500ms.png` 显示「正在导入 95 / 688 · 黄霄雲 - 以我之躯.flac」；逐首推进；`i1b_after_tap_21500ms.png` / `i1b_after_tap_81500ms.png` 显示报告「**导入 481 首，跳过重复 207 首**」，列表剩 207 首待认领。
- 日志：`[2026-12-22T21:25:19Z] import.done imported=481 dup=207 fail=0 cancelled=false missed=0 overflow=0`（`t1_import/i1b_import_all_688.mp4` 录屏，报告截图 `i1b_after_tap_*.png`）。
- 结论：**不再有 200 首截断**；688 首一次全部处理，0 失败/0 溢出；下载页曲数 199 → **680**（`post-import/counts.json`；`t6_downloads/t6_downloads_680.png` 显示 680 首 / 45 小时 31 分 / 25888 MB）。
- 选择器（库外路径）在 r7 恢复 `asCopy:true` 后可用：`t1_import/pk3_selected.png` → `pk3_after_open.png`（报告「跳过重复 1 首」）；日志 `picker.outcome picked 1 → import.classify total=1 inPlace=0 external=1 → acquire.ok → import.done imported=0 dup=1 fail=0 cancelled=false missed=0 overflow=0`。
- **系统 Files 选择器 887 全选的结论（iOS 限制，App 侧不可修）**：
  - r5（`asCopy:false`）：Files 选 1 首 / 3 首 / 887 首，点「打开」都有按压态（录屏帧 `t1_import/…`、`s1_import3.mp4`），但选择器不收起、`import.log` 无 `picker.callback`（`picker.presented` 后无回调）；见 `t1_import/s5_after_open_3s.png` 与日志。
  - r16 基线（`asCopy:true`）+ 887 首：`picker.presented 17:34:29Z → picker.dismissed 17:38:14Z / cancelled`（`baseline/import.log`、`baseline/`），3m45s 无 `picker.callback`，与老板录屏的「转圈后无下文」一致。**推断（非日志事实）**：asCopy:true 先由系统复制选中文件；约 7GB 的大复制导致长时间转圈后失败/被关闭——日志没有复制字节数，`picker.dismissed` 也无法区分系统收起与交互关闭。
  - 因此最终分工：**App 内 887 首走 App 内列表全选认领**（不压缩、不截断、不复制）；「选择文件」只服务库外小批（系统先复制一份，已验证可用）。文案与 G33 R4 已同步（`ImportSheet` 文案、`DocumentPickerLive` 注释）。

## 2 I2 全局整行反馈（我的收藏亮带为参照，其他页面同壳）

- 收藏列表参照：`t2_feedback/t2_fav_120ms.png`（120ms 整行灰白亮带扩散）→ `t2_fav_240ms.png`（240ms 全宽亮带）；`t2_fav_row_flash.mp4`。
- 其他页面同壳（B 站期数 sheet，r5）：`t2_feedback/t2_flash_120ms.png`（第 235 期行整行亮带）→ `t2_flash_240ms.png`（sheet 收起并切到第 235 期）；`t2_row_flash_bili.mp4`。
- 代码：`JZRowShell` 唯一整行反馈（52%→100% 扩散、动作延迟 0.30s）；本次把三榜行、搜索联想、B 站期数行、导入候选、我的歌单等行统一到该壳；按钮类用 `JZPress`/`JZSecondaryButton`；G33 R10 禁 `.plain/.bordered/.automatic`（白名单 3 处 + 显式逃逸注释）。r5/r7 同代码。

## 3 I3 搜索联想从搜索框下沿向下展开

- `t3_search/t3_search_open.png`（空输入：最近搜索）→ `t3_suggest_typed.png`（输入 `qing`，联想行从搜索框下方出现）→ `t3_suggest_wa.png`。
- 逐帧：`t3_suggest_frame_top.png`（输入 `wa` 的过渡帧：联想面板顶边贴住搜索框下沿，旧「最近搜索」在背后淡出；由 `t3_suggest_anim.mp4` 抽帧）。
- 代码：搜索联想 `.opacity.combined(with: .scale(scale: 0.94, anchor: .top))`；Reduce Motion 只淡入。

## 4 I4 解析/加载时进度条下无迷你菊花

- 未缓存歌曲「WA」（うさぎDISCO，酷我）在搜索页点开：`t4_resolve/t4_after_750ms.png` 与 `t4_after_2250ms.png` 显示「正在解析音源…」/「正在加载音源…」，**中央按钮为菊花**；0:00 进度条下方只有文字，**没有小 ProgressView**（`t4_uncached_resolve.mp4` 录屏；r7）。
- 代码：`ProgressPane` 只保留中央 `player.resolving` 菊花与文字，移除 resolvingRow 的 mini `ProgressView()`；r5/r7 同代码。

## 5 I5 三榜歌曲行间无横线

- 酷我热歌榜 + 网易热歌榜：`t5_charts/t5_kuwo_netease_charts.png`（01/02/03 之间只有留白，无 Divider）。
- Bilibili 全站音乐榜：`t5_charts/t5_bili_chart.png`（首页模块 01–03 无横线；榜单页见 §11）。
- 代码：删除 `DiscoverHomeSections`/`DiscoverBilibiliSection` 行的 Divider，行改 `JZRowShell`（相同高度 60 保留）。r5/r7 同代码。

## 6 I6 下载页结构对齐旧版（大标题可折叠 + 页头随列表滚走 + 旧排布）

- `t6_downloads/t6_downloads_top.png`：系统大标题「下载」+ 搜索抽屉（搜索框 + 未解决清单）+ 96 渐变卡「我的下载」/摘要/播放全部/随机/保存位置路径（`Music · Lyrics · Cover`）/歌手胶囊（全部 199、周杰伦 23…）。
- `t6_downloads_scrolled1.png` / `t6_downloads_scrolled2.png`：滚动后大标题折叠为 inline「下载」，96 卡/摘要/路径/歌手条全部滚走，列表占满；搜索框留在导航下方。
- `t6_downloads/t6_downloads_680.png`（r7，导入后 680 首 / 45 小时 31 分 / 25888 MB）；`t6_search/t6_search_focus_r5.png` / `t6_search_y_r5.png`（r5，04:41）：点搜索框键盘弹起、首行 96 卡/摘要/歌手条折叠、列表行顶到搜索框下；输入 `y` 后结果（星晴/STAY）可见。（早先同名 `t6_search_focused/y.png` 与 `t6_downloads_top.png` 逐字节相同、图上未弹键盘，已删除，不再作为证据。）
- 代码：`DownloadsScreen` 改为 List 首行页头 + `safeAreaInset(.top)` 搜索行 + `.navigationBarTitleDisplayMode(.large)`；v3 原有工具入口（导入/更多/编辑/未解决/保存位置）保留。

## 7 I7 歌单广场来源/排序按钮重做 + 左右滑动

- `t7_square/t7_square_kuwo.png`：来源为文字分段 tab「酷我 | 网易」（选中加粗+主色+下划线+细竖分隔），排序为胶囊「热门 / 最新」，3 列封面墙。
- `t7_square/t7_square_netease.png`：切到网易（30 张 · 网易歌单），排序行按旧版规则隐藏。
- 滑动方向：`t7_square/t7_transition_1.png` → `t7_transition_2.png` → `t7_transition_3.png`（`t7_back_kuwo.mp4` 抽帧，旧内容向左出、新内容从右入，逐帧可见）；`t7_source_switch.mp4`、`t7_back_kuwo.mp4`。
- 代码：`PlaylistSquareScreen` 用 `DiscoverTextSegmentedTabs` + `DiscoverFilterPill`，`.id(source-sort)` + `.asymmetric(.move(edge:).combined(.opacity))`，`withAnimation` 与 reduceMotion 只淡入；标识保留（`discover.square.source.*`/`discover.square.sort.*`）。

## 8 I8 播放中拖进度条不失步

- 操作：歌词页（喜欢你，3:59）拖进度条从 ~0:40 到约 60%（y=0.815）。`t8_seek/t8b_seek_120ms.png`（2:28，歌词跳到目标段）→ `t8b_seek_520ms.png`（2:28，高亮「每晚夜里自我独行」）→ `t8b_seek_1520ms.png`（2:30，高亮「随处荡 多冰冷」）→ `t8b_seek_3520ms.png`（2:32，同一行，继续推进）。
- 结论：目标位置、歌词索引、进度条一致且继续推进；没有旧 tick 把位置/歌词拉回（`t8_seek_sync2.mp4`）。
- 代码：`PlaybackState.pendingSeekToken/seekRevision`、`beginSeek`、`applyTick(position:duration:)`、`.seekSettled`；engine 串行 performSeek、最新覆盖、generation guard；暂停/打断/路由丢失不清在途令牌（停止/换歌/失败清）；单测 20+3 条（WSL 1688/0）。

## 9 I9 歌词交互（点空白回封面 / 滚动选行 / 再点才 seek）

- 点空白回封面：`t9_lyrics/t9_blank_tap_to_cover.png`（歌名「喜欢你」）——在歌词页左侧边距点一下即回到封面，未跳进度。
- 滚动：`t9_lyrics/t9_scrolled.png`（3:06，居中行「像昨天 你共我」带圆角背景 + 时间 03:15；「回到当前」按钮出现），`t9b_scrolled.png`（另一段，居中「那可爱面容 02:02」）。
- 第一次点选：`t9_lyrics/t9d_before.png`（当前行 1:15）→ `t9d_after_tap1.png`（非当前行「那些慢吞吞悲情的音乐」出现背景 + 时间 01:17，进度仍 1:15，不跳）；第二次点同一点：`t9d_after_tap2.png`（该行变为粗体当前行、回到当前消失、进度跳到 1:17，随后续播）。
- 录屏：`t9_two_step_tap2.mp4`（第一次/第二次点选）；blank tap、滚动高亮见 `t9_scrolled.png`。
- 代码：`LyricLineRow` 文本命中区 + focus 背景/时间；`LyricsList` 手动浏览（scroll 选行会话、0.18s settle、0.35s 防误触）、点非 focused 行先选中、点 focused 行才 `model.seek(to: line.start)`；`seekRevision` 触发退出预览；空白 `onTapGesture` 回封面。

## 10 I10 切歌立即暂停旧歌（带音频证据）

- 录屏（系统「录屏」+ 麦克风开，保存到 Photos）从 `/DCIM/105APPLE/IMG_5456.MP4` 取出（1:08.58）；证据片段 `t10_switch/t10_switch_audio_clip.mp4`（原视频 47s 起 15s）；分析见 `t10_switch/audio_analysis.txt`。
- 操作：正在播放「来自天堂的魔鬼」时，在下载列表点「星晴」行 → 播放器切到「星晴」0:04（`t10_switch/row_switch_rec.png` 为切换后；`t10_switch/next_switched_rec.png` 为切换前下载列表、迷你条仍显示旧歌；切换瞬间的音频以录音为准；均为 r5）。
- 音频 RMS（50ms）：旧歌到 52.90s 仍 0.18–0.42；**52.95–53.55s 归零至 0.0044–0.0048（约 0.65s 完全静音）**；53.60s 起新歌前奏（0.02–0.04），64s 后人声/鼓点 0.13–0.25。**旧歌完全停止后新歌才开始，无重叠**。
- 代码/单测：`PlaybackReducer.start()` 在 .playing 时先 `.pause` 再 `.resolve`（效果顺序锁定）；engine 依次执行并做 generation guard；heartbeat `.command(.next)` 在等 provider 前先 pause；`PlaybackReducerTests/PlaybackEngineTests` 新增 20+3 条覆盖 startQueue/userTappedRow/下一首/上一首/自动推进/心动 next。

## 11 I11 Bilibili 全站音乐榜去「往期」

- `t11_bili/t11_bili_chart.png`：热歌榜/二创榜 + 「第 236 期 · 12月18日更新 ⌄」pill；**没有「往期」文字按钮**。
- `t11_bili/t11_period_sheet.png`：点 pill 打开「往期期数」sheet（行可点，r5 已改为 JZRowShell 亮带，见 §2）。
- 代码：`BiliChartScreen` 移除 `discover.bili.periods` 按钮，保留 `discover.bili.period` pill；`BiliPeriodSheet` 行改 `JZRowShell`（accessibilityValue/isSelected）；`DiscoverUITests.testBilibiliPeriodSheetSwitchesPeriod` 改点 pill。

## 12 额外修复（不在 11 条内，但真机发现）

- 下搜索框聚焦 → 离页（切 Tab/入 sheet）后键盘跟随到别的 Tab：r5（be7fa76）04:56 实测复现（切到发现页后键盘仍在）；r7 加 `DownloadsScreen.onDisappear { searchFocused = false }`；**该条键盘行为在 r7 上未重新完整复测**（复测时点按搜索框未进入焦点；不在 11 条范围内）。
- 选择器 `asCopy:false` 在 iOS 27.2.1 选 1 首也不回调 didPick；恢复 `asCopy:true`（M8–6 验证过的实现），只服务库外文件（§1 已有日志）。

## 13 未验 / 限制

1. 系统 Files 选择器 887 全选仍不可用（iOS 的系统级行为）；App 内全选路径已一次处理 688 首（481 首导入、207 首指纹重复仍待认领），库内共 680 条记录——见 §0。这是产品口径调整：App 内文件用 App 内列表。
2. 录制为「系统录屏 + 麦克风」：麦克风采集了扬声器外放声音与环境声；内部音频和解码无音轨分离，但静音段/无重叠已由 RMS 明确显示。
3. 键盘离页弃焦点一条未在 r7 完整复测（不属 11 条）。
4. 11 条相关的真机证据大部分取自 r5（`be7fa76`）：I2-Bili、I3、I5、I6 的结构/搜索聚焦折叠、I7、I8、I9、I10、I11；r7 只复验/补拍了 I1、I2 收藏行、I4、I6 的 680 首与文案（r7 产品代码与 r5 的差异见 §0）。
5. 未清理测试数据：设备上导入了 481 首（老板原意的歌曲入库）、Photos 里留有本次录屏（IMG_5456，未删）；录屏控制已从控制中心移除（05:32），全能签无线传输保持开启。
