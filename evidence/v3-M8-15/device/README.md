# v3-M8-15 · 真机定向验证（**最终包 r27 = 2.5.12 (15) `d36fd8bd`**；r26 `9d277a5e` / r24 `ae49521f` 为历史）

- 设备：iPhone15,4 / iOS 27.2.1，UDID `00008120-0014286E36C2601E`，USB 在线；手机/电脑同一 Wi-Fi。
- **最终包 r27**：`evidence/v3-M8-15/ipa/JZ-Music-v2.5.12-d36fd8b-r27-ios-unsigned.ipa`
  （6,910,588 B，sha256 `3f15a48aa09e47ed07d174024dccd361973bc7114596d24003fb9bf73b69e657`，
  本地 audit 16/16，CI IPA #27 / run `52123447270`，产品代码 `d36fd8bd` = T46/T47）。
  安装：`qn_sign.py pipeline` → `Installation succeed` 2026-12-27 **22:49:52** → launched（`install-r27.log`）。
  r27 相对 r26 只改播放/取流/缓存/网络状态链（`fix-scope` 见 `root-cause/T46-*.md` / `T47-*.md` 与
  `evidence/v3-M8-15/README.md`）；T40/T41/T42/T43 路径未改（r26/r24 真机证据复用 + r26c T43 / r27 T40 补充见下）。
- 历史包 **r26**：`evidence/v3-M8-15/ipa/JZ-Music-v2.5.12-9d277a5-r26-ios-unsigned.ipa`
  （6,876,351 B，sha256 `3513c44c334a5f07dbbd777c6570a748675c8bf5016a0c9bfdc2598994ad02e1`，
  本地 audit 16/16，CI IPA #26 / run `52069092300`）。
  安装：`qn_sign.py pipeline` → `Installation succeed` 2026-12-27 **14:42:55** → launched（`install-r26.log`）。
  r26 相对 r24 只改选择器呈现确认（`DocumentPickerLive.swift` + `TimeBudget` 两个常量）与 UITests 失败诊断，
  T40/T41/T42 路径未变（复用下面 r24 真机证据）；T43 见文末「r26 复验」。
- 历史包 **r24**（T40–T43 首次真机验证来源）：`JZ-Music-v2.5.12-ae49521-r24-ios-unsigned.ipa`
  （6,872,504 B，sha256 `073537bbfd4a5025fec9604bb1b38adbb737caa19ae3dfbb1911bdcd773b05e8`，
  audit 16/16，CI IPA #24 / run `52057223145`），安装 2026-12-27 **12:46:00**（`install-r24.log`）。
  r25（765b1015，提出“presentingViewController 建立即挂上+过早重试”，真机复验失败，已由 r26 取代）。
- 驱动：`tools/dev/phone_driver.py`（HID 真点击/截图，lease `m815`）；计时用截图文件墙钟 mtime
  （精确到毫秒）；T43 r26c 复验未录屏（截图时序 + import.log 时间戳足够），T40 有录屏
  `r26c-t40a-rapid.mp4` / `r27-t40-rapid.mp4`。
- 安装后状态：下载库为空（0 首 / 0 B，先于本轮的数据异常状态，见 M8-14 记录）；`Download_backup` 690 项；
  `tmp/com.jz.musichelper-Inbox` 0 项。

## T40 歌手页「显示更多」限流根因修复（林俊杰 / 陈奕迅）

- **林俊杰页**（`r24-t40-01-artist-open.png`：81.9 万粉丝 · 1225 首 · 82 张专辑，初始 20 首）：
  - 滚到底（`r24-t40-02-bottom.png`）：`已显示 20 / 1225` +「显示更多」；
  - 连续点「显示更多」4 次，每次都成功追加：
    - `r24-t40-03-after-page2.png`：**已显示 39 / 1225**
    - `r24-t40-04-after-page3.png`：**已显示 59 / 1225**
    - `r24-t40-05-after-page4.png`：**已显示 77 / 1225**
    - `r24-t40-06-after-page5.png`：**已显示 91 / 1225**
    - 无 10 秒转圈等待、无「刚才没取到，点重试」；去重后数量差（39/59/91）是歌手列表内重复曲目被
      `DiscoverArtistPaging.appendTracks` 去重。
- **陈奕迅页**（`r24-t40-07-eason-open.png`：59.3 万粉丝 · 3068 首，初始 20 首）：
  - `r24-t40-08-eason-bottom.png`（已显示 20 / 3068）→ 显示更多 →
    `r24-t40-09-eason-after-page2.png`：**已显示 40 / 3068**（r22 录屏里同一路径转圈约 10s 后失败）。
