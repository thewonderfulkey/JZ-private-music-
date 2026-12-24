# HANDOFF · v3-M8-9（2026-12-25，最终候选 `992882c0` / r5）

> 状态：**最终候选 `992882c0`（r5）已完成机器判据、UI、最终 IPA、真机 V3–V9 与清理；独立裁判 **PASS（0 MUST_FIX，风险见 §3）**；见 `evidence/v3-M8-9/judge/`。** 本轮只差证据/文档提交；没有未完成的验收项（风险见下）。
> 分支 `v3/m5-library`；产品 commit `992882c0`（本地导入歌词接 LyricsEngine + G35）；基线 `c8d43074`；版本 `2.5.6 (8)`。
> 证据：`evidence/v3-M8-9/README.md`、`manifest.json`、`ipa/`、`ci/`、`device/final/`、`judge/`。
> 本会话 goal：`goal-81699459-9362-4fd8-9fca-02916bf589c1`（完成前保持唯一活跃；旧会话 `session-da078d17...` 已 done、旧 goal 已 pause；截至写本文件仅本会话 `session-c288b134...` running）。

## 0 本轮目标与边界

- 目标：补完 r14 留下的 M8-9 收尾——修本地导入歌词播放页不显示；最终包上补齐 V1–V9 真机证据；CI UI targeted；证据包 manifest；独立裁判；只出一个最终包。
- 明确不做：不重传/不删除 `Documents/Download_backup` 的 690 个文件；不换证书；不导入旧 675 条；不并发抢手机；不在 UI 另起第二套歌词逻辑。
- 允许/已改：`JZCoreKit` 本地歌词源（`LocalLyricsAdapter`、`SidecarLocalLyricsProvider`、`LyricsEngine` 本地绕过缓存）、`AppContainer+Lyrics.swift`、pbxproj、G35、`LocalLyricsTests`、`test_baseline`、文档与证据。
- 未动：旧 `ios/`、搜索/取流/身份/队列/封面内核、backup 690 个文件、证书。

## 1 最终交付

- 最终包：`evidence/v3-M8-9/ipa/JZ-Music-v2.5.6-992882c-r5-ios-unsigned.ipa`，**6,631,248 B**，SHA-256 **`727B2DA22CCB510AD2A64D312A073B962C39EBE87375CD76D1B99693147D219A`**；audit **16/16**；主二进制 `ded792d70f8a73f7fe01f178526c4047fcc597f4971b32ec4cea150b77044afd` 与 r14 `1fc2272df22b6f7d555929744c43adcaa6a5fe6f33cdd1c33488784d8fc826df` 不同。
- CI（head 均 `992882c0`）：`verify-fast` run #15 / `51636541171` attempt 1 success；`ui-targeted` run #12 / `51638979085` attempt 2 success（49 tests / 0 failures / `TEST SUCCEEDED`）；`ios-v3-ipa` run #5 / `51638047802` attempt 2 success。
- 真机：全能签安装 2.5.6 (8) 成功；最终记录 680、Music 680、Cover 680、Lyrics 662；`Download_backup` 690 / 27,376,735,176 B 未变；测试记录/夹具/`ImportM89` 全部清空；`Documents/Inbox`/`ImportStaging` 不存在；Reduce Motion 已恢复关闭。
- 流水线 run 的排队取消（UI #11、UI #12 attempt 1、IPA #5 attempt 1）是 runner 容量，不是测试失败；最终 success 以 attempt 2 为准。

## 2 本轮完成的关键验证

- **本地歌词**：修复前《마리야 (Maria)》暂无歌词；最终包显示 **60 行 · 本地**；《你还要我怎样》修复前 LRCLIB、现在 **38 行 · 本地**。`LocalLyricsTests` 5、G35（19 红 + 2 绿，共 21 例）、Core 1706/0、适配器 14/0。
- **V3–V9**：V3 无未解决入口；V5 左滑编辑/删除位置与编辑页；V6 保存触发 auto-match 且锁定专辑保留；V7 77 首筛选全选、切筛选 0 选择、删除测试记录清音频/封面/歌词旁车；V8 最终包按住歌手卡截图显示 0.95 缩放 + 0.78 变暗和录屏；V9 本地歌词、空白单击不退/双击退、Reduce Motion 开关与恢复截图。详见 `evidence/v3-M8-9/README.md` §4。
- **最终包重型导入**：相对 r14 只改本地歌词，导入/删除链路未改，3/150/690 证据复用 `device/import/`；最终包复验了系统多选入口（`ImportM89` 六项，1 导入 5 重复）。
- **受控夹具**：`M89 Test *` 五个 3 秒夹具（不同 SHA/title 标签、同歌手同时长）被 `IdentityEngine` 相似度去重为 1 条（不是字节相同）；一次误选 6 个 App JSON + 1 首音频的结果（1 导入、6 JSON 不支持）留在 `import-after-test.log`，该音频就是 V6 夹具；两者最终都已删除。

## 3 风险 / 未验 / 建议

1. **V6 匹配候选质量（中高，历史同型）**：`Someone Like You(Complete version originally performed by Adele)` 是 Kuwo 翻唱版；旧线 v2.4.204/209 已有“冒充原唱的翻唱/版本版一律拒”，v3 `MetadataMatchingLive` 用 `IdentityEngine` 但版本词表未识别这个英文翻唱标题。归类=同类变体/旧能力未迁移。建议下一轮补词表 + IdentityEngineTests + 闸；本轮不改搜索/取流身份门，避免在最终包后临时改码。
2. **V4 右滑**：`G33` 证明结构上只有 trailing；最终包合成右滑无删除但被行按钮当点击。真实手指右滑未单验；建议下一轮用 XCUITest/真实手指复核误触，不改全局 ButtonStyle。
3. **690 重型导入**：最终包未重跑，按导入链路未变复用 r14；未来再改导入链路必须重跑 690。
4. **V9 Reduce Motion**：已做开关/恢复与歌词页截图、代码分支；未做逐帧录屏量测。
5. 本地歌词只解析带时间戳 LRC（现有 662/662 全是 LRC）；纯文本歌词非本轮范围。
6. 最终包用完整 `ios-v3-ipa` workflow（不是 fast IPA）。

## 4 不要碰 / 后续迭代入口

- 不要重传/删除 `Download_backup` 的 690 个文件；不要重新导入旧 675 条；不要换证书；不要并发抢手机。
- 不要把本地歌词挪回 UI 第二套逻辑；继续走 `LyricsEngine`。
- 新会话若迭代 V6 身份门，先读 `evidence/v3-M8-9/README.md` §6、`CHANGELOG.md` v2.4.204/v2.4.209、`Identity.swift` 与 `MetadataMatchingLive.swift`；改完重跑 Core/门/最终包与真机。
- 新会话若迭代 V4 右滑，先用真实手指/AXCUITest 复现，不要改共享全局 ButtonStyle 或 DownloadRow trailing 顺序。
