# KB-0057 · 真机时序测试坑：慢工具命令插在动作之间，12 秒窗口早已结束 → 动作批处理 + 时间戳 + 日志对账

- **类型**：method
- **领域**：真机验证 / 工具链 / 识曲实时活动
- **关键词**：真机测试, 时序, 延迟, 12 秒, 识曲, 切后台, 按 Home, 截图慢, pymobiledevice3, launch-application, 诊断清空, 环形缓冲, 批处理, 时间戳, 录屏
- **状态**：active
- **首次发现**：2026-12-31（老板当场指出）
- **关联**：`evidence/v3-M8-25/device/r63-t109-listening.png`、`r63-t109-bg-2s.png`、`r63-t109-bg-16s.png`、`r63-diag-t109-1.txt`；`.tmp-m825/dev.py`；`tools/dev/phone_tool.py`；T109/T110

## 适用范围（老板 2026-12-31 追加：不限于测试）

- **任何必须在时间窗口内完成的操作**都适用：真机测试、识曲 12/15/20 秒一轮、按 Home 切后台、锁屏/灵动岛小卡出现时机、转场/弹层/toast/动画、定时器（助眠定时、淡出）、「切歌前完成」「点下一首之前」这类连续动作、直播/实时活动限时状态、请求超时窗口等。
- 判断句：**这件事的有效期是不是以秒计？** 是 → 动作必须同一批完成 + 记时间戳 + 证据用日志时间线对照，不许在中间插入慢工具命令或人工停顿。

## 现象（用户可观察）

- 测「识曲 12 秒一轮进行中，按 Home 切后台应继续」时，脚本顺序是：点麦克风 → 等 1.5s → **截图** → 按 Home → 截图。
- 结果按 Home 时那一轮 12 秒早跑完了：截图/录屏只证明「回合结束后在后台」，不能证明「进行中离开不停」。
- 同类坑：用 `pymobiledevice3 launch-application` 回前台，会把 App 重新拉起，进程内诊断环形缓冲被清空，事后拿不到刚发生的那一轮记录（本次 22:17 诊断只剩重启后的 `car.monitor:started` 与预取进度）。

## 取证（怎么确认为真）

- 实测耗时：`dev.py shot`（pymobiledevice3 core-device screenshot）一次从发出到落盘约 **15–20 秒**；22:15:43 保存第一张截图后，仅「按 Home + sleep 2 + 再截一张」就已是 22:16:03。12 秒识曲窗口远小于一次截图往返。
- 本轮错误顺序（r63）：tap 麦克风（22:15:4x）→ shot（22:15:43，`r63-t109-listening.png`）→ key home → shot（22:16:03，`r63-t109-bg-2s.png`）。诊断 `r63-diag-t109-1.txt` 从 22:17:18 `car.monitor:started` 开始，说明这次回前台是 `launch` 重启的新进程，之前的 `recognize.start` / `recognize.capture` / 结果条目全部丢失。
- 对比正确做法（上一轮 r61 也有同类问题）：动作之间插入任何慢命令（截图、剪贴板、导出、启动）都会让「动作发生时刻」不可控。

## 根因（为什么）

- 真机通道每一步都是跨进程往返（core-device、剪贴板、截图、导出），固定延迟数秒到十几秒；而产品窗口（识曲 12/15/20s、转场、弹层）通常只有几秒。按「调完一个工具再调下一个」的自然节奏 = 把关键动作推迟到窗口之后。
- App 诊断是进程内 200 条环形缓冲：重启即清空。`launch-application` 会重启进程，所以「测完再 launch 回前台看诊断」必然丢现场。
- 截图本身不带动作时刻，只有保存时刻；只凭截图顺序无法证明开始→切后台的时间关系。

## 无效/错误尝试（避免重走）

- 「先点开始，截个图确认在听，再按 Home」→ 截图耗 15–20s，窗口已关，证据无效。
- 「测完用 `dev.py launch` 回前台看诊断」→ 进程重启，环形缓冲清空，现场丢失。
- 「看截图里灵动岛有麦克风图标就算后台继续」→ 图标可能是系统录音指示残留/正在 resolving，不能代替带时间戳的日志与状态。

## 有效解法（现在怎么做）

1. **动作批处理**：把「开始 → 切后台/锁屏/点小卡按钮」写进**同一条** `pwsh`/脚本按顺序执行，每步打印 `Get-Date -Format HH:mm:ss.fff` 时间戳；开始到目标动作之间的 sleep 只留 ≤1–2 秒；**中间绝不插截图/剪贴板/导出**。
2. **窗口后再取证**：等一轮 12/15/20s + 解析时间过去后再截图/录屏；想证明「后台持续」用 `phone_tool.py record <秒> <out>` 录屏或锁屏截图，配合诊断时间线（`recognize.start` → `recognize.capture`（在 Home 之后的时间戳）→ `recognize.fail:...` / 结果 / `recognize.activity:request`）。
3. **回前台不要 launch**：从主屏幕点 App 图标切回（本机第二页 `JZ 音乐` 约 x=0.17, y=0.50），保留进程内诊断；随后在「设置 → 导出诊断」生成 `Documents/诊断/diagnostics-*.json`，用 HouseArrest（`.tmp-m825/pull_tmp.py`）拉出，比剪贴板可靠且不会被旧剪贴板内容干扰。
4. **必须先重启时**：先导出诊断文件再重启；重启后的诊断只能证明重启后发生的事。
5. **证据自检**：时序类结论必须写出「动作时间戳 vs 轮次起止时间戳」的对照；没有这个对照的截图不算证据。
6. **通用化**：凡是带时限的产品状态（定时器、倒计时、转场、toast、实时活动、请求超时、自动续播等），操作/验证都先问「有效期多长」，再决定批处理脚本；不要把「中间看一眼」当默认步骤。

