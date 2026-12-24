# HANDOFF · v3-M8-9（2026-12-25 01:18，交接）

> 新会话第一件事：读本文件 + `docs/dev/v3-M8-9-plan.md` + `docs/requirements/2026-12-24-下载导入与歌词交互修复.md`。
> 分支 `v3/m5-library`，本文件写入时 HEAD `2a80affa`（docs/evidence：C 方案真机 3/150/690 证据与 HANDOFF；其前代码提交 `71ef224e`）。代码/文档/证据已 commit/push；之后若再改本 HANDOFF 会有一次纯文档提交，以 `git log` 为准。工作区仍有大量历史未跟踪文件，不要 add。
> 本会话 goal：**已 pause**（id `goal-03bb0d8e-ac9b-4f48-ad4c-92d1531e305e`，revision 2，phase `paused`，activation `disarmed`）；新会话先确认旧会话已停，同一任务只允许一个活跃会话。

## 0 本轮目标与边界

- 老板拍板 **C 方案**：系统导入改回「多选文件 + `asCopy: true`」单一入口；**不走 B（换证书）**；彻底解决并防复发，再继续 M8-9 690 首、V1–V9、CI、证据包、独立裁判。
- 明确不做：不重传/不删 `Documents/Download_backup` 的 690 个文件；不导入旧 675 条；不换证书；不重做 App 内歌曲列表/文件夹递归/未解决前端入口；不并发抢手机。
- 允许改：`ios-v3` 导入/下载删除链路、`tools/gates/g33*`、`tools/dev/test_baseline.txt`、`docs/requirements/2026-12-24-*`、`docs/ios/REPEAT-OFFENSES.md`、`docs/dev/v3-M8-9-plan.md`、`evidence/v3-M8-9/**`。未动：搜索/取流/身份/播放内核、旧 `ios/`、690 个源文件、证书。

## 1 已完成（按时间）

1. **历史查重（§0-B）**：关键词选择器/asCopy/导入/664；命中 `CHANGELOG.md` v2.4.49（系统选择器主入口 + Inbox/tmp 清理）、v2.4.51（664 首 245 失败因 tmp 约 1 分钟被清；回调先抢 `ImportStaging`，40 秒预算 + 连续 5 个 ENOENT）、v3 `7077766f`（asCopy:true 但保留 App 内列表）、`c29d1f8f`（改成 `.folder`+`asCopy:false`）。归类=**同类变体/设计回归（旧问题复发）**；写进需求 §5、G33、REPEAT-OFFENSES 第 65 行。
2. **判据先红后绿**：需求 V1/V2/§3/§4 更新；G33 R4/考试重铸；WSL Core 1697→1699（抢取预算/熔断 + Inbox/tmp 判定）；静态闸 `run_all.py` **30 闸 + 30 考试全绿**；`test_baseline` 1699。
3. **C 方案代码**（commit `11c3e3c3`）：
   - `FilePicking.pickAudioFiles()`/`LocalLibrary.pickFiles()`/`LocalLibraryModel.pickFiles()`/`ImportSheet` 唯一入口（标识 `import.section.files`/`import.pickFiles`）。
   - `DocumentPickerLive`：`UIDocumentPickerViewController(forOpeningContentTypes: [.audio, .item], asCopy: true)` + `allowsMultipleSelection = true` + `shouldShowFileExtensions = true`；禁 `.folder`/`asCopy:false`/单选。
   - `LocalImportSourceLive+Folder.swift` → `+Files.swift`：picker URL 一律 `.externalStaged`/`.picker`，不递归文件夹、不判库内；`Inbox` 不进行库扫描；逐首开/关 security scope；抢取 40s/连续 5 ENOENT；成功/取消后清理 Inbox/tmp 临时副本（只匹配 `Documents/Inbox` 与 tmp，`Download_backup` 永不匹配）。
   - `LocalLibraryServing` 移除 `appFolderAudioFiles`/`claimAppFolderFiles`；`ImportEngine.performPickedImport` 直接 `runBatch(inPlace: [], externalURLs: ..., ...)`。
   - `LocalImportCopy`/UI 文案改为“选择文件/多选文件”，UI 测试标识同步。
