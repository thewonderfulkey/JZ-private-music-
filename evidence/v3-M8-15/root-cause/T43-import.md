# T43 根因：导入延迟（1.5s 等待）与「备份全部音乐」无法导入（选择器 Inbox 同名残留）

- 来源：老板 2026-12-27 11:07 反馈；基线 r22（2.5.11 (14) `52782929`，手机 iPhone15,4 / iOS 27.2.1，USB 在线）。
- 真机操作全部走 `tools/dev/phone_driver.py`（HID 真点击 + 截图，lease `m815`）；截图在 `evidence/v3-M8-15/device/`。

## 一、延迟（约 2s）

- 录屏/截图：下载 Tab（空态）→ 点左上「…」→ 菜单出现（`m815-03-menu.png`）→ 点「导入本地音乐」。
  间隔截图：0.1s / 0.5s / 1.0s 仍在下载页（`m815-04..06`），约 2.6s 选择器才出现（`m815-08`）；
  墙钟 mtime：11:27:44（t1）→ 11:27:48（t5）出现「我的 iPhone」。
- 代码：`DocumentPickerLive.pickAudioFiles()` 先 `await Self.waitForTransientOverlaysToDismiss()`：
  把 `scene.windows` 里**所有** `windowLevel > .normal`、可见、有 rootVC 的窗口当成“菜单窗口”（键盘 / 文本特效 /
  系统常驻窗口同样满足），一直 30ms 轮询到 `TimeBudget.pickerOverlayDismissTimeout = 1.5s` 上限才继续 present。
  上一轮 r22 真机实测「1.1s 还在等、2.0s 弹出」（`evidence/v3-M8-14/device/README.md` §T36）就是等满上限。
- 结论：延迟根因 = 系统 `Menu` 产生的临时窗口 + 粗暴“等所有高层窗口”兜底；上一轮把它写成 residual 放过是错的。

## 二、「Download_backup（备份）全部音乐」无法导入

### 现场证据（老板操作 11:01–11:04，`Documents/诊断/import.log`）

```
[2026-12-27T03:01:52Z] picker.presented types=audio,item asCopy=true multiple=true
[2026-12-27T03:01:55Z] picker.dismissed
[2026-12-27T03:01:55Z] picker.outcome cancelled
...（同样 3 次）...
[2026-12-27T03:02:55Z] picker.presented ...
[2026-12-27T03:04:22Z] picker.dismissed
[2026-12-27T03:04:22Z] picker.outcome cancelled      ← 持续 87 秒没有 picker.callback
...（03:04:36/42/47/53 又 4 次 presented，均无 callback）...
```
- 全程 **10 次 `picker.presented`，0 次 `picker.callback`**：选中的文件根本没有交给 App（导入引擎还没开始）。

### 本次真机复现（11:27–11:41，r22）

- 经菜单打开选择器（`m815-08`），进入 `我的 iPhone → JZ 音乐 → Download_backup`（690 项，`m815-12`）。
- 单选第 1 个文件「ヨルシカ - 老…[网易_妖狐酷我]」→ 点「打开」→ **无 `picker.callback`**（`m815-13` / 之后多张截图）。
- 点「全选」→ 690 个文件全部勾选（`m815-14`）→ 点「打开」→ 界面原地不动；等待 2.5 分钟以上仍 **无 callback**，
  Inbox 文件数**没有增加**（`m815-15`）。
- 之后：退出选择器（下滑 → `picker.dismissed`），再点空态 CTA「导入本地音乐」→ 两次
  `picker.failed not-presented` + `picker.outcome failed import-picker-present-failed`（03:39:01 / 03:40:15），
  并出现一次空白 ImportSheet（`m815-26/27`）。

### 关键发现：选择器 Inbox 里 98 个 12-24 遗留同名副本

