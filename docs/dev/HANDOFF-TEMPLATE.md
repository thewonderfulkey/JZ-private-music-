# HANDOFF-TEMPLATE（上下文交接单模板，M8-10 T15）

> 规则见 `~/.dsh/skills/private-music-dev-loop/SKILL.md` §13.1。上下文 >80% 或出现折叠提示时，先停新活、暂停 goal，再按本模板覆盖写 `docs/dev/HANDOFF.md`，然后 `ceo_new_session(project:"Private_music", ...)`。
> 核心：**任务台账逐项抄全，未完成项不能消失**；新会话只看 HANDOFF 就能开工。

```markdown
# HANDOFF · <轮次/版本>（<日期>，HEAD <sha>）

## 0 一句话状态
本轮目标：…；完成度：T?–T? 完成 / T?–T? 未完成；候选/证据状态：…

## 1 本轮目标与非目标
- 要做什么：…
- 明确不做：…

## 2 任务台账（逐项，不得省略；状态只用：未开始/进行中/已实现待验/已验待证据/完成）
- [状态] T1 <名称> — 改动：<文件>；验证：<命令/CI>；证据：<路径>；阻塞/风险：…
- [状态] T2 …

## 3 未完成 / 阻塞 / 半成品（新会话先做）
1. Tn：卡在哪、试过什么、下一步第一动作；半成品文件/commit；复跑命令。
2. …

## 4 当前分支 / worktree / 版本
- 分支 & HEAD：…；未提交文件：…；是否已 push：…
- 版本/构建：…；最终包/候选：…（路径 + sha256 + 版本号）
- 手机与真机状态：USB/在线/装包版本/未完成真机项；手机不在线写“离线，真机项未验”。

## 5 已验证据 / 判据
- 本地：gates（33/33，含 G37 知识库本体）/ core tests（N/0）/ adapter tests（N/0）
- CI：verify-fast / ui-targeted / ipa 的 run/commit/结果（只写实际绿）
- 真机：证据路径 + 关键断言
- 独立裁判：PASS/条件/未做

## 5b 本轮 KB（知识库本体，必填；规则见 `AGENTS.md` §0-C 与 `docs/knowledge/README.md` §0f）
- 开工前已查：`python tools/dev/kb.py search <本轮关键词>` → 命中的路径卡（KB-XXXX）与影响。
- 每轮固定判定门（二选一，必须原样写结论）：`KB 本轮：已更新 KB-XXXX（原因）` 或 `KB 本轮：未更新（原因；引用 §0c 第 N 条 / 复用 KB-XXXX 已覆盖，并明说未更新）`；不允许沉默跳过（触发/免更新清单见 README §0b–§0c，执行 Agent 有判断权，老板可推翻并触发规则迭代）。
- 更新明细：KB-XXXX <一句话>（卡片：`docs/knowledge/paths/...`）；若未更新，说明满足哪条免更新理由 / 复用哪张卡。
- 校验：`python tools/dev/kb.py check` 通过（G37 闸）；`index.json` 已登记。
- 旧卡被推翻：旧卡 id → 新卡 id / superseded 说明（不删历史）；老板推翻“未更新”时，按 README §0f 补卡并更新 KB-0007 规则迭代记录。

## 6 允许改 / 未动文件 / 风险
- 允许改：…；未动：…
- 必须处理的风险（只列必须处理且已入 handoff_tasks 编号的；每条给建议）：…；已知/接受的未验项写 plan/CHANGELOG/证据，不在这里堆。

## 7 新会话第一件事（≤3 条，可直接执行）
1. 读 `docs/dev/v3-M*-plan.md` 任务台账与本文 §3；`python tools/dev/kb.py search <本轮关键词>` 查知识库（AGENTS.md §0-C）；确认旧会话 goal 已 paused。
2. 先做：<最靠前未完成项>（命令/文件/验收）。
3. 完成后更新台账/证据/知识库（新根因必写路径卡，KB 本轮未更新要写原因）；上下文再 >80% 时按 §13 再次交接。

## 8 旧会话 goal 状态
- goal：<id / 无>；状态：paused（已确认 activation=disarmed）；旧会话已停，不自动续跑。
```
