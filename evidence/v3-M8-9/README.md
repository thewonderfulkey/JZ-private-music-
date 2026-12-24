# v3-M8-9 证据（2026-12-25 · 最终包 `992882c0` / r5）

> 状态：**PASS**（独立裁判 **PASS**，0 MUST_FIX；机器判据、最终 IPA、UI targeted run #12 attempt 2、真机 V3–V9 已齐；非阻断风险与文档更正见 §6/§9）。
> 需求：`docs/requirements/2026-12-24-下载导入与歌词交互修复.md`
> 计划：`docs/dev/v3-M8-9-plan.md`
> 分支：`v3/m5-library`；基线 `c8d43074`；最终产品提交 `992882c0`；版本 `2.5.6 (8)`。

## 0 本轮范围与边界

- 承接 r14（`71ef224e`）的 C 方案真机成果：3 首 / 150 首 / 690 文件全选导入，690 → 导入 680、跳过重复 8、失败 2（两个 JSON 不支持）；封面 680、歌词 662；`Download_backup` 690 / 27,376,735,176 B 未变。
- 本轮新增：**本地导入歌词接入既有 `LyricsEngine`**（`LocalLyricsAdapter` + `SidecarLocalLyricsProvider`，读 `Download/Lyrics/<基名>.lrc`；本地曲目绕过/不写网络词缓存；播放页来源显示「本地」），并在新最终包上完成 V3–V9、CI、证据包。
- 明确不做：不重传/不删除 `Documents/Download_backup` 的 690 个文件；不换证书；不导入旧 675 条；不并发抢手机；不另起 UI 第二套歌词逻辑。
- 允许改：`ios-v3/Packages/JZCoreKit/**`、`JZMusicUI/JZFeatures/Player/**`、`ios-v3/App/AppContainer*.swift`、pbxproj、`tools/gates/g35*`、`tools/gates/run_all.py`、`tools/dev/test_baseline.txt`、`docs/**`、`evidence/**`。
- 未动：旧 `ios/`（冻结闸）、搜索/取流/身份/队列/封面内核、690 个 backup 文件、证书。

## 1 机器判据

| 判据 | 结果 | 证据 |
|---|---|---|
| 静态闸 + 考试 | **31 道闸 + 31 场考试全绿**（G35 新增 + G35 考试；G35 考试 19 红 + 2 绿（共 21 例）） | [local-gates-31.log](ci/local-gates-31.log) |
| Core/Domain | **1706 / 0 failures**（基线 1706；`LocalLyricsTests` +5） | [local-logic-1706.log](ci/local-logic-1706.log) |
| 适配器 | **14 / 0** + 假绿自检 | 同上 `verify.sh --logic-only` |
| CI verify-fast | **run #15（`51636541171`）attempt 1 success**，head `992882c0`，gates/logic/adapters 三 job 全 success | [run](ci/verify-fast-992882c-run.json)、[jobs](ci/verify-fast-992882c-jobs.json)、[logs](ci/logs/verify-fast-992882c/) |
| CI UI targeted | `ios-v3-ui-targeted` **run #12（`51638979085`）attempt 2 success**；计划选 ALL 49 条；`Executed 49 tests, with 0 failures`、`TEST SUCCEEDED` | [run](ci/ui-targeted-final-run.json)、[jobs](ci/ui-targeted-final-jobs.json)、[result](ci/ui-targeted-final-result.json)、[log](ci/ui-targeted-final.log) |
| 最终 IPA | `ios-v3-ipa` **run #5（`51638047802`）attempt 2 success**，head `992882c0`；artifact `17791017205` | [run](ci/final-ipa-run.json)、[jobs](ci/final-ipa-jobs.json)、[artifacts](ci/final-ipa-artifacts.json) |
| 独立裁判 | 待 §9 回填 | [judge/](judge/) |

CI UI targeted 的排队取消记录：run #11（`51636541180`）和 run #12 attempt 1 都在 queued 15 分钟后被 GitHub 取消、**没有跑任何测试**（[run11](ci/ui-targeted-run11-cancelled-run.json)、[run12 attempt1](ci/ui-targeted-run12-attempt1-cancelled-run.json)）；run #12 attempt 2 才在 runner 上执行。最终 IPA run #5 attempt 1 同样因排队取消后 `rerun-failed-jobs`（[attempt1](ci/final-ipa-attempt1-cancelled-run.json)），attempt 2 成功。

