# evidence/v3-M8-25 交付（2.5.26 (33)，2027-01-01）

## 1 本轮任务（T105–T110、T114、T115、T116–T118；T102/T104 已取消）

- **T105** 播放页更多菜单只留「分享」（心动模式额外保留「不感兴趣」），系统原生小菜单；r56/r59 真机 + r47 手动录屏已验证（`device/r47-manual-more-menu-t328.png`）。
- **T106/T108** 分享面板（卡片/歌曲）：歌曲一键自动（已下载任意档直发且不删；未下载与播放同一取流口径；播放缓存命中复制临时目录后内嵌标签；临时清理；缺封面明确提示）。卡片已按 **T114** 重设计（见下）。
- **T107/T109/T110/T112/T113/T115** 听歌识曲：单轮不自动续轮、没听出/失败停住、重试必须手动；本轮进行中离开不停；灵动岛（实时活动）仅 App 非 active 时显示；动作由阶段决定（取消/查看结果/重试/播放/收藏/继续识别）；App 图标长按「听歌识曲」走 SceneDelegate 冷/热启动；识别出结果自动弹开灵动岛（AlertConfiguration）；后台不能从零起录音 → 重试回 App（老板选 A）；r63/r65/r67/r47 真机已验证。
- **T114 分享卡片重设计**（老板 2026-12-31 23:0x「太丑」→ 2027-01-01 22:05「做成最新单曲/我的歌单那种封面」→ 22:54「D 版较好，封面太大、字小没居中、字体平平无奇、封面缩小后要装饰填空白」→ 23:1x 选 **D2a 黑胶**）：
  - 样式：360×480pt（3x → 1080×1440）；封面 200pt 居中偏左、黑胶唱片从右侧滑出（24 圈唱片纹 + 朱砂标签「JZ」+ 中心孔）；封面模糊 + 深色压暗 0.60 + 暗角作底（随封面变化）；信息放大居中：来源徽标 → 歌名（霞鹜文楷 Medium 29.3pt，两行自动缩）→ 歌手 14pt → 专辑 10pt → 朱砂短线；底部「来自… · JZ 音乐」居中；无封面深墨底 + 描边占位 + 音符；无链接/二维码/签名。
  - 字体：**霞鹜文楷 Medium**（LXGW WenKai，SIL OFL 1.1）子集 9977 字 / 4,849,808 B（原 25.8MB）随 App 内置：`ios-v3/App/Resources/Fonts/LXGWWenKai-Medium.ttf` + `OFL.txt`、Info.plist `UIAppFonts`、pbxproj Resources（四处登记）；PostScript 名 `LXGWWenKai-Medium`。
  - 样张：`t114-samples/`（round1 A/B/C 纸色；`round2/` D/E/F 仿 App 卡；`round3/` D2a 黑胶/D2b 声波/D2c 朱印 + `T114-D2样张对比.png`，WenKai 实际渲染）。
- **T116** 小卡不做、改灵动岛：开关文案「开启后台识别小卡」→「开启后台识别」+ 说明同步；需求/计划/测试锚点同步。
- **T117** 结果页/灵动岛「播放」同曲已加载且暂停时只开播放页不恢复：新增 `QueueStarting.playAndStart`（play 后若 paused 补 `.command(.play)`），列表点行仍 `play`（T32）；+3 单测。
- **T118** 仅 Wi-Fi 下载 + 蜂窝时把已缓存（正在播放）分享也拦：`StreamServing.resolveLocalOrCached`（只读本地/播放缓存、不触网），分享先查本地/缓存命中直接分享，未命中才拦；+5 单测。
- **UI targeted 五红修复**（慢 runner）：识曲 tick 1000/800→2000、分享等待 12→30s、歌词手动浏览自动回位 demo 时长缝 `JZ_LYRIC_AUTO_RETURN_SECONDS`（只影响 demo，正式默认 4s 不变）、隐藏 Tab AX `isHittable` 断言→底栏 `tab.recognize` 选中态。
- **T102/T104** 老板 2027-01-01 指示取消（未改代码）。