- **诊断**（设置 → 关于 → 导出诊断文件 → `diagnostics-2026-12-27T04-53-33Z.json` →
  `diagnostics-r24.json`，`r24-diag-02-diagnostics.png` / `r24-diag-05-about-diagnostics.png` /
  `r24-diag-06-exported.png`）：
  - `2026-12-27T04:50:20Z info discover.artistSongs.cache artist=1062 page=1 n=20`
  - `04:51:00Z info discover.artistSongs.ok artist=1062 page=2 n=20`
  - `04:51:19Z info discover.artistSongs.ok artist=1062 page=3 n=20`
  - `04:51:34Z info discover.artistSongs.ok artist=1062 page=4 n=20`
  - `04:51:40Z info discover.artistSongs.ok artist=1062 page=5 n=20`
  - 200 条缓冲中**无** `discover.artistSongs.fail`（无 429 / 超时）。
- 对照 r22 复现（`.tmp-m815/device/m815-*`，12-27 11:27）：约 2.6s 后才弹选择器、林俊杰 157 后再点转圈
  约 10s 报错；r24 同一页面路径已连续 4 页成功、陈奕迅第 2 页成功（`root-cause/T40-artist-more.md`）。

## T41 多歌手选择弹层完全不透明

- 搜索「千里之外」→ 第一行 QQ《千里之外》周杰伦/费玉清（`r24-t41-10-player.png` 播放页，
  歌手行「周杰伦 / 费玉清」）。
- 点歌手行 → 多歌手选择弹层（`r24-t41-11-chooser-early.png`、`r24-t41-12-chooser-later.png`）：
  - 全宽贴底、仅顶部 24pt 圆角、底部与屏幕底边严丝合缝；
  - 背景为**纯黑不透明**（`floatingDarkSurface = Color.black`），背后播放页控件**不可透见**；
    对照 r22（`evidence/v3-M8-14/device/final-t35-04-chooser-later.png`，0.97）可隐约看到背后控件；
  - 两行歌手（周杰伦 1705 首 / 费玉清 1363 首）；
  - 点遮罩（`r24-t41-13-chooser-dismissed.png`）关闭回播放页。
- G36 R15/T41 锚点 + 红例：`c.need_raw(TOKENS, floatingDarkSurface = Color.black(?!.opacity))`。

## T42 搜索「镇魂街」封面

- 发现 → 搜索 → 历史词「镇魂街」（`r24-t42-02-search-typed.png`）→ 结果
  `r24-t42-03-results.png`：`QQ 20 · 网易 20 · 酷我 20 · 酷狗 20`。
- 首屏此前 r22 录屏缺封面的酷我行均已有封面：
  - 「魂-《镇魂街 第四季》」（文一丁）
  - 「也许再见 (男声版)」（小旭乐团）
  - 「【镇魂街-主题曲】守护」（TME 有声剧场/听…）
  - 「陪你到这里 (抒情版)」（小时姑娘）
- 向下滚动 4 屏（`r24-t42-04-scroll1.png` … `r24-t42-07-scroll4.png`）：
  酷我「忠魂守誓」（高铭）、「孙斩天 MST」（吴烦）、「笑笑·慈谕心垣」（高铭）、「紧张」（翟锦彦）
  等行均显示封面；未见大面积空白封面行。
- 解析侧：真实夹具 `kuwo_search.json` 20 条中 9 条带 `web_albumpic_short`，断言为
  `https://img2.kuwo.cn/star/albumcover/...`；缺失行由同结果集跨源回填（`SearchCoverBackfill`）。

## T43 导入本地音乐：零延迟 + 备份全部音乐

### 零延迟（应用内菜单 → 系统选择器）

- 下载页 → 左上「…」→ 新**应用内菜单**（`r24-t43-02b-menu.png`，`downloads.menu` 浮层，
  「导入本地音乐」一项）。
- 点「导入本地音乐」后的截图墙钟（毫秒）：
  - `r24-t43-03-pick-t1.png` 12:46:36.263：仍是下载页（点击瞬间）
  - `r24-t43-04-pick-t2.png` 12:46:36.858：**系统选择器已在屏**（我的 iPhone）
  - `r24-t43-05-pick-t3.png` 12:46:37.723：选择器完全展开
  - `r24-t43-06-pick-t4.png` 12:46:38.848：稳定停留