4. **真机 11c3e3c3 / r12 包 3 首**：系统 picker 回调 3 首，`import.done imported=3`；Inbox/ImportStaging 不存在；`Download/Music` 3；`Download_backup` 690 未动。证据 `evidence/v3-M8-9/device/import/`。
5. **发现并修复封面丢失**（commit `e02bcdb7`）：
   - 现象：3 首 FLAC 本地确有 32817 B 内嵌封面，记录 `coverURL=nil`、日志 `import.cover-data-missing`。
   - 根因：`finishExternal` 先 `commitNew`（move staging 到 Download/Music），再按原 staging 路径读封面 → 文件已不在。
   - 修复：commit 前读取封面字节；新增 `ImportEngineTests.testCoverBytesAreReadBeforeCommitMovesStagingFile`（事件序 cover<commit）；REPEAT-OFFENSES 第 66 行。WSL Core 1700/0。
   - 真机 e02bcdb7 / r13：3 首重导 **covers=3**；随后 150 首 **imported=150、covers=150、with_lyrics=136**，Inbox/ImportStaging 不存在，`Download/Music` 150、`Download_backup` 690；日志 150 条 `acquire.temp-cleanup ... ok`、`import.done imported=150 ... fail=0`。证据 `evidence/v3-M8-9/device/import/import-after-150.log`、`records-after-150.json`、`Downloads-after-150.json`、`15/16` 截图。
6. **发现并修复删除旁车残留**（commit `71ef224e`）：
   - 现象：删 150 条测试记录后 `Download/Music=0`，但 `Download/Cover=150`。
   - 根因：`DownloadEngine.delete` 只删 `localPath` 音频，不删 `Download/Cover/<base>.jpg`、`Download/Lyrics/<base>.lrc`。
   - 修复：按 `item.fileName` 同步删两类旁车；新增 `DownloadEngineTests.testDeleteRemovesAudioAndSidecars`；REPEAT-OFFENSES 第 67 行；需求 V7 补“删除清理旁车”；WSL Core 1701/0（基线 1701）。
7. **CI**：
   - `11c3e3c3`：verify-fast 全绿（run 51620120068）；fast IPA success（run 51620230557，包 r12）。
   - `e02bcdb7`：fast IPA success（run 51624766418，包 r13，sha256 `82CEA744...`）；verify-fast logic 因 macOS 容量 cancelled（gates/adapters 绿）；UI 因新 push concurrency 取消。
   - `71ef224e`：verify-fast **success**（run 51629268624），fast IPA **success**（run 51629269317，包 `JZ-Music-v2.5.6-71ef224-r14-ios-unsigned.ipa`，sha256 `BFF4E71D920E35EA6CEE12FA54023E7A27EB9F34BE2698E4B5DCC4A7E134A20B`）；UI targeted run 51629268608 仍 **queued**。
8. **最终候选包 r14 已安装真机并完成 C 路径验证**：
   - 删除 3 条旧记录：Music 0、Cover 0、Lyrics 删掉 3 条（另有 133 条旧包删除残留歌词已手动清掉）。
   - 重新导入 150 首：`records=150、covers=150、import.done imported=150`；删除后 `Download/Music=0、Cover=0、Lyrics=0`（最终包验证删除旁车修复）。
   - 删除测试目录 `Documents/Import150`（150 个文件；只删测试文件夹）。
   - **690 文件（Download_backup 全选）**：界面报告 **导入 680 首、跳过重复 8 首、失败 2 首**；两个失败是 `copy-manifest.json`/`hash-verify-report.json`（不支持 .json），合计 690，无截断。记录 **680**（全部有歌名/歌手）、`Download/Music 680`、`Download/Cover 680`、`Download/Lyrics 662`；`import.log`：`acquire.done files=688 fail=2 missed=0 early=false`、`import.done imported=680 dup=8 fail=2`；`Documents/Inbox`/`Cache/ImportStaging` 不存在；`Download_backup` **690 / 27,376,735,176 B 未变**（`backup-after-690.json`）。
   - 证据：`evidence/v3-M8-9/device/import/36-picker-selected-690.png`、`37-after-open-690-30s.png`、`import-after-690.log`、`records-after-690.json`、`Downloads-after-690.json`、`backup-after-690.json`。
   - 设备当前：r14 包，App 停在导入结果页（680/8/2），下载列表 680 条，Inbox/Staging 空，Download_backup 690 未动；无 Import150 目录。
9. 过程已验证（r13 包）：左滑编辑在删除左边（截图 23）、点编辑打开 MetadataEditor（截图 24）、点行起播并打开播放页（截图 25，封面正常）、V9 手势（直接 RSD 快速双 tap 封面进歌词 27、空白单 tap 不退 28、空白双 tap 退出 29）。**本地歌词未显示，见 §2**。

