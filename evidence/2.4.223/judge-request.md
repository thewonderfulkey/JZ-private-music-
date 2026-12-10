# 裁判请求 · 轮次 2.4.223

请把本文件和 `evidence/2.4.223/manifest.json` 一起交给一个**没参与开发**的裁判 Agent，
按 `tools/dev/judge.md` 的铁律判 PASS/FAIL。裁判不许读源码、不许改文件、不信 declarations。

## 判据（照 manifest 字段核）

| 项 | 通过条件 |
|---|---|
| lint | `criteria[id=lint].exit == 0` |
| tests | `criteria[id=tests].build_exit == 0` 且 `failed_items` 全在已知项 |
| screenshots | `criteria[id=screenshots].count >= 1` 且每张 `captured_at >= git.commit_time` |

已知失败（不算判不过，但要点名）：zlib 解压底座可用 / 裸 deflate 可用 / 真实 KRC 解密成功 / 合成 KRC 解密成功

## 输出（裁判只回这一段）

```
VERDICT: PASS | FAIL
REASONS:
- [判据项] 引用 manifest 字段和值
MUST_FIX:
- 要补什么证据
```

## 判决之后

- PASS → 提交（`git add -A evidence/2.4.223 && git commit`）
- FAIL → 按 MUST_FIX 回去补证据或修代码，**重跑 `bash tools/dev/loop.sh 2.4.223`**，不手改判据