## 2 关键改动（产品提交，分支 fix/m811）

- `b953a984`：T109/T110 后台 Intent `postAndWaitForHandling`；`relevanceScore`；KB-0057。
- `f573e776`：T112 灵动岛倒计时系统计时 + 只在阶段变化刷新；T113 SceneDelegate 快捷入口。
- `61bbb43a`：小卡重试/继续识别改回 App 前台（老板选 A）。
- `6847db86`：T115 结果那次 update 带 `AlertConfiguration`；T112 小卡倒计时修正。
- `cc029357`：2.5.25 (32) + CHANGELOG + KB-0058/0059（r47 = 最终已验证手动包）。
- `0bc679d2`：T116 文案；T117 `playAndStart`；T118 `resolveLocalOrCached` + 先本地/缓存后拦；UI targeted 五红修复；KB-0057/0058/0059/0060；T114 第一轮样张。
- `eed1dc28`：T114 卡片重设计（`ShareCardView` 重写 + `DesignTokens` 新令牌 + `Palette.shareCardBackdrop` + 字体 OFL 子集/Info.plist UIAppFonts/pbxproj + 版本 2.5.26 (33) + CHANGELOG + KB-0061 + 样张 round2/round3）；`StreamEngineTests` 参数顺序修复；`AppContainer.makeTuning`（歌词自动回位 demo 时长缝）；`PlayerUITests` 时序缝。
- `2634fbf3`：T114 黑胶纹 24 圈 + 信息块宽 306.7pt 对齐样张。
- `d1186b79`：T114 `placeholderRingRadius` 拼写修正（编译）。

## 3 本地 / CI

- 本地（T114 落码后）：gates **66/66**（33 闸 + 33 场考试，599.9s，`.tmp-m826/gates-t114.log`）；`kb.py check` **61 张**；`tools/ios/check_pbxproj_v3.py` 通过；G06/G12 通过。
- CI（head `d1186b79`，2.5.26 (33)）：
  - **verify-fast 53160881922 success**（attempt 2；attempt 1 的 logic 偶发 `GenrePrefetchEngineTests.testLibraryPrefetchIsSerialAndPersists` 1 失败 —— 与改动无关，重跑 **2012 tests / 0 failures**；gates success、adapters success）。
  - **fast-ipa 53160891681 success** → **r70**：`ipa/final-d1186b79/JZ-Music-v2.5.26-d1186b7-r70-ios-unsigned.ipa`，**10,748,246 B**，sha256 `6476a71ba98f665e41476a79ae8cb43dd8d8c3a184a5d501a497888743a5576e`，`ipa/audit-ipa-r70-d1186b79.json` **17/17**；包内 `LXGWWenKai-Medium.ttf` 4,849,808 B、Info.plist UIAppFonts `['LXGWWenKai-Medium.ttf']`、版本 2.5.26 / 33。
  - **ui-targeted 53160886655 success**（scope：`PlayerUITests/testLyricsLineSeekAndBackToCurrent`、`PlayerUITests/testShareCardPreviewGeneratesAndSends`、`PlayerUITests/testShareSongFreshAutoResolvesAndSends`、`SystemSurfaceUITests/testMoreMenuShareOpensShareSheet`）：**4 tests / 0 failures**（358s + 78s；`TEST SUCCEEDED`；卡片发送 `testShareCardPreviewGeneratesAndSends` 通过=新 ShareCardView 在模拟器可渲染；歌词「回到当前」通过=auto-return 时长缝生效；`ci/ui-targeted-d1186b7-*.json`）。