## 2 未完成 / 风险 / 未知

- **本地导入歌词在播放页不显示**：记录 `fileTruth.lyrics` 有 1342~1427 字、MetadataEditor 可见，但 `LyricsEngine` 只走网络词源/缓存，没有本地歌词源；截图 27 显示“暂无歌词（词源没有收录）”。这是 M8-9 V2/V9 的实质缺口。建议下一轮先新增本地歌词适配器（读 `fileTruth.lyrics`/`Lyrics/<base>.lrc`，走同一 `LyricsEngine` 身份闸），不要在 UI 另起第二套；修完重跑 3/150/690（690 实测 30 秒级，可重跑，但绝不重传/删 backup）。
- V3（未解决入口）、V4（右滑无删除，已左滑截图）、V5（编辑入口，已开编辑器）、V6（保存后自动匹配）、V7（最终包全选删除旁车已验）、V8（全局点击反馈）、V9 视觉（渐小渐淡/Reduce Motion）尚未全部在最终包逐条取证；V3/V8 以及 V6 需要补截图/记录。
- 证据包/独立裁判未做；`evidence/v3-M8-9/manifest.json` 尚无；`docs/requirements/FR-TRACE.md` 未回填 M8-9。
- UI targeted 仍 queued（共享组件变更 → 映射 ALL 49 条，可能耗时长）。`71ef224e` 的 CI 证据（run/jobs JSON）尚未落盘到 `evidence/v3-M8-9/ci/`；当前 `ci/verify-fast-run.json` 还是 `11c3e3c3` 旧版。
- 旧 `11c3e3c3`/r12、`e02bcdb7`/r13 均不是最终交付包；最终候选以 `71ef224e` 或“修本地歌词后的新 commit”为准。

## 3 下一步（按序）

1. 先决定/处理本地歌词缺口（建议做，走 LyricsEngine 适配器 + 单测；修完 dispatch fast IPA 重装）。如果老板接受本包暂不含本地歌词，则直接以 `71ef224e` 为最终候选。
2. 收 CI：`71ef224e` UI targeted（51629268608）等绿；抓 run/jobs JSON 到 `evidence/v3-M8-9/ci/`；verify-fast/fast IPA 已 success。若重包，重新收最终 commit 的 CI。
3. 在最终包上补 V3–V9 真机逐条取证：未解决入口不存在、右滑无删除、左滑编辑在右、编辑保存后自动匹配、全选删除清理旁车、全局点击反馈、歌词双击/滑动/视觉（给本地歌词或在线有词歌曲）、Reduce Motion。
4. 最后：提交证据包 `evidence/v3-M8-9/manifest.json`（criteria + git + CI + device + recordings/unverified）、更新 plan/FR-TRACE/需求 §6，独立裁判盲审 PASS；**最终只发一个最终包**，不往群里发中间包。
5. 交接：按 0-A 先 pause goal → 写本 HANDOFF → `ceo_new_session(project:"Private_music", text:"【承接上一轮】先读 docs/dev/HANDOFF.md …")` → 核对返回 `workspaceId`。只允许在 Private_music 工作区分组新开；找不到工作区就停下告诉老板。

## 4 不要重复 / 不要碰

- 不要重传/删除 `Documents/Download_backup` 的 690 个文件（27,376,735,176 B；`evidence/v3-M8-9/device/backup_remote_verify.json` 与 `backup-after-690.json`）。
- 不要重新导入旧 675 条；不要删除 `Download_backup`；不要碰用户其它 Documents 文件。
- 不要换证书/pipeline 的 `items[0]`；不要写死全能签 IP；手机与电脑同 Wi-Fi，地址用 `qn_sign.py check` 自动发现。
- 不要恢复 `.folder`/`asCopy:false`/单选/App 内歌曲列表；不要放松 G33 R4/考试；不要为绿改断言。
- 不要把本地歌词塞进 UI 第二套逻辑；如果修，走 `LyricsEngine` 适配器/身份闸。
- 设备操作只能一个 agent 串行，不要并发抢手机。

## 5 交接状态

- 本会话 goal id `goal-03bb0d8e-ac9b-4f48-ad4c-92d1531e305e` 已按 0-A 设为 **paused**（revision 2，phase paused，activation disarmed）；本轮不再新建 goal。
- 旧会话只发最后一条收尾消息，不再执行工具调用。新会话先在 Private_music 工作区分组接续（`ceo_new_session` 已按规则核对 `workspaceId`）。
