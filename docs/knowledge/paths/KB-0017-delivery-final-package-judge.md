# KB-0017 · 交付口径：一个候选只出一个最终包 + 独立裁判 PASS + 产品树零差异 + CI-only 记录

- **类型**：process
- **领域**：交付 / 独立裁判 / CI / 证据
- **关键词**：交付, 最终包, 中间包, 独立裁判, PASS, MUST_FIX, 产品树零差异, product-tree-check, CI-only, [skip ci], manifest, 二进制不同, audit 16/16, 版本单一源, 诚实缺口, 证据包, 候选冻结
- **状态**：active
- **首次发现**：2026-12-24/25（M8-8～M8-10 交付轮固化）
- **来源**：`evidence/v3-M8-10/README.md`、`manifest.json`、`judge/judge-request.md`、`judge/verdict.json`；`evidence/v3-M8-10/ci/ui-*`；`CHANGELOG.md` v2.5.5–v2.5.7；`AGENTS.md` 项目规则；`tools/dev/audit_ipa_v3.py`
- **关联**：commit `32ca5b53`（M8-10 最终产品）、`b36b0bce`/`108142ef`（docs/evidence 提交）、`d3f3481e`/`4ae77d23`（CI-only）；闸 G37（知识库）

## 现象（曾经的坑）

- 中间包发群 / 一个候选出多个包 → 版本混乱；
- 产品 commit 之后又顺手改产品代码（或测试/CI 改动混进产品 commit）→ 裁判无法确认“被验的就是交付的”；
- 旧的失败候选/旧真机证据被当成最终证据；未验项写成“全量通过”；
- 包内版本号对但主二进制与上一版相同（空包）或版本号别处又改了一份。

## 取证（怎么确认为真：M8-10 实际做法）

- 最终产品 `32ca5b53`（2.5.7 (10)），之后提交只有 docs/evidence + `[skip ci]`；manifest 记录 `product_commit`/`docs_evidence_commit`/`post_product_commits`/`ci_only_commits`；
- 独立裁判（只读，另写 `judge/judge-m8-10.md` + `verdict.json`）= PASS（0 MUST_FIX）；首轮 2 项证据/文档 MUST_FIX 闭合复核通过；
- 最终 UI #25（ALL 56：56 tests/0 failures/`TEST SUCCEEDED`）、verify-fast #25 三绿、IPA #7 success；audit 16/16；主二进制 `d68c3b52…` 与 r6 `e48b8aca…`、r5 `ded792d7…` 不同；最终包已装真机并数据前后一致；
- 旧候选 2.5.7 (9)/r6 因 UI #20 作废并保留历史（不抹掉失败）；`product-tree-check.txt` 证明产品树零差异。

## 根因（为什么）

- 交付不是“测试绿了”而是“**所有必须项在当前依赖指纹上有 PASS + 裁判 PASS**”；任何产品代码变动都会让之前的验证指纹失效；
- CI/测试/runner 修复（如 `d3f3481e`、`4ae77d23`）不属于产品行为，但必须单独提交并记录原因，不能混进产品 commit 让裁判分不清。

## 有效解法（现在怎么做 / 交付清单）

1. **候选冻结**：产品提交后，外环跑一次完整验证（本地闸 + Core/适配器 + 受影响 UI + 真机风险项 + IPA 编译/audit）。
2. **一个候选只出一个最终包**；中间包不发群；最终包前核对版本单一源（`Version.xcconfig`，LF）、二进制与上一版不同、audit 16/16、名称含 commit/r 号。
3. **产品 commit 之后只允许 docs/evidence/tools/CI-only 提交**；交付前生成 product-tree check：`git diff --name-only <product>..HEAD -- ios-v3/ ios/` 必须为空；CI-only 提交在 manifest 记录。
4. **证据包**：`evidence/<轮>/README.md`（目标/边界、T 表、CI/本地、真机、风险/未验、复现命令）+ `manifest.json`（product_commit/version/r/CI runs/IPA/sha/二进制/文件 sha256/criteria/judge/device/unverified）+ CI run/jobs/日志 + IPA/audit + 真机证据 + `judge/`。
5. **独立裁判**：另起一个只读评审（可子 Agent），请求模板写明待审对象、事实、已知风险、MUST_FIX 维度；裁判只写 `judge/judge-*.md` 与 `verdict.json`；**不把 lead 自述当结论**；PASS 后交付。
6. **诚实缺口**：真机是定向就写定向（不写“全量通过”）；未验/风险写 README/manifest/verdict；旧候选证据标历史。
7. **最终包发群**：唯一最终包（中间包不发）；发布记录留档（文件 id/时间/回读 sha 一致）。

## 防再犯（闸 / 结构约束）

- manifest 的 `product_commit`/`post_product_commits`/`ci_only_commits`/`files(sha256)` 字段 + `product-tree-check.txt`；
- 独立裁判（外部评审）作为交付门（G37 之外的人工/子 Agent 闸）；
- 交付前 `CHANGELOG.md`、`FR-TRACE.md`、plan、README、manifest 一并更新；
- 版本/二进制/audit 的机器检查（`audit_ipa_v3.py`、版本单一源闸/出包闸）。

## 检索提示（下次遇到什么先看这张）

- “要不要发群/出包/要不要重跑全量/独立裁判怎么写/MUST_FIX 怎么闭合/manifest 怎么填/product-tree-check/CI-only 提交/测试改了算不算产品改动/版本号 bump 规则”。
- 任何时候准备“交付”前先读这张 + `evidence/v3-M8-10/README.md` 与 `judge-request.md` 作为最新范本。

## 追加（2026-12-29 · 出包闸版本解析对 CRLF 的复发（同型第 2 次）：工作流剥离 `\r`）

- 现象：r31（2.5.21 (27)，`e1241f1b`）fast-ipa/ipa job 编译成功，但出包闸报 `包内构建号 27 != 27`（`evidence/v3-M8-21/ci` 归档前日志见 `.tmp-m821/r30/ci-fail/`；与 2026-12-25 fast-ipa #18 同一个坑）。
- 根因：PowerShell `Set-Content` 写 `Version.xcconfig` 时第二行带 `\r`，工作流 `grep | cut -d= -f2 | tr -d ' '` 不剥 `\r` → `CODE=27\r`，与 Info.plist 的 `27` 比较失败。
- 修法（结构上不让再犯）：`Version.xcconfig` 改回 LF；`.github/workflows/ios-v3-ipa.yml` 与 `ios-v3-fast-ipa.yml` 的 VERSION/CODE 解析都加 `| tr -d '\r'`（Windows 编辑器/脚本写成 CRLF 也不再炸）；提交 `c2712b01`。
- 检索提示：看到 `包内构建号 N != N` 或 `包内版本 X != X` → 先查 `Version.xcconfig` 是否 CRLF / 工作流是否剥了 `\r`；不要再只靠"记住用 LF"。
