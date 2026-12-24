# v3-M8-9 独立裁判请求（2026-12-25）

## 0 身份与独立性

你是本轮（M8-9）**独立裁判**，没有参与实现。你的任务是对抗性核对：只认可复核证据和代码事实，不把 lead 的 README/manifest 自述当结论。

- 只读；**不要修改源码、测试、数据或任何证据文件**。唯一允许写入的是：
  - `evidence/v3-M8-9/judge/judge-m8-9.md`（你的报告）
  - `evidence/v3-M8-9/judge/verdict.json`（机器可读结论）
- **不要操作手机**（真机已在本轮最终状态，设备只可读结论，不再动）。
- 可读任意仓库文件、证据、截图、日志、CI run/job/artifact，运行只读命令；要求独立复核，不受 lead 的推理影响。
- 只审当前 `992882c0` 最终包/M8-9 这一轮；历史轮次证据按 manifest 的复用说明核对，不要把历史失败重新算到最终包，也不要忽略它们。

## 1 待审对象

- 分支 `v3/m5-library`；基线 `c8d43074`；最终产品提交 `992882c0`（`fix(ios): 本地导入歌词接入 LyricsEngine + G35 闸（M8-9 V2/V9）`）；版本 `2.5.6 (8)`。
- 最终包：`evidence/v3-M8-9/ipa/JZ-Music-v2.5.6-992882c-r5-ios-unsigned.ipa`，6,631,248 B，SHA-256 `727B2DA22CCB510AD2A64D312A073B962C39EBE87375CD76D1B99693147D219A`，audit 16/16；来自 `ios-v3-ipa` run #5（51638047802）attempt 2 success；主二进制 `ded792d7…` 与 r14 `1fc2272d…` 不同。
- 需求：`docs/requirements/2026-12-24-下载导入与歌词交互修复.md`（V1–V9 + 本地歌词缺口）。
- 计划：`docs/dev/v3-M8-9-plan.md`；追溯：`docs/requirements/FR-TRACE.md` M8-9 节。
- 证据总入口：`evidence/v3-M8-9/README.md`、`evidence/v3-M8-9/manifest.json`；CI 原始 JSON/日志在 `evidence/v3-M8-9/ci/`；真机证据在 `evidence/v3-M8-9/device/final/`；重型导入复用 r14 证据在 `evidence/v3-M8-9/device/import/`。
- CI 目标（均 head `992882c0`）：
  - `ios-v3-verify-fast` run #15 / `51636541171` attempt 1 success（gates / logic 1706/0 / adapters 14/0）。
  - `ios-v3-ui-targeted` run #12 / `51638979085` attempt 2 **success**（plan 选 ALL 49；`Executed 49 tests, with 0 failures`、`TEST SUCCEEDED`；见 `ci/ui-targeted-final-result.json` 与 `ci/ui-targeted-final.log`）。
  - `ios-v3-ipa` run #5 / `51638047802` attempt 2 success。
  - 排队取消的 attempt（UI #11、UI #12 attempt 1、IPA #5 attempt 1）只作 runner 容量记录，不算测试失败。

## 2 本轮目标与验收

- 完成 r14 已经真机验证的 C 方案成果后的收尾：**修本地导入歌词在播放页不显示**，然后在新最终包上逐条补齐 V1–V9 真机证据、CI、证据包和独立裁判；最终只允许一个最终包。
- 真机硬约束：不重传/不删除 `Documents/Download_backup` 的 690 个文件；不换证书；不导入旧 675 条；不并发抢手机；测试记录/夹具/ImportM89 最终清空。
- 最终状态要求：记录 680、Music 680、Cover 680、Lyrics 662；Download_backup 690 / 27,376,735,176 B 不变；Inbox/ImportStaging 不存在；Reduce Motion 已恢复关闭。
- 最终包必须包含本地歌词代码（不是 r14），必须来自完整 workflow，audit 通过且二进制与 r14 不同。

## 3 lead 自述的已验/未验（请独立核对，不要照抄）

**已验（请抽样/核对）**：
- 本地歌词：`LocalLyricsAdapter` + `SidecarLocalLyricsProvider` + 同一个 `LyricsEngine`；G35、LocalLyricsTests 5、Core 1706/0、适配器 14/0；最终包 Maria 显示 60 行·本地、你还要我怎样 38 行·本地，旧 r13/r14 截图显示暂无歌词。
- V3 无未解决入口（最终包截图）；V5 左滑编辑在删除左 / 编辑页；V6 保存触发 auto-match，锁定专辑保留（记录 JSON）；V7 77 首筛选全选、切筛选选择剪为 0、实际删测试记录清理旁车（计数 682/682/681/663 → 681/681/680/662）；V8 最终包按住歌手卡的前/中/后截图 + 录屏；V9 空白单击不退/双击退、Reduce Motion 开/关截图和本地歌词页。
- 最终安装/状态：全能签 Installation succeed，2.5.6 (8)；装前/最终状态、backup 690/27,376,735,176 B。
- CI：verify-fast #15 success，IPA #5 attempt 2 success，audit 16/16，UI #12 attempt 2 最终结果见证据。