## 防再犯（闸 / 结构约束）

- 本轮起所有真机时序类验证（识曲 12/15/20s、后台/锁屏/灵动岛、转场、toast、实时活动）按本卡第 1–5 条执行；plan/HANDOFF 写「真机时序证据必须附动作时间戳与诊断日志行对照」。
- 工具调用纪律：一条命令里完成「触发 + 切状态」；`shot`/`clipboard-get`/`launch` 不得出现在触发与目标动作之间。
- 诊断采集优先走「导出诊断文件 → HouseArrest 拉取」，不依赖剪贴板；需要保留现场时禁止 `launch-application`。
- 每次时序类真机证据包附：命令回显时间戳、诊断日志摘录（含 Home 时间）、截图/录屏文件；缺任一项视为未验。

## 慢 runner 的 UI 测试（2027-01-01 追加，CI ui-targeted 52993537166 五红复盘）

- 现象：ui-targeted 52993537166（29 tests / 5 failures）在 CI **慢 runner** 上失败，功能本身 r47 手动录屏已验通过。五条分三类：
  1. **识曲轮次窗口太短**（RecognizeUITests 2 条）：`JZ_RECOGNIZE_TICK_MS` 800/1000 → 一轮 9.6/12s，慢 runner 上 XCUITest 每次查询 1–2s，「继续识别→聆听→点取消」之间窗口已结束，取消点落在本轮结束后又开新一轮（实际停在「听出来了 / 正在聆听…」）→ tick 改 2000（一轮 24s），等待终态同步放宽。
  2. **完整流程等待窗口太短**（PlayerUITests 分享 1 条）：取流→下载→内嵌→系统分享→完成回调链 >12s，失败时实际停在「正在打开系统分享…」→ 等最终态「已分享」放宽到 30s（最终态必须仍是已分享，不是接受中间态）。
  3. **依赖 AX 命中/动画时序的断言不可靠**（SystemSurface 1 条 + PlayerUITests 歌词 1 条）：隐藏 Tab 的搜索入口 `isHittable` 在慢 runner 上滞后 → 改断言用户可观察的底栏选中态（`tab.recognize` 的 `.isSelected`；JZTabBar 已加 trait）；seek 后的滚动动画期间 `swipeUp()` 被吞 → 先 settle，没出现「回到当前」再滑一次（仍必须真出现）。
- 纪律：UI 等待一律等**用户可观察的最终态**，窗口按慢 runner 留足余量；不为过测去接受中间态/不加无意义 sleep；轮次时长只由测试环境变量控制；同一流程的多个用例共用同一窗口口径（参考 KB-0019 真机与模拟器分工）。

## 慢 runner 追加（2027-01-02，ui-targeted 53171590617：21 tests / 2 failures）

- 现象：`PlayerUITests.testShareCardPreviewGeneratesAndSends`、`PlayerUITests.testShareSongDownloadedUsesExistingDirectly` 卡在 `openSharePanel()` 的 `sheet.share` 10s 等待（「分享面板没打开」）；同一 run 里其它 4 条分享/更多菜单用例都通过（`testMoreMenuOnlyShareAndSharePanelHasBothModes`、`testShareSongFreshAutoResolvesAndSends`、`testShareSongLowQualityAutoDowngradesWithoutPrompt`、`SystemSurfaceUITests.testMoreMenuShareOpensShareSheet`），且同 run 慢到 `testEveryPanelOpens` 285s、`after` 单条 1–2 分钟 → 归类 **慢 runner 时序**，不是产品功能回归（T120/T122 未改更多菜单/分享链路）。
- 有效解法（测试口径，不改产品）：`openMoreMenu` 等小菜单出现 8→15s；`openSharePanel` 分享项 5→10s、`sheet.share` 10→20s，等不到就重新打开菜单再点一次（最多两次），最终态仍必须是 `sheet.share` 真出现；沿用 `openPlayer()` 的二次点击口径。
- 防再犯：任何新的「菜单点击 → 弹层出现」UI helper 一律用 15s/10s/20s 窗口 + 最多一次重试；等待断言只等最终态，不改成 `sleep`/不降级断言。

## 检索提示（下次遇到什么先看这张）

- 「真机测试时序 / 12 秒 / 按 Home 切后台 / 截图太慢 / 测完诊断没了 / launch 重启清空 / 灵动岛证据怎么取 / UI targeted 慢 runner / JZ_RECOGNIZE_TICK_MS 窗口 / 隐藏 Tab isHittable」→ 先看这张。
- 相关：KB-0006（真机动画逐帧取证）、KB-0019（真机与模拟器分工/证据诚实口径）。
