# HANDOFF · v3-M8-9（2026-12-24 23:26）

> 新会话第一件事：读本文件 + `docs/dev/v3-M8-9-plan.md` + `docs/requirements/2026-12-24-下载导入与歌词交互修复.md`。
> 当前分支 `v3/m5-library`，已提交 HEAD `c29d1f8f`（v2.5.6 build 8）；工作区还有未提交证据/临时文件，源码本轮改动已提交。

## 0 老板最新追加（本轮必须处理）

1. **为什么没有在上下文折叠前新开会话**：已确认是执行疏漏。已把交接规则提到项目 skill 最高优先级（见 `~/.dsh/skills/private-music-dev-loop/SKILL.md` 顶部），新会话必须是在 `Private_music` 工作区分组里由 `ceo_new_session(project:"Private_music", ...)` 创建；不得用 `cwd` 兜底成未分组。
2. **旧版系统层级导入**：老板记得“未重构时有一个版本可以从系统层级导入 App 目录以外的歌，且一次性全部导入”。已查冻结旧线 `ios/JZMusicHelper/Views/DownloadsTabView.swift`：
   - 旧版系统入口是 **多选文件选择器**，不是文件夹选择器：`UIDocumentPickerViewController(forOpeningContentTypes: [.audio, .item], asCopy: true)` + `allowsMultipleSelection = true`（约 2202 行），支持一次选多首，选中 URL 交给旧导入流程（约 2160–2243 行）。
   - 旧版另一个入口是 **App 内文件夹浏览器**（从 `JZ 音乐` 目录里列文件、全选本页、扫描整个 JZ 音乐）——正是本轮老板要求去掉的 UI。
   - 结论：旧版没有“选择文件夹递归导入”。旧版可借鉴并可能移植的是 **系统多选文件 + asCopy:true**（在当前签名下文件会被复制到 Inbox，能工作）；但它不能“选一个目录一次性导入 690 首”，除非系统多选页支持全选，需真机确认。
   - 待决策：是否加系统多选文件兜底；是否加 App 内“只列文件夹、不列歌曲”的目录兜底；还是换通配符/匹配 bundle ID 的签名。老板原话是希望参考旧版方案后给建议。

## 1 已完成

- 代码（提交 `c29d1f8f`）：
  - 导入：ImportSheet 只剩“选择文件夹”单入口；DocumentPickerLive `[.folder]` + `asCopy:false` 单选；`LocalImportSourceLive+Folder` 递归展开；库内就地、库外逐首 staging；测试 +4。
  - 下载 Tab：移除未解决清单前端入口；已完成行 trailing 动作 delete（最右）→ edit（左）；编辑页保存后 `editMetadata` 内自动 `rematch`；批量编辑加“全选/取消全选”；selection 唯一真源 `DownloadSelectionModel`。
  - 点击反馈：全仓去掉 `jzPressSubtle`，Discover 卡片/歌手/歌单/横幅/最近播放/我的歌单入口统一 `.jzPress`；首页三榜仍 `JZRowShell`。
  - 歌词：空白/遮罩/头部双击退出；`LyricLineRow` 距离缩放+透明度；`LyricsList` visualFocus。
  - 闸：G33 R4 改文件夹单入口 + 禁 leading swipe；G33 考试通过；G06/G34 通过。
- 本地：`python tools/gates/run_all.py` → 30 闸 + 30 考试全绿（127.3s）；WSL Core 1697/0（基线 1697）；IPA 审计 16/16；主二进制 `2a7414218f700ff4` 与上一版不同。
- CI（head `c29d1f8f`）：
  - verify-fast run #10 success（gates/adapters/logic）。
  - fast IPA run #11 success；包 `evidence/v3-M8-9/ipa/JZ-Music-v2.5.6-c29d1f8-r11-ios-unsigned.ipa`（6,627,675 B；sha256 `A63E9322B7AC3FC02737D0064F9B264030165691C94E2B8BF5A26531293C85FD`）。
  - ui-targeted run #6 与 dispatch run #7 均 `cancelled`（macos-15 job 排队 15 分钟被取消；plan 成功；非测试失败）。待重跑：可先查 arm64 runner 容量，或经老板同意改用 `macos-15-intel`（fast-ipa 已这样做）。run #7 计划 job 选择 ALL。
