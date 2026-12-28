# 证据对账裁判请求（v3-M8-19，最终候选 r32 = 2.5.19 / 22）

> ⚠ 历史 round1 请求（M8-19 r32 候选）；round1 判决 FAIL 已归档为 `verdict-*-round1.json`。
> 修正后的最终候选（r36 = 2.5.20 (23) / 6f58b89c）裁判请求见 `evidence/v3-M8-20/judge/judge-request-evidence.md` / `judge-request-functional.md`，最终 manifest 见 `evidence/v3-M8-20/manifest.json`。


> 你是**证据对账裁判**（只读、不改产品代码/证据；只写你的判决文件）。
> 规范见 `tools/dev/judge-v3.md`（证据对账部分）。**不许凭声明下结论**，只信 `manifest.json` 的指纹/CI/哈希/时间链与工作区实际文件。
> 本轮证据包：`evidence/v3-M8-19/`；manifest：`evidence/v3-M8-19/manifest.json`。
> 产品提交 `e9faaa70`（2.5.19 / 22，r32）；测试-only 修复 `734a7128`（DiscoverUITests 40→80pt）；基线 `086b48e0`。

## 你要逐项核对

1. **manifest 指纹**：`files[]` 的 `sha256/bytes` 与实际文件逐条一致（未签名产品 IPA `evidence/v3-M8-19/ipa/*.ipa` 与 manifest 本身按约定不在 files 内）；`criteria` 全部 `ok=true`；`residuals` 如实登记未验项与 CI 历史；两位裁判的 verdict 字段（如尚未写入则视为待收尾，不因此单独判 FAIL，但要在 checked 里说明）。
2. **CI**：
   - verify-fast **#64**（run 52296952314，head `e9faaa70`）success：gates/logic/adapters 三 job 全 success；日志含 `Executed 1823 tests, with 0 failures`、`全绿：33 道闸 + 33 场考试，共 66 项`、适配器 39/0。
   - ui-targeted **#62**（run 52314798763，head `6f5a9552` test-only）success：**2 tests / 0 failures** + `** TEST SUCCEEDED **`（精确子集：`testChartHeaderCollapsesWithScroll` + `testArtistDirectoryFuzzySearchByAlias`）；历史 #60（run 52292667128，head e9faaa70）= failure：32 tests / 1 failure（Downloads 14/0、Favorites 3/0、Discover 仅新增用例首段 40pt 慢拖位移不足）；#61（run 52305338372，head 734a7128 test-only）= failure：15 tests / 2 failures（新增用例第二段位置阈值 20pt 等于实测上限 ~20pt；artist 搜索慢加载）；6f5a9552 测试-only 修复（等数据行、阈值 10pt、artist 先等歌手墙、UI runner 支持 Class/testMethod）后 #62 通过；产品代码 e9faaa70 未改。
   - fast-ipa **#32**（run 52292655187，head e9faaa70）success。
   - verify-fast **#65**（head 734a7128）= failure 但为 logic runner 未获取（cancelled），gates/adapters success，非代码失败，已在 residuals 记录。
   - 历史 verify #63 cancelled、fast-ipa #31 / ui #59 编译失败已由 e9faaa70 修复；核对 manifest/residuals 未写成绿。
3. **IPA**：`evidence/v3-M8-19/ipa/audit-fast-ipa-32.json` 16/16 ok、版本 2.5.19/22；IPA 6,958,857 B / sha256 `6410dbf09d0f72a9c28bc378de21be875c470af16810bec5a5ae0cc25fe9801b`；主二进制 23,068,096 B / `78bfb7fbdf79ca843acaca6e65dc51e8bb03c8fb2e28db737e9a04897a564c05`；`device/install-r32-sign.log` 安装成功；`device/reinstall-r32-after-diag.log` 装回 r32。
4. **真机证据**：r32 截图 `r32-chart-expanded/mid40/compact/restored`、`r32-bili-expanded/compact`、`r32-playlist-expanded/compact`、`r32-favorites/compact`、`r32-downloads-expanded/compact` 存在且可解码；T55 diag 证据 `diag/import-log-r33-diag-tail.txt` 含 presented asCopy=false → 46s 无 callback → dismissed/cancelled；基线 `device/import-baseline-asCopyTrue/`；`device/delete-backup.log` 与 `Downloads-after-delete.json`（680 首/records）。未拍真机的歌手页/已导入歌单/最新单曲是否在 residuals 如实登记。
5. **文档一致性**：`docs/requirements/2026-12-28-列表头部收缩移植与导入卡顿验证.md` §6 的老板选 B（21:30）记录、`docs/dev/v3-M8-19-plan.md` T54/T55 状态、`docs/dev/HANDOFF.md`、`CHANGELOG.md` 与证据一致；KB 结论为「未更新（交付/文档/发布整理，复用既有卡）」且 `python tools/dev/kb.py check` = 35 张通过。
6. **仓库展示**：`README.md` 最新版本/大小/SHA/链接与证据一致；`docs/images/v3/*` 存在；文首声明 iOS v3 主端、Android/Windows 不发布；所有本地链接存在；未把 `iPad`/M9 写成已支持；未把 `M0–M7` 写成超出事实（M8 进行中）。如发现数字/链接/声称与事实不符 → must_fix。
7. 任何缺失/不符证据支撑的声称 → 记入 `must_fix`；`verdict=FAIL`。

## 输出

只写 `evidence/v3-M8-19/judge/verdict-evidence.json`（UTF-8 JSON）：

```json
{"role":"evidence-reconciliation","round":"v3-M8-19","verdict":"PASS|FAIL","must_fix":["..."],"checked":["..."],"notes":["..."]}
```

并在最终回答里原样给出该 JSON。不要修改其它文件。

