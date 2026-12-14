# M5 片 4（设置页 11 组）独立裁判请求

- 被验代码：`7dfe2171`（分支 `v3/m5-library`；本轮真机走查阶段未改产品代码，只有证据/场景/文档/测试脚本校准；被验包自身含此前的 `AppearanceColor` 改名修复）
- 证据包：`evidence/v3-M5/manifest.json`（由 `tools/dev/evidence_v3.py --round v3-M5 --code-sha 7dfe2171 --device-slices settings --ci-run-json evidence/v3-M5/ci/run.json --ci-jobs-json evidence/v3-M5/ci/jobs.json` 生成）
- 判据口径：`docs/dev/v3-M5-plan.md` §1.7（S4-1 … S4-14）、`docs/requirements/2026-12-12-iOS重写-需求文档.md` §5.14 / FR-APP-011 / FR-LYR-011 / FR-DATA-005 / FR-MULTI-002
- 可核对材料（均只读）：`manifest.json`、`ci/run.json`、`ci/jobs.json`、`local-verify.txt`、`gates.txt`、`swift-test.txt`、`simulator/build/v3-uitest.log`、`device/settings/**`、`S4-EVIDENCE-INDEX.md`（仅导航）
- 规则：不改任何文件；不读产品源码；不信 `declarations`；只看 manifest 中的 facts、CI、日志/截图哈希互证；证据缺失或时间顺序不对判 FAIL。
- 输出：仅 `VERDICT / REASONS / MUST_FIX`（格式同 `tools/dev/judge-v3.md`）。

## 需要核对的判据链

1. **本机判据**：`criteria[id=local-verify.txt].ok=true` 且含 `判据全过`；`criteria[id=gates.txt].ok=true`：**17 道闸 + 17 场考试**全绿（含本片新增 **G21 设置第二源**），pbxproj 通过；`criteria[id=swift-test.txt]`：`executed=555`、`failures=0`。
2. **CI**：`ci.ok=true`，run #52（`49336205380`），四个 job（gates/logic/simulator/ipa）全 success，head_sha=`7dfe2171`；`build/a1-drill-result.log` ok；`build/v3-uitest.log` ok：**37 tests / 0 failures**、`TEST SUCCEEDED`，含 `SettingsUITests` 10 条及 `PlayerUITests.testFontSizeSyncsBetweenSettingsAndPlayer`。
3. **真机**：`criteria[id=device/settings].ok=true`，且其 26 项 checks 全 true；13 轮 `manifest.json` verdict 全 PASS 且判据数达标（a 46、b1 8、b2 12、c1 15、c2 27、d1 16、d2 7、d3 25、e1 15、e2 10、f1 10、f2 5、f3 5）；`e1/export-proof.json` 的 `ok=true`（导出与 `Data/Favorites.json` 逐字节相等）。
4. **判据映射（S4-1…S4-14）**：
   - S4-1 11 组齐全/顺序/无 9 项下线项/无备份同步 → a 轮 + simulator SettingsUITests。
   - S4-2 外观三档立即生效 + 重启保留 + 深色 5 Tab → b1/b2 轮 + UI 用例。
   - S4-3 歌词字号唯一源、双向同步、缓存 0–1000 步进/清空确认 → c1/c2 轮 + `swift-test.txt` + UI。
   - S4-4 播放缓存写入/统计/清空/大小口径 → c1/c2 轮（c1 实际文件 mp3+json，c2 清空）+ `swift-test.txt` + UI。
   - S4-5 识曲 12/15/20 秒落盘 + 重启保留 → d1/d2 轮 + UI。
   - S4-6 仅 Wi-Fi/后台下载开关、已下载数、保存位置共享 sheet → d1/d2 轮 + UI + `DownloadEngineTests`。
   - S4-7 数据清理（取消/确认、0、页面空态、收藏不动） → d3 轮 + UI + `LibraryDataAdminTests`。
   - S4-8 心动熟悉度滑杆/默认文案 → A/d1 轮 + UI/单测（现场未拖动，按默认值记录）。
   - S4-9 车载开关 + 播放诊断（记录条数/复制/上次启动正常切后台 vs 未正常退出） → d1/d2/e/f 轮 + `LaunchStateStoreTests` + UI。
   - S4-10 iCloud 开关读回 + 导出收藏数据逐字节核对 → e1 轮 + `BackupPoliciesTests`/`FavoritesExporterTests` + UI。
   - S4-11 关于页版本/构建号/版权/留存/诊断条数、无导出诊断文件 → a 轮 + UI。
   - S4-12 9 项下线 → a 轮 + UI。
   - S4-13 设置唯一实例 → G21 + `SettingsStoreTests` + 真机落盘（d1/d2/c2）。
   - S4-14 模拟器 UI 全绿 + 真机设置页走查 + 相邻面回归（深色五 Tab、搜索/播放/收藏/下载页） → simulator + device/settings。
5. **诚实登记**（必须在判决里点名，不据此单独判红）：E1/E2 按现场基线改为搜索结果新增《晴天》/收藏页取消；C1/C2/E1 用拼音候选输入中文；F1 先播本地歌以产生诊断记录；`evidence_v3.py` 按实际 camelCase 设置键重写了检查；A 轮首版 `scroll_to "关于JZ音乐"` 因目标在屏幕底部超出 helper 接受带误判 1 条，改 `scroll_to "数据"` 后重跑 46/46；OCR 的 0 计数以 snapshot 为准；iCloud 整机恢复、飞行模式播缓存、识曲倒计时消费、车载续播、关于页四项/一键导出诊断、自定义外部保存位置备份排除均未在本片真机覆盖。
6. **收尾**：post 快照 `favorites=["你比从前快乐"]`、搜索/最近/识曲计数 0、`lyrics_cache=0`、播放缓存 `[]`、设置默认值、旧 `downloads.json` 与旧版目录文件数不变、导出只保留历史 alias/fingerprint 文件（favorites-* 已删）。