- `tmp/com.jz.musichelper-Inbox/` 在复现前有 **98 个文件**（例：`ヨルシカ - 老人と海 [网易_妖狐酷我].flac`），
  `stat` 显示 mtime/birth 均为 **2026-12-24 22:25–22:36**（上一轮 690 导入尝试的遗留临时副本）；
  同名源文件在 `Download_backup` 里仍有。
- `asCopy: true` 时 iOS 把选中的文件按**原文件名**复制进 `tmp/<bundle-id>-Inbox/`；同名文件已存在时，
  点「打开」后系统不复制、也不回调 `didPickDocumentsAt`（`picker.callback` 不出现）。
- 这也解释了：单选的正是同名文件（`ヨルシカ - 老人と海 [网易_妖狐酷我].flac`）→ 同样无回调；
  690 全选 → 第一个同名冲突就卡住；退出后新的选择器 present 也出现失败/空白。

## 根因

1. **延迟**：下载页入口用 SwiftUI `Menu`（高于 `normal` 层的临时窗口），动作触发时菜单正在退场，
   UIKit 忽略直接 `present`（UI #39 已暴露）；上一轮改成「等所有高层窗口消失（最长 1.5s）」→ 真机延迟约 2s。
2. **备份全部音乐无法导入**：`asCopy: true` 的临时副本按原名落在 `tmp/<bundle-id>-Inbox/`；上次失败/取消/中断
   （本次是 12-24 的 98 个副本）留下的同名文件没有清理，系统再次选择同名文件时不复制、不回调。
   App 在 present 前从不清理这些临时目录（`acquire` 只清本次拿到的 URL，取消/中途退出就留下）。

## 有效解法（T43，已落码，提交 3841c608）

1. **应用内菜单** `DownloadMoreMenu`（`JZMusicUI/.../Download/DownloadMoreMenu.swift`）替代 SwiftUI `Menu`：
   同一窗口浮层、无临时窗口；点项即关浮层并直接 present 选择器。保留 `downloads.more` / `downloads.import` /
   `downloads.writebackSelected`。
2. **删除等待**：去掉 `waitForTransientOverlaysToDismiss()` 与 `TimeBudget.pickerOverlayDismissTimeout/Poll`，
   选择器 present 零等待。
3. **present 前清空选择器 Inbox**：`LocalLibraryPolicies.Import.clearPickerInboxes(temporaryURL:documentsURL:)`
   只清 `tmp/*-Inbox/` 与 `Documents/Inbox/` 里的临时副本（源文件不动），`import.log` 记 `picker.inbox-cleanup removed=N`。
4. 闸/测试：G36 R15/T43（禁等待/禁 Menu/必须清理 Inbox + 红例）；`PickerInboxCleanupTests`（只删 *-Inbox、
   保留 tmp 其它文件、空目录 no-op）。

## 验证（r24 真机，2026-12-27）

- **零延迟**：下载页 →「…」→ 应用内菜单（`device/r24-t43-02b-menu.png`）→ 点「导入本地音乐」：
  点击后第一张截图 `device/r24-t43-03-pick-t1.png`（12:46:36.263）仍是下载页；第二张
  `device/r24-t43-04-pick-t2.png`（12:46:36.858，0.6s 后）系统选择器已在屏，
  `device/r24-t43-05-pick-t3.png`（12:46:37.723）完全展开。`import.log` 04:46:36Z
  `picker.inbox-cleanup removed=0` → `picker.presented`。对照 r22 复现：0.1s/0.5s/1.0s 仍在下载页、
  约 2.6s 才出现（`.tmp-m815/device/m815-04..08`），且 1.5s 等待代码已删（G36 T43 反锚定）。
- **单选 1 首**（Download_backup 第 1 个 `.flac`，53.4MB）：选中 `device/r24-t43-11-one-selected.png` →
  打开 → `import.log` 04:47:34Z `picker.callback 1`、`import.done imported=1 dup=0 fail=0`；
  结果页 `device/r24-t43-15-after-open-4.png`「导入 1 首」。
