# v3-M8-8 修复计划（2026-12-24，老板 5 条 + 4 条拍板）

> 分支 `v3/m5-library`；基线 `013bac3`（v2.5.4 build 6 / r127）；目标版本 v2.5.5 build 7。
> 需求单：`docs/requirements/2026-12-24-歌词同步与歌曲行统一修复.md`。
> **状态：已交付（2026-12-24）**：本地闸 30+30、Core 1690/0、适配器 14/0；CI verify-fast #9 三绿、ui-targeted #4（6 条）/#5（8 类 30 条）全绿、ipa #4 成功；IPA 审计 16/16 + 二进制与上版不同；独立裁判 PASS（无 MUST_FIX）；最终包已发群（file `om_x100b7df3a02290a8b10b8466dadf0f0`，10:09:51，回读 sha 一致）。最终包 `evidence/v3-M8-8/ipa/out/JZ-Music-v2.5.5-d69986b-r4-ios-unsigned.ipa`（6,661,253 B，sha256 `d4c7ab79…`）。**未验：无真机；无逐帧视觉/截图；15 条未受影响 UI 未重跑。**

## 0 目标与边界

- 修 5 条：seek/歌词/音频对应；网易式歌词滚动动效；下载页统一 SongRow；点击反馈全局一致；歌单广场首次切源闪烁。
- 允许改：`ios-v3/Packages/JZCoreKit/**`（播放核心/测试）、`JZMusicAdapters/JZAudio/**`、`JZMusicUI/JZFeatures/{Player,Download,Recognize,Library/SongRow,Discover,Shell}`、`ios-v3/UITests/**`、`tools/gates/**`、`tools/dev/test_baseline.txt`、`docs/**`、`evidence/**`。
- 不许动：旧 `ios/`；搜索/取流/身份/封面策略；下载/导入业务语义；首页三榜/队列紧凑视觉；新增模块/设置项。
- 影响面：播放内核/seek → 全部播放路径；歌词视口 → 播放页；SongRow → 所有歌曲行；歌单广场 → 发现来源/排序切换。

## 1 分组与文件范围

| 组 | 条目 | 文件范围 | 状态 |
|---|---|---|---|
| A 播放内核 | 1（seek/音频落点） | `JZCore/Playback*.swift`、`JZDomain/Ports.swift`、`JZDomain/Playback/PlaybackEngine.swift`、`JZAudio/AudioPortLive*.swift`、`JZAudio/DemoPorts.swift`、对应测试 | 落码完成；Core 1690/0 |
| B 播放页/歌词 | 1（歌词复位/拖动预览）、2 | `JZFeatures/Player/{PlayerModel,ProgressPane,LyricsList,LyricLineRow,PlayerStyle}.swift`、`UITests/PlayerUITests.swift` | 落码完成；待编译/UI |
| C 下载页行 | 3、4 | `JZFeatures/Library/SongRow.swift`、`JZFeatures/Download/{DownloadRow,DownloadsScreen}.swift`、`JZFeatures/Shell/RootShellView.swift`、`UITests/DownloadsUITests.swift` | 子 Agent 落码中 |
| D 识曲行 | 3、4 | `JZFeatures/Recognize/{RecognizeVersionRow,RecognizeScreen}.swift`、`UITests/RecognizeUITests.swift` | 子 Agent 落码中 |
| E 歌单广场 | 5 | `JZFeatures/Discover/Detail/{PlaylistSquareScreen,PlaylistSquareModel}.swift`、`App/DemoDiscover.swift`、`UITests/DiscoverUITests.swift` | 落码完成；待编译/UI |
| F 闸/文档/交付 | 全部 | `tools/gates/g33*`、`tools/dev/test_baseline.txt`、`docs/**`、`evidence/**` | 待做 |

## 2 判据

- **V1** 拖动中进度条/时间/当前歌词行预览目标；松手后保持目标直到音频确认实际落点；旧 tick 不结算；锁屏 seek 走同一 `seekRevision`；被拒 seek 不复位；连续 seek 最新胜；手动浏览中拖进度后「回到当前」消失并回到当前。
- **V2** spring 滚动；当前行放大、邻行渐隐；行高槽位稳定；Reduce Motion 无动画；调参/点选/时间/回到当前保留。
- **V3** 下载完成行 = 收藏页同款 SongRow（52/80/20/整屏亮带/心形/平台胶囊/时长）；无「下载完成」第三行；进行中/失败/文件丢失 footer；音质/体积/状态在长按菜单+朗读；编辑/左滑/长按/无障碍标识保留。
- **V4** 识曲「其他版本」= SongRow（52/80/整屏亮带，保版本徽标/标识）；首页三榜/队列视觉不变，反馈仍统一；G33 防回退。
- **V5** 歌单广场三 lane 预载；首次切网易/首次切最新：请求态立即变、旧内容/meta 保留，目标落定后一次方向滑动；快速连点最新胜；刷新/重试不触发页面转场；Reduce Motion 只淡入。
- **闸**：`python tools/gates/run_all.py` 全绿（含新规则与考试）；Core 1690/0；适配器 14/0；CI verify-fast ≤8min；受影响 UI 子集全绿；三道出包闸；唯一最终包发群。

## 3 状态行

- 2026-12-24 08:40：老板拍板 4 条；三线并行落码。
- 2026-12-24 08:50：Core/Domain 1690/0（seek 音频确认落点、旧 tick 不结算、实际落点≠目标）；歌单广场 lane/预载/已就绪提交落码。
- 2026-12-24 09:28：verify-fast run #9 三绿；ui-targeted run #4（6 条）/ #5（8 类 30 条）全绿；ipa run #4 成功；IPA 审计 16/16 + 二进制与 v2.5.4 不同。
- 2026-12-24 10:00：证据归档 `evidence/v3-M8-8/`；独立裁判进行中。
- 2026-12-24 10:10：独立裁判 PASS（无 MUST_FIX）；最终包已发群并回读 sha 一致。
