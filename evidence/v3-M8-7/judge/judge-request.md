# v3-M8-7 独立裁判请求（2026-12-23）

## 0 身份与独立性

你是本轮（M8-7）的**独立裁判**，不参与本轮实现。只读审查证据、代码与 CI，找 MUST_FIX；不要修改任何源码/测试/数据，不要操作手机（真机已交还老板）。允许运行本机只读命令/测试（例如 WSL `bash tools/dev/verify.sh --logic-only`）。请把最终结论写入 `evidence/v3-M8-7/judge/judge-m8-7.md`，并在回复里给出同一结论的摘要。

## 1 本轮目标与交付口径

- 老板 2026-12-23 00:00 左右 11 条真机反馈（iPhone 15 / iOS 27.2.1 / v2.5.3 build 5）：
  1. 下载→导入→选择文件→Files 全选 887 首：转圈后没下文；
  2. 点击反馈全局统一为「我的收藏」歌曲行那种整行亮带；
  3. 搜索联想从屏幕上方展开，要从搜索框向下展开；
  4. 切歌加载未缓存歌曲时进度条下方有小菊花，要去掉；
  5. 酷我/网易/Bilibili 三榜歌曲行之间不要横线；
  6. 下载页 UI 对齐重构前最后一版（大标题可折叠 + 页头随列表滚走 + 旧版排布）；
  7. 歌单广场来源/排序按钮太丑，重排 + 左右滑动切换；
  8. 播放中拖进度条后歌词/进度条/歌曲对不上（严重）；
  9. 歌词：点歌词外空白回封面；滚动到非当前行有强调+时间，再点这一行才 seek（防误触）；
  10. 切歌时没有立刻暂停旧歌；
  11. Bilibili 全部页「往期」文字按钮与期数 pill 重复，去掉「往期」。
- 老板要求：**最终全部通过实机测试才交付出包**；交付口径：判据全过 + 真机逐条通过 + 独立裁判 PASS（项目规则 `jz-ipa-bugfix`/`jz-dev-workflow`）。允许的路径与不动的边界见需求单 `docs/requirements/2026-12-23-播放歌词与界面反馈修复.md`（旧版 `ios/` 冻结只读；不改搜索/取流/身份/封面口径；不新增模块；无临时 workaround）。

## 2 待审对象

- 代码：分支 `v3/m5-library`；主体 `ebf8898a`（r117 主体）+ `cd641e66`（独立审查修复）+ `be7fa76`（编译修复：LyricLineRow 的 textStyle `.caption1`；fast-ipa 触发路径）+ `7077766`（真机复核：恢复 `asCopy:true`，App 内 887 首走 App 内列表全选；文案/G33 R4/需求/清单）+ `a830952`（DownloadsScreen 离页弃搜索焦点）+ `2ee549b`（证据/文档/CI macos-15-intel）+ `b4a6595`（测试竞态修正：heartbeat next 用例等 ready→play effect；产品代码不变）。
- 最终产品代码等价于 `a830952`；真机走查包：r5 `be7fa76` 与 r7 `a830952`（版本 v2.5.4 build 6）。
- 需求/判据：`docs/requirements/2026-12-23-播放歌词与界面反馈修复.md`（含 §1.1 审查补约束、§1.2 真机复核修正）、`docs/dev/v3-M8-7-plan.md`、`docs/dev/v3-M8-7-device-checklist.md`、`docs/requirements/FR-TRACE.md`（M8-7 节）。
- 证据：`evidence/v3-M8-7/README.md`、`evidence/v3-M8-7/device/README.md`（逐条索引）、`evidence/v3-M8-7/device/**`（截图/录屏/日志/计数 JSON）、`evidence/v3-M8-7/ipa-fast/`（真机包与 audit）。
- 本机实测（2026-12-23 05:42 WSL）：gates 29 道 + 29 考全 PASS；`swift test` **1688 / 0 failures**（基线 1688）；适配器 14/0。
- CI：主工作流（`.github/workflows/ios-v3.yml`）2026-12-23 改为 `macos-15-intel`（arm64 标准池连续排队被取消，`timeout-minutes` 逻辑 60 / 模拟器 240 / IPA 60）；run #124（head `b4a6595`）在请求写作时进行中；`fast IPA` run #8（同 head，设备走查用，artifact 只留 Actions）也在进行中。**最终四绿结果与最终 IPA 以主工作流为准**（若裁判写作时未完成，请按「条件 PASS + 待 CI 闭合」处理，不要猜）。

## 3 真机证据与已知未验（重点核对「是否诚实、是否把未验写成已验」）

