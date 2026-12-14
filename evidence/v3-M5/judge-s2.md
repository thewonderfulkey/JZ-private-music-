# M5 片 2（下载域）独立裁判判决：PASS

- 被验代码：`90b75d81`（2026-12-14T16:11:01+08:00 / 08:11:01Z）
- 证据包：`evidence/v3-M5/manifest.json`（CI run #49241733966 / r38，四 job 全 success；89 张截图）
- 裁判：独立 Agent（未参与本片开发；只读 manifest / 日志 / 截图 / 计划判据，不读源码）
- 第 1 轮 FAIL 记录保留在下方「第 1 轮判决」，没有删。

```
VERDICT: PASS
REASONS:
- [快照与被验代码] git.commit=90b75d81…，commit_time=08:11:01Z；新 manifest generated_at=09:12:53Z，
  判决复核时（17:15）manifest 与证据目录自 17:13 后无再变更，快照稳定。
- [未变 criteria] local-verify.txt / gates.txt（15 闸 + 15 考试、pbxproj 83 对象）/ a1-drill /
  swift-test.txt（executed=386、failures=0、All tests passed）/ build/v3-uitest.log
  （Executed 8 tests 0 failures + TEST SUCCEEDED）全部 ok=true，sha256 与磁盘一致，log_mtime 全部 ≥ commit_time。
- [CI 四 job] ci.ok=true、run #38、head_sha=90b75d81…；gates/logic/simulator/ipa 全 success。
- [模拟器截图/版本单一源] simulator 3 张 + xc 2 张，captured_at 均 ≥ commit_time；ipa job success。
- [真机七轮] runs：a 12/12（17:12:15+08）、b 3/3（17:12:43+08）、c 6/6、d 8/8、e 5/5、f 3/3、g 6/6，
  verdict 全 PASS、无 ok=false；a/b 轮截图 captured_at 全部 ≥ commit_time（第 1 轮旧图问题已消除）。
- [截图完整性] screenshots 89 张：磁盘缺失 0、sha256 不一致 0；device/downloads.shots 74 张
  （a 27 / b 4 / c 9 / cellular-blocked 1 / d 10 / e 8 / f 6 / g 9）全部存在、sha256 一致、captured_at ≥ commit_time。
- [删除含文件] after-delete.json：file_exists=false、records_count=0，checked_at 08:16:35Z ≥ commit_time，sha256 一致。
- [锁屏后台完成] background：samples=118；lock_shot_before=08:38:32Z、lock_shot_after=08:39:03Z；
  downloading_at=08:38:35.202Z（47.6%、1073125/2253462）与 completed_at=08:38:36.221Z
  均落在两张截图之间；receivedBytes=expectedBytes=2253462。
- [诚实缺口，按口径点名不判红] notification_observed=false（需求口径「通知权限可拒不影响」）；
  FR-DL-010 真机断网分支未取证（HID 控制通道经手机网络，切断即失联，已登记未验）；
  保存位置换目录、未解决清单弹层只有模拟器证据、真机未测。
- [备注] screenshots 另含 device/favorites 10 张（12-13 的片 1 旧证据，片 1 判决已按其 commit 0da1d6ee 核过），
  不属本片判据依赖，不影响本片结论。
MUST_FIX:
- 无
```

## 第 1 轮判决（2026-12-14 16:56，保留）

```
VERDICT: FAIL
REASONS:
- 真机 a 轮 captured_at=2026-12-14T12:50:19+0800（04:50:19Z）、b 轮 12:50:53+0800（04:50:53Z），
  早于 commit_time 08:11:01Z；两轮截图全部早于 commit → 违反「截图/日志不得早于 commit」铁律，
  7 轮里 2 轮属旧图。
- 判决期间（16:53–16:56）a/ 目录正被并发重跑写入：manifest 记录的 29 张 a 轮截图多次采样缺 27–29 张，
  现存文件 sha256 与 manifest 记录全部不一致 → a 轮证据无法按 manifest 核验（判不了即 FAIL）。
MUST_FIX:
- 补 a、b 两轮在 90b75d81 之后重跑的真机证据，使 runs.a/b.captured_at 与每张截图 captured_at 均 ≥ commit_time。
- 重跑完成后重新生成 manifest.json，保证 screenshots[] / device/downloads.shots[] 引用的每张截图
  在磁盘存在且 sha256 一致。
```

修复动作（本轮）：A 轮（12/12 PASS，17:10–17:12）与 B 轮（3/3 PASS，17:12:32–17:12:43）在
`90b75d81` 之后重跑；manifest 于 17:12:53 重新生成（89 张截图，sha256/时间全部重算）；
裁判第 2 轮复核 PASS，MUST_FIX 无。

> 过程透明：第 1 轮重跑时手机 Wi-Fi 被 iOS「断开到明天」策略卡住，App 的「仅 Wi-Fi 下载」正确拦截
> （面板文案「仅 Wi-Fi 下载已开启，连上 Wi-Fi 再下」）——该截图保留为
> `device/downloads/cellular-blocked/`，作为 FR-DL-006 的真机证据；Wi-Fi 连回后 A/B 才跑通。
