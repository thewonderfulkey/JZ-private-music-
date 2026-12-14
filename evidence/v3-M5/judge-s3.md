# M5 片 3（导入 / 编辑 / 写回 / 去重 / 补全队列 / 存储自检）独立裁判判决：PASS

- 被验代码：`b60e9190`（2026-12-14T21:56:59+08:00；分支 `v3/m5-library`）
- 证据包：`evidence/v3-M5/manifest.json`（CI run #49 / id `49302856533`，四 job 全 success；195 张 `device/import` 截图）
- 裁判：独立 Agent（未参与本片开发；只读 manifest / 日志 / 截图 / 判据 / 原始 JSON；不改文件）
- 判决：**第 1 轮 PASS**（MUST_FIX：无；另点出 5 处口径瑕疵，已在落库前订正，见文末）

## 裁判原文（VERDICT / REASONS / MUST_FIX）

```
VERDICT: PASS
REASONS:
- [证据链/CI] manifest：git.commit=b60e9190、branch=v3/m5-library、commit_time=2026-12-14T21:56:59+08:00、
  generated_at=22:52:36+08；6 条 criteria 全 ok=true。CI run #49（49302856533）四 job 全 success。
- [日志内容/时间] local-verify.txt(21:58:50)、gates.txt(22:00:04)、swift-test.txt(22:00:16)、
  v3-uitest.log(22:25:23) 均 ≥ commit_time；磁盘 sha256 全等于 manifest。swift-test：477 passed/0 failed/0 skipped；
  gates：16 闸+16 考试全绿、pbxproj 85 对象/3 target；v3-uitest：26 started/26 passed/0 failed、TEST SUCCEEDED，
  含 testBatchWritebackEntryOpensSheetAndShowsReport passed。
- [截图总账] device/import 195 张：缺失 0、bytes 不符 0、sha256 不符 0；最早 mtime/captured_at 22:26:13，全部晚于 commit。
- [A/B] a 17/17、b 3/3；a/after-import.json：Cache/ImportStaging=0、Download/Music=700、legacy 688/688、new=6。
- [Q/Q2] q 4/4、q2 2/2；queue-before 5 条 pending/attempts=0；after-run 5 条 pending/attempts=1/no-match；
  after-relaunch 与 after-run 相同；三文件 mtime 22:28:10→22:29:29→22:29:52。
- [C/D] C 18/18：after-edit-record title=导入测试一X、locked=[title]、coverURL=null；
  D 15/15：实看 m5imp-70（不一致）/m5imp-71（以文件为准后一致），列表回导入测试二。
- [E/F] E 10/10：writeback-proof PASS，音频体 fixture/writeback sha256 均 21f323e2…（36675B），
  ffmpeg 读 title=导入测试一X/artist=测试歌手甲/album=导入专辑/时长 3s；实看 m5imp-43（写入 1 首、无「不一致」）。
  F 10/10：sidecar 内容 sidecar-lyric-test；wav sha 0c8a1483…/264748B == fixture；实看 m5imp-94（只写旁车 1 首）。
- [G/H] G 10/10：writeback-proof-2/3 PASS、音频体不变、第三方可读、标签正确；file.bytes=36776 ≠ fixture 36797；
  实看 m5imp-a4（弹层全宽、写入 2 首）。H 11/11：records-after count=6、你比从前快乐在 titles 且 network origin；
  实看 m5imp-b1（跳过重复 1 首）。
- [I] 16/16：before 四类 seeds 4/4 true、trash=131072、legacy 688/688、new=6；after seeds 0/4、trash=0、
  legacy 688/688、new=6 且标题全同；Download/Music 701→700、字节 Δ=2,097,152（2MiB）；
  Cache/Audio、Cache/ImportStaging、.Trash 各 1→0；实看 m5imp-80/81/82/83。
- [C2] 23/23：after-rematch-record：title=晴天X、locked=[title]、source=auto-matched、matchedPlatform=qq、
  matchedID=0039MnYb0qxYhV；实看 m5imp-c24（记录 晴天X/文件 晴天 不一致）与 m5imp-c26（重开仍 晴天X）。
- [防伪交叉核对] 日志 sha256、195 张截图 sha256、队列/编辑记录/去重记录/存储前后/C2 记录 sha256 均与磁盘一致；
  独立重算三个 mp3 fixture 音频体 sha256 均 21f323e2…，与 E/G proof 一致。
- [诚实缺口/事故] checklist/FR-TRACE/INCIDENT 已登记：选择器未真机选文件、批量停止进行中态未截到
  （WritebackBatchTests 通过）、相册选封面未真机点、删除记录不回收旁车/队列任务、误删旧版《晴天》.lrc/.jpg
  已恢复但不能保证逐字节一致、首次 I 清空旧 .Trash 9 个诊断包。事故未影响 S3 判据，但属真实数据影响，
  交付说明需向机主点名。
MUST_FIX:
- 无
```

## 口径瑕疵订正（裁判点名，不判红；已在本文件落库前完成）

1. `docs/dev/v3-M5-plan.md` S3-10 的「四类 5.1MB→0」改为「四类均非零（约 2.3MB）→0」（最终轮不含旧 `.Trash` 2.9MB）。
2. `docs/dev/v3-M5-S3-device-checklist.md` 结束语「旧版 688 首与 688 个旁车未动」改为与事故段一致：
   688 首音频全在；两个误删旁车已恢复；最终 Cover=688、Lyrics=671。
3. 选择器口径：`checklist` / `FR-TRACE` 改为「模拟器只断言 `import.pickFile` 入口存在，未实际点开系统选择器/选文件」。
4. `checklist` 未覆盖清单补上「相册选封面」。
5. `FR-TRACE` E 轮 9/9 → 10/10；`S3-EVIDENCE-INDEX` I 轮 15/15 → 16/16。

## 证据自洽备注

- 交付后设备已清理回原状：`post-clean-device-state.json`（Download/Music=689 = 688 旧版 + 老板《你比从前快乐》；
  Cover=688、Lyrics=671；旧版 688/688 全在；新记录 1 条）。
- 误删旁车恢复说明见 `device/import/INCIDENT-legacy-companions-restored.md`（无法保证与原旁车逐字节一致）。