- 真机：iPhone 15 / iOS 27.2.1；04:39 装 r5（be7fa76），05:24 装 r7（a830952，保留用户数据）；两包差异只有 `DocumentPickerLive`（asCopy）、`LocalImportCopy` 文案、`DownloadsScreen.onDisappear`。
- 已验（细节/文件名见 `evidence/v3-M8-7/device/README.md`）：
  1. App 内 688 首全选→认领所选：`import.done imported=481 dup=207 fail=0 cancelled=false missed=0 overflow=0`；进度 95/688 截屏；Downloads 199→680；选择器 r7 选 1 首 `picked 1 → acquire.ok → import.done imported=0 dup=1`（r5 asCopy:false 选 1/3/887 首无 didPick）。
  2. 收藏行 120/240ms 亮带；B 站期数行同壳亮带（r5）。
  3. 输入 `qing`/`wa` 联想面板贴搜索框下沿；过渡帧 `t3_suggest_frame_top.png`。
  4. 未缓存「WA」解析/加载中：中央菊花 + 文字，进度条下无迷你 ProgressView（`t4_resolve/t4_after_750ms.png`、`t4_after_2250ms.png`）。
  5. 酷我/网易/Bili 三榜无横线（`t5_charts/`）。
  6. 下载大标题折叠、页头滚走、搜索抽屉折叠页头（`t6_downloads/`、`t6_search/`；r7 680 首截屏）。
  7. 文字分段 tab + 排序胶囊；切换源的方向滑动（`t7_square/t7_transition_*.png`、`t7_back_kuwo.mp4`）。
  8. 拖进度条 2:28 → 歌词跳到目标、高亮 2:30/2:32 续播（`t8_seek/t8b_seek_*.png`、`t8_seek_sync2.mp4`）。
  9. 空白点回封面；滚动高亮+时间；第一次点选（1:15 不变）、第二次点跳 1:17（`t9_lyrics/t9d_*.png`、`t9_two_step_tap2.mp4`）。
  10. 系统录屏+麦克风音频：旧歌 52.90s 停，52.95–53.55s 静音（0.0044–0.0048），53.60s 新歌起（`t10_switch/audio_analysis.txt`、`t10_switch_audio_clip.mp4`）。
  11. Bili 全页无「往期」；期数 pill 打开往期期数 sheet（`t11_bili/`）。
- **已知未验/限制**：
  - 系统 Files 选择器 887 全选仍不可用（asCopy:false 无回调；asCopy:true 大复制后系统不收起/不回调；产品口径改为 App 内列表全选）。
  - I3/I5–I9 的证据取自 r5（be7fa76），r7 产品代码仅改了选择器/文案/离页焦点（§2 说明）；I1/I2（收藏行）/I4/I10/I11 及 I6 文案在 r7 上复验或补拍。
  - 额外修的「下载页离页弃搜索焦点」在 r7 未完整复测（不属 11 条）。
  - 未逐项重跑 M8-6 全量回归矩阵；本轮共享组件改动为行壳/按钮风格/下载页头/搜索联想/播放内核（有 G33 + UI 用例变更，但 UI 用例需 CI simulator 证明）。
  - 测试数据保留（导入 481 首入库；Photos 留本次录屏）；控制中心临时加的录屏控制已移除；全能签无线传输保持开启。

## 4 请审的 MUST_FIX 维度

1. **11 条覆盖**：每条是否都有实现 + 真机证据；有没有「说了没做」或口径反了（尤其 #1：老板原话是 Files 全选 887；现改为 App 内 688 全选 + 记录系统限制，请判断这是否诚实且可交付，或构成 MUST_FIX）。
2. **结构与边界**：是否仍是一套引擎/一套行壳；`asCopy:true` 恢复与 M8-6 验证一致；无临时 workaround/第二真值源；旧 `ios/` 未动；G33 R4/R10 与新代码一致；`DocumentPickerLive` 新注释是否与证据相符。
3. **真机诚实性**：`device/README.md` 与截图/JSON/日志是否自洽；有没有把未验写成已验（r5/r7 的区分、File 选择器限制、离页焦点未复测）。
4. **本地判据**：WSL `swift test` 1688/0（包括刚修的心跳 next 竞态）；gates 29+29；测试基线 1688。
5. **CI 与交付**：主工作流 #124（`b4a6595`）gates/logic/simulator/ipa 是否四绿；最终 IPA 的 identity/audit/版本 2.5.4 build 6；若 simulator 未完成，必须写「待 CI 闭合」，不得用「应该会过」放行。macos-15-intel 切换是否只是 CI 基础设施、是否影响交付口径要说明。
6. **交付风险**：遗留限制是否足以阻止交付；最终发群包身份与口径。

## 5 输出要求

在 `evidence/v3-M8-7/judge/judge-m8-7.md` 写：
- §0 结论（PASS / 条件 PASS（列闭合项）/ FAIL + 一句理由）；
- §1 MUST_FIX（若有：编号、证据位置、为什么必须、最小闭合方式）；非 MUST_FIX 建议另列；
- §2 逐项核对表（11 条 + 未验项是否如实 + 已知限制）；
- §3 证据/数字核对（commit、版本、测试数、闸、IPA sha、导入/音频数字、r5/r7 分工）；
- §4 条件闭合记录（CI #124 四绿、最终 IPA、任何补证）；
- 结论只认证据；**未闭合项不得写 PASS**。若 CI #124 未完成，请明确「待 CI 闭合」，先给条件 PASS（如其余无 MUST_FIX）。

## 6 独立性声明

裁判不得修改源码或测试；如发现需改码的 MUST_FIX，写清最小改法，由 lead 处理并重新取证。裁判可读任意仓库文件、运行本机只读验证命令、检查 CI 日志/artifact（只读）。
