# M6 片 1 证据归档（S1 关键元数据）

S2（2026-12-15）在**同一 `evidence/v3-M6/`** 续写真机/CI 证据前，把 S1 的关键元数据备份到这里；
S1 的 `device/discover/{pre,d1..d11,post,source,manual}` 轮次目录**保持原位不动**（S2 只追加 `s2_*`/`d12..` 轮次）。
S1 的 `simulator/` 截图与 `ipa/` 包在 S2 `ci_fetch_v3.py` 覆盖前已归档到 git 提交 `905501bd`（S1 交付提交），
需要完整 S1 产物时从该提交取：`git show 905501bd:evidence/v3-M6/manifest.json` 等。

## 本目录内容（均来自 S1 交付提交 `905501bd`）

| 文件 | 说明 |
|---|---|
| `manifest.json` | S1 证据总清单（16 轮、436 张截图、criteria 全 ok；裁判 PASS） |
| `judge-s1.md` / `judge-s1-request.md` | S1 独立裁判判决与请求 |
| `S1-EVIDENCE-INDEX.md` | S1 证据索引 |
| `local-verify.txt` / `gates.txt` / `swift-test.txt` | S1 本机判据（18 闸 + 18 考试、673 tests） |
| `run.json` / `jobs.json` | S1 CI run #56（四 job 全绿） |

## S2 口径（时间链）

- S1 轮次 `captured_at` 早于 S2 commit，**只作跨片回归 / S1 不退化证据，不作 S2 时间链**；
- S2 时间链 = S2 的本地判据/CI/真机轮次 `captured_at` ≥ S2 `git.commit_time`（`c384d56f` 起）。
- S2 内容见 `../S2-EVIDENCE-INDEX.md`（真机前草稿；真机后回填）。