- `import.log`：`04:46:36Z picker.inbox-cleanup removed=0` → `picker.presented types=audio,item
  asCopy=true multiple=true`。
- 对照 r22 复现（`.tmp-m815/device/m815-04..08`）：0.1s / 0.5s / 1.0s 仍在下载页，约 2.6s 才出现
  选择器（1.5s 等待代码 `waitForTransientOverlaysToDismiss` 已删，G36 T43 反锚定）。

### 单选 1 首 → 回调 + 导入成功

- 选择器 → `我的 iPhone`（`r24-t43-07-jz-folder.png`）→ `JZ 音乐` → 滚动 →
  `Download_backup`（690 项，`r24-t43-10-backup.png`）→ 勾选第 1 个文件
  `ヨルシカ - 老人と海 [网易_妖狐酷我].flac`（53.4 MB，`r24-t43-11-one-selected.png`）→ 点「打开」。
- `import.log`：
  - `04:47:34Z picker.callback 1`
  - `04:47:34Z picker.outcome picked 1`
  - `04:47:34Z import.picked total=1 external=1`
  - `04:47:34Z acquire.ok ... 53382931 -> ...`
  - `04:47:35Z import.done imported=1 dup=0 fail=0 cancelled=false missed=0 overflow=0`
- 结果页 `r24-t43-15-after-open-4.png`：「导入本地音乐 / 导入结果 / 导入 1 首」。

### 全选 690 首 → 回调 + 导入结果

- 结果页点「选择文件」重开选择器（`r24-t43-16-append-picker.png`）→ 同一路径进 `Download_backup`
  →「全选」（`r24-t43-18b-all-selected.png`，690 个勾选）→ 点「打开」。
- 5s 时进度页 `r24-t43-19-all-open-5s.png`：`正在取回 689 / 690 · 银临 - 眉南边.flac`（已选 690 个文件）。
- `import.log`：`04:48:36Z import.acquire.done files=687 fail=3`；
  `04:48:49Z import.done imported=679 dup=8 fail=3 cancelled=false missed=0 overflow=0`。
- 结果页 `r24-t43-20-all-result.png`：
  「导入 679 首，跳过重复 8 首，文件已不在原位置 1 首，失败 2 首」，逐项列出原因：
  - 不支持的格式 (2)：`copy-manifest.json`、`hash-verify-report.json`（备份目录里混入的 JSON，不支持 .json）
  - 文件已不在原位置 (1)：`ヨルシカ - 老人と海 [网易_妖狐酷我].flac`（本轮先前已单独导入过，临时副本已被
    cleanup 移除，报 `tempExpired`，非静默）
  - 跳过重复 8 首：备份目录内重复曲目（去重引擎唯一口径）
- 容器核对（`container-state-r24.txt`）：
  - `Documents/Download/Music`：**680** 个文件
  - `Documents/Data/Downloads.json`：**680** 条记录，全部 `completed`（`Downloads-r24.json`）
  - `Documents/Download_backup`：**690** 项（源文件未动）
  - `tmp/com.jz.musichelper-Inbox`：**0** 项（present 前清理 + acquire 后清理）
  - 设置页（`r24-diag-03-settings-bottom.png`）：「已下载 680 首 / 保存位置 JZ 音乐 > Download/Music」
- 说明：老板原话「点击该音乐软件中的备份中全部的音乐之后无法导入」对应本机 Files 里
  `我的 iPhone → JZ 音乐 → Download_backup`（690 项）；r22 时 `tmp/com.jz.musichelper-Inbox`
  有 12-24 遗留 98 个同名副本导致系统选择器不回调（`root-cause/T43-import.md` 记录的 r22 复现
  `.tmp-m815/device/m815-*`）；r24 在 present 前自动清理 Inbox，回调恢复。

## r26 T43 复验（选择器呈现确认看门狗，历史候选包）

- 背景：r24 去掉 1.5s 等待后真机 T43 通过，但 CI UI targeted #44 用 1s `not-presented` 看门狗在慢模拟器上
  过早判失败（两条导入用例 90s 没等到选择器）；r25 的“同步判挂上+下一帧重试”在真机上误判并连发 12 次
  （`import.log` 06:28:22Z `picker.retry ignored-present ×12` → `failed not-presented`，已回退）。
  r26 改为 present 只调一次（零等待）+ 5s 确认看门狗（挂上即结束，5s 仍没挂上才有限重试一次）。