- **全选 690 首**（`device/r24-t43-18b-all-selected.png`）→ 打开：5s 时进度页
  `device/r24-t43-19-all-open-5s.png`（正在取回 689/690）→ `import.log` 04:48:49Z
  `import.done imported=679 dup=8 fail=3`；结果页 `device/r24-t43-20-all-result.png`
  「导入 679 首，跳过重复 8 首，文件已不在原位置 1 首，失败 2 首」——失败项列出明确原因
  （`copy-manifest.json` / `hash-verify-report.json` 不支持 .json；本轮先前已导入过的同名 flac
  因临时副本已不在原位置报 `tempExpired`，非静默），8 首重复为备份目录内重复曲目。
- **容器核对**（`device/container-state-r24.txt`）：`Documents/Download/Music` 680 个文件、
  `Downloads.json` 680 条全部 completed（先前 1 + 本次 679）、`Download_backup` 690 项未动、
  `tmp/com.jz.musichelper-Inbox` 0 项；设置页 `device/r24-diag-03-settings-bottom.png` 显示「已下载 680 首」。
- 1.5s 等待已不存在；`picker.inbox-cleanup` 每次 present 前执行；同类残留清理有 `PickerInboxCleanupTests`。

## 追加（r25/r26，UI #44 慢模拟器回归与最终修法）

- **现象**：r24（去掉 1.5s 等待）真机 T43 通过，但 CI UI targeted #44（38 tests / 2 failures）两条导入用例失败：
  点空态 CTA / 菜单「导入本地音乐」后 90s 内系统选择器未出现（同一 runner/模拟器 r22 通过）。
- **定位**：r24 在 present 后 1s 用 `presentingViewController == nil` 判失败；慢模拟器上选择器挂上晚于 1s，
  看门狗过早 `finish(.failed)` → 结果页/ImportSheet 出现，选择器没有留在界面上。
  r25 尝试“建立即挂上、被忽略下一帧重试”，真机复验把 12 次重试跑在同一个主队列轮次内并误判失败
  （`picker.retry ignored-present ×12` → `picker.failed not-presented`，r25 真机复现）——
  再次验证 KB-0026 的 r20 教训：不能用 `presentingViewController` 过早判“没挂上”并重放 present。
- **最终修法（9d277a5e，r26）**：`present` 只调用一次（零等待、不重放）；
  `TimeBudget.pickerPresentConfirmTimeout = 5s` 作为“始终没挂上”的看门狗（挂上即结束、不做任何事），
  5s 后仍没挂上才有限重试一次；被其它 modal 占用 50ms×3 有限重试；`topViewController` 取 key window /
  normal 层可见窗口兜底。G36 T43 反锚定保持（无 `waitForTransientOverlaysToDismiss` / `windowLevel > .normal` /
  `pickerOverlayDismissTimeout`）。
- **r26 真机复验**（安装 14:42:55，`install-r26.log`）：菜单 `device/r26-t43-01-menu.png` → 点「导入本地音乐」→
  `r26-t43-02-pick-t1.png`（14:43:11.905 下载页）→ `r26-t43-03-pick-t2.png`（12.309）→
  `r26-t43-04-pick-t3.png`（13.085 系统选择器完全展开）→ `r26-t43-06-backup.png` →
  选 1 首已导入过的同名 flac（`r26-t43-07-selected.png`）→ 打开 → `import.log` 06:43:33Z
  `picker.callback 1`、`import.done imported=0 dup=1 fail=0`；结果页 `r26-t43-08-result.png`「跳过重复 1 首」；
  容器（`container-state-r26.txt`）：Music 680 / Downloads 680 completed / Download_backup 690 / Inbox 0。
  r24 的全选 690 导入（679 导入 / 8 重复 / 3 失败）证据保留（present 之后的 acquire/导入链未改）。
- **UI 复验**：`evidence/v3-M8-15/ci/`（DownloadsUITests 在 r26 上通过；结果见 README/manifest）。
