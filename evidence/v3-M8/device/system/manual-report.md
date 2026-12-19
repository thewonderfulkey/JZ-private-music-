# M8-S1 真机人工报告（evidence/v3-M8/device/system/manual-report.md）

- captured_at: 2026-12-20T02:35:00+08:00
- operator: 机主（口述）+ Agent 代记（**人工段进行中；未完成项均为 unverified**）
- device: iPhone 15（iOS 27.2.1）；无第二台设备
- app_build: JZ-Music-v2.5.0-cdc5bcf-r83-ios-unsigned.ipa（全能签重签；被验 commit cdc5bcfc）
- notes: r2 新包；pre 基线 clean（收藏 1 / 下载 0 / 搜索·最近·识曲 0 / 旧版 688 / 导出仅 favorites / 播放记忆 `你比从前快乐` paused 0.5s / `listLoop` / `carAutoPlay=true` / `downloadNotifications=false`）；自动轮 pre 2/2、about 26/26、export 11/11、share 6/6；无第二台设备（G-12 两项条件 unverified）；无 USB/AirPlay 设备（规则表 L 覆盖）；D-C 用天猫精灵蓝牙模拟车里；通知系统权限 pre 状态待确认（旧包轮次为「关着」）；`sys.car.bt_hot` 本机不可构造（已有历史且不卸载）→ 条件 unverified（L 覆盖）。