- r26 真机（14:42:55 安装，`install-r26.log`）：
  - `r26-t43-01-menu.png`（应用内菜单）→ 点「导入本地音乐」；
  - `r26-t43-02-pick-t1.png` 14:43:11.905（下载页）→ `r26-t43-03-pick-t2.png` 14:43:12.309 →
    `r26-t43-04-pick-t3.png` 14:43:13.085（系统选择器「我的 iPhone」完全展开）→
    `r26-t43-05-pick-t4.png` 14:43:14.072；
  - `import.log` 06:43:12Z `picker.inbox-cleanup removed=0` → `picker.presented types=audio,item asCopy=true multiple=true`
    （无 retry / 无 failed）；
  - `r26-t43-06-backup.png`（Download_backup 690 项）→ 选 1 首（`r26-t43-07-selected.png`）→ 打开 →
    06:43:33Z `picker.callback 1`、`import.done imported=0 dup=1 fail=0`；结果页
    `r26-t43-08-result.png`「跳过重复 1 首」（该曲 r24 已导入，库不变）；
  - 容器（`container-state-r26.txt`）：Music 680 / Downloads 680 completed / Download_backup 690 / Inbox 0。

## r26 T43 受控残留复验（功能裁判 round1 MUST_FIX ②）

r26 上人为预置 20 个与 `Download_backup` 同名的 `tmp/com.jz.musichelper-Inbox` 占位副本
（`inbox-leftover-before.txt`；另曾捕获 64 个真实已复制残留 `inbox-leftover-64.txt`），再从导入结果页
「选择文件」打开选择器（**不先用外部脚本清 Inbox**）：

- 进入前：`tail`/清单见 `inbox-leftover-before.txt`；
- `import.log`（`import-log-r26c.txt`）：`picker.inbox-cleanup removed=20` → `picker.presented types=audio,item …`
  → 进入 `Download_backup` 全选 690（`r26c-t43-11-all-selected.png`）→ 点打开 → `picker.callback 690`
  → `import.acquire.done files=688 fail=2` → `import.done imported=0 dup=688 fail=2 cancelled=false missed=0 overflow=0`
  （688 首均已存在，2 个 `.json` 不支持）；
- 结果页 `r26c-t43-12-after-open-20s.png`；容器 `container-state-r26c.txt`：Music 680 /
  Downloads.json 680 completed（`Downloads-r26c.json`）/ Download_backup 690 未动 / **Inbox 0**。
- 相关截图：`r26c-t43-02-menu.png`、`r26c-t43-03-picker.png`、`r26c-t43-08-picker2.png`、`r26c-t43-09-backup2.png`、
  `r26c-t43-10-one-selected.png`、`r26c-t43-11-all-selected.png`、`r26c-t43-12-after-open-20s.png`。

## r27 T46 下一首/离线失败自动恢复（`d36fd8bd`）

- 受控离线：控制中心（`r27-cc-01.png` 等）开飞行模式（不离开 App，进程存活）；状态栏 `✈`。
- 最近播放列表滚到未缓存歌曲《红模仿》（周杰伦，酷我 `kuwo_138807`，不在 `Library/Caches/Media`）→
  `r27-t46-28-offline-fail.png`（23:05）：页面显示「网络不可用，等网恢复后重试」+「重试」按钮，
  0:00 / -3:05，**停在原曲不自动跳歌**；4 秒后 `r27-t46-29-offline-still.png` 同一画面。
- 关飞行模式（控制中心，`r27-cc-10-open.png` / `r27-cc-11-off.png`），**不动手机**：
  `r27-t46-30-after-net-04.png`（0.4s）→ `r27-t46-31-after-net-14.png` → `r27-t46-32-after-net-34.png`（0:01，
  已起播同一首《红模仿》FLAC 929 kbps 无损/酷我）→ `r27-t46-33-after-net-64.png`（0:04）。
- 诊断 `diagnostics-r27-t46.json`（15:06:31Z 导出，17 条）：
  `15:05:37 playback.resolve.start track=kuwo_138807 index=46 intent=userTap excluding=0` →
  `stream.offline kuwo_138807` → `playback.resolve.fail … reason=offline` →
  `playback.failure offline track=kuwo_138807 badSources=0 generation=2` →
  `15:05:55 playback.retry-on-network track=kuwo_138807` →
  `playback.resolve.start …` → `15:05:58 stream.resolved target=kuwo_138807 stage=platform backend=kuwo.xinghai
  source=kuwo_138807 sourceDuration=185 kbps=929 container=flac bytes=21487819` →
  `playback.resolve.ok … backend=kuwo.xinghai origin=network` → `playback.load.start …` → `audio.owner:acquire:music`。
