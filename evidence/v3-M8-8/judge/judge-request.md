# v3-M8-8 独立裁判请求（2026-12-24）

## 0 身份与独立性

你是本轮（M8-8）的**独立裁判**，没有参与实现。只读审查证据、代码与 CI，找出 MUST_FIX；不要修改任何源码/测试/数据，不要操作手机。允许运行本机只读命令（如 `python tools/gates/run_all.py`、`bash tools/dev/verify.sh --core-only`、读取 CI 日志/证据）。请把结论写入 `evidence/v3-M8-8/judge/judge-m8-8.md`，并在回复中给同一结论摘要。

## 1 本轮目标与老板拍板

来源：IPA 交付群 12-24 07:07 录屏 + 5 条反馈；12-24 老板经管家转发拍板 4 条口径：
1. 歌词/seek：保留手动浏览；拖进度、锁屏 seek、连续拖动强制回当前；消除双 seek 版本号；音频确认落点后再定最终显示；拖动中歌词预览；手动滑动后仍按「回到当前 / 4 秒」回位。
2. 行统一范围：下载页 + 识曲「其他版本」换 `SongRow`（52/80/整屏亮带）；首页三榜、队列保持紧凑行，只统一点击反馈。
3. 下载行信息：完成行纯 SongRow；音质/体积/状态进长按菜单与朗读；进行中/失败/文件丢失保留 footer。
4. 歌词动效：只复刻网易滚动动效（spring、当前行放大、邻行渐隐）；保留 JZ 调参（慢一点/归零/快一点/字号）和两步点选 seek。
5. 歌单广场首次切源闪烁：三 lane 预载，请求态/已呈现态分离，已落定才提交一次方向滑动；排序同理。

需求/边界：`docs/requirements/2026-12-24-歌词同步与歌曲行统一修复.md`；计划：`docs/dev/v3-M8-8-plan.md`；验收矩阵：`docs/ios/SIMULATOR-VERIFY-MATRIX.md` I25–I29；重复错误清单：`docs/ios/REPEAT-OFFENSES.md` 61–64 + G34 表。

## 2 待审代码与版本

- 分支 `v3/m5-library`；代码 HEAD `d69986b3ece53385837171798418e0a7444439e1`（主体 `88e97568` + 手势竞态收尾 `d69986b3`）。
- 基线 `013bac3`（v2.5.4 build 6）；本轮 v2.5.5 build 7（`ios-v3/App/Version.xcconfig` 单一源）。
- 改动范围：JZCore 播放/reducer、JZDomain 端口/引擎、JZAudio seek、JZMusicUI Player/Download/Recognize/Library(SongRow)/Discover(PlaylistSquare)/Shell、UI 用例、G33/G34 闸、文档/证据。

## 3 机器证据（以文件为准）

- 证据目录：`evidence/v3-M8-8/`；总览 `README.md`；CI metadata `ci/summary.json`、`ci/*-run.json`、`ci/*-jobs.json`；日志 `ci/logs/**`。
- 最终 IPA：`ipa/out/JZ-Music-v2.5.5-d69986b-r4-ios-unsigned.ipa`（6,661,253 B，sha256 `d4c7ab79d624bf1b8f89c8455cf1d7f7f670df1b8b10d344357e84172bcaaa44`）。
- 本地：全量闸 30 + 30 全绿（122.1s）；Core 1690/0（基线 1690）；适配器 14/0 + 自检。
- CI（head d69986b3）：
  - verify-fast run #9：gates / logic / adapters 三 job success；
  - ui-targeted run #4（push 只命中后一笔改动的 6 条 Player/Heartbeat/Tuning）success；
  - ui-targeted run #5（dispatch 8 个受影响类：Discover/Downloads/Favorites/Recognize/Player/Heartbeat/Tuning/SearchFocus，30 条）：**success，30/30，1301.7s**（其中 3 条为本轮新增：首次切源/首次切排序/拖进度复位）；
  - ipa run #4 success；包审计 16/16；主二进制 `bd527222e518cd78` 与 v2.5.4 `2d6cc12d5683038b` 及 releases 历史包均不同。
- 闸：G34（新增；含红/绿考试）+ G33 R4/R5/R9 同步；`python tools/gates/run_all.py` 应 30+30 全绿。

## 4 已知未验 / 限制（重点核对诚实性）

- 本机未连接 iPhone（`pymobiledevice3 usbmux list` 为空）；**无真机**。音频真实 seek 落点只在 FakeAudio/单测层验证；真实设备听感/网络流大文件未验。
- 没有逐帧人工观感/录屏；歌词动效、下载行视觉、广场转场由代码 + 行为/UI 测试证明。UI 测试无截图 artifact（ui-full 未跑）。
- 本轮未重跑全量 45 条 UI；只跑受影响 30 条 + 后一笔 6 条；未受影响的 15 条按依赖未变复用。run #5 结果已补进 `ci/summary.json` 与 `README.md`。
- 音频 seek 仍保留 0.4s 容差（现在 UI 用音频真实落点，不再“UI 目标=音频位置”的假一致）；若要求逐帧精确需另评估。
- 手动浏览 4 秒自动回位仍保留（合规）；录屏后半段脱离是再次手动滑动，不是 seek 复位失败。

## 5 MUST_FIX 审查维度

1. **5 条覆盖**：每条是否都有实现 + 对应测试/闸；有没有把「推荐口径」做成别的东西（如下载页完成行是否真的纯 SongRow；识曲版本行是否 80/整屏亮带；广场是否 loading 不再成为转场目标）。
2. **结构**：seek 是否单一真源；音频落点是否真回传；旧 tick 是否不再结算；ProgressPane/歌词是否共享 `displayPosition`；歌词手动浏览/seek 竞态是否闭合；下载行是否只做薄包装；广场是否三 lane 预载 + 请求/呈现分离；有无第二套实现/临时特判/定时器补丁。
3. **边界**：旧 `ios/` 未动；搜索/取流/身份/封面/队列口径未改；首页三榜/队列紧凑视觉保留；无新模块/设置项/数据迁移。
4. **闸与考试**：G34 是否真拦（不是只查注释/字符串）；G33 R4/R5/R9 是否与新规范一致；测试数基线 1690；有没有为了绿而放宽规则。
5. **证据诚实性**：CI 结论/日志/包 sha/审计/二进制身份/是否真发群；未验项是否如实；没有“应该会过”。
6. **交付风险**：无真机/无视觉逐帧/15 条未重跑是否足以阻止交付；若不足以阻止，给出可接受的剩余风险。

## 6 输出

写入 `evidence/v3-M8-8/judge/judge-m8-8.md`：
- §0 结论（PASS / 条件 PASS（列闭合项）/ FAIL + 一句理由）；
- §1 MUST_FIX（编号、证据位置、为什么必须、最小闭合方式）；非 MUST_FIX 建议另列；
- §2 逐条核对表（5 条 + 4 条拍板 + 未验诚实性）；
- §3 数字核对（commit/版本/测试数/闸/CI run/IPA sha/二进制身份）；
- §4 剩余风险与结论。

**run #5 已 success；仍未闭合/未验项不得写成已闭合。**