> `ci/` 里还保留更早迭代的 verify-fast/ui-targeted 本地日志与 run JSON（旧 commit），它们是历史留档，不参与最终判据；最终判据以本节的 `verify-fast-992882c-*`、`ui-targeted-final-*`、`final-ipa-*`、`local-*` 为准。

## 2 最终包与安装

- 包：`JZ-Music-v2.5.6-992882c-r5-ios-unsigned.ipa`，**6,631,248 B**，SHA-256 **`727B2DA22CCB510AD2A64D312A073B962C39EBE87375CD76D1B99693147D219A`**；[IPA](ipa/JZ-Music-v2.5.6-992882c-r5-ios-unsigned.ipa)、[CI audit](ipa/ipa-audit-r5.json)、[本地 audit](ipa/ipa-audit-r5-local.json)。
- audit 16/16 通过；主二进制 21,914,928 B，SHA-256 `ded792d70f8a73f7fe01f178526c4047fcc597f4971b32ec4cea150b77044afd`；r14 二进制 21,903,712 B / `1fc2272df22b6f7d555929744c43adcaa6a5fe6f33cdd1c33488784d8fc826df`；身份闸确认两包不同（[identity](ipa/identity-r5-vs-r14.txt)）。
- 全能签安装：`Installation succeed` + `launched com.jz.musichelper`（[install-r5.log](device/final/install-r5.log)）；设备识别版本 **2.5.6 (8)**（[app-version-r5.json](device/final/app-version-r5.json)）。证书未更换。
- 装前/装后与最终状态：[state-before-install.json](device/final/state-before-install.json)、[after-install-state.json](device/final/after-install-state.json)、[final-state.json](device/final/final-state.json)、[records-before-install.json](device/final/records-before-install.json)、[final-records.json](device/final/final-records.json)。

## 3 本地歌词修复（真机前后）

- 前：r13/r14 的《마리야 (Maria)》记录已有 1342 字本地旁车歌词，但播放页显示“暂无歌词（词源没有收录）”（[旧截图](device/import/27-lyrics-direct.png)）；另一首《重返地球》在 r14 装新包前也显示“暂无歌词”（[before-r14](device/final/before-r14-return-to-earth-no-lyrics.png)）。
- 后（最终包）：Maria 显示 **60 行 · 本地**（[v9-maria-local-lyrics](device/final/screenshots/v9-maria-local-lyrics.png)）；《你还要我怎样》显示 **38 行 · 本地**（[v9-local-lyrics-source](device/final/screenshots/v9-local-lyrics-source.png)，r14 时是 35 行 · LRCLIB）。来源标签均为「本地」。
- 实现：`LyricsSourceID.local`；`LocalLyricsAdapter`（`LyricsParsing.lrc`，走 `LyricsEngine` 的同一身份闸/选词）；`SidecarLocalLyricsProvider`（TrackID → 下载记录 → `LocalLibraryPolicies.Writeback.lyricsSidecarPath` → `FileStore`）；`LyricsEngine` 本地曲目绕过并禁止写入 4h 网络词缓存；`AppContainer+Lyrics.swift` 装配本地 + 网络六源；`LyricsPane` 来源 `local → 本地`。
- 测试/闸：`LocalLyricsTests` 5 条；G35（19 红 + 2 绿，共 21 例）；`test_baseline=1706`。[REPEAT-OFFENSES](../../docs/ios/REPEAT-OFFENSES.md) 第 68 行。历史查重归类：**同类变体（旧线 `4e9b09d9` 本地歌词优先能力未迁移到 v3 `LyricsEngine`）**。

## 4 V3–V9 真机逐条（最终包）