| check_id | status | detail |
|---|---|---|
| sys.widget.add | pass | Agent 截图实测：主屏已有 JZ 音乐小/中组件（`d_w/m8-w-00-home.png`、`m8-w-01-small.png`、`m8-w-02-medium.png`）；两尺寸显示正常；机主可复核 |
| sys.widget.three_songs | pass | Agent 截图实测：小/中均显示组标题「今日精选·粤语金曲」+ 3 首（光辉岁月/海阔天空/喜欢你，歌名+歌手，互不重复；2026-12-20 复算一致）；`d_w/m8-w-01-small.png`、`m8-w-02-medium.png` |
| sys.widget.next_day | unverified | 待人工：改系统日期到 12-21 → 影视 OST（体面/大鱼/凉凉）；跑完恢复自动时间（Agent 不改系统日期，等机主操作） |
| sys.widget.tap_discover | pass | Agent 实测：冷启动杀 App 后点整块 → 发现页根部（`m8-w-04-tap-cold.png`：发现+搜索歌曲、无播放列表、不弹播放页）；前台在设置页时点整块 → 回发现页（`m8-w-05-before-foreground.png`→`m8-w-05-tap-foreground.png`）；r2 暂停 MiniPlayer 可显示暂停态 |
| sys.widget.no_app_group | pass | 静态 G28 R4 + IPA 审计 16/16（无 entitlements/App Group）+ 主屏 Widget 正常显示（App 未打开时也显示静态池；`m8-w-00-home.png`）；无共享容器依赖 |
| sys.intent.visible | unverified | 待人工（Shortcuts App 可见 3 个动作） |
| sys.intent.fav | unverified | 待人工（收藏非空 → 收藏页 + 整列随机起播，不自动弹播放页） |
| sys.intent.fav_empty | unverified | 条件项：不破坏收藏基线（1 首 `你比从前快乐`）→ 未验 |
| sys.intent.recognize | unverified | 待人工（识曲页自动开始，不要求命中） |
| sys.intent.search | unverified | 待人工（搜索页已填 `晴天` 并出结果） |
| sys.intent.cold_start | unverified | 待人工（杀 App 后 Shortcuts 冷启动三动作） |
| sys.intent.foreground | unverified | 待人工（App 前台时三动作） |
| sys.intent.playing | unverified | 待人工（播放中三动作；无两路声音叠加） |
| sys.car.bt_resume | unverified | 待人工（断开→重连蓝牙续播当前；r2） |
| sys.car.bt_hot | unverified | 条件项：仅无历史放热门；本机已有历史且不卸载，无法构造 → 未验（L 测试覆盖） |
| sys.car.no_trigger | unverified | 待人工（有线耳机/外放不触发；USB/AirPlay 无设备记录实际） |
| sys.car.playing_untouched | unverified | 待人工（播放中连蓝牙：继续原曲原进度） |
| sys.car.switch_off | unverified | 待人工（关闭车载自动播放后连蓝牙不触发；随后恢复 ON） |
| sys.car.resume_gate | unverified | 待人工（r2：<3s/近尾/自然播完 → 重开暂停记住同一首；连蓝牙续播当前，自然播完从 0 秒；不放热门） |
| sys.car.disconnect_pause | unverified | 待人工（断开蓝牙 → 暂停） |
| sys.notify.default_off | unverified | 待人工（默认关：首次下载不弹权限窗、无通知、下载正常完成） |
| sys.notify.allow_fg | unverified | 待人工（打开开关 → 系统允许/或经系统设置允许；开关保持开；前台完成通知） |
| sys.notify.allow_bg | unverified | 待人工（开关开 + 系统允许；后台完成通知） |
| sys.notify.deny_download | unverified | 待人工（系统拒绝/开关关：回关+去系统设置提示；下载仍完成、无通知；关闭不撤授权） |
| sys.notify.tap | unverified | 待人工（点击完成通知 → 下载页） |
| sys.export.files_visible | pass | Agent 实测：`d_e/m8-e-files-01.png`（Files › 诊断：`diagnostics-2026-12-19T18-20-03Z.json` 与 `favorites-2026-12-19T15-31-27Z.json` 并列；旧 3 份诊断已 pre 前删除） |
| sys.export.openable | pass | Agent 实测：`d_e/m8-e-files-02-open.png`（点开为纯 JSON 可读：format=jz-diagnostics、app/device/logs/favorites；非 ZIP/乱码） |
| sys.share.panel | unverified | 证据已取：`d_e/share/m8-share-05-system-sheet.png`（系统分享面板预览《你比从前快乐》· 吴宗宪…；完整文案待机主确认） |
| sys.share.no_link | unverified | 证据已取：同上；预览无 http/签名；完整文案待机主确认（ShareTextTests 已证全平台无链接） |
| sys.deeplink.discover | pass | Agent 实测：Widget 点击使用 `jzmusic://discover` → 冷启动/前台均落发现页根部（`d_w/m8-w-04-tap-cold.png`、`m8-w-05-tap-foreground.png`；不自动播放/不弹播放页）；r2 暂停记忆时 MiniPlayer 可显示暂停态 |
| sys.deeplink.routes | unverified | 已验：`jzmusic://favorites` → 收藏页（`d_e/deeplink/m8-dl-favorites.png`；收藏 tab 选中、MiniPlayer 暂停）；`jzmusic://discover` 由 Widget 点击覆盖；**recognize/downloads/settings/search?q=晴天/player 待机主用 Safari/Shortcuts 验证**（Safari 地址栏自动化点「前往」不稳定，已停自动重试） |
| sys.deeplink.unknown | pass | Agent 实测：Safari 打开 `jzmusic://no-such-target` → 系统询问在 JZ 音乐中打开 → 打开后落发现页 + 顶部提示「这个链接没有对应页面，已回到发现页」、不弹播放页；`d_e/deeplink/m8-deeplink-00-safari-prompt.png`、`m8-deeplink-01-unknown.png`、`m8-deeplink-02-notice.png`；`M8_SYS_DEEPLINK` 4/4 PASS |
| sys.multi.devices | unverified | 条件项：无第二台 iPhone/iPad → 未验（不得单机冒充） |
| sys.multi.overwrite_keep | unverified | 条件项：无第二台设备 → 未验（覆盖安装已由主设备安装保留旧数据佐证，但不计 G-12 覆盖项） |
| sys.multi.legacy_device | unverified | M9/FR-MULTI-003；第二台旧数据升级留 M9/G-12 |
| sys.cleanup.files_restored | unverified | 待人工收尾（删本轮下载与本轮 diagnostics、保留 favorites；复原开关/权限/日期/断点静默） |

> 填写纪律：`pass` 只写亲眼看到/亲耳听到/机器截图可回看的；detail 指向证据（截图/快照/`diag-copy.txt`/Files 截图）；`fail` 如实写并记 §8.3；`unverified` 写原因。条件/延后项按 checklist §4.8 规则；**任何一项必需 fail 都会让 `checks.json` 对应 check false + issue**。
