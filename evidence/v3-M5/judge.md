# M5 片 1 独立裁判判决：PASS

> **注（2026-12-14 片 2 交付时加，不改原文）**：片 2 判决见同目录 `judge-s2.md`。
> `manifest.json` 与 `ci/` 已由片 2 重新生成（被验代码 `90b75d81`、CI run #49241733966 / r38），
> 片 1 当时的 r33 产物被同一轮目录覆盖；**片 1 的结论以本文件文字为准**（r33 四 job 全绿、13 条 UI 用例 0 失败）。

- 被验代码：`0da1d6ee`（2026-12-14T00:46:26+08:00 / 16:46:26Z）
- 证据包：`evidence/v3-M5/manifest.json`（CI run #49136185882 / r33，四 job 全 success）
- 裁判：独立 Agent（未参与开发，只读 manifest / 日志 / 截图 / 源码，并亲自重跑 G17 闸与考试）
- 第 1 轮 FAIL 记录保留在下方「第 1 轮判决」，没有删。

```
VERDICT: PASS
REASONS:
- [硬规则1] 6 条 criteria 全 ok=true，log_sha256 与磁盘逐一相等，6 条 log_mtime 全部 ≥ code commit
  0da1d6ee（16:46:26Z）：local-verify 17:14:38Z、gates 17:15:07Z、swift-test 17:14:38Z、
  a1-drill 16:59:36Z、v3-uitest 17:06:20Z、device/favorites 17:13:02Z。
- [硬规则2] ci.ok=true；run #33 head_sha=0da1d6eed49e…；gates / logic / simulator / ipa 四 job 全 success。
- [硬规则3] v3-uitest.log 里 FavoritesUITests 5 条全 passed（504/559/627/655/729 行），
  第 1352 行 `Executed 13 tests, with 0 failures`，第 1362 行 `** TEST SUCCEEDED **`。
- [硬规则4] swift-test.txt / local-verify.txt 均为 `Executed 356 tests, with 0 failures` +
  `Test Suite 'All tests' passed`；test_baseline.txt `min_tests=356` ≤ 356。
- [硬规则5] gates.txt 第 14 行 G17 闸 PASS、第 28 行 G17 考试 PASS、第 31 行「14 道闸 + 14 场考试全绿」、
  第 32 行「pbxproj 检查通过：79 个对象，3 个 target」。
- [硬规则6] A 轮 verdict=PASS 10/10、B 轮 verdict=PASS 2/2，无 ok=false；
  Favorites.json payload 非空且含 title/artists/duration/id.platform/platform；RecentPlays.json 2 条非空。
- [硬规则7] 逐张重看截图：a/m5-01 收藏页 1 首 + 实心心形；a/m5-02 取消后 0 首 + 空态；
  a/m5-05 MiniPlayer 实心；a/m5-07 播放页实心；b/m5-11 冷启动后仍在；
  simulator/01-launch.png 为发现页浅底，captured_at 17:00:10Z 落在 run#33 第 6 步。
  15 张截图 sha256/size 全一致，captured_at 全部 ≥ commit（0 张早于）。
- [硬规则8] code commit 之后 ios-v3 无改动（git diff 0da1d6ee..HEAD -- ios-v3 为空）；
  LibraryStore 是收藏唯一写入口；FavoriteModel 只读 FavoriteState 投影、写转发；
  SongRow 由搜索/收藏/最近共用；G17 规则+考试存在且重跑 exit 0。
- [硬规则9] FR-TRACE 的 M5 段把未做的写成「未开始 / 登记」（FR-FAV-003→M9、设置页→S4、
  下载/导入→S2/S3、识曲历史 UI→M7），没有把没做的写成已完成。
- [修复项复核] 旧一轮 xcresult 截图已消失；xc/ 只剩 r33 的两张（17:06:26Z）；
  evidence_v3.py 的「日志早于 commit 即红」防呆是真实代码，不是死代码。
MUST_FIX:
- 无
```

## 第 1 轮判决（2026-12-14 01:16，保留）

```
VERDICT: FAIL
REASONS:
- 两条 log_mtime 早于 code commit：a1-drill 08:59:36Z、v3-uitest 09:06:20Z < 16:46:26Z。
  内容本身是本次 CI 产物（zip 内 DOS 时间 16:59:36 / 17:06:20，run#33 job 步骤对得上），
  错在解包把 zip 的 UTC 墙钟当本地 +08:00 落盘（−8h），即仓库 tools/dev/extract_artifact_utc.py
  记录的坑；M5 这一轮退回了 Expand-Archive。
- 同一偏移污染截图 captured_at；另有旧一轮 xcresult 的两张截图混进 manifest.screenshots。
MUST_FIX:
- 用 extract_artifact_utc.py 重解，重生成 manifest，并让 evidence_v3.py 在 log_mtime < commit 时报红。
```

修复动作（`bcc57a1b`）：重解 artifact（mtime=UTC）→ 重生成 manifest（criteria/screenshots 全部 ≥ commit）
→ 删除旧一轮 xc 截图 → `evidence_v3.py` 加时间顺序防呆 → 裁判复核 PASS。