| 项 | 验收 | 最终包证据 | 结论 |
|---|---|---|---|
| V3 | 下载 Tab 搜索框后无「未解决清单」入口 | [v3-downloads-no-unresolved](device/final/screenshots/v3-downloads-no-unresolved.png)；`DownloadsUITests.testDownloadsHasNoUnresolvedEntry`（UI 49 条子集） | 通过 |
| V4 | 下载行只 trailing，任何行无 leading 删除 | `G33 R1/R2`（代码只 `.swipeActions(edge: .trailing)`）；左滑截图见 V5；合成右滑**未出现删除**（[v4-right-swipe-old-hid-drag](device/final/screenshots/v4-right-swipe-old-hid-drag.png)，但被行按钮识别为点击打开播放器，见 §6 风险） | 通过（negative 有结构闸；真实手指右滑单列风险） |
| V5 | 左滑按钮：删除最右、编辑（铅笔）在左；可打开编辑 | [v5-left-swipe-edit-delete](device/final/screenshots/v5-left-swipe-edit-delete.png)、[v5-metadata-editor](device/final/screenshots/v5-metadata-editor.png)；UI `testSwipeEditSitsLeftOfDelete` | 通过 |
| V6 | 保存手填信息后自动匹配；手填/锁定字段不被覆盖；匹配用改后记录值 | 前：[v6-before-record](device/final/v6-before-record.json)（`source=local-import`、`locked=[]`）；后：[v6-after-record](device/final/v6-after-record.json)（`source=auto-matched, matchedPlatform=kuwo, matchedID=326236480, locked=["album"]`，album `那叫albumtest` 保留）；[编辑前](device/final/screenshots/v6-editor-before.png)、[填专辑](device/final/screenshots/v6-editor-album-filled.png)、[保存后行](device/final/screenshots/v6-after-save.png)、[保存后锁定态](device/final/screenshots/v6-editor-after-save.png)；`WritebackBatchTests` 7/0（含改后值查询/锁定/保存即匹配） | 通过（锁定与匹配触发）；候选质量见 §6 风险 |
| V7 | 编辑态全选只选当前筛选结果；筛选变化剪枝；删除同时清音频/封面/歌词旁车 | 周杰伦 77 首筛选 → 编辑 → 全选显示 **已选 77 首**（[v7-select-all-filtered-77](device/final/screenshots/v7-select-all-filtered-77.png)）；切到林俊杰 → **已选 0 首**（[v7-filter-change-prunes-selection](device/final/screenshots/v7-filter-change-prunes-selection.png)）；实测删除 M89 Test 3 前 682/682/681/663、删后 681/681/680/662（[before](device/final/after-v7-import-state.json)、[after](device/final/after-delete-m89-state.json)）；删除确认 [v7-delete-confirm](device/final/screenshots/v7-delete-confirm.png)、[v7-after-delete-m89](device/final/screenshots/v7-after-delete-m89.png)；最后测试记录删除 [v7-someone-delete-confirm](device/final/screenshots/v7-someone-delete-confirm.png)、[v7-after-delete-someone](device/final/screenshots/v7-after-delete-someone.png)；r14 已做过 150 条多选删除并清旁车 | 通过 |
| V8 | 我的歌单/最新单曲/歌手/歌单广场/横幅/最近播放统一 `.jzPress`，无 `jzPressSubtle` | `G33 R10`；真机按住周杰伦歌手卡：[按下前](device/final/screenshots/v8-press-before.png) / [按住中 0.95 缩放 + 0.78 变暗](device/final/screenshots/v8-press-during.png) / 松开后进入歌手页（[v8-press-after](device/final/screenshots/v8-press-after.png)）；录屏 [v8-click-feedback-artist2.mp4](device/final/recordings/v8-click-feedback-artist2.mp4) | 通过 |
| V9 | 本地歌词来源；空白单击不退/双击退；当前行突出、邻行渐小渐淡；Reduce Motion 不缩放/不乱跳 | 本地歌词来源与前后见 §3；[空白单击仍在歌词](device/final/screenshots/v9-blank-single-stays.png)、[空白双击回封面](device/final/screenshots/v9-blank-double-returns.png)；[Reduce Motion 开](device/final/screenshots/rm-motion-on.png)、[开着时的本地歌词页](device/final/screenshots/v9-reduce-motion-lyrics.png)、[已恢复关](device/final/screenshots/rm-restored-off.png)；`LyricLineRow` Reduce Motion 时 scale 固定 1、`LyricsList` 用无动画滚动；见需求/`PlayerUITests` 与 G35 | 通过（动画未逐帧量测，见 §6） |