- 装载失败（AVPlayer 抛错）瞬间无稳定人工触发手段：由 7 条确定性单测（`PlaybackEngineTests` /
  `PlaybackReducerTests` / `StreamEngineTests`）与新增诊断字段覆盖；真机验的是离线失败→网恢复自动续播
  （FR-SRC-008）与失败态不自动跳歌。`r27-t46-*` 其余为中间尝试（`r27-t46-10/11` 是换飞行模式前后
  进程重启的尝试，不作最终证据；`r27-t46-28..33` 为最终序列）。

## r27 T47 《星晴》信息对但播到伴奏（`d36fd8bd`）

- **起始状态**：把旧错版缓存（`device/t47/cache-netease_186149.mp3`，4,086,431 B / 4:15.36 / 128 kbps /
  Lavf56.41.100）与旧 sidecar（写目标 259.4s 的 `cache-netease_186149.json`）放回设备
  `Library/Caches/Media/netease_186149.{mp3,json}`（22:51 前），模拟老板遇到过的旧缓存。
- 最近播放 → 点《星晴》（网易 `netease_186149`）：
  - `r27-t47-02-after-tap-15s.png`（22:51）：播放页《星晴》周杰伦，总时长 **-4:19**、MP3 321 kbps / 网易；
  - `r27-t47-04-after-close.png` / `r27-t47-06-after-close.png`（1:04 / -3:15）；
  - `r27-t47-05-source-sheet.png`：音源详情 后端 `qq.luoyue`、容器 mp3、实测码率 321 kbps、体积 9.9 MB、
    字节头嗅探、身份结论同一录音。
  - 设备缓存已被替换：`device/t47/r27-netease_186149.mp3` 10,378,741 B / sha256 `9f4a6098…` /
    ffmpeg **4:19.40 / 320 kbps / LAME3.99r**；`device/t47/r27-netease_186149.json` =
    `{"schemaVersion":2,"duration":259,"title":"星晴","artists":["周杰伦"],"versionClass":"studio","savedAt":"2026-12-27T14:51:38Z","album":"Jay","sourceTrackKey":"qq_001Zi7Ly4ZtVQk","backend":"qq.luoyue"}`。
  - 二次点播（`r27-t47-09-second-play.png`，0:06 / -4:13）：命中缓存；
  - 诊断 `diagnostics-r27-t47.json`（14:55:54Z，28 条）：
    `14:51:29 playback.resolve.start track=netease_186149 index=6 intent=userTap excluding=0` →
    `14:51:29 warning stream.cache-reject netease_186149 reason=identity` →
    `14:51:34 stream.resolved target=netease_186149 stage=rescue backend=qq.luoyue source=qq_001Zi7Ly4ZtVQk
    sourceDuration=259 kbps=321 container=mp3 bytes=10378741` →
    `14:51:34 playback.resolve.ok … backend=qq.luoyue origin=network` → `playback.load.start …`；
    `14:54:57 stream.cache netease_186149` → `playback.resolve.ok … backend=playbackCache origin=playbackCache`。
- 旧/新缓存与旧/新 sidecar、`RecentPlays.json`、`PlaybackSnapshot.json` 存档于 `device/t47/`；
  根因与修复：`root-cause/T47-xingqing-accompaniment.md`（KB-0033）。

## r27 T40 显示更多（最终包复核；2026-12-27 23:16 – 12-28 00:10）

- **r27-t40f（23:16:33–23:17:44）**：脚本尝试删 p2+ 缓存，`r27-t40f-step-log.json` 的 `clearedCache: []`
  记录**该轮未删除任何缓存**（不据此推断目录状态，也不是“清掉了缓存”）。林俊杰页（初始 20 / 1225）
  连续 12 页 p2..p13 全部成功：
  - `r27-t40f-p02.png` … `r27-t40f-p13.png`（每页页脚「已显示 X / 1225」、「显示更多」按钮均在，
    无失败文案、无 10s 等待）；`r27-t40f-final.png` 终值 **249 / 1225**；
  - step-log 每页加载 0.14–0.51s；录屏 `r27-t40-rapid.mp4`（记录最后一次运行，时间见 step-log）。
  - 该轮之后 App 重启过，**没有保留这一轮的 `discover.artistSongs.ok` 诊断**；不能拿后续导出的诊断当作该轮证据。
