# HANDOFF · 接口容灾与自建取流端口调研（2026-12-31；T100/T101/T103 已完成；T102 待拍板）

## 0 一句话状态

- **T100 已交付**：知识库索引 summary/changes + 渐进式披露，提交 `f93e2ab1` 已 push `origin/main` 与 `origin/fix/m811`。
- **T101 已完成**：接口失效容灾调研（A/B/C 方案对比与边界）→ `docs/dev/2026-12-31-接口失效容灾调研.md`（`ffb67ada` + 边界补充 `be888538`）。
- **T103 已完成**：自建取流端口调研 → `docs/dev/2026-12-31-自建取流端口调研.md` + 新增 **KB-0056**；结论：取流直链由平台按权限临时签发，第三方只是代办；12 腿 9 条第三方（8 家）/3 条第一方（匿名几乎不可用）/QQ 无第一方；先酷我最可行，网易/QQ/酷狗靠登录与权限；禁止绕 VIP/DRM/风控。
- **T102 仍 pending**：等老板拍板（A/B/C 路线；以及是否做自建取流、试点平台/形态/账号边界）。**本轮未改产品代码、未出包、未向真实平台发请求**。

## 1 本轮目标与非目标

- 已做：T103 调研——现状 12 腿拆解、取流链接产生机制、逐平台可行性/难度、推荐路线与红线；落报告 + KB-0056。
- 明确不做：不改 `ios-v3/**`、不出包、不动 r44/Release；不替代老板做合规/账号策略拍板；未做任何外部平台实测。

## 2 任务台账

- [done] **T100** 知识库图书馆索引（summary/changes、kb.py 渐进式披露、校验与考试同步）— `f93e2ab1` push main/fix/m811；验证：kb.py check、G37 gate+exam 通过、manifest 129 文件 0 mismatch。
- [done] **T101** 调研：接口突然失效时的稳定性与“立刻可替换”机制 — 报告 `docs/dev/2026-12-31-接口失效容灾调研.md`。
- [done] **T103** 调研：自建取流端口（取流链接怎么制作/怎么来 + 分平台可行性）— 报告 `docs/dev/2026-12-31-自建取流端口调研.md`；新增 KB-0056；`kb.py check` 56 张通过；G37 gate+exam 通过。
- [pending] **T102** 接口失效容灾/自建取流方案落地：等老板拍板 A（远程源配置+健康冷却+备用源）/ B（+自有网关）/ C（只补备用源），以及自建取流试点（平台/形态/账号边界/是否授权受控验证）。拍板后先过 `requirement-gate` 再写需求/设计/计划。

## 3 未完成 / 阻塞 / 半成品

1. **T102 等老板拍板**：
   - 路线 A/B/C（见容灾调研报告 §6）；若选自建取流：是否先做**酷我受控验证**（1 次外部只读请求，需授权+预算）、形态选服务端（可热修）/ App 内直连（发版才修）、是否支持用户自己的登录态、是否接受“仅免费/自有账号有权限、不绕 VIP”的边界。
   - 自建取流调研报告 §6 列的拍板问题。
2. **待复核的风险事实**：酷我 `mobi.s` 匿名 320k 只有 2026-10-22《晴天》一次证据；2026-11-26 基线未复测 `mobi.s`（`antiserver` 仅 1/14）——不能当“已成立”，需受控复核。
3. 无其它半成品。

## 4 当前分支 / worktree / 版本

- 分支 `fix/m811`；本轮 docs/KB 提交落在 `be888538` 之后（见 `git log` 最新提交），push `origin/main` 与 `origin/fix/m811`。
- 产品版本未变：r44 = 2.5.24 (31)，产品 `7201877f`；未改 `ios-v3/**`；未重新出包。
- 工作区有大量历史未跟踪目录/证据，**勿 `git add -A`**。
- 手机：本轮未操作，设备状态沿用上一轮。

## 5 已验证据 / 判据

- 自建取流调研：`docs/dev/2026-12-31-自建取流端口调研.md`、`docs/knowledge/paths/KB-0056-self-hosted-stream-resolver-feasibility.md`。
- 引用证据：`docs/api/线路基线实测-2026-11-26.md`（12 腿实测：网易官方 0/11、酷狗官方 0/18、酷我官方 1/14、oiapi 0/11/9 试听、gdstudio/meting 11/11、星海酷狗 18/18 等）；`docs/api/晴天连通性测试报告.md`（QQ purl 空、网易 weapi url:null、酷我 mobi.s 320k 10,797,030 B）；`docs/api/GitHub音乐源连通性测试报告.md`（100 条社区源完整可用 1 条=1.0%）；`docs/api/V6签名算法.md`/`V7签名算法逆向与外发验证诊断.md`（聚合源也会改协议）。
- 代码证据：`StreamEndpoints.swift`（URL/key 硬编码）、`StreamAdapterRegistry.swift:12-25`（12 腿）、`QQAdapters.swift`/`NeteaseAdapters.swift`/`KuwoKugouAdapters.swift`；`docs/api/MobiMusic对照-我们缺什么与兜底建议.md` 缺口 2/3。
- 本轮验证：`python tools/dev/kb.py check` → 56 张通过；G37 gate/exam 过；`evidence/v3-M8-24/manifest.json` 重建（129 文件，0 mismatch）。
- 本轮未做产品构建/CI/真机；未向任何真实平台发请求。

## 5b 本轮 KB

- **KB 本轮：已更新 KB-0056（新增：自建取流端口可行性——平台签发/第一方与第三方/分平台难度/红线）**；index 56 张；`kb.py check` 通过。T101 阶段曾判未更新，T103 新增一张卡。

## 6 允许改 / 未动文件

- 允许改（本轮）：`docs/dev/2026-12-31-自建取流端口调研.md`、`docs/knowledge/paths/KB-0056-self-hosted-stream-resolver-feasibility.md`、`docs/knowledge/index.json`、`docs/dev/HANDOFF.md`、`evidence/v3-M8-24/scripts/build_manifest.py`、`evidence/v3-M8-24/manifest.json`。未动：`ios-v3/**` 产品代码、r44 IPA、Release、手机/真机。
- 必须处理的风险：无（调研阶段；待老板拍板 T102）。

## 7 新会话第一件事

1. 读 `docs/dev/2026-12-31-自建取流端口调研.md` §0/§6、`docs/knowledge/.../KB-0056...md` 与 `handoff_tasks list`。
2. 等老板拍板：是否做自建取流试点（酷我受控验证 / 服务端 vs App 内 / 登录态与权限边界）；先过 `requirement-gate`，再写需求/设计/计划。

## 8 旧会话 goal 状态

- 本会话无 goal；无并行活跃会话。