## 5 受控测试数据与清理（最终包）

- 预置 6 个夹具（全部仅放 `Documents/ImportM89`；未碰 `Download_backup`）：5 个 `M89 Test *.flac`（带封面/LRC）+ 1 个 `Someone Like You.flac`（无专辑/封面）。见 [fixtures-pushed.json](device/final/fixtures-pushed.json)、[fixtures-import-folder.json](device/final/fixtures-import-folder.json)。
- 最终包系统多选文件入口：ImportSheet 只有「选择文件」[v6-import-sheet](device/final/screenshots/v6-import-sheet.png)；选择器内 ImportM89 六项 [v7-picker-importm89-folder](device/final/screenshots/v7-picker-importm89-folder.png)、全选 [v7-importm89-select-all](device/final/screenshots/v7-importm89-select-all.png)、打开 [v7-import-result](device/final/screenshots/v7-import-result.png)（导入 1、跳过重复 5）。
- 说明 1（V6 夹具来源）：一次误选把 6 个 App JSON 一起送进导入，结果 1 首音频导入、6 个 JSON 报不支持（[import-after-test.log](device/final/import-after-test.log)，`import.done imported=1 dup=0 fail=6`）；未损坏任何库内数据，`Someone Like You` 正好作为 V6 夹具。该记录被 V6 编辑并自动匹配后，与 M89 Test 3 一并由批量编辑删除。
- 说明 2（V7 测试夹具）：5 个 M89 夹具同为 54,779 B、各自不同 SHA-256 与 title 标签（artist/album/时长/歌词相同）；去重走 `LocalDedupe` → `IdentityEngine.verdict`，歌名仅差一位数字被判 same，因此导入只落 1 条（`import.done imported=1 dup=5 fail=0`，[import-after-v7.log](device/final/import-after-v7.log)），**不是文件字节相同**。最终包多行“全选/筛选剪枝”用 77 首真实筛选行验证（只验证选择，不删除），实际删除/旁车清理用测试记录验证；r14 已有 150 条多选删除旁车证据可复用。UI `testEditModeSelectAllSelectsVisibleRows`、`testEditModeMultiDeleteNeedsConfirm` 覆盖多选/确认。
- 清理：`ImportM89`、根目录 6 个夹具文件全部移除，`Inbox`/`ImportStaging` 不存在（[fixture-cleanup.json](device/final/fixture-cleanup.json)）；最终无测试记录（[final-state.json](device/final/final-state.json) 680 条、[final-downloads-680](device/final/screenshots/final-downloads-680.png)），`Download_backup` 690 / 27,376,735,176 B 未变。

## 6 未验 / 风险

1. **V6 自动匹配候选质量（历史同型：旧能力未迁移）**：`Someone Like You` 夹具无专辑/封面，保存后 Kuwo 匹配到的是“Complete version originally performed by Adele”翻唱候选（时长 4:47 vs 本地 4:45），标题随候选改写；锁定专辑 `locked=["album"]` 与手填值确实保留。**§0-B 查重**：`CHANGELOG.md` v2.4.204（“冒充原唱的翻唱/版本版一律拒”）和 v2.4.209（男声翻唱被版本闸拦）已有同类规则；v3 `MetadataMatchingLive` 确实复用 `IdentityEngine.verdict`，但其版本词表未识别 `Complete version/originally performed` 这类英文翻唱标题，因此判为 `isSame`。归类=**同类变体 / 旧能力未迁移到 v3 身份门词表**。本轮没有改匹配词表（会改变搜索/取流身份门，超出 M8-9 已确认改动范围，且不能在最终包后临时改码）；建议下一轮补版本词 + IdentityEngineTests + 闸。匹配触发/锁定/改后值查询口径本身已验证通过。另：真机证据只证明这三项；记录级 `coverURL` 写回未在真机证明（保存后行封面仍可能是兜底展示），封面合并仅由 `WritebackBatchTests` 单测覆盖；裁判已把它登记为非阻断边界。
2. **V4 合成右滑**：`phone_driver` 和旧 `pymobiledevice3 ... hid drag` 两种合成右滑都未出现删除，但被行按钮识别为点击、打开了播放器；真实手指右滑尚未单独验。验收的 negative leading delete 由 G33 结构闸钉死；建议下一轮用真实手指/XCUITest 复核误触是否需要收窄行命中，不改全局 ButtonStyle。
3. **690 重型导入未在最终包重跑**：最终包相对 r14 只改本地歌词（导入/删除链路未改），因此 V1/V2 的重型 3/150/690 证据复用 r14；最终包复验了系统多选入口（`ImportM89` 6 项、1 导入 5 重复）和本地歌词。若后续再改导入链路，必须重跑 690。
4. **V9 Reduce Motion 行为验证深度**：已完成系统开关打开/恢复与歌词页截图；`LyricLineRow`/`LyricsList` 的 reduceMotion 分支有代码和自动化证据，但未做逐帧录屏量测。
5. 本地歌词只支持带时间戳 LRC（现有 662/662 全是 LRC）；纯文本无时间戳歌词不在本轮范围。
6. 最终包由完整 `ios-v3-ipa` workflow 产出（不是 fast IPA）；CI UI targeted 排队取消不构成测试失败，最终以 run #12 attempt 2 为准。