- 前次 UI targeted 52993537166（6847db86，29 tests / 5 failures）→ 本会话修复；53143515270（0bc679d2，6 tests）只剩歌词 1 条（自动回位 4s 窗口 < 慢 runner 查询）→ 加 demo 时长缝（`JZ_LYRIC_AUTO_RETURN_SECONDS=30`，仅 DEBUG+demo，正式默认 4s 不变）。

## 4 真机（iPhone 15 / iOS 27.2.1）

- r47（2.5.25 (32) = cc029357）手动录屏（老板 2027-01-01 18:14 交付群，6:42）：结果页 ♡ 实/空、结果页播放、继续识别→取消回 idle、灵动岛展开/收藏/继续识别、后台开关关闭、更多菜单只分享、分享（关 Wi-Fi-only 后）均通过；关键帧 `device/r47-manual-*.png`。
- r67/r65/r63 证据见 `device/r63-*`、`r65-*`、`r67-*`（识曲单轮/灵动岛/快捷入口/重试回 App/T115 自动弹开；T115 的 tooQuiet 根因=电脑输出音量 0+静音，已还原）。
- **r70（2.5.26 (33)）待老板手动录屏验证**（手机离线，手动测试单 `manual-test-r48.md`）：T114 卡片新样式/缺封面、T116 开关新文案、T117 结果/灵动岛「播放」暂停恢复、T118 仅 Wi-Fi 下载+蜂窝分享已缓存/未缓存。

## 5 未验 / 如实记录

- T114 新卡片与 T116/T117/T118 的真机表现**尚未验证**（新包 r70 未装；等老板手动录屏）。
- 模拟器 UI 已验证新卡片渲染可发送（`testShareCardPreviewGeneratesAndSends` 通过，4/0），真机视觉效果以老板 r70 录屏为准。
- T107/T109/T110 各自完整回归沿用 r47 手动录屏 + 53143515270 通过项；最终交付前以 UI targeted（含本 head 的完整 scope）与老板 r70 录屏为准。
- 封面清晰度：样张里「爱情转移」封面取自 r65 真机截图（约 676px），质量受来源限制；App 内取图上限 1024px。
- 字体子集不含繁体扩展区（Big5 一级常用已含）；极少数生僻/繁体字会由系统字体兜底（不崩）。
- T78 锁屏/来电/耳机路由、T76 真实 34 首整批无损升级、T90 全库单次预取未补完（429 停批）等历史缺口保留（缺硬件/源侧限制）。

## 6 KB

- 新增：KB-0057（真机/UI 慢 runner 时序纪律 + 2027-01-01 五红复盘）、KB-0058（分享一键自动/缓存副本/out-of-root + T118 仅 Wi-Fi 顺序）、KB-0059（识曲实时活动 iOS 边界 + T116 小卡改灵动岛）、KB-0060（T117 显式播放同曲暂停不恢复 → playAndStart）、KB-0061（T114 卡片重设计：仿 App 卡 + 内置霞鹜文楷子集 + 黑胶装饰 + 字体登记）。
- `kb.py check` **61 张**通过。

## 7 当前状态 / 待办（2027-01-02 00:3x 更新）

- 代码/CI 全绿：d1186b79 → verify-fast 53160881922 success（2012/0）、fast-ipa 53160891681 success（r70，audit 17/17）、ui-targeted 53160886655 success（4/0）；本地 gates 66/66、kb 61 张。
- **唯一剩余外部依赖：老板用 r70 按 `manual-test-r48.md` 连续录一条视频发交付群** → 逐帧核对 T114 卡片新样式/缺封面、T116 开关新文案、T117 播放暂停恢复、T118 仅 Wi-Fi 下载+蜂窝分享已缓存/未缓存 → 证据包/manifest → 双裁判 → CHANGELOG/README/plan/HANDOFF 定稿 → Release v2.5.26 + main。

## 8 发布

- 当前候选包：**r70**（2.5.26 (33)，d1186b79，见 §3）；上一版 r47（2.5.25 (32)）为已验证手动包。
- Release/push main 待最终验证后更新（待填）。
