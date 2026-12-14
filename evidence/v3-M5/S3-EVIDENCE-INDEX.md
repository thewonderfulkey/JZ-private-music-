# M5 片 3 证据索引（导入 / 编辑 / 写回 / 去重 / 补全队列 / 存储自检）

- 被验代码：`b60e9190`（`v3/m5-library`；之后只追加证据/文档提交）
- CI：run #49（`evidence/v3-M5/ci/run.json`、`ci/jobs.json`）四 job 全绿
- 生成器：`python tools/dev/evidence_v3.py --round v3-M5 --code-sha b60e9190 --device-slices import --ci-run-json evidence/v3-M5/ci/run.json --ci-jobs-json evidence/v3-M5/ci/jobs.json`
- 本索引只是导航；原始日志/截图/JSON 为准。`manifest.json` 由工具生成，不是自述。

## 本地与 CI

| 项 | 文件 | 看什么 |
|---|---|---|
| 一条命令本地判据 | `local-verify.txt` | `✔ 1/2`、`✔ 2/2`、`判据全过`、477 tests 0 failures |
| 静态闸 + 考试 + pbxproj | `gates.txt` | 16 道闸 + 16 场考试全绿；pbxproj 85 对象 3 target |
| 逻辑断言 | `swift-test.txt` | `Executed 477 tests, with 0 failures`、`All tests passed`；基线 `tools/dev/test_baseline.txt=477` |
| CI 四 job | `ci/run.json`、`ci/jobs.json` | gates/logic/simulator/ipa 全 success；head_sha=`b60e9190` |
| 模拟器 26 条 UI 用例 | `simulator/build/v3-uitest.log` | `TEST SUCCEEDED`、0 失败；含新增 `testBatchWritebackEntryOpensSheetAndShowsReport` |
| IPA | `ipa/JZ-Music-v2.5.0-b60e919-r49-ios-unsigned.ipa` | 包闸通过、包内版本 2.5.0、二进制与历史包不同 |

## 真机走查（`device/import/`）

顺序：A → B → Q → Q2 → C → D → E → F → G → H → I → C2 → cleanup（清理不入证据）。
每轮目录含 `manifest.json`（OCR 判据 + 截图清单 + verdict）与截图。

| 轮 | 判据（计划 §1.6） | 证据文件（除 manifest/截图） |
|---|---|---|
| A 导入 | S3-1/2 | `a/after-import.json`（`Cache/ImportStaging == 0`）；`a/manifest.json` 17/17 |
| B 重启保留 | S3-1/8 | `b/manifest.json` 3/3 |
| Q 补全一轮 | S3-3 | `q/queue-before.json`（5 pending/attempts 0）→ `q/queue-after-run.json`（5 pending/attempts 1/no-match）；`q/manifest.json` 4/4 |
| Q2 重启续跑 | S3-3 | `q/queue-after-relaunch.json`（5 pending/attempts 1）；`q2/manifest.json` 2/2 |
| C 编辑+锁定 | S3-4 | `c/after-edit-record.json`（title=`导入测试一X`、`locked=[title]`、`coverURL=null`）；`c/manifest.json` 18/18 |
| D 对齐+以文件为准 | S3-5 | `d/manifest.json` 15/15 + `m5imp-70/71` 截图 |
| E 写回 | S3-6 | `writeback-proof.json`（audio body 不变 + ffmpeg 读 title=`导入测试一X`）；`e/manifest.json` 10/10 |
| F wav 旁车 | S3-7 | `f/sidecar.json`（lrc=`sidecar-lyric-test`）、`f/wav-hash.json`（wav sha256==fixture）；`f/manifest.json` 10/10 |
| G 批量写回 2 首 | S3-8 | `g/writeback-proof-2.json`、`g/writeback-proof-3.json`（音频体不变、文件字节已变）；`g/manifest.json` 10/10 |
| H 本地/在线去重 | S3-9 | `h/records-after.json`（count=6，在线来源《你比从前快乐》仍在）；`h/manifest.json` 11/11 |
| I 存储自检 | S3-10 | `i/storage-before.json`、`i/storage-after.json`（四类垃圾 2.3MB→0；旧版 688/688 全在；新记录不变；只少 2MB 孤儿）；`i/manifest.json` 16/16 |
| C2 真歌重匹配+锁定 | S3-4 | `c2/after-rematch-record.json`（`source=auto-matched`、matchedID 非空、`locked` 含 title、title=`晴天X`）；`c2/manifest.json` |

收尾后设备状态：`device/import/post-clean-device-state.json`（Download/Music=689 = 688 旧版 + 老板《你比从前快乐》；
Cover=688、Lyrics=671；旧版 688/688 全在；新记录 1 条）。

独立裁判：`evidence/v3-M5/judge-s3.md`（**PASS**，MUST_FIX 无；5 处口径瑕疵已在落库前订正）。

关键只读取证脚本（均在 `tools/dev/`）：
`device_import_evidence.py`（记录/队列/旁车/哈希）、`device_verify_writeback.py`（音频体字节级 + ffmpeg 读标签）、
`device_storage_audit.py`（I 轮造四类垃圾与清理前后快照）、`make_import_fixtures.py --special`（5 基础 + h1/c2 夹具）。

## 事故与诚实缺口（不藏）

- **旧版旁车误删与恢复**：`device/import/INCIDENT-legacy-companions-restored.md`（误删旧版《周杰伦 - 晴天》`.lrc/.jpg`；从旧 URLCache/FLAC 内嵌图恢复；不能保证逐字节一致；旧 688 首音频未动）。
- **首次 I 轮清空旧 `.Trash`**：9 个旧诊断包（2.9MB，本来就在废纸篓）；最终轮用自造 `.Trash/zz-自检废纸篓-可删.txt` 取证。
- **未真机覆盖**：系统「选择文件」选择器；批量写回「停止」进行中态（2 首小文件瞬间完成，停止语义由 `WritebackBatchTests` 证明）；相册选封面。
- **已知限制（未在片 3 修）**：删除记录不回收旁车/补全队列任务（见 `FR-TRACE.md` 片 3 缺口）。
- 详细逐条说明见 `docs/dev/v3-M5-S3-device-checklist.md` 与 `docs/requirements/FR-TRACE.md`。