## 7 复现命令

```bash
# 本地（同一产品 commit 992882c0）
python tools/gates/run_all.py
# WSL Swift 6.0.3:
bash tools/dev/verify.sh --logic-only
# 最终包包内核验：audit 16/16
python tools/dev/audit_ipa_v3.py --ipa evidence/v3-M8-9/ipa/JZ-Music-v2.5.6-992882c-r5-ios-unsigned.ipa --out /tmp/audit-r5.json
python tools/ios/check_ipa_identity.py --new evidence/v3-M8-9/ipa/JZ-Music-v2.5.6-992882c-r5-ios-unsigned.ipa --against evidence/v3-M8-9/ipa/JZ-Music-v2.5.6-71ef224-r14-ios-unsigned.ipa
```

CI 运行：`ios-v3-verify-fast` #15、`ios-v3-ui-targeted` #12 attempt 2、`ios-v3-ipa` #5 attempt 2，全部 head `992882c0`。

## 8 相关文档

- 需求：`docs/requirements/2026-12-24-下载导入与歌词交互修复.md`
- 计划：`docs/dev/v3-M8-9-plan.md`
- 重复错误：`docs/ios/REPEAT-OFFENSES.md` #65–#68
- FR 追溯：`docs/requirements/FR-TRACE.md`（M8-9 节）
- 独立裁判：`evidence/v3-M8-9/judge/`

## 9 独立裁判

- **结论：PASS，0 MUST_FIX**（[judge-m8-9.md](judge/judge-m8-9.md)、[verdict.json](judge/verdict.json)）。
- 裁判独立核对：HEAD/产品树；最终 IPA 6,631,248 B / sha256 `727B2DA2…`；主二进制 `ded792d7…` ≠ r14 `1fc2272d…`；最终 IPA 二进制含 `LocalLyricsAdapter` / `SidecarLocalLyricsProvider` / `LocalLyricsSource` 符号（r14 为 0）；audit 16/16；Maria / 你还要我怎样 本地歌词前后截图；verify-fast #15、UI #12 attempt 2（49/0/`TEST SUCCEEDED`）、IPA #5 attempt 2；最终 680 条记录 / Music 680 / Cover 680 / Lyrics 662、backup 690 / 27,376,735,176 B、测试数据清空；当时 manifest 220 文件哈希/尺寸全匹配。
- 裁判的非阻断风险：V6 翻唱候选（旧线 v2.4.204/209 身份能力未迁移；需老板知悉，下一轮补版本词/排序）；V6 真机未证明记录级 `coverURL` 写回；V4 真实手指右滑未验；690 重型导入复用 r14；Reduce Motion 未逐帧量测；本地歌词只支持带时间戳 LRC。
- 裁判指出的文档更正已落实：G35 考试 **19 红 + 2 绿（共 21 例）**；`REPEAT-OFFENSES` #68 改为最终包真机已验证；纠正“M89 夹具字节相同”的措辞为“身份/去重判定为 same”。
- **最终 PASS 以本报告和 `manifest.json` 的 judge 段为准。**
