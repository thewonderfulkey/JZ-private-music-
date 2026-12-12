# 裁判判决 —— v3-M0

- 日期：2026-12-13 02:33（Asia/Shanghai）
- 裁判：独立 subagent（未参与开发；只读 `manifest.json` + 点名截图，不读源码/日志原文）
- 被判证据包：`evidence/v3-M0/manifest.json`（commit `1a36045`，CI run #9，run 49009450073）
- 判据来源：`tools/dev/judge-v3.md` + 架构文档 §12 M0 退出判据

## VERDICT: PASS

## REASONS（逐条引用 manifest 字段）

- **[本机判据]** `criteria[id=local-verify.txt]`：ok=true，missing_result_lines=[]；log_sha256 与文件实测一致；log_mtime=2026-12-12T18:32:08Z ≥ `git.commit_time`=18:21:42Z。
- **[闸 + 考试]** `criteria[id=gates.txt]`：ok=true，missing_result_lines=[]；命令含 `run_all.py`（5 道闸 + 5 场考试）与 `check_pbxproj_v3.py`；`git.changed_files` 含 G01/G02/G03/G13/G19 及其考试脚本；log_sha256 一致、mtime ≥ commit_time。
- **[核心断言]** `criteria[id=swift-test.txt]`：ok=true，`executed=15`、`failures=0`；`Executed N tests, with 0 failures` / `All tests passed` 结果行齐全；sha256 一致。
- **[CI 四 job]** `ci.ok=true`，`ci.run_number=9`；`ci.head_sha=1a36045af3f026e0d88081bffe61bc4b6cf745b7` 与 `git.commit` 相同；gates / logic / ipa / simulator 四 job 全部 `status=completed, conclusion=success`；时间窗 18:21:51Z → 18:30:35Z 均晚于 commit_time。
- **[A-1 依赖方向演练]** `criteria[id=build/a1-drill-result.log]`：ok=true；G19 三注入（跨包/同包×2）+ G02 注入全红、输出「A-1 演练通过」；sha256 一致、mtime ≥ commit_time。
- **[截图]** `screenshots` 1 张：`evidence/v3-M0/simulator/evidence-v3-shots/01-launch.png`，bytes=118792、sha256=b10fb7… 与 manifest 一致，`captured_at`=18:31:17Z ≥ commit_time；目视为 iPhone 模拟器空壳页，底部五 Tab「发现/收藏/识曲/下载/设置」齐全，中央为「发现 / M0 骨架」占位。
- **[版本单一源]** CI 的 ipa job（未签名壳包 + 版本/嵌入闸）`conclusion=success`。

## MUST_FIX

- 无。判决只基于 `criteria / git / ci / screenshots` 四类字段与点名截图的目视核对，未采信 `declarations` 自述；无 null 字段、无缺失日志、时间顺序全部成立。

## 备注

- 本片的 A-1 口径在本轮被**实测推翻并更正**（Xcode 打包构建不拦 import）：更正后的守门人是 G19 + G02，演练按闸判，不以"编译失败"当判据（架构 ADR-16 / `evidence/v3-M0/simulator/build/a1-*.log`）。