- **`r27-gate-00-bottom.png`（23:21:04）**：页面显示 **304 / 1225**，仅作页面累计状态截图；
  `r27-gate-step-log.json` 从 23:21:22 起（artist1062Page17 0.327s → 陈奕迅 p1 6.05s），且该轮没有之后截图，
  **不能把 304 归因于这一轮**；该轮同样未导出诊断。
- **r27-t40diag（2026-12-28 00:08:55–00:09:54 本地；UTC 12-27 16:08–16:10，手机仍为 r27）**：
  - `r27-t40diag-step-log.json`：清掉 **16** 个 `artist-1062-p2..p17` 旧缓存（`clearedCache` 16 项）；
    p2..p11 共 10 页全部成功（每页 0.18–0.31s，`found: true`）；`r27-t40diag-final.png` 显示 **211 / 1225**；
    逐页截图 `r27-t40diag-p02.png`…`r27-t40diag-p11.png`；
  - 导出 `diagnostics-r27-t40diag.json`（16:10:10Z，31 条）：`discover.artistSongs.ok artist=1062 page=1..11`
    共 11 条（16:08:56Z→16:09:48Z），**无 `discover.artistSongs.fail`**（另含 15:48 gatepair 两条历史 ok）。
- 以上 r27-t40f / r27-gate-00-bottom.png / r27-t40diag 是不同轮次，不把页数/诊断/截图混写成同一次；
  这些截图中无失败文案、无 10s 等待。
- 中间失败的自动滚动尝试（未停稳/点偏）截图 `r26c-t40a-fail-p3.png` 等**不作证据**；
  r26 的 `r26c-t40a-*`（20→280 / 1225，14 页，root-cause/T40 记录）保留作等价代码证据。
- **2 秒节流排队（真机计时，r27 最终包）**：重启 App（清内存 artist model）、删掉 陈奕迅(47)/周杰伦(336) 的
  `artist-<-id>-p1.json` 缓存；点陈奕迅 → p1 网络请求；0.45s 后点返回、再 0.55s 后点周杰伦 → p1 网络请求
  （两次请求间隔 1.445s < 2s）：
  - `r27-gatepair3-step-log.json`（attempt 3）：陈奕迅 tap→落盘 **0.369s**；周杰伦 tap→落盘 **0.840s**
    （无排队时 ≈0.33–0.37s）；周杰伦落盘距陈奕迅 tap **2.285s**（= 闸槽位 2.0s + 网络 ~0.3s）；
  - `diagnostics-r27-gatepair.json`（15:49:03Z 导出）：`15:48:44 ok artist=47 page=1 n=20` →
    `15:48:46 ok artist=336 page=1 n=20`（**ok 时间戳 2s 间隔**），无 fail；`r27-gatepair3-ok-3.png`（周杰伦页）。
  - attempt 1/2 因返回点太早未能打开周杰伦页，不作证据。`diagnostics-r27-gate.json`（15:26:49Z 导出）
    是另一轮仅 3 条陈奕迅 p1 ok 的诊断，不作为多页或 2s 排队证据。

## 未验 / 边界

- T43 r26c 未录屏（截图 + import.log）；T40 有录屏（r26c/r27），T40/T46/T47 另有截图 + 诊断（见上）。
  时序以截图文件墙钟 + 诊断/导入日志时间戳为准。
- 未测飞行模式下的 T40 失败分支（如 429/超时）：由 `RetryPoliciesTests` / `RetryAdaptersTests`
  （429/403/cancelled 不重试、瞬态默认 1 次重试）与 `ArtistDetailModelTests`（失败立即暴露）覆盖；
  真机只验证正常网络下的成功路径。
- T43 全选导入产生的 680 首保留在设备 `Download/Music`；`Download_backup` 690 项未动。
- T41 只测了多歌手弹层（周杰伦/费玉清）；单歌手直进艺术家页未改（G36 R4 既有回归由 UI 覆盖）。
- T46 的「装载失败（AVPlayer 抛错）」路径无真机人工触发手段（单测覆盖）；r27 真机验了离线失败→
  网恢复自动续播同一首、失败态不自动跳歌。
- T47 残余：元数据（同名/歌手/时长都一致）完全正确的伴奏无法用元数据识别（需内容指纹，本卡未做）；
  SourceSheet 身份结论文案未改；旧 sidecar 一律失效（离线旧缓存需在线重解析）。
