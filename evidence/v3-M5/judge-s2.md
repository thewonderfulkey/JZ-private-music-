# M5 片 2（下载域）独立裁判判决：PASS

- 被验代码：`90b75d81`（2026-12-14T16:11:01+08:00 / 08:11:01Z）
- 证据包：`evidence/v3-M5/manifest.json`（CI run #49241733966 / r38，四 job 全 success；90 张截图；
  含机主真机录屏的「断网播本地」证据）
- 裁判：独立 Agent（未参与本片开发；只读 manifest / 日志 / 截图 / 计划判据，不读源码）
- 判决轮次：第 1 轮 **FAIL**（A/B 旧图 + 目录并发写）→ 第 2 轮 **PASS**（A/B 在提交后重跑、manifest 重生成）
  → 第 3 轮 **PASS**（新增机主录屏：飞行模式下点已完成行、音频连续 32.75s）。
  第 1 轮 FAIL 原文保留在下方，没有删。

## 第 3 轮判决（新增「断网播本地」录屏后复核，2026-12-14 17:25）

```
VERDICT: PASS
REASONS:
- [新增 offline_playback 证据齐备] manifest.criteria[id=device/downloads].offline_playback：
  recording=evidence/.../offline-playback/recording.mov、recording_sha256=42b51dae…、
  summary_sha256=d38cb1c6…、duration_seconds=37.5、audible_total_seconds=32.75、
  first_audible_seconds=4.5、network_state_observed={airplane_mode:true, wifi_connected:false, cellular:false}。
- [sha256 链一致] 磁盘 recording.mov sha256 = manifest = summary.source_sha256；summary.json 与
  statusbars.png 的 sha256 也与 manifest / screenshots 记录一致（三份文件均在）。
- [有声区间独立重算] audio.txt 150 个 0.25s 采样，RMS>-60dBFS 连续区间 4.5–37.25s = 32.75s ≥20s；
  裁判另用 PyAV 解码 AAC 音轨独立复算：有声 4.5–37.0s（32.5s）、峰值 0.75，容器时长 37.478s ≈ 37.5s。
- [画面复核] statusbars.png 13 帧逐帧可见：全程 ✈ 飞行模式，仅起始帧有 Wi-Fi、之后无 Wi-Fi/蜂窝；
  从 recording.mov 抽帧：0.5s 控制中心仍「中国移动 5G+Wi-Fi」→ 2s 已开飞行模式 → 3.0s 下载页无 mini player
  → 约 4.3s mini player 出现且为播放态、4.5s 起有声；画面为下载页「1 首 2.1 MB / 已完成 / 你比从前快乐」。
  结论：真机（飞行模式）下点已完成行起播、持续有声，成立。
- [时间顺序] recording.mov mtime=17:22:16、summary/statusbars/audio=17:23:53、manifest generated_at=09:24:01Z，
  均 ≥ commit_time。
- [其余硬规则仍成立] 5 个日志 criteria 全 ok、sha256 一致、log_mtime ≥ commit；15 闸 + 15 考试、
  pbxproj 83 对象；swift-test executed=386/failures=0；v3-uitest 8 条 0 失败 + TEST SUCCEEDED；
  CI r38 四 job success；真机七轮 a–g 全 PASS 且时间均 ≥ commit；screenshots 90 张缺失 0、sha256 不一致 0。
- [诚实缺口点名，不判红] notification_observed=false（需求口径「通知权限可拒不影响」）；
  保存位置换目录、未解决清单弹层仍只有模拟器证据。FR-DL-010 真机断网分支本轮已由真机录屏直接取证，
  上一轮「未取证」项已关闭。
MUST_FIX:
- 无
```

## 第 2 轮判决（修复 A/B 旧图后复核，2026-12-14 17:15）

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

修复动作（第 2 轮）：A 轮（12/12 PASS，17:10–17:12）与 B 轮（3/3 PASS，17:12:32–17:12:43）在
`90b75d81` 之后重跑；manifest 于 17:12:53 重新生成（89 张截图，sha256/时间全部重算）；
裁判第 2 轮复核 PASS，MUST_FIX 无。

补充动作（第 3 轮）：机主在 IPA 发布群发来 37s 真机录屏（12-14 17:22），内容为飞行模式（✈、无 Wi-Fi/蜂窝）
下打开下载页点「你比从前快乐」已完成行、本地起播；录屏落 `device/downloads/offline-playback/recording.mov`，
由 `tools/dev/device_offline_recording.py` 重算音频包络与状态栏拼图并生成 summary.json；
manifest 于 17:24 重新生成（90 张截图），裁判第 3 轮复核 PASS，MUST_FIX 无。

> 过程透明：第 1 轮重跑时手机 Wi-Fi 被 iOS「断开到明天」策略卡住，App 的「仅 Wi-Fi 下载」正确拦截
> （面板文案「仅 Wi-Fi 下载已开启，连上 Wi-Fi 再下」）——该截图保留为
> `device/downloads/cellular-blocked/`，作为 FR-DL-006 的真机证据；Wi-Fi 连回后 A/B 才跑通。