**已知风险/未验（请判断是否构成 MUST_FIX 或可接受）**：
- V6：保存后 auto-match 选中 Kuwo “Complete version originally performed by Adele”（翻唱版，标题被改写，时长 4:47 vs 4:45），但手填专辑 `locked=["album"]` 保留；匹配触发/锁定口径过，候选质量存疑。§0-B 查重发现旧线 v2.4.204/209 已有“冒充原唱的翻唱/版本版一律拒”规则，v3 MetadataMatchingLive 复用 IdentityEngine 但版本词表未识别该英文翻唱标题，归类为同类变体/旧能力未迁移；本轮未改匹配词表（会改搜索/取流身份门），请裁判判断是否为本轮交付 MUST_FIX。
- V4：结构闸只允许 trailing，左滑用例通过；最终包两种合成右滑都未出现删除，但被行按钮识别为点击打开播放器；真实手指右滑未单验。
- 最终包没有重跑 690 首全量（相对 r14 只改本地歌词，导入/删除链路未改，复用 r14 证据）；最终包重验了系统多选入口（ImportM89 六项，1 导入 5 重复）。
- V9 Reduce Motion 有开关与歌词页截图、代码分支，但未逐帧量测动画。
- 本地歌词只解析带时间戳 LRC（现有 662/662 全是 LRC）。
- 测试夹具数据：M89 五个 3 秒夹具是不同 SHA-256/title 标签、同歌手同时长，去重走 `LocalDedupe`→`IdentityEngine.verdict` 判为 same（不是字节相同），只落 1 条；V7 的“多行全选”用 77 首真实筛选行验证（未删除），实际删除/旁车用测试记录与 r14 150 条删除证据；一次误选 6 个 JSON + 1 音频的结果见 `import-after-test.log`，测试记录已清空。

## 4 请审的 MUST_FIX 维度

1. **需求覆盖**：V1–V9 + 本地歌词缺口是否都有实现/证据；有没有把未验写成已验；最终交付是否只有一个最终包/证据包。
2. **结构与边界**：本地歌词是否接入唯一 `LyricsEngine`（无第二套 UI 歌词逻辑）；导入/删除/选择是否复用既有唯一真源；G35/G33 是否可执行；是否存在临时方案/绕过；产品树是否有超出范围的改动；最终包是否真的包含 `992882c0` 本地歌词修复。
3. **真机证据诚实性**：截图/JSON/计数/时间点是否自洽；最终 680/680/662、backup、测试夹具清空是否可核；V4/V6 风险是否如实；Reduce Motion 是否夸大。
4. **CI/判据**：verify-fast、UI targeted、最终 IPA 的 head、run/attempt、job 状态、日志数字、artifact、audit、二进制身份是否对得上；取消的 queued attempt 不能被当成测试失败或成功。
5. **交付风险**：已知风险是否足以阻止交付；如果 PASS，是否要带条件；如果 FAIL，最小闭合动作是什么。

## 5 输出要求

在 `evidence/v3-M8-9/judge/judge-m8-9.md` 写：
- §0 结论：`PASS` / `PASS_WITH_CONDITIONS` / `FAIL` + 一句理由。
- §1 MUST_FIX（若有：编号、证据位置、为何必须、最小闭合方式）；非 MUST_FIX 建议另列。
- §2 V1–V9 + 本地歌词逐项核对表（通过/风险/未验）。
- §3 数字与证据核对（commit、版本、CI run、测试数、IPA sha、audit、设备计数、backup、测试清理）。
- §4 条件/残留（如有）。
- 结论只认证据；**UI targeted 最终结果未核实、最终包 audit/身份未核实、设备最终状态未核实、或任何 MUST_FIX 未闭合时，不得给 PASS**。
- 在 `evidence/v3-M8-9/judge/verdict.json` 写：`{"verdict":"PASS|PASS_WITH_CONDITIONS|FAIL","must_fix":[...],"notes":"...","reviewer":"independent-subagent","at":"..."}`。

## 6 独立性声明

裁判不得修改源码或测试；如需要改码的 MUST_FIX，写清最小改法，由 lead 处理并重新取证。裁判可以读取任意仓库文件、运行只读验证命令、检查 CI 日志/artifact；不要操作手机。