- 真机（v2.5.6 build 8 已装并验证）：
  - 已用新 UI“编辑 → 全选 → 删除所选 → 确认”删除 675 条旧下载；`Downloads.json` 记录数 = 0，下载 Tab 空态正常。
  - `Documents/Download_backup` 已推送 **690 个文件 / 27,376,735,176 B（27.38 GB）**；本地与远端逐文件大小校验通过（`evidence/v3-M8-9/device/backup_remote_verify.json`）。
  - 系统文件夹选择器在 JZ 音乐→Download_backup 和外部 VLC 都试过：点“打开”不触发 `didPick`；`诊断/import.log` 只有 `picker.presented types=folder`，无 callback；`.fileImporter` 文件夹选择同样不返回。已恢复：关闭弹层，停在下载 Tab 空态，手机连接正常。

## 2 关键发现（导入阻塞的根因）

- 全能签签名后 App 的 entitlements：
  - `CFBundleIdentifier = com.jz.musichelper`
  - `application-identifier = 9FTC7XBR6A.nsk-1666.v-team.cn`
  - 只有 1 个证书 profile（`9FTC7XBR6A_4BF52684E61DC9A833C5B75B455B84EB`），无法切换通配符 profile。
- 这是 Files 选择器的**签名 App ID 不匹配**：文件 `asCopy:true` 因复制到 Inbox 可用；文件夹只能就地安全书签，`fileproviderd` 解析失败，picker 回调为空（与 `VoidyWay/FilePickerFixer` README 记载一致）。因此不是 `asCopy:false` 单选逻辑的 bug，也不是用户没点中“打开”。
- 结论：**在当前全能签签名下，任何系统文件夹选择器（UIKit 或 SwiftUI fileImporter）都无法返回目录**。要真机导入 690 首，必须选：
  - A. 加 App 内目录兜底（只列文件夹，不列歌曲；老板最初说“不再使用 app 内文件夹导入”，需重新确认）；
  - B. 换通配符或匹配 `com.jz.musichelper` 的证书重签；
  - C. 移植旧版系统多选文件选择器（可导入 App 外文件；但“一次选 690 个文件”是否支持全选需真机验证，不能算目录递归导入）。

## 3 待办（按顺序）

1. 向老板汇报旧版方案发现，按老板选择落码；若要加兜底，必须先更新需求/计划，不得违背“单一路径/不展示 App 内歌曲列表”的原始要求，除非老板明确同意作为签名限制下的兼容兜底。
2. 修复或确定导入方式后，继续真机：导入全部 690 首，验证内嵌歌名/歌手/专辑/封面/歌词、重复/失败报告；验证下载 Tab 其余 7 项 + 歌词双击/滑动 + 全局点击反馈。
3. CI：重跑 ui-targeted（解决 macos-15 排队取消）；必要时更新 UI 测试期望（新增用例 49 条）。
4. 更新 `docs/dev/v3-M8-9-plan.md` 状态、证据包 `evidence/v3-M8-9/`、独立裁判 PASS；最终只发一个最终包；所有未验项如实写。

## 4 不要重复/不要碰

- **不要重新传 690 个文件**（已在手机 `Documents/Download_backup`，不要再次走 25.5GB 传输）。
- 不要删除 `Documents/Download_backup`；不要重新导入旧 675 条（已删）。
- 不要用 `cwd` 建未分组会话；新会话必须 `ceo_new_session(project:"Private_music", ...)` 并核对返回的 `workspaceId`。
- 不要为绿放宽 G33/G06，不恢复 App 内歌曲列表/未解决前端入口（除非老板明确改变验收）。
- 旧 `ios/` 冻结只读；不要写它。
- 手机当前连接正常；设备操作只留给一个 agent，避免并发抢手机。
