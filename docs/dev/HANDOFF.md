# HANDOFF · 接口失效容灾调研（2026-12-31；T100 已完成；T101 调研完成，T102 待老板拍板）

## 0 一句话状态

- **T100 已交付**：知识库索引 summary/changes + 渐进式披露，提交 `f93e2ab1` 已 push `origin/main` 与 `origin/fix/m811`（台账 107 项全 done）。
- **本轮新任务（老板 2026-12-31）**：接口/取流端口都是逆向或公开接口、随时可能失效，研究“如何保稳定、接口失效时改什么能立刻接着用”。
- **调研已完成**：报告 `docs/dev/2026-12-31-接口失效容灾调研.md`；**T101 done**；**T102 pending**（等老板在方案 A/B/C 中拍板）。**本轮未改产品代码、未出包**。

## 1 本轮目标与非目标

- 实现：现状盘点（各能力来源数、端点/密钥硬编码证据、缺失机制）→ 可行方法对比 → 推荐路线与失效处置表 → 待拍板选项。
- 明确不做：不改产品代码、不出包、不改 r44/Release；不修改接口源本身；不绕过鉴权/付费/风控。

## 2 任务台账

- [done] **T100** 知识库图书馆索引（summary/changes、kb.py 渐进式披露、校验与考试同步）— 完成并提交 `f93e2ab1`（push main/fix/m811）；验证：kb.py check 55 通过、G37 gate+exam 通过、manifest 129 文件 0 mismatch。
- [done] **T101** 调研：接口突然失效时的稳定性与“立刻可替换”机制（现状盘点 + 可行方法对比 + 推荐）— 报告 `docs/dev/2026-12-31-接口失效容灾调研.md`（2026-12-31），含现状证据、M0–M7 方法对比、推荐 P0/P1、失效处置表。
- [pending] **T102** 接口容灾方案落地：按老板拍板（A 远程源配置+健康冷却+备用源补齐 / B 再加自有网关 / C 只补备用源）走需求门→设计→计划→实现。

## 3 未完成 / 阻塞 / 半成品

1. **T102 等老板拍板**：三条路线与配置托管位置见调研报告 §6。拍板后第一件事：按 `private-music-dev-loop` 先过 `requirement-gate`（问题陈述/增量价值/约束 + 最小解预检），再写 `docs/requirements/` 需求文档，之后才是设计/计划/代码。
2. 调研报告里指出的现状缺口（供拍板后落地）：
   - 所有端点/密钥/参数硬编码在 Swift（`StreamEndpoints.swift` 等），改地址或换腿必须重新发版；
   - v3 没有旧线的 `BackendHealth` 冷却（旧线 `ios/JZMusicHelper/Services/PlaybackRules.swift:398`，架构 §9.4 计划继承但未落）。
3. 无其它半成品。

## 4 当前分支 / worktree / 版本

- 分支 `fix/m811`；T101 报告与 HANDOFF 以 docs 提交落在 `f93e2ab1` 之后（见 `git log` 最新提交），并 push `origin/main` 与 `origin/fix/m811`。
- 产品版本未变：r44 = 2.5.24 (31)，产品 `7201877f`；未改 `ios-v3/**`；未重新出包。
- 工作区仍有大量历史未跟踪目录/证据，**勿 `git add -A`**。
- 手机：本轮未操作，设备状态沿用上一轮（iPhone 15 / iOS 27.2.1 / r44）。

## 5 已验证据 / 判据

- 调研报告：`docs/dev/2026-12-31-接口失效容灾调研.md`。
- 现状证据（代码引用）：`StreamEndpoints.swift`（12 腿 URL+key 硬编码）、`StreamAdapterRegistry.swift:12-25`、`SearchEndpoints.swift`、`LyricsEndpoints.swift`、`StreamEngine.swift:76-197`（本地/缓存 → 本平台并行 → 跨平台补源）、`SleepSourceAdapter.swift:11`（助眠唯一 baseURL）、`AppContainer+Genre.swift:57`（唯一 plist key）、旧线 `ios/JZMusicHelper/Services/PlaybackRules.swift:398`（BackendHealth）与架构 §9.4（`iOS重写-架构设计.md:1375-1380`）。
- 社区源实测：`docs/api/GitHub音乐源连通性测试报告.md`（100 条记录，完整可用 1 条/1.0%）。
- 本轮为文档调研，未运行产品构建/CI/真机；`kb.py check` 55 张通过（文档改动不影响 KB）。
- 重建 `evidence/v3-M8-24/manifest.json` 使 HANDOFF 哈希一致（129 文件，0 mismatch）。

## 5b 本轮 KB

- **KB 本轮：未更新**——本轮是纯调研（未改变行为/口径/验证方法，未产生可复用根因或修法）；调研结论落 `docs/dev/2026-12-31-接口失效容灾调研.md`；方案拍板并落地后，把选定口径与结构约束写成知识卡（新增或更新 KB-0008/KB-0032/KB-0037 相关条目）。

## 6 允许改 / 未动文件

- 允许改（本轮）：`docs/dev/2026-12-31-接口失效容灾调研.md`、`docs/dev/HANDOFF.md`、`evidence/v3-M8-24/manifest.json`（重建哈希）。未动：`ios-v3/**` 产品代码、r44 IPA、Release、手机/真机。
- 必须处理的风险：无（调研阶段；缺口已进 T102 待拍板）。

## 7 新会话第一件事

1. 读 `docs/dev/2026-12-31-接口失效容灾调研.md` §0/§6 与 `handoff_tasks list`（确认 T102 待拍板）。
2. 等老板在 A/B/C 中选定路线及配置托管位置；拍板后先过 `requirement-gate`，再写需求文档/设计/计划。

## 8 旧会话 goal 状态

- 本会话无 goal；无并行活跃会话。
