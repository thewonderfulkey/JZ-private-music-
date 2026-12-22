# M8-6 下载页「导入本地音乐」无法导入 · 只读审计

- 日期：2026-12-21
- 范围：**只读**；未改产品代码、未构建、未碰手机。仅写本文件。
- 对象：v3 `ios-v3/`（分支 `v3/m5-library`，HEAD `812304d2`）；旧版只读 `ios/JZMusicHelper/`；录屏 `.tmp_m8_6/feedback_1221.mp4`；历史会话与 CHANGELOG。
- 证据等级（全文统一）：
  - **【帧证】** 录屏逐帧/像素实测（可复现，见 §10.1）
  - **【码】** 当前代码直读（file:line）
  - **【史】** 历史会话 / CHANGELOG / 旧版源码
  - **【推】** 由【帧证】【码】【史】推出，尚未在真机直接验证
  - **【待拍板】** 产品取舍，需老板定

---

## 0. 结论速览

1. **12-21 录屏复现了旧版一模一样的「点打开没反应」。** 140.50–144.90s 之间，右上角「打开」按钮出现 **5 次按下态**（按钮放大/变亮后复原：峰值约 140.55、142.90、143.25–30、143.80、144.85s；正常 89×58 px → 峰值 108×69 px）；**每次选择器都没有收起、没有回调、没有进度**。146.7s 用户改点顶部中间「Music ⌄」标题，147.0s 弹出文件夹路径菜单（Files 本机菜单，说明选择器 UI 本身仍响应），148.7s 关菜单，149.1s 下拉关闭选择器；150.0s 回到 ImportSheet，无进度/报告/错误；152.5s 起下载页仍 **0 首**。**【帧证】**
   - 这不是「没点中打开」，也不是「取消」：按钮按压动画明确被系统识别，用户尝试了 5 次；之后才点标题、才下拉。**App 侧没有收到任何 URL**（无进度、无报告、无 alert、sheet 状态不变）。
   - **取证坑**：`.tmp_m8_6/frames/` 是 2s 抽帧，`t144.0.jpg`、`t146.0.jpg` 恰好是两次按压之间的正常态，容易误判为「没点打开」。必须 0.05s 抽帧或做按钮 bbox 检测（§10.1）。

2. **直接根因（与旧版同因）：v3 用回了旧版已经放弃的 SwiftUI `.fileImporter`。**
   - v3：`ImportSheet.swift:44-53` `.fileImporter(isPresented:allowedContentTypes:[.audio,.item], allowsMultipleSelection:true)`，挂在 **ImportSheet（一个 sheet）内部** 的 NavigationStack 上；没有 `onCancellation`、没有 picker 阶段日志、没有模态 presenter/占用重试。
   - 旧版：v2.4.42–43 的 SwiftUI `.fileImporter`「点打开没回调」→ v2.4.43 换掉；v2.4.45 用 UIKit `UIDocumentPickerViewController(asCopy:false)` 仍失败；**v2.4.46 起改为 UIKit 模态 `UIDocumentPickerViewController(forOpeningContentTypes:[.audio,.item], asCopy:true)` 从顶层 VC 呈现**；v2.4.49 老板明确「**就是用系统选择器导成功的**」，系统选择器回主路径；v2.4.51 的 664 首批量就是走这条 UIKit 选择器（随后暴露出 asCopy 临时副本 60s 清理，已由「先抢后解析」修掉）。**【史】**
   - 即：**`.fileImporter` / 就地（asCopy:false）= 旧版明确失败的机制；UIKit asCopy:true = 旧版唯一真机验证可用的机制。v3 恰好用回了前者。** v3 计划自己写着「系统『选择文件』选择器仅模拟器点开入口」，UI 用例只验入口/关闭（`v3-M5-plan.md:100`、`ImportMetadataUITests.swift:20-52`），真机 picker 路径从未验过。**【码】+【史】**
   - 失败的具体机制未定论（候选：SwiftUI `.fileImporter` 在 sheet 内嵌套呈现 / 就地 security-scope 握手 / 多选 / 本机容器文件 / 700 首 27GB 大目录或 asCopy 副本准备异常 / iOS 版本）；需要 §7.4 的 A/B 真机判据（换外部小目录、换单文件、换 UIKit asCopy:true 对照）。**但「换回旧版验证过的 UIKit asCopy:true 适配器」是成本最低、历史证据最强的修法。**

3. **但只修 picker 还不够：v3 在旧版填过的坑上有 5 处明确回退（其中 R1、R2 是 P0 数据安全/旧批量根因），另有入口重叠/按钮不可见/记录迁移缺口。** 详见 §4：
   - **R1（P0，覆盖/误删）**：`ImportEngine` 生成重名只查「记录里的文件名」，不查 `Download/Music` 盘上已有文件；`adopt` 遇到同名目标**先删再放**；取消/入库失败回滚又会直接 `remove(localPath)`。当来源本来就在 `Download/Music`（App 目录入口 / 选择器选 App 内文件），或与未入库旧文件同名时，会**覆盖/删除用户原有文件**。旧版 r167 前把盘上文件名放进 `taken` 避免覆盖；v3 丢了。**【码】**
   - **R2（P0/P1，旧批量根因未根治）**：旧 v2.4.51 的「664 首导到第 59 秒失败 245 首」根因是 asCopy 临时副本约 60s 被系统清掉；旧版修法是**回调一进来先全抢进 ImportStaging**（40s 预算、连续 5 个 ENOENT 即停、写真实错误、`moveItem`）。v3 只做到「每首先 stage 再解析」（旧方案 C），**没有抢取阶段、没有预算/中止、200 首上限且溢出标成「存不进 App 目录」**。700 首全选必然 500 首失败；若选择器走 asCopy，200 首后段也可能 ENOENT。**【码】+【史】+【推】**
   - **R3（P1，安全作用域时序错误）**：`ImportEngine` 在 `stage` 之前用 `DownloadFileWriter.exists/size` 去摸**选择器给的源 URL**；`LocalImportSourceLive.stage` 里 `fileBytes` 也在 `startAccessing` **之前**。外部 App / iCloud 的安全作用域 URL 会先在 preflight 失败（`.unreadable`）或 stage 失败（`.storageFailed`）。旧版在读取前 `startAccessing`；Apple 文档要求先 `startAccessingSecurityScopedResource` 再访问。**【码】+【文档】+【推】**
   - **R4（P1，失败又变黑箱）**：stage 把所有 `NSError` 吞成 `AppFailure.unknown("import-stage")`，引擎再收成 `.storageFailed`；picker `.failure` 统一「出了点问题，重试一次」；取消静默；v3 只有 200 条内存诊断环，**没有旧版 `诊断/import.log` 的逐文件真实错误**，更没有 picker 呈现/回调事件。旧 r167 好不容易留下的「ENOENT vs EACCES vs 空间不足」在 v3 丢失。**【码】+【史】**
   - **R6（P1，封面/歌词旧坑）**：导入读标只用 AVFoundation（`TagReadingLive`），自己的 ID3/FLAC/MP4 解析器只在写回回读用；旧 v2.4.75 明确「AVFoundation 读不了 FLAC Vorbis Comment」并补了自有解析 + 嵌入歌词写 `.lrc`。v3 读标不读歌词；`missingFields` 永远含 `lyrics` → **每首必进补全队列**；`runCompletion` 只合并展示字段（含远端 coverURL），不下载封面字节、不取歌词；无标签文件写死 `artist=未知歌手`、`title=文件名`，没有旧版 `parseFileName`，匹配大概率 no-match。**【码】+【史】**

4. **12-21 的另一层现实**：盘上 `Download/Music` 有 27.38 GB 旧文件（12-14 真机 A 轮证物，同一测试机、27.38 GB 与录屏一致：700 个 / 27,380,445,037 B；旧记录 688、新记录 6），12-21 下载页却是 0 首；ImportSheet 首屏 7 行里**前两行就是 Files 里勾选的两首**（按 MiB↔MB 换算，4.7 MB↔4.5 MiB、31.6 MB↔30.1 MiB），且「从 App 目录导入」的「导入所选 0 首」禁用按钮在深色下**文字几乎不可见**（看起来像空胶囊）。即使用户不走系统选择器，也不容易发现 App 目录入口能导这两首；但根子还是选择器打不开。**【帧证】+【史】+【码】**

5. **结构方案（一句话）**：① 外部文件唯一走**旧版验证过的 UIKit 模态选择器（`asCopy:true`）适配器**，picker 层级从 View 移到 Platform 端口并落阶段日志；② 保留唯一 `ImportEngine`，输入从「裸 URL」改成带**来源/所有权**的 `AcquiredFile`；源 URL 的所有 I/O（含 security scope）收回 Platform 的 `acquire()`；外部文件**先全抢进 staging 再解析**（40s/5 ENOENT），App 内文件**就地认领、不复制不改名、删不得**；③ 命名同时查记录+盘上+本批，`adopt` 禁止静默覆盖；④ 错误分类+真实 NSError 落盘；⑤ 格式表与可播容器对齐；⑥ 读标改用自有解析器并补歌词/封面；⑦「从 App 目录导入」重新定位为「App 内已有音乐/旧版曲库认领」，不是选择器失败的 workaround；⑧ 旧版 27GB 曲库优先走就地认领（M9 提前或过渡入口）。**外部获取路径只保留一条（系统选择器）；App 内认领不算第二条获取路径。**

6. **判据（一句话）**：本机单测钉住「不摸源 URL / 先抢后解析 / 不覆盖 / 就地认领 / 错误映射 / 格式表」；模拟器 UI 钉住 App 目录导入、取消、失败可见；真机先做 picker A/B（`.fileImporter` vs UIKit `asCopy:true`）再钉住外部 1 首 MP3、1 首 FLAC、多选、取消、无权限、iCloud、重复、700 首批量、覆盖保护、导入后列表/收藏/离线播放，用 picker/导入日志 + HouseArrest 拉取记录/哈希取证。

7. **待拍板（最关键的 6 个）**：① 系统选择器是否直接换回旧版 UIKit `asCopy:true`（推荐）还是先 A/B；② App 目录入口定位（认领旧曲库 vs 选择器备用）与是否恢复「共享到 JZ 音乐」；③ 是否提前做旧版 27GB 曲库迁移/就地认领（M9）；④ 支持格式（ape/ogg 旧版明确不支持，v3 现在宣称支持）；⑤ 坏文件/读标失败是拒绝提示还是保留标不可读；⑥ 批量上限与同曲不同音质是否替换。完整 11 项见 §9。

---

## 1. 录屏取证（`.tmp_m8_6/feedback_1221.mp4`）

### 1.1 时间线（导入段）

| 时间 | 画面事实 | 证据 |
|---|---|---|
| 8s | 下载页空态：我的下载 **0 首 · 0.0 MB**；保存路径 `JZ 音乐/Download/Music` | `frames/t008.0.jpg` |
| 24–26s | 点「⋯」→「导入本地音乐」；ImportSheet 弹出 | `frames/t028.0.jpg`、`t030.0.jpg` |
| 30–33s | ImportSheet：选择文件导入 + 从 App 目录导入（首屏 7 行）；「导入所选 0 首」胶囊为深色、文字几乎不可见 | `frames/t030.0.jpg`、`t032.0.jpg` |
| 34s | 系统文件选择器打开在「我的 iPhone」根目录；随后进入 `Music` 文件夹 | `frames/t034.0.jpg` |
| 约 138.7s | 已进入 `Music` 文件夹（路径菜单显示 `Music → Download → JZ 音乐 → 我的 iPhone`，即 `我的 iPhone/JZ 音乐/Download/Music`，27.38 GB） | `frames/t146.0.jpg`；0.1s 抽帧 |
| 140.50–140.65s | **第 1 次按「打开」**：按钮由 89×58 放大到 102×66 并变亮，随后复原；**选择器未收起、无回调** | 0.05s 抽帧 bbox/像素（§10.1）；全帧 `p140.55` |
| 142.85–143.00s | **第 2 次按「打开」**：峰值 102×66；无收起/无回调 | 同上 |
| 143.20–143.35s | **第 3 次按「打开」**：峰值 **108×69**；无收起/无回调 | 全帧 `p143.30` |
| 143.75–143.80s | **第 4 次按「打开」**（短按）：峰值 99×65；无收起/无回调 | 同上 |
| 144.75–144.90s | **第 5 次按「打开」**：峰值 101×66；无收起/无回调 | 同上 |
| 145.3–146.6s | 静止；2 个勾仍在；「打开」仍在右上 | `frames/t146.0.jpg`（正常态） |
| 146.6–146.8s | 用户改点顶部中间「Music ⌄」标题（标题胶囊高亮）；「打开」保持正常 | 0.05s 抽帧 |
| 147.0–148.5s | 弹出**文件夹标题路径菜单**：`Music 文件夹 · 27.38 GB` / `Download` / `JZ 音乐` / `我的 iPhone` / `拷贝` / `显示简介`；列表仍可见、2 个勾仍在、右上「打开」仍在 | `frames/t148.0.jpg`；0.25s 抽帧 |
| 148.75s | 菜单消失，回到 Music 文件列表；**没有选中菜单里的任何一项**（仍在 Music） | 0.25s 抽帧 |
| 149.0–149.3s | 149.0s 列表仍在；149.1s 文件列表整体向下滑走，149.3s 露出 ImportSheet → **下拉手势关闭选择器** | 0.1s 抽帧 |
| 150.0–151.5s | 回到 ImportSheet：无进度条、无导入报告、无错误/警告；App 目录列表仍为首屏 7 行（未选中）；「导入所选 0 首」禁用胶囊文字几乎不可见 | `frames/t150.0.jpg`、`t152.0.jpg` |
| 151.8–152.4s | ImportSheet 下滑关闭；152.5s 起回到下载页 | `frames/t152.0.jpg`、`t154.0.jpg` |
| 152.5–155.5s | 下载页仍为 **0 首 · 0.0 MB**；盘上 27.38 GB 旧文件未出现在列表 | `frames/t154.0.jpg` |

> **按钮按压判定方法**：取红色按钮区域 `x=380..540, y=100..220`，红色掩码求 bbox。正常态恒为 `(428,517,117,175)=89×58`、均值 BGR≈(115,132,252)；按下态放大到 93–108 宽、61–69 高，均值升到 (127–137,155–174,252)。以 `w≥93` 检出 5 段：140.50–140.65、142.85–143.00、143.20–143.35、143.75–143.80、144.75–144.90；其余时间（138.7–140.4、145.3–146.6、148.7–149.0）恒为正常态（w=89）。**[帧证]**

### 1.2 与任务转述的出入（请以帧为准）

1. **不是 146s 才点一次「打开」，而是 140.5–145.0s 至少 5 次按压失败，146.7s 才改点标题。**
   - 任务转述漏掉了 140.5–144.9s 的 5 次按压，把 146.7s 的**标题点击**记成了「146s 点打开」；`frames/` 是 2s 抽帧（`t144.0`、`t146.0` 恰在两次按压之间的正常态），0.25s 缩略图也不易肉眼分辨短按。实际顺序：**5 次「打开」→ 无效 → 点标题 → 标题路径菜单 → 关菜单 → 下拉取消**。**【帧证】**
   - 147–148s 的菜单是 Files 的**文件夹标题路径菜单**，只有 `Music / Download / JZ 音乐 / 我的 iPhone / 拷贝 / 显示简介`，不是「拷贝/移动/iCloud/文件」；它与「打开」无关，只能证明 Files 进程 UI 仍响应。**【帧证】**
2. **「7 个文件」不是第二来源/路径不一致**：
   - ImportSheet 是 `ScrollView + VStack + ForEach`（`ImportSheet.swift:26-34,137-139`），7 只是**首屏可见行**；12-14 真机 A 轮证物显示 `Download/Music` 有 **700 个文件 / 27,380,445,037 B（27.38 GB）**（`evidence/v3-M5/device/import/a/after-import.json`），12-21 路径菜单同样显示 27.38 GB。
   - 首两行就是 Files 里勾选的两首：`[SUNO V5]孙燕姿-我不难过-黑人福…` MP3 4.5 MB ↔ Files 4.7 MB；`『ユイカ』- 紺色に憧れて.flac` FLAC 30 MB ↔ Files 31.6 MB。差异来自单位：`ByteText.megabytes` 用 `1,048,576`（`DownloadQueries.swift:128-135`、`DownloadPolicies.swift:42`），Files 用十进制 MB。其余 5 行 3.5↔3.6、4.7↔4.9、4.8↔5.0、5.3↔5.5、3.5↔3.7 同理。**【帧证】+【推】（强）**
   - 结论：**选择器选的文件和「从 App 目录导入」列的是同一目录 `Documents/Download/Music`**；不是 `Documents/Music`，也不是 ImportStaging。
3. **不是「系统在复制/等待中」**：5 次按压之间页面无 spinner、无进度、无按钮文案变化；如果是旧版 r167 的 asCopy 复制慢，应当是「点一次后系统复制、回调迟到」，而不是连按 5 次都无任何反馈、picker 自身也不收起。**【帧证】+【推】**
4. **不是整体卡死**：同一次录屏里 146.7s 标题点击能弹菜单、149.1s 下拉能关闭 picker，Files 侧 UI 正常；卡住的是「打开」完成/回调这一环。**【帧证】**

### 1.3 能证明 / 不能证明

| 能证明（观察） | 不能证明（需另证） |
|---|---|
| 140.5–145.0s 至少 5 次「打开」按压被系统识别（按钮放大/变亮），但 picker 不收起、App 无导入、无进度、无报告、无 alert | 回调为何没来：SwiftUI `.fileImporter` 缺陷 / sheet 内嵌套呈现 / 就地 security-scope 握手 / 多选 / 本机容器文件 / iOS 版本 |
| Files UI 自身响应（标题菜单、下拉关闭）→ 不是选择器进程卡死 | 宿主 App 主线程是否参与阻塞（本次无导入在跑，可能性低，但需日志/真机排除） |
| 146.7s 的点击落在标题、147.0s 是标题路径菜单；148.7–149.1s 是用户主动关闭 | 其他文件位置（外部 App / iCloud）是否同样失败；旧版 UIKit asCopy:true 在 12-21 同机是否可过 |
| 取消后 App 无错误提示（与 SwiftUI 取消不调用 onCompletion 的文档一致） | 是否回调已到但被 SwiftUI 吞掉（无日志，无法区分） |
| App 目录首屏前两行就是所选两首；禁用态「导入所选 0 首」文字几乎不可见 | 下载页 0 首与盘上 27.38GB/700 文件并存的记录层原因（M9 未迁移？记录被清/丢？） |
| 下载页 0 首不是列表刷新 bug（根本没发生导入） | 老板此前失败是否也是同一现象（本次已足够定案，但历史次数不明） |

---

## 2. 当前 v3 两条链路（as built）

### 2.1 「选择文件导入」

```
ImportSheet.swift:71-86  「选择文件」按钮 → isPickerPresented = true
ImportSheet.swift:44-53  .fileImporter(isPresented:allowedContentTypes:[.audio,.item],
                         allowsMultipleSelection:true) { result in
                           .success(urls) → Task { await model.importFiles(urls) }
                           .failure       → alertText = FailureCopy.message(for: .unknown("import-picker"))
                         }
  ↑ 挂在 sheet 内 NavigationStack 上；旧版不带 onCancellation；无 picker 日志/无模态 presenter/无占用重试
LocalLibraryModel.swift:79-89  isImporting=true; lastImportReport=nil; progress=(0,total);
                         await service.importFiles(urls); report=...; isImporting=false;
                         appFolderFiles=await appFolderAudioFiles(); refreshCompletion()
LocalLibrary.swift:71-74  start(); importer.importFiles(urls)
ImportEngine.swift:72-156  逐 URL（最多 200；溢出→.storageFailed）：
  processFile(ImportEngine.swift:168-266)
    1) 扩展名白名单 container(forFileName:)                      :171
    2) files.exists(at: url.path) / files.size(at: url.path)      :174-179  ← 摸源 URL（未开 scope）
    3) source.stage(url)                                          :186
         LocalLibraryLive.swift:39-62: fileBytes 先看属性 :44；startAccessing :48；copyItem :57
    4) tags.facts(atPath: staged.url.path)                        :196  ← AVFoundation
    5) 去重 duplicates.duplicateID(for:in: existing)              :216  ← 只比记录
    6) 封面：tags.coverData → files.write(Cover/...)              :225-237
    7) files.adopt(tempURL: staged, path: Download/Music/<名>)     :241  ← 同名先删再放
    8) 全部成功后 records.insertImported(drafts)                  :133  → persistAll + broadcast
    9) 结束 clearStagingArea()                                    :153
```

- **本次失败点**：5 次「打开」后 `.fileImporter` 的 completion 没有到达（或 SwiftUI 没 dismiss）；`model.importFiles` 从未被调用，所以没有进度/报告/alert/list 变化（录屏 t150 与此完全一致）。
- 进度/取消：`ImportEngine.emitProgress` 每完成一首发一条（`:287-293`）；`ImportSheet.swift:196-219` 显示进度与「取消导入」；`LocalLibraryModel.swift:96-99` 取消。
- 结果：`ImportSheet.swift:234-247` 显示 `report.summary` 与逐条 `failure.fileName · reason.displayName`；`model.alertText` 只承接 picker `.failure`；导入失败不进 alert。
- 列表刷新：`DownloadEngine.insertImported` 写记录、`persistAll()`、`broadcast()`（`DownloadEngine.swift:442-468,357-362`）；`DownloadModel` 已订阅 `changes()`（`DownloadModel.swift:85-97`）→ 理论上自动刷新。A 轮真机 5 首 PASS（`evidence/v3-M5/device/import/a/manifest.json`、`after-import.json`）也证明「写入+刷新」这条是通的。**【码】+【史】**

### 2.2 「从 App 目录导入」

```
ImportSheet.swift:54-57  .task { await model.start(); await model.loadAppFolder() }
LocalLibraryModel.swift:75-77  appFolderFiles = await service.appFolderAudioFiles()
LocalLibraryLive.swift:17-37  枚举 [Documents 根, Documents/Download/Music]（不递归、不看自定义保存位置），
                              扩展名白名单、0<大小≤200MB；按文件名排序
ImportSheet.swift:96-142  列表（非懒加载 VStack）；点行 toggle selectedPaths；
                          顶部「导入所选 N 首」（selected 为空时 .disabled + opacity 0.4）
ImportSheet.swift:185-190  picked = appFolderFiles.filter(selected)；await model.importFromAppFolder(picked)
LocalLibraryModel.swift:91-94  importFromAppFolder → 同一个 importFiles(urls)（注释：不另开导入路径）
```

- 关键事实：**扫描包含 `Download/Music`**（`LocalLibraryLive.swift:20`），即下载/导入的正式目录；旧版全容器扫描明确跳过 `Download/Music`（`ios/JZMusicHelper/Services/DownloadManager.swift:2628`）。
- 所以「从 App 目录导入」在 12-21 场景里实际是「把旧版留在 `Download/Music` 的 700 个文件列出来」，但复用的是外部导入的 `stage`（复制）→ `adopt`（改名/移动）逻辑，**不是就地认领**。**【码】**
- 自定义保存位置：`DownloadFileWriter.destinationPath` 会落到自定义目录（`DownloadFileWriter.swift:31-37,233-247`），但 App 目录扫描只认 Documents/Documents/Download/Music（`LocalLibraryLive.swift:20`）→ 路径不一致。**【码】**

### 2.3 UI 与文案现状

- `ImportSheet.swift:66-68` 写「从「文件」里挑音频：aac / ape / flac / m4a / mp3 / ogg / wav」；`:116` 写「文件 App 里把歌放进「JZ 音乐」文件夹，这里会列出来」。
- 文案把 ape/ogg 列为支持，但 `StreamPolicies.playableContainers` 不含 ape（`StreamPolicies.swift:42-44`），旧版明确把 ape/ogg 当 iOS 无解码器跳过（`NameMatch.swift:749-760`、CHANGELOG v2.4.47 文案）。**【码】+【史】**
- 用户可见失败文案不在 `FailureCopy`：`ImportFailureReason.displayName` 与 `ImportReport.summary` 位于 `LocalLibraryModels.swift:200-247`（G15 自称「文案唯一出处」在 `FailureCopy.swift:3`）。**【码】**

### 2.4 关于「打开」按钮与两种 picker 的差异（直答任务关切）

- **「打开」按钮由系统文档选择器自己处理**：它是 Files 远程视图里的系统按钮，App 既不能拦截也不能改文案；App 能做的只有：
  - `.fileImporter`：设 `allowedContentTypes` / `allowsMultipleSelection`，等 SwiftUI 把 `Result<[URL], Error>` 交回来；取消不回调（旧重载）；无 `asCopy` 参数、无 `shouldShowFileExtensions`、无 `documentPickerWasCancelled`、无顶层 VC 占用重试。
  - `UIDocumentPickerViewController`：自己设 `forOpeningContentTypes`、`asCopy`、`allowsMultipleSelection`、`shouldShowFileExtensions`，自己 present 在顶层 VC 上，自己接 `didPickDocumentsAt` / `documentPickerWasCancelled`，可记录每一步、可重试。
- **`.fileImporter` vs UIKit 的差异正是旧版踩出来的**：v2.4.42–43 `.fileImporter` 失败、v2.4.45 `asCopy:false` 失败、v2.4.46 引入 UIKit `asCopy:true`、v2.4.49 老板确认成功（`session-8c50a532`、CHANGELOG v2.4.43/45/46/49）。`.fileImporter` 文档承诺 security-scoped URL，接近就地模式；`asCopy:true` 则让系统把选中文件复制成 App 自有副本，不依赖就地 security-scope 握手。
- **security-scoped 生命周期**：v3 在 `.fileImporter` 回调里 `Task { await model.importFiles(urls) }`（`ImportSheet.swift:49`），把访问放到回调外；`ImportEngine` 先用 `DownloadFileWriter.exists/size` 摸源 URL（`:174-179`），`LocalImportSourceLive.stage` 的 `fileBytes` 也在 `startAccessing` 之前（`:44-49`）。若走就地 URL，这会失效；若走 `asCopy:true`，URL 是 App 自有临时副本，不需要 scope，但必须**立刻全抢**（R2）。两套路径不能用同一套「先 exists/size 再 startAccessing」的顺序。
- **App 自身容器不是所有权问题**：`Documents/Download/Music` 里的文件本来就在沙盒内，不需要 security scope；本次录屏也未走到 `stage`（选择器都没收起）。所以 R0 不是「文件在自家容器导致 scope 失败」；但「本机容器/700 首大目录」仍可能是 `.fileImporter` 的触发条件（§7.4 D0 ②），需 A/B 排除。

---

## 3. 旧版「同样的问题」根因与最终修法（历史）

### 3.1 旧版多轮时间线（只列导入相关）

| 轮次 / 版本 | 现象 | 当时结论/根因 | 修法 | 证据 | v3 是否继承 |
|---|---|---|---|---|---|
| v2.4.42（11-21 凌晨） | 能选中、点「打开」没反应 | 导入在 MainActor 做重 IO（SHA-256 整读、copyItem），主线程堵死，选择器回调排在后面 | 导入移出主线程 + 进度/取消 + 真实错误 | `CHANGELOG.md:6586-6598`、`PENDING-FIXES-2026-11-21.md:43-78` | **已继承**：v3 引擎/标签/落盘全是 actor，主线程只做 UI |
| v2.4.43 | 仍点「打开」没反应 | 主线程已移走，仍无响应 → 结论「SwiftUI `.fileImporter` 呈现/委托连线被吞」 | **换掉 `.fileImporter`**，改 UIKit `UIDocumentPickerViewController` | `CHANGELOG.md:6519-6523` | **未继承（直接回退）**：v3 又用回 `.fileImporter` |
| v2.4.45 | UIKit 模态仍无响应 | 认为需模态呈现；用 `UIDocumentPickerViewController(asCopy:false)` 试 | 模态呈现 + `asCopy:false` | `CHANGELOG.md:6418-6432`；`asCopy:false` 复盘见 `:6346-6376` | — |
| v2.4.46 | 同上 | 结论「系统选择器不回调」→ 主路径改 App 内文件浏览器 + 「共享到 JZ 音乐」；选择器降级为 `asCopy:true` 备选 | 新增 `ImportBrowserView`、`CFBundleDocumentTypes`、`onOpenURL`/AppDelegate open-in、`DocumentPickerPresenter`（**UIKit + asCopy:true + 顶层 VC + 多选 + 显示扩展名**） | `CHANGELOG.md:6346-6376`、旧 `Info.plist:54-75`、`DownloadsTabView.swift:2176-2260` | **部分**：App 目录列表有；**Open-In/共享入口没有**（v3 `Info.plist` 无 `CFBundleDocumentTypes`；`.onOpenURL` 只认 jzmusic scheme，`RootShellView.swift:147-150`、`AppIntentRouter.swift:95-101`）；**UIKit asCopy:true 选择器没有** |
| v2.4.47–v2.4.49 | 失败原因、时长读不出；随后「又退化」 | ① 失败文案只有文件名 → 写真实原因 + Core Audio 时长兜底；② 老板 14:56 明确「**就是用系统选择器导成功的**」→ 推翻「选择器不回调」结论；r162「没反应」最可能是 `asCopy:true` 复制大文件耗时，不是坏了 | 系统选择器回到主入口（即 UIKit `DocumentPickerPresenter`）；`asCopy:true` 临时副本清理；`诊断/import.log` 记录呈现/回调/取消 | `session-8c50a532`（11-21 13:13–14:31，user 原话「就是用系统选择器导成功的」）、`CHANGELOG.md:6156-6198`、`:6262-6310` | **未继承**：v3 无 picker 阶段日志；无 asCopy 临时副本清理；取消静默 |
| v2.4.51（11-21 晚） | 全选 664 首（27GB）→ 导入 419、失败 245；两轮都卡第 **59 秒** | **定案**：`UIDocumentPicker(asCopy:true)` 的临时副本放 App tmp，iOS 约 1 分钟后清掉（前台也清）；前 444/419 首 0 失败，之后每首 ~70ms 失败，系统原话 `未能打开文件…因为它不存在`；空间剩 303GB，不是写满；根因被「读不出时长」文案藏住 | **回调一进来先抢进 `Documents/ImportStaging`**（同卷克隆）再解析；40s 预算 + 连续 5 个 ENOENT 即停；失败写 `domain/code + localizedDescription`；`moveItem`；报告「没赶上 N 个」；修掉 667 次 startAccessing 不 stop | `session-ff36d761`（11-21 14:38–15:25）、`CHANGELOG.md:6052-6116`、`r167_mini_assertions.swift:1-9,19-58`、旧 `DownloadManager.swift:2332-2413`、`NameMatch.swift:948-991` | **未继承**（关键回退）：v3 是「每首先 stage 再解析」（旧方案 C），无抢取/预算/中止；批量上限 200 且溢出标 `.storageFailed`；真实错误丢失 |
| v2.4.47 / v2.4.54 / v2.4.64 / v2.4.75 | 导入后封面 6/662、歌词 503/662 | ① 导入链路从未联网匹配；② 文件名兜底死拆「歌手 - 歌名」，遇到「歌名 - 歌手」拆反；③ `AVFoundation` 读不了 FLAC 的 Vorbis Comment → 歌名/歌手/专辑/封面/歌词全空 → 退回文件名；④ 文件自带完整信息仍进补全队列 | `MetadataMatcher`/`MetadataWriter`；标签优先、文件名兜底并标 `filenameGuess`/`metaSource`；`localMetadata` 补自有 `readFields`（mp3/flac/m4a）；嵌入歌词写 `.lrc`；自带完整信息不入补全队列 | `session-f93a0f19`（11-21 22:17）、`CHANGELOG.md:5883-5912,5446-5460,5052-5074` | **部分回退**：v3 有 matcher，但导入读标仍只用 AVFoundation；不读歌词；不带歌词侧写；tagless 写死 `未知歌手`、没有 `parseFileName`；`missingFields` 永远含 lyrics → 每首必入补全；补全只改展示字段、不取封面字节/歌词 |
| 旧版 r167 前 | 同名文件覆盖风险 | 旧版 `taken` 同时收「记录里的文件名」+「`Download/Music` 盘上已有文件名」；`uniqueBaseName` 避开；`moveItem` 到不冲突的新名 | 旧 `DownloadManager.swift:2314-2321,2472-2499` | **未继承**：v3 只收记录文件名（`ImportEngine.swift:90-91,268-278`）；`adopt` 同名先删（`DownloadFileWriter.swift:45-47`） |
| 旧版 r167 前 | 重复导入 | 整文件 SHA-256 判同文件；`FavoriteRules.isSameRecording` 判同一首（同曲留最高音质，低音质替换） | 旧 `DownloadManager.swift:2437-2468`、`NameMatch.swift` | **未继承**：v3 只有 `LocalDedupe` 身份判定（`LocalDedupe.swift:16-27`），无内容哈希；重复一律跳过、不替换音质；`DownloadItem` 无 contentHash 字段（`Download.swift:104-161`） |
| 旧版 r167 前 | 未知扩展名/伪装后缀 | 文件头嗅探 mp3/flac/m4a/wav；ape/wma/dsf/ogg 明确不支持；支持 m4b/aiff/aif/caf/alac | 旧 `DownloadManager.swift:2375-2387,2591-2602`、`NameMatch.swift:749-760` | **未继承**：v3 仅按扩展名；无嗅探；ape/ogg 宣称支持；aac→m4a；m4b/aiff/caf/alac 被拒 |

### 3.2 旧版最后到底怎么修的（一句话版）

- **选择器**：旧版最终不再用 SwiftUI `.fileImporter`，而是 `UIDocumentPickerViewController(forOpeningContentTypes: [.audio,.item], asCopy: true)`，多选、显示扩展名、从顶层 VC 模态呈现、3 次占用重试、每步写 `诊断/import.log`（旧 `DownloadsTabView.swift:2202-2207,2214-2228`）。**注意旧版 v2.4.48 曾把 `asCopy:true` 也记成「不回调」，v2.4.49 已自我纠错**：老板实测系统选择器可导，r162 的「没反应」最可能是 asCopy 复制等待；不能把 v2.4.48 的错结论当依据（`CHANGELOG.md:6156-6198`）。v2.4.49 老板确认可用；v2.4.51 的 664 首就是这条。
- **批量**：回调后**立即全抢进 `ImportStaging`**（40s 预算/连续 5 ENOENT 停）→ 再从暂存解析/哈希/入库；入库用 `moveItem`；失败写真实 NSError；报告「没赶上」并提示一次 ≤150 首（旧 `DownloadManager.swift:2332-2413`、`NameMatch.swift:948-991`）。
- **元数据**：标签优先 + 文件名兜底（标 `filenameGuess`）；读标先 AVFoundation、缺字段再自有 `readFields`（FLAC Vorbis/PICTURE）；嵌入歌词写 `.lrc`；自带完整信息不入补全（旧 CHANGELOG v2.4.64/v2.4.75）。
- **v3 继承结论**：只继承了「单引擎/actor/staging 目录/失败清理/补全队列有状态」；**没继承**旧版最后那套「UIKit asCopy 选择器 + 先抢后解析 + 真实错误 + 自有标签读 + 盘上重名保护 + Open-In 兜底」。**12-21 录屏直接复现的正是「选择器回退」这一条（R0）；另 R1–R4、R6 是潜在/条件性回退。**

---

## 4. 根因清单（按严重度）

> 标「确认」= 代码/帧/历史直接可证；标「待验证」= 需真机；标「条件触发」= 需特定输入。

### R0（P0，直接原因·帧证）`.fileImporter` 的「打开」按下有效但选择器不收起/无回调；v3 回退了旧版已弃用的机制
- 证据：
  - 录屏 140.50–144.90s 共 5 次「打开」按下态（按钮 89×58 → 93–108×61–69，变亮后复原），picker 全程未收起；146.7s 才点标题；150s 回 sheet 无进度/报告/alert；下载页仍 0 首。**【帧证】**
  - v3：`ImportSheet.swift:44-53` 使用 SwiftUI `.fileImporter`（旧重载，无 `onCancellation`），挂在 sheet 内；`v3-M5-plan.md:100` 自述真机 picker 未验；`ImportMetadataUITests.swift:20-52` 只验入口/关闭。**【码】**
  - 旧版：v2.4.42–43 `.fileImporter` 失败→v2.4.43 换掉（`CHANGELOG.md:6519-6523`）；v2.4.45 UIKit `asCopy:false` 仍失败（`:6418-6432`、复盘 `:6346-6376`）；v2.4.46 起 UIKit `asCopy:true` 顶层 VC 模态（`:6346-6376`、旧 `DownloadsTabView.swift:2202-2227`）；v2.4.49 老板确认系统选择器可用（`session-8c50a532`）；v2.4.51 664 首走此路径（`CHANGELOG.md:6052-6116`）。**【史】**
- 与旧版的同因判断：`.fileImporter` 按 Apple 文档返回 security-scoped URL（更接近旧版 `asCopy:false` 的就地模式）；旧版里 `.fileImporter` 与 `asCopy:false` 都没成功，**唯一真机验证成功的是 `asCopy:true`**。v3 恰好回到失败组合。**【史】+【推】**
- 候选机制（未定论，§7.4 用 A/B 分清）：SwiftUI `.fileImporter` 在 sheet 内嵌套呈现丢回调；就地 security-scope 握手失败；多选/`.item`；文件在 App 自身容器；**700 首 27GB 大目录 / 副本准备异常**；iOS 版本回归；宿主主线程（本次无导入在跑，可能性低）。
- 影响：**「导入本地音乐」主入口完全不可用**；用户连点 5 次无反馈；与旧版 11-21 的「点打开没反应」完全同症状。
- 结论：**先换回旧版验证过的 UIKit 模态 `asCopy:true` 适配器并加阶段日志**；若 A/B 证明 `.fileImporter` 在某条件下可用，也必须把条件写死并有日志，不能靠猜。

### R1（P0，条件触发·数据安全）重名只查记录不查盘，`adopt` 先删后放；取消/回滚会删原文件
- 证据：
  - `ImportEngine.swift:90-91`：`existing = records.records()`；`usedNames = Set(existing.compactMap(\.fileName))` —— **不扫 `Download/Music` 盘上文件**。
  - `ImportEngine.swift:211-213`：`fileName = uniqueFileName(DownloadFileNaming.fileName(...), used: usedNames)`；`uniqueFileName` 只查 `used`（`:268-278`）。
  - `DownloadFileWriter.swift:39-60`：`adopt` 若目标存在 → `removeItem(at: target)` 再 `moveItem`/`copyItem`。
  - `ImportEngine.swift:242-259`：adopt 之后若 `cancelRequested` → `files.remove(at: destination)`；`:140-151` 批量入库失败 → 对 `draft.localPath` 全部 `files.remove`。
  - 旧版对照：`DownloadManager.swift:2314-2321` 把盘上文件名加入 `taken`；`:2472-2499` `uniqueBaseName` 避开并 `taken.insert(base)`。
- 触发路径：
  1. **App 内旧文件**：`Download/Music` 有未入库的 `歌手 - 歌名.ext`；用户从「从 App 目录导入」或「选择文件」选中它。若标签算出的目标名 = 源名，`adopt` 先删源再放暂存副本；若之后取消/入库失败/进程被杀，**原文件被删且无法恢复**。若目标名与**另一个**未入库文件同名，**那个文件被静默覆盖**。
  2. **外部文件同名**：导入外部 `周杰伦 - 晴天.mp3`（标签 周杰伦/晴天），盘上恰有未入库旧文件 `周杰伦 - 晴天.mp3` → 旧文件被覆盖。
  - 视频场景：`Download/Music` 有约 700 个未入库旧文件（A 轮证物 700 个/27.38GB；12-21 菜单 27.38GB），且旧版命名正是 `歌手 - 歌名.ext` → **条件高度吻合**。
- 影响：用户旧曲库丢文件/被覆盖，且报错可能是「成功」；违反 FR-LIB-001「不残留/不丢文件」与存储安全底线。
- 结论：**必须结构性修**（命名集合加盘上；`adopt` 禁止隐式覆盖；就地认领不删源；回滚只删本轮新建的暂存/新文件）。

### R2（P0/P1，确认+待验证）旧批量根因未根治：没有「先抢」，200 上限与错误分类错
- 证据：
  - `ImportEngine.swift:93-101`：`batch = urls.prefix(200)`；超出部分直接生成 `.storageFailed`（「存不进 App 目录」）；无分批、无提示。
  - `ImportEngine.swift:103-129`：逐首 `processFile`（stage→解析→adopt）后才下一首；**没有把全部源 URL 先拷进 staging 的阶段**。
  - `LocalLibraryLive.swift:39-62`：`stage` 只拷当前这一首；没有 40s 预算、没有连续 ENOENT 中止。
  - 旧版对照：`DownloadManager.swift:2332-2413` 先遍历全部 URL 抢进 `ImportStaging`（`ImportGrabRules.grabBudget=40`、`consecutiveMissingAbort=5`，`NameMatch.swift:954-991`）；CHANGELOG v2.4.51 明写 `asCopy` 临时副本 ~60s 清理、旧 664 首/245 失败。
  - `.fileImporter` 是否也产生 tmp 副本：Apple 文档只承诺 security-scoped URL，未承诺 asCopy 语义；旧版 `.fileImporter`/`asCopy:false` 没走到回调；**v3 真机未验**。若换 UIKit `asCopy:true`，tmp 清理一定适用。
- 触发：
  - 用户按录屏里的「全选」把约 700 首选上 → 前 200 首尝试导入，其余 500 首报 `.storageFailed`（假原因）；若选择器走 tmp 副本，200 首内也可能后段 ENOENT；v3 不会中止，会把余下全记成 `.unreadable`/`.storageFailed`。
  - 即使只选 200 首，单首 30MB+ FLAC 时 200 首 ≈ 6GB+ 复制+读标，是否跨 60s 取决于机型/磁盘；需要真机计时。
- 影响：老问题在 700 首旧曲库上**大概率复现**；用户看到「失败 500 首 · 存不进 App 目录」会误以为空间不足，实际是上限/副本过期。
- 结论：恢复「先全抢再解析」；批量超限必须分清「超上限」与「副本过期」；给分批指引/自动分批。

### R3（P1，确认代码；条件触发）安全作用域开始得太晚，且跨端口摸源 URL
- 证据：
  - `ImportSheet.swift:47-50`：`.success(urls)` 里 `Task { await model.importFiles(urls) }` —— 访问发生在回调返回后的异步任务里；旧版 `.fileImporter` / `asCopy:false` 的就地模式失败史说明不能把「回调外再开 scope」当默认安全。
  - `ImportEngine.swift:174-179`：`files.exists(at: url.path)`、`files.size(at: url.path)` 在 `source.stage(url)`（`:186`）之前；`DownloadFileWriter.exists/size` 直接 `FileManager` 摸绝对路径（`DownloadFileWriter.swift:75-86`），**没有对选择器 URL 调 startAccessing**。
  - `LocalLibraryLive.swift:44-49`：`stage` 先 `fileBytes(at: url)`（`attributesOfItem`），后 `startAccessingSecurityScopedResource()`；`fileBytes` 失败 → 抛 `unknown("import-too-large")`。
  - Apple 文档：`.fileImporter` 提供 security-scoped URL，需先 `startAccessingSecurityScopedResource` 再访问、用完 stop（§10.3）。
  - 旧版对照：`DownloadManager.swift:2334` 展开前、`:2370` 每首复制前 `startAccessing`；CHANGELOG v2.4.51 还修了 667 次不 stop 的泄漏。
- 触发：从**别的 App 容器**（如 Light Player 文件夹）或 **iCloud Drive 未落盘占位**选文件。`.fileImporter` 返回的 URL 第一步 `exists/size` 可能 false/nil → `.unreadable`（「读不了这个文件」）；即使过了，`stage` 的 `fileBytes` 在 scope 前失败 → `.storageFailed`。**视频里的文件在 App 自己 `Download/Music`，无需 scope，所以这条不解释 12-21 录屏，但解释「换外部文件就导不进」。**
- 附带：未处理 iCloud 占位（无 `startDownloadingUbiquitousItem`/`isUbiquitousItem` 检测；scope 开失败也不区分原因）。

### R4（P1，确认）失败不可见/失真：真实 NSError 被折叠，诊断只有内存 200 条且无 picker 事件
- 证据：
  - `LocalLibraryLive.swift:58-60`：`catch { throw AppFailure.unknown("import-stage") }` —— 原始 `NSError`（ENOENT/EACCES/ENOSPC）被丢弃；`:44-47` 属性失败也抛 `import-too-large`（名不副实）。
  - `ImportEngine.swift:186-190`：任何 stage 抛错都记 `.storageFailed`；`:174-176` exists/size 失败记 `.unreadable`；`:241-252` adopt 失败记 `.storageFailed`；`:140-151` 批量入库失败也 `.storageFailed`。用户只能看到 4 个粗分类（`LocalLibraryModels.swift:200-208`）。
  - `ImportSheet.swift:50-51`：picker `.failure` 统一 `FailureCopy.message(for: .unknown("import-picker"))` = 「出了点问题，重试一次」；取消不回调（见 §1.3）。
  - 诊断：`DiagnosticsLive.swift:8-24` 只有 200 条内存 ring（`Policies.swift:1-3`）；导出取最近 200 条（`ExportPolicies.swift:14-15`）；**没有任何 picker 呈现/回调/取消事件**；导入 700 首时 `import.*` 很快被挤掉，杀进程即丢。旧版专门有 `诊断/import.log` 逐首记真实错误（CHANGELOG v2.4.49/v2.4.51）。
  - 用户可见文案散在 `LocalLibraryModels.swift:200-247`，不在 `FailureCopy`（G15）。
- 影响：本次 5 次「打开」无响应，既无 `import.log` 也无 picker 事件，只能靠录屏像素分析定案；下次再复现仍难分清「没回调 / 回调慢 / 回调失败」。违反 NFR-REL-001（失败 ≤3s 可见、原因+下一步）。
- 结论：错误分类 + 原始 domain/code 进持久化导入日志；**picker 呈现/回调/取消/失败必须落日志**；`.failure`/取消分开；文案收口 `FailureCopy`。

### R5（P1，确认）格式/UTType 政策与可播性不一致
- 证据：
  - `ImportSheet.swift:44-46`：`allowedContentTypes: [.audio, .item]`；`.item` 根类型 → **任意文件都可选**（包括 .txt/.sqlite/.lexClip），与「只挑音频」矛盾；当前未在选后按 UTType 过滤。
  - `LocalLibraryPolicies.swift:11-19`：支持 `mp3/m4a/aac/flac/wav/ape/ogg`；`aac → .m4a`（`:14`）→ 目的地按 `container.fileExtension` 改成 `.m4a`（`ImportEngine.swift:211`、`Stream.swift:34-45`、`DownloadVerification.swift:40-49`）；**旧版保留 `.aac`**（旧 `DownloadManager.swift:2445` 只影响 quality 容器，不改扩展名）。
  - `StreamPolicies.swift:42-44`：可播容器 = mp3/m4a/aac/flac/wav/ogg，**不含 ape**；旧版把 ape/ogg/wma 明确列为 `knownUnsupported`（`NameMatch.swift:754-760`），导入时跳过并解释「iOS 没解码器」。
  - 旧版支持 `m4b/aiff/aif/caf/alac`（`NameMatch.swift:749-751`），v3 会判 `.unsupportedType`。
  - `ImportEngine.swift:196-200`：`TagReadingLive` 读标失败返回 `unreadable: true` 的 facts（不是 nil），引擎照样导入；`.ape/.ogg` 或改名 `.mp3` 的坏文件会「导入成功」，列表有记录但可能无法播/无标签；旧版读不出/不支持会跳过并报原因。
  - 无文件头嗅探（旧版 `sniffAudioExtension` 支持 mp3/flac/m4a/wav，旧 `DownloadManager.swift:2591-2602`）。
- 影响：用户选 ape/ogg 以为能播，实际放不了；aac 被改名 m4a；改后缀文件无法识别；`.item` 让用户可选非音频后只得到「不支持的格式」。
- 结论：一张格式表 = 可播容器 + 明确「仅归档/不支持」政策；UTType 从表生成；补嗅探；`.aac` 不改名；`unreadable` 按决策处理（见 §9）。

### R6（P1，确认代码+史）元数据/封面/歌词旧坑未继承
- 证据：
  - 导入读标：`LocalLibraryLive.swift:82-135` 只用 `AVURLAsset.load(.metadata)` + `commonKey`（title/artist/album/artwork）+ duration；读不到返回 `unreadable`；**没有读歌词**。自己的 `TagContainerEditor.readFacts`（ID3/FLAC Vorbis+PICTURE/MP4，`TagContainerEditor.swift:36-51`）只在 `TagWritingLive.readBack` 用（`TagWritingLive.swift:31-34`）。
  - 旧版实证：v2.4.75「`AVFoundation` 读不了 FLAC 的 Vorbis Comment → 歌名/歌手/专辑/封面全空 → 退回文件名兜底」；修法是 AVFoundation 后补 `readFields` + 标签优先 + 文件内歌词写 `.lrc`（`CHANGELOG.md:5052-5074`）。
  - 12-14 A 轮的一枚 ffmpeg FLAC 夹具（`tools/dev/import-fixtures/jzimp-04-无损测试一.flac`，含 Vorbis title/artist）确实导成了 `测试歌手丁 - 无损测试一.flac`（`after-import.json:test_marked_files`）→ **该夹具在当前系统上 AVFoundation 读到了 tag**；但 v3 没有旧版那层「读不全再自有解析」兜底，对旧曲库 FLAC 不保证；**歌词是代码确定不读**。
  - `FileFacts.swift:37-46`：`missingFields` 永远把 `lyrics` 算缺失（因为导入 facts.lyrics 恒 nil）→ 每首必入补全队列；`ImportEngine.swift:136-139`。
  - `LocalLibrary+Writeback.swift:182-206`：`runCompletion` 只用 `matching.match` 合并 `DisplayedTrack`（`MetadataMatchingLive.swift:16-33`）；不下载封面字节、不取歌词、不写旁车；`MetadataOverrides.swift:49-69` 合并 `coverURL`（可能是远端 URL）。
  - 无标签兜底：`ImportEngine.swift:202-203`：`title = 文件名去扩展名`，`artists = [未知歌手]`；**没有** `parseFileName`（旧 `NameMatch.swift:812-831`）把 `歌手 - 歌名`/`歌名 - 歌手` 拆开。
  - 旧 f93a0f19 根因：导入链路没有联网匹配；文件名兜底死拆「歌手 - 歌名」遇到「歌名 - 歌手」拆反；猜值当真值。v3 有 matcher，但 tagless 走 `未知歌手 + 全文件名`，查询必歪 → 匹配大概率 no-match（A/Q 轮 5 个夹具也显示 no-match 重试）。
- 影响：导入成功 ≠ 信息完整；旧版「封面/歌词缺失」仍会部分复发；每首无谓进补全队列（700 首→队列 500 上限/每轮 20/失败 3 次）；`unreadable` 文件标不可读但列表仍出现。

### R7（P1，帧证+码）入口重叠 + 禁用按钮不可读 + 无全选/无已导入标记
- 证据：
  - ImportSheet 同时放「选择文件导入」（亮 CTA，`ImportSheet.swift:71-86`）与「从 App 目录导入」（列表含 `Download/Music`）；两处指向同一批文件（§1.2）。用户走前者选 App 内文件，是**绕了一圈做同一件事**；本次因 R0 还没走通。
  - 「导入所选 0 首」：`ImportSheet.swift:131` `.opacity(selectedPaths.isEmpty ? 0.4 : 1)` + `foregroundStyle(Palette.surface)`；深色下文字与底色几乎同色 → `t030/t150` 帧里看起来像**空胶囊**（§10.1）。这会让「从 App 目录导入」看起来没有可点的导入按钮；而首两行正是那两首。
  - 无「全选」「搜索」「只看未在列表」；`ForEach` 非懒加载（`ImportSheet.swift:24-34,137-139`）；700 行在打开/刷新时全量建视图 → 可能卡顿（**【推】**，A 轮只测 5 首）。
  - 旧版有「全选本页」「扫描整个 JZ 音乐并导入」（旧 `DownloadsTabView.swift:1917-1928,2133-2148`），且全容器扫描跳过 `Download/Music`（旧 `DownloadManager.swift:2628`）。
- 影响：即使 R0 修好，用户仍会优先走亮 CTA 的 Files 选择器去选 App 内文件；一旦选择器再出问题就完全卡住。App 目录的真实价值（就地认领旧曲库）被「看起来只有 7 个文件 + 空胶囊」掩盖。

### R8（P1，确认）旧版「共享到 JZ 音乐」不经过选择器的兜底被丢了
- v3 `Info.plist:57-60` 只有 `UIFileSharingEnabled` / `LSSupportsOpeningDocumentsInPlace`，**无 `CFBundleDocumentTypes`**（旧 `Info.plist:54-75` 有 public.audio/mp3/m4a/flac/wav/aiff 等）；`AppDelegate.swift` 无 open-in；`.onOpenURL` 只处理 `jzmusic://`（`RootShellView.swift:147-150`、`AppIntentRouter.swift:95-101`）。
- 旧版在 v2.4.46 把「共享到 JZ 音乐」当第三条不经过选择器的路（CHANGELOG 6346-6372）；v3 只剩选择器与 App 目录两条。**在 R0 未修/系统选择器真的不可靠时，v3 没有已验证的退路。**【史】+【码】

### R9（P2，确认）「App 目录」扫描范围与文案/自定义位置不一致
- `LocalLibraryLive.swift:20` 只扫 `Documents` 根与 `Documents/Download/Music`（不递归、不扫 `Documents/Music` 等子目录、不扫自定义保存位置）；`:116` 文案「把歌放进「JZ 音乐」文件夹，这里会列出来」会让用户把歌放进子文件夹后看不到。
- 旧版可进子文件夹 + 全容器递归（旧 `DownloadsTabView.swift:1831+`、`DownloadManager.swift:2612-2637`）。
- 自定义保存位置：下载/导入目标可到外部目录（`DownloadFileWriter.swift:134-181,233-247`），App 目录列表看不到。

### R10（P2，确认）取消/并发/报告细节
- `LocalLibraryModel.swift:96-99` 取消时立刻 `isImporting=false`，引擎仍可能跑到下一个检查点；进度回调可能再把 `isImporting` 置真（`LocalLibraryModel.swift:215-220`）。
- 重入：`ImportEngine.swift:73-78` 返回所有 URL `.storageFailed`（「存不进 App 目录」），应为「正在导入中/请稍后」。
- 关闭 sheet：`ImportSheet.swift:38-41` 只是 `onClose`；导入中可关闭，进度/报告留在已关的 sheet，下载页无横幅；失败只在 sheet 里可见。
- `ImportSheet.swift:241` `ForEach(report.failures, id: \.fileName)`：不同目录同名文件会重复 id（SwiftUI 行为未定）。
- `ImportFailureReason.duplicate`（`LocalLibraryModels.swift:198`）从未产出；重复只以报告计数出现（`ImportReport.duplicates`），无逐条。

### R11（待查/可能 P0）下载页 0 首 vs 盘上 700 个未入库旧文件
- 12-14 真机 A 轮证物（同一测试机；27.38 GB 与 12-21 录屏一致）：`Download/Music` 700 文件 / 27,380,445,037 B；`legacy_record_count=688`、`legacy_files_present=688`、`new_record_count=6`（`evidence/v3-M5/device/import/a/after-import.json`）。
- 12-21 录屏：下载页 0 首；路径菜单 27.38 GB；`Data/Downloads.json` 状态未知。
- 代码：旧版记录要到 M9 才迁移（`StorageAuditRules.swift:4-7`）；`DownloadRecordStore.load()` 读 `Data/Downloads.json`，空/坏 → `[]`（`DownloadModels.swift:139-149`）。若 12-21 之前没有清数据而记录从 6 变 0，可能是记录丢失/解码失败/被清理，属另一条 P0，需拉 `Data/Downloads.json` 核对（判据 D13）。**【待查】**

### 不是根因的（已排除，别再往这叠补丁）
- **主线程阻塞**：v3 导入在 actor（`ImportEngine`/`LocalLibrary`/`TagReadingLive`/`DownloadFileWriter`）；本次选择器打开期间没有导入在跑；旧 v2.4.42 的「主线程堵死」不解释本次。**【推】（低概率，仍需日志排除）**
- **选择器进程卡死**：同一段录屏里标题菜单（146.7–148.7s）与下拉关闭（149.1s）都正常，Files UI 响应。
- **写盘/列表刷新**：`adopt` → `insertImported` → `persistAll` → `broadcast` → `DownloadModel` 订阅；A 轮真机 5 首 PASS + 列表行出现；不是本次失败点。
- **App 自己容器内的安全作用域/所有权**：自身 `Documents/Download/Music` 不需要 scope；本次是连 picker 都没收起，尚未走到 `stage`/`startAccessing`。R3 是外部文件/修好 picker 后的下一道坑。
- **取消导致误报**：v3 当前取消是静默（与文档一致），录屏 150s 无错误提示是预期行为；错的是**失败时也没具体原因**（R4）。

---

## 5. 结构性修复方案（一套引擎、两条来源语义、一条外部获取路径）

> 原则：不为这次 bug 加特判；同事实只留一个真值源；能写不出来的错误就不靠人记。以下按「先止血、再结构」排序，但结构一次定清，避免第二轮再回退。

### 5.1 目标结构

```
[外部文件] 系统选择器(唯一外部入口)
     └─ FilePicking 端口（Platform 层：UIKit UIDocumentPickerViewController(asCopy:true)
            + 顶层 VC 模态 + 多选 + 显示扩展名 + 取消/失败/日志）
            ↓ [URL]（app 自有临时副本；asCopy 由系统复制到 tmp/Inbox）
[App 内已有] 目录扫描(仅 App 容器/自定义保存位置)
     └─ InContainerSource（只返回未认领文件；不复制）
            ↓
       ImportAcquire（唯一「获取/认领」层；Platform 实现）
         - external: 先把全部 URL 抢进 Cache/ImportStaging（40s 预算/连续 5 ENOENT 停）
         - inContainer: 已在 Download/Music → 就地；否则搬到库目录（事务化）
            ↓ AcquiredFile { stagedURL/原地URL, originalName, bytes, container, ownership, origin }
       ImportEngine（唯一引擎，JZDomain）
         校验(格式表/大小/可读) → 读标(自有解析器+AVFoundation 时长) → 去重 → 落盘/登记 → 写记录 → 补全入队
            ↓ ImportReport（成功/重复/失败/取消 + 真实原因 + 下一步）
       DownloadRecord（唯一列表真值源）→ broadcast → 下载页
```

**硬边界（结构上让错误写不出来）**：
1. **先修 R0：选择器改回旧版验证过的 UIKit `asCopy:true` 适配器**。`ImportSheet` 不再直接用 `.fileImporter`；改为 `model.pickFiles()` → Platform 的 `DocumentPickerLive`：
   - `UIDocumentPickerViewController(forOpeningContentTypes: audioTypes, asCopy: true)`；`allowsMultipleSelection = true`；`shouldShowFileExtensions = true`；从 key window 顶层 VC 模态 present；顶层被占用时短重试；delegate 分开 `didPickDocumentsAt` / `documentPickerWasCancelled`；每步写日志。
   - 若团队坚持 SwiftUI `.fileImporter`：必须先用 §7.4 的 A/B 证明在当前 iOS 上「打开」能稳定回调，并用 iOS 17 的 `onCancellation` 重载 + 日志；否则不许上线。**不要再猜「系统层面」**——旧版最后是用 UIKit `asCopy:true` 解决的，v3 没有理由退回失败机制。
2. **`ImportEngine` 不许碰源 URL**：只能拿 `AcquiredFile`。源 URL 的 `startAccessing`、属性、复制、iCloud 占位全部在 Platform 的 acquire 内完成；引擎不调用 `DownloadFileWriter.exists/size` 于源 URL。→ 消灭 R3，且 `stage` 失败不再错标「文件太大」。
3. **所有权二选一**：`.externalStaged`（本轮新建，可移动/回滚删）vs `.inPlace`（用户已有文件，**任何情况下不许 remove/覆盖/改名**）。回滚只删 `.externalStaged` 或本轮新生成的目的地副本。
4. **命名集合唯一**：`taken = 记录里的 fileName ∪ Download/Music 盘上文件名 ∪ 自定义保存位置文件名 ∪ 本批已用名`；生成名字只走这一个函数（复用/保留旧 `uniqueBaseName` 口径）。`adopt` 目标存在 → **抛冲突**（或先换唯一名），**禁止 `removeItem(target)`**；真正需要替换旧文件时走显式「替换」动作（不在导入里）。
5. **外部文件先全抢再解析**：`acquire` 一次性把选择器返回的全部 URL 拷进 `Cache/ImportStaging`（同卷 move/克隆；40s 预算；连续 5 个 ENOENT 即停；记录「没赶上 N 个」并给分批指引）；之后解析不再受 tmp 清理影响。→ 恢复 r167。
6. **App 目录入口重新定位**：改为「**App 内已有音乐/旧版曲库认领**」：
   - 只列**未被记录认领**的文件；已认领不列（或明确标「已在列表」）；
   - 已在 `Download/Music` → 就地登记（零复制、零改名、不删源）；在 `Documents` 根/其他子目录 → 移入库目录（事务化，入库成功后再删源，或保留源并标来源）；
   - 支持「全选/搜索/只选未认领」；列表用 `LazyVStack`/`List`；
   - 文案改成「这里的歌已经在 App 里，认领后直接进下载列表，不复制文件；外面来的歌用「选择文件」」；
   - **旧版 27GB 曲库**：能读旧 `downloads.json` 就优先按旧记录认领（M9 迁移的只读子集）；没有旧记录再扫描盘上文件。**不要要求用户手动逐批导入 700 首来迁移。**
7. **`Info.plist` / Open-In**：若拍板保留「共享到 JZ 音乐」作为不经过选择器的外部入口，则恢复 `CFBundleDocumentTypes`（audio UTType 列表）+ `onOpenURL`/AppDelegate file URL 接同一 acquire；否则明确不做，别留半截。**若 UIKit 选择器 A/B 仍失败，Open-In + App 内认领就是主路径。**
8. **格式表唯一**：`LocalLibraryPolicies.Import.supportedExtensions` 由 `StreamPolicies.playableContainers` 推导/对齐；UTType 列表从同一表生成（`UTType(filenameExtension:)`），去掉 `.item`；补齐旧版支持（若拍板：m4b/aiff/aif/caf/alac）；ape/ogg 若保留必须明确「不可播放」策略；aac 保持 `.aac`；对未知/改后缀做文件头嗅探（旧版 mp3/flac/m4a/wav）。
9. **读标唯一**：导入读标改成「自有解析器（`TagContainerEditor.readFacts`）优先；AVFoundation 只补时长/系统能读的字段」；把嵌入歌词写 `.lrc`；`LocalFileFacts.lyrics` 真正填上；补全队列只在 **title/artist/album/cover/lyrics 真缺** 时入队；`runCompletion` 若要补封面/歌词，必须真的取字节/取词并写旁车，否则改名「仅补展示信息」且不要宣称补全。
10. **错误分类 + 文案收口**：见 §6；所有用户可见失败/空态文案进 `FailureCopy`（G15）；诊断落盘（见 §6.3）。
11. **picker 阶段日志（本次定案缺的就是这个）**：在 `Diagnostics` 增加持久化 `import.log`（或扩充导出，至少保留最近一次导入的 picker/grab/parse 事件，不被 200 条环冲掉）：`picker.presented` / `picker.callback n` / `picker.cancelled` / `picker.failed domain/code` / `grab.start n` / `grab.done x/y` / `import.done`。这样下一次再报「无法导入」，先看日志就能分清：没回调 / 取消 / 拷贝慢 / 权限 / 空间 / 上限 / 读标失败。

### 5.2 改动面（仅建议，不在本次落码）

| 层 | 文件 | 改什么 |
|---|---|---|
| Platform | 新 `DocumentPickerLive.swift`（JZPlatform） | 替换 `.fileImporter`：`UIDocumentPickerViewController(asCopy:true)` + 顶层 VC + 多选/扩展名 + 取消/失败 + 日志 |
| Platform | `LocalLibraryLive.swift` | `LocalImportSourceLive.acquire`（先 scope 后属性、全抢、保留 NSError、iCloud 识别）；`appFolderAudioFiles` 扫未认领+自定义位置；`TagReadingLive` 用自有解析器+时长兜底+歌词 |
| Platform | `DownloadFileWriter.swift` | `adopt` 禁止隐式覆盖；新增 `registerInPlace`/`commitNew`；冲突返回错误；回滚只删本轮文件 |
| Domain | `ImportEngine.swift` | 输入改 `AcquiredFile`；先 acquire 后 parse；所有权感知的 commit/rollback；命名查盘；错误分类；进度两阶段；去掉源 URL 的 `exists/size` |
| Domain | `LocalLibraryModels.swift` | `ImportOrigin`/`ImportOwnership`/`AcquiredFile`；`ImportFailureReason` 加关联原因；`ImportReport` 加分组/下一步；进度 phase |
| Domain | `LocalLibraryPolicies.swift` | 格式表与可播对齐；批量/预算/上限常量；`FailureCopy` 迁移 |
| UI | `ImportSheet.swift` | 去掉直接 `.fileImporter`，改 `model.pickFiles()`；App 目录列表改认领、未认领过滤、全选/搜索、Lazy；按钮禁用态可读；报告/失败/下一步；关闭保护；同名 ForEach 用 UUID |
| UI | `LocalLibraryModel.swift` | `pickFiles()`、取消语义、并发保护、报告保留 |
| Core | `FailureCopy.swift` | 导入失败/空态/下一步文案唯一出处 |
| Core/Infra | `DiagnosticsLive.swift` / 导出 | 持久化 import 日志；picker/grab/parse 事件 |
| App | `Info.plist` / `RootShellView.swift` / `AppDelegate.swift` | 若拍板恢复 Open-In：声明 audio UTType + file URL 进同一 acquire |
| Tests | `ImportEngineTests.swift`、新增 `LocalImportSourceTests.swift`、`ImportMetadataUITests.swift`、`tools/dev/device_*` | 见 §7 |
| Docs | `v3-M5-plan.md`、FR 追溯、M9 迁移说明 | 更新缺口/判据状态；登记旧版曲库认领 |

### 5.3 明确不要做的

- 不要给 `.fileImporter` 加 `sleep`/延迟/“先关菜单再弹”的补丁来“修”回调；先用日志与真机 A/B 证明。
- 不要把「从 App 目录导入」继续当系统选择器失败的 workaround；两个入口必须语义不同（外部导入 vs 内部认领）。
- 不要在 `adopt` 里保留 `removeItem(target)` 再靠“我们应该不会重名”兜底；重名冲突必须由命名集合/返回错误显式处理。
- 不要把 ENOENT/权限/空间/iCloud/超限/读标失败全部塞进 `.storageFailed` / `.unreadable` 两个筐。
- 不要宣称支持 ape/ogg 却不在导入时校验可播性/明确告知；不要用 `.item` 让任意文件可选后靠报错兜底。
- 不要为“旧版 664 首能导”再把 `maxFilesPerBatch` 放大到 700 而不做先抢/分批/空间预检；200×平均 40MB 的 tmp+staging+最终三份峰值也要预检可用空间。
- 不要新增第二套导入/去重/标签读取；就是现有 `ImportEngine` + `TagContainerEditor` 收口。

---

## 6. 失败分类与可执行提示（建议口径）

### 6.1 错误分类表（检测点 → 文案 → 下一步 → 诊断）

| 分类 | 检测点（建议） | 用户可见提示（建议，全部进 `FailureCopy`） | 下一步 | 诊断（持久化） |
|---|---|---|---|---|
| 选择器取消 | `onCancellation` / `documentPickerWasCancelled` | 不报错；可选轻提示「已取消」 | 重选 | `import.picker-cancelled` |
| 选择器失败/无回调 | delegate error / `.failure`；或超时无回调（如 5s） | 「文件选择器没有把文件交回来：请重试；仍不行改用「共享到 JZ 音乐」或 App 内已有音乐」 | 重试/换入口 | `import.picker-failed domain/code`；`import.picker-no-callback ms` |
| 临时副本过期 | acquire 时 ENOENT 4/260；连续 5 个即停 | 「系统临时副本过期：N 首没拿到，已导入 M 首。请一次选 150 首以内再导一次」 | 分批重试 | `import.temp-expired` |
| 无权限 | scope 失败 / EACCES 257 | 「没有权限读取「X」：在「文件」里长按 → 共享/存到「我的 iPhone」后再选」 | 另存后重试 | `import.permission-denied` |
| iCloud 未下载 | `isUbiquitousItem` 且未下载 / scope 失败 + 文件缺失 | 「「X」还在 iCloud，没下载到本机：先在「文件」里打开一次」 | 下载后重试 | `import.not-downloaded` |
| 不支持格式 | 扩展名不在表 / 嗅探不符 | 「「X」是 <ext>，iOS 不能播放；支持：…」 | 转码/换文件 | `import.unsupported ext` |
| 文件太大 | > 200MB | 「「X」超过 200MB，没导入」 | 换文件 | `import.too-large` |
| 批量超限 | 选中 > 200 | 「一次最多 200 首：多出的 N 首没导入，请分批」 | 分批 | `import.batch-overflow` |
| 存储空间不足 | `fileWriteOutOfSpace` / 预检 | 「存储空间不足，导入中断；已导入的保留，清理后重试」 | 清理 | `import.disk-full` |
| 落盘失败 | copy/move 错误 | 「写不进 App 目录（<原因>）；已回滚，无残留」 | 重试 | `import.storage-failed domain/code` |
| 写记录失败 | insert 数量不符 | 「文件已回滚，没能写进列表；重试一次」 | 重试 | `import.record-failed` |
| 重复（同文件/同一首） | 字节指纹/身份引擎 | 「跳过重复 N 首：…」 | — | `import.duplicate` |
| 坏文件/读标失败 | 自有解析 + AVFoundation 都读不出 | **待拍板**：默认「不可读，未导入」（推荐）；或保留并标不可读 | 换文件/修复 | `import.read-failed` |
| 取消导入 | 取消标记 | 「已取消（已导入 N 首）」 | — | `import.cancelled` |
| 重入 | `importing` 为真 | 「正在导入中，等这一批完成」 | 等 | `import.reentrant` |

> 现状对照：v3 目前只有「不支持的格式 / 文件太大 / 读不了这个文件 / 存不进 App 目录 / 已经在列表里」5 个粗类（`LocalLibraryModels.swift:193-209`），且 R3/R4 会把多种真因映射错；**R0 的「无回调」连分类都没有**。上表是替换口径，不是叠在旧类上打补丁。

### 6.2 提示位置/时机

- picker 返回成功后 ≤1s 内进入进度态（即便先抢也要显示「正在取回 x/y」）；解析阶段显示「正在导入 x/y」；`ImportProgress` 加 `phase`。
- 结束报告固定在 sheet 顶部（现有 `ImportSheet.swift:28-31` 已置顶），按「成功 / 跳过重复 / 失败」分组；失败每条显示**文件名 + 真因 + 下一步**，不只一个词。
- 导入中关闭 sheet：要么禁止（导入中禁用关闭/下滑），要么在下载页显示横幅/入口「导入 N 首完成/失败 M 首」；不要只把报告留在已关闭的 sheet 里。
- picker 取消：不要弹错误（`onCancellation`/delegate cancel）。
- picker 无回调：5s 超时给明确提示（「文件选择器没有把文件交回来」），并保留日志；不要让用户连点 5 次无任何反馈（本次录屏）。**【新增判据：picker 5s 无回调即视为失败，而不是静默】**
- 同名失败项：`ForEach` 用 `UUID`/index，不用 `fileName` 做 id。

### 6.3 取证日志（必须先落）

- 旧版靠 `诊断/import.log` 才在两轮内定案 59s 根因（CHANGELOG v2.4.51）；v3 只有 200 条内存 ring（`DiagnosticsLive.swift:8-24`），本次 5 次「打开」无响应也没有任何日志。建议：
  - 在 `Documents/诊断/import.log` 追加写（或 `Data/Diagnostics` 专用文件），每条带时间戳，记录 picker 呈现/回调/取消/失败、acquire 起止/预算/缺失计数、每文件失败 `domain/code/localizedDescription`、adopt 冲突、最终报告。
  - 同时进 `DiagnosticsPort` 最近 200 条，便于「一键导出诊断」顺带带走；但**不能只依赖内存环**。
  - 覆盖：`import.picker.presented`、`import.picker.callback`、`import.picker.cancelled`、`import.picker.failed`、`import.picker.no-callback`、`import.acquire.*`、`import.fail *`、`import.done *`。

---

## 7. 判据（本机 / UI / 真机 + 取证）

> 现状基线：本机有 `ImportEngineTests` 11 例（`ImportEngineTests.swift:316-604`，纯假件）；**没有 `LocalImportSourceLive`/`TagReadingLive`/picker 的测试**；UI 用例只验入口/关闭（`ImportMetadataUITests.swift:20-52`）；真机 A 轮只验了「Documents 根 5 首 → App 目录导入」（`v3-M5-plan.md:100`、`evidence/v3-M5/device/import/a/*`）。以下判据对当前 v3 多处为**红**，用于施工后验收。

### 7.1 本机 / CI（逻辑 + 静态闸）

| ID | 判据 | 当前状态 | 取证 |
|---|---|---|---|
| L0 | picker 适配器可单测：`PickOutcome`（picked/cancelled/failed/noCallback）→ 对应状态/文案；`DocumentPickerLive` 用假 presenter 验证「取消不报错、失败映射、无回调超时」；`ImportSheet` 不直接依赖 `.fileImporter` | 当前**红**（无适配器/无 onCancellation/无超时） | 新单测 + 审查 |
| L1 | `ImportEngine` 不再用 `DownloadFilePort` 摸源 URL；源 URL I/O 只在 `LocalImportSourceLive.acquire`。可用纯逻辑/依赖注入测试：源 URL 在假 files 里不存在，仍能通过 acquire 成功 | 当前**红**（`ImportEngine.swift:174-179`） | 新单测 + 代码审查/静态检查 |
| L2 | 先抢后解析：acquire 阶段把全部 URL 拷进 staging 后才读标；40s 预算；连续 5 个 ENOENT 即停；报告 `tempExpired` + 下一批指引 | 当前**红**（无 acquire 阶段） | `ImportEngineTests` 新用例（假时钟/假缺失）；对齐旧 `ImportGrabRules`（`r167_mini_assertions.swift:19-58`） |
| L3 | ENOENT(4/260) / EACCES(257) / ENOSPC / iCloud / 超限 / 读标失败分别映射到 §6 分类；原始 NSError 进诊断 | 当前**红**（`LocalLibraryLive.swift:58-60`、`ImportEngine.swift:186-190`） | 新单测 + 假 `DiagnosticsPort` 断言事件 |
| L4 | 重名冲突不覆盖：预置未入库 `Download/Music/周杰伦 - 晴天.mp3`（内容 B）；导入标签为 周杰伦/晴天 的外部文件（内容 A）→ B 仍在（或唯一名 A/跳过），绝不静默替换；报告说明 | 当前**红**（`ImportEngine.swift:90-91,211-213`、`DownloadFileWriter.swift:45-47`） | 新单测（假 files 记录 remove 调用 + 内容）；真机判据 D5 |
| L5 | 就地认领：App 目录来源已在 `Download/Music` → 不复制、不改名、不删源；取消/入库失败不删源；记录用现有 fileName/localPath | 当前**红**（`stage`+`adopt` 复制/改名/可能删源） | 新单测 + 假 files 断言 `adoptedPaths`/`removedPaths` 为空；D5 |
| L6 | 批量 >200：返回明确 `batchOverflow`（或自动分批），绝不标 `.storageFailed`；单批总字节/可用空间预检 | 当前**红**（`:93-101`） | 新单测；D11 |
| L7 | 格式表与 `playableContainers` 对齐/显式政策：ape/ogg 按拍板；aac 保持 `.aac`；未知后缀按头嗅探；m4b/aiff/caf 按拍板 | 当前**红**（`LocalLibraryPolicies.swift:11-19`、`StreamPolicies.swift:42-44`） | 新表驱动单测（扩展名→容器→目的地扩展名） |
| L8 | 读标：FLAC Vorbis title/artist/album/cover、MP3 ID3、M4A ilst 由自有解析器读出；嵌入歌词写 `.lrc`；`facts.lyrics` 非 nil → 完整文件不入补全 | 当前**红**（`TagReadingLive` 只 AVFoundation、不读词；`missingFields` 恒含 lyrics） | 用 `tools/dev/import-fixtures/*` 或新夹具单测；真机 D2/D10 |
| L9 | 去重：同字节文件二次导入跳过；同一首不同文件跳过/按拍板替换；同批重名加序号；不产生重复记录/重复文件 | 当前部分（身份去重有；无字节哈希；不替换音质） | `LocalDedupeTests` + 新用例；D8 |
| L10 | 取消/回滚：取消后无 staging、无本轮新文件、无旁车；`.inPlace` 源绝不删 | 当前部分（外部 staged 会回滚；inPlace 有删源风险） | 新单测；D3 |
| L11 | 文案收口：所有导入失败/空态/下一步文案只来自 `FailureCopy`；`ImportFailureReason.displayName`/`ImportReport.summary` 不再直接出用户字符串 | 当前**红**（`LocalLibraryModels.swift:200-247`） | 静态闸 + 审查 |
| L12 | 断言数只增不减；新增用例在 CI logic 跑；0 skip | 待施工 | CI 日志 |

### 7.2 UI / 模拟器（XCUITest）

| ID | 场景 | 通过标准 | 当前状态 | 取证 |
|---|---|---|---|---|
| S0 | picker 入口（不能操作系统选择器）：仅在单元测试覆盖 PickOutcome；UI 只验证「选择文件」按钮可点、sheet 正常 | — | 无 picker 测试 | 单测 + 真机 |
| S1 | App 目录导入 2 首（模拟器 Documents 预置 2 个夹具） | 打开 ImportSheet → 列表显示未认领 2 行；点选 2 行 → 按钮文案**可读**「导入所选 2 首」且可点；导入 → 进度/报告「导入 2 首」；关闭 → 下载页出现 2 行；再开 ImportSheet 不再列这 2 首（或标已导入） | 当前部分：A 轮真机 Documents 根 5 首 PASS；模拟器无此用例；按钮禁用态不可读 | XCUITest 截图 + 断言 + 模拟器容器列表 |
| S2 | App 目录为空 | 显示空态文案；不出现空胶囊/不可点按钮；不崩 | 当前部分（文案有；空胶囊仍在） | 截图 |
| S3 | 导入中取消 | 进度态出现；取消后报告「已取消（已导入 N 首）」；无残留；源文件仍在 | 未验（需可拖慢的夹具或测试 seam） | 截图 + 容器检查 |
| S4 | 失败可见 | 选 1 个不支持格式/超大文件 → 报告逐条显示真因 + 下一步；不静默；关闭再开仍在/可查 | 当前部分（有失败行，但只有粗原因） | 截图 + 断言 |
| S5 | 导入后收藏可见 | 点红心 → 收藏页出现；重启模拟器仍在 | 未验 | 截图 + 记录文件 |
| S6 | 700 行列表性能 | 打开/滚动不卡顿（首帧/滚动帧时间有界） | 当前非懒加载；未验 | Instruments/帧时间（推断风险） |

### 7.3 真机（必须逐条；串行排队，一人操作）

> 工具：`tools/dev/device_push_import.py`（推 Documents）、`tools/dev/device_import_evidence.py`（拉记录/队列/哈希）、`tools/dev/device_download_files.py`（ls/pull/rm/stat）、`tools/dev/phone_tool.py`。**所有测试文件用 `jzimp-` 前缀；不碰老板 700 首旧文件**（除 D5 的专用测试名 `【AAA】` 且先用唯一名核对）。取证统一：屏幕录制（开触控显示或第二机位拍手）+ 新 `import.log` + `下载页/ImportSheet/报告` 截图 + HouseArrest 拉取 `Data/Downloads.json`、`Download/Music` 列表/哈希、`Cache/ImportStaging` 空、`诊断` 导出。

| ID | 场景 | 通过标准 | 当前可过？ | 取证 |
|---|---|---|---|---|
| **D0** | **picker A/B（最高优先，先定 R0）**：① 当前 `.fileImporter`，在**外部/新建小目录**选 1 个小 MP3 → 连点 2–3 次「打开」；② 当前 `.fileImporter`，在**录屏同条件**（`Download/Music`，选 2 首）→ 连点 2–3 次；③ 换 UIKit `UIDocumentPickerViewController(forOpeningContentTypes:[.audio], asCopy:true)` 顶层 VC，对 ①② 各重复；④ 可选：`.fileImporter` 挂到 root（非 sheet）/单选/外部 App 文件/iCloud 文件，隔离变量 | ① 若外部小目录可用、② 失败 → 触发条件含「本机容器/大目录」，对应 asCopy 或路径处理；① 也失败 → `.fileImporter` 呈现/回调问题；③ 若 UIKit 通过 → 采用 UIKit asCopy:true；若①③都失败 → 系统/OS 层，转 Open-In + App 内认领主路径，并记录 iOS 版本 | **未验；录屏已显示 ② 失败（5 次按压）** | 录屏（0.05s 抽帧判按压）+ `import.log`（presented/callback/no-callback）+ 版本截图 |
| D1 | **从「文件」外部导入 1 首 MP3**（放到另一 App 文件夹或 iCloud Drive，点「选择文件」→选 1→点右上「打开」→等） | `import.log` 出现 `picker.callback 1`；≤1s 进度；报告「导入 1 首」；关 sheet 后下载页 1 行；`Download/Music` 有文件；断网可播；红心进收藏且重启仍在 | **未验**；当前 R0 阻断 | 录屏 + log + pull + 截图 |
| D2 | **从「文件」外部导入 2 首（1 MP3 + 1 FLAC）** | 同上，报告「导入 2 首」；FLAC 歌名/歌手/专辑/封面/歌词按拍板完整；FLAC 可播 | **未验**；R0/R6 风险 | 录屏 + log + pull + 文件哈希 + 播放截图 |
| D3 | **选择器取消**（选 2 首后下拉关闭） | 不出现错误提示；无进度/报告；无文件写入；无 staging 残留；`import.log` 有 cancelled | 录屏已显示「无错误/无导入」；log 未验 | 录屏 + log + 列表 |
| D4 | **App 目录导入**（`device_push_import.py` 推 2 首到 Documents 根；开 App 目录→选 2→导入） | 报告「导入 2 首」；下载页 2 行；`Download/Music` 2 首；源文件处置符合拍板（保留或移走）；无残留 | A 轮 5 首 PASS（旧逻辑）；需按新认领逻辑复验 | 录屏 + pull + 截图 |
| D5 | **旧曲库就地认领 + 覆盖保护**：① 在 `Download/Music` 预置未入库的 `【AAA】jzimp - 碰撞测试.mp3`（内容 B，测试后删）；② 用外部文件（内容 A，标签 artist=`【AAA】jzimp`、title=`碰撞测试` → `DownloadFileNaming` 目标名正好是 `【AAA】jzimp - 碰撞测试.mp3`）导入；③ 再从 App 目录认领该预置文件；④ 取消/入库失败注入 | ② 不得覆盖 B（B 哈希不变，A 用唯一名或跳过）；③ 不复制不改名，记录指向原路径，文件计数不变；④ 取消/回滚后 B 仍在 | **当前红**（R1） | 预置/导入前后哈希（`device_import_evidence.py --file-hashes-json`）+ 文件列表 + 录屏 + log |
| D6 | **无权限 / iCloud 未下载**：iCloud Drive 放 1 首不下载（或另一 App 容器无权限）→ 选文件 | 给出对应具体提示（「还在 iCloud…先下载」/「没有权限…」）+ 下一步；≤3s 可见；不报「存不进 App 目录」；无残留；若系统自动下载则成功导入 | 当前**红**（R3/R4） | 录屏 + log（domain/code）+ 截图 |
| D7 | **无文件**：空 App 目录；或选文件后源被删 | 空目录显示空态；源消失报「文件不存在/已移走」，不伪装成功 | 部分（空态有；源消失归 unreadable 无下一步） | 截图 + log |
| D8 | **重复文件**：D1/D2 后再导同一文件；同批两份同名；同一首不同音质（按拍板） | 报告「跳过重复 N 首」；列表/磁盘不增；同批同名 `... 2`；音质替换按拍板 | 部分（身份去重有；无字节哈希/不替换） | 录屏 + pull 记录/文件计数 + log |
| D9 | **失败可见**：重命名 `.txt`→`.mp3`（或拍板的不支持格式）；>200 首；>200MB 文件；**picker 连续 2–3 次无响应超时** | 逐条失败显示真因 + 下一步；不静默、不假成功；超限与副本过期分开；无回调有 5s 超时提示；报告停留可读 | 当前**红**（R0/R2/R4/R5） | 录屏 + 截图 + log + pull |
| D10 | **导入后链路**：列表/收藏/离线播放/重启/存储自检 | 列表 0→N（含首数/体积）；点行播本地；断网仍可播；红心收藏；重启仍在；`Data/Downloads.json` 有记录；`Cache/ImportStaging` 空；自检无孤儿误报 | 写入/刷新应可过（A 轮）；封面/歌词按 R6 可能红 | pull JSON + 哈希 + 录屏 + 截图 |
| D11 | **批量回归（旧 r167）**：一次选 150 首（先）；再 200 首/700 首（按拍板） | 150 首全进；200/700 按拍板：要么分批全进，要么明确超限提示；不出现「没赶上」假失败；进度两阶段；总耗时与预算记录 | 当前**红**（R2） | 录屏 + log（grab/parse 时间）+ pull 记录 |
| D12 | **700 首旧曲库 App 目录**：先在测试容器/备份上或只读统计；不碰真旧文件 | 列表性能可接受；只列未认领；全选认领 0 复制、0 覆盖、0 删除；700 条记录/文件数一致；可与 M9 迁移合并验收 | **未验**；当前红（R1/R7） | 录屏 + 前后 `ls`/哈希 + 记录计数；最好在测试机/克隆容器做 |
| D13 | **记录层核对（R11）**：拉 `Data/Downloads.json` 与 `legacy downloads.json` | 若记录应存在而列表 0：定位是空/坏/被清/迁移未做；给出结论；不把迁移缺口伪装成导入失败 | **待查** | `device_import_evidence.py --records-json` + 旧 `downloads.json` |
| D14 | **版本/环境取证** | 记录机型、iOS 版本、App 版本/构建、文件所在位置；log 带版本 | — | 设置→关于页截图 + 诊断导出 |

### 7.4 本次录屏的「最小真机判据」（定 R0）

录屏已经给出「5 次按下无响应」；下一步只需一次受控 A/B，把「换什么能好」钉死：
1. **A（外部小目录）**：在**小目录**放 1 个 `【AAA】jzmp3-test.mp3`（外部文件/新建目录，排除 700 首大目录与 App 自身容器干扰）；
2. **A′（复现同条件）**：在 `Download/Music`（700 首/27GB）选 2 首——先确认是不是「大目录/本机容器」触发；
3. 录屏开触控显示（或第二机位拍手）；打开下载页→导入本地音乐→选择文件→选中→**像录屏一样连点 2–3 次右上「打开」**；
4. 判定：若按钮有按下态但 picker 5s 不收起/回调 → 记录 `picker.no-callback`；立刻导出诊断；
5. **B（UIKit）**：换 UIKit `UIDocumentPickerViewController(forOpeningContentTypes:[.audio], asCopy:true)` 顶层 VC 模态 adapter（旧版 `DocumentPickerPresenter` 同款），对 A 与 A′ 各重复 2–3 次；
6. 判定：UIKit 能收起+回调（`picker.callback 1`）→ **采用 UIKit asCopy:true**；若 A/B 都不行 → 系统/OS 层，记录 iOS 版本，改走 Open-In（`CFBundleDocumentTypes`）+ App 内认领为外部主路径，不要再让用户点「打开」；
7. 附加隔离（可选）：`.fileImporter` 挂到 root（不在 sheet）、单选、外部 App 文件、iCloud 文件各一次，确定触发条件。

---

## 8. 与老板原话逐条对应

| 老板/线索 | 审计回答 |
|---|---|
| 「下载页导入歌曲部分还是遇到旧版同样问题，无法导入」（12-20 第 5 条、12-21） | **12-21 录屏直接复现「点打开没反应」**：140.5–145.0s 至少 5 次按下「打开」，按钮有按下态，picker 不收起/无回调；146.7s 才点标题，147s 出现标题菜单，149s 下拉取消；App 未收到文件。根因是 v3 用回旧版已弃用的 `.fileImporter`；旧版最终验证可用的是 UIKit `UIDocumentPickerViewController(asCopy:true)` 顶层 VC 模态（v2.4.46 引入、v2.4.49 老板确认、v2.4.51 批量跑过 664 首）。另 R1–R4/R6 是修好 picker 后的下一批坑。 |
| 「旧版曾有完全相同的问题，必须查历史根因」 | 旧版是多轮叠加：v2.4.42 主线程阻塞（v3 已避免）→ v2.4.42–43 `.fileImporter` 失败 → v2.4.45 UIKit `asCopy:false` 失败 → v2.4.46 **UIKit `asCopy:true` 顶层 VC 模态**（可用）+ App 浏览器/Open-In 兜底 → v2.4.49 老板确认系统选择器可用 → v2.4.51 先抢后解析修 664 首 tmp 60s → v2.4.47/75 自有标签读+歌词。v3 只继承了 actor 与 staging 目录；**picker 回退到 `.fileImporter`（直接复发），先抢/真实错误/盘上重名保护/自有标签读/Open-In 都没继承**。 |
| 「只保留一套导入引擎与一条正确的文件获取路径」 | 保留 `ImportEngine` 唯一引擎；外部文件唯一走系统选择器（推荐 UIKit asCopy:true 适配器，先 A/B），App 内已有文件走「就地认领」（不是第二条引擎/不是 workaround）；两者输入统一为 `AcquiredFile`。 |
| 「从 App 目录导入定位与边界」 | 它不是选择器备胎；它是**App 内已有文件/旧版曲库认领**入口（不复制、不改名、不删源；只列未认领；支持全选；自定义位置也扫）。若 UIKit 选择器 A/B 仍失败，则 Open-In + App 内认领作为外部主路径，移除「必须点打开」的失败入口。 |
| 「旧版 27GB 曲库」 | 12-14 证物 700 文件/27.38GB、旧记录 688、新记录 6；12-21 列表 0。M9 迁移未做（`StorageAuditRules.swift:4-7`）。建议提前做「旧版记录/文件就地认领」，否则用户只能手动选 700 首，而且现版本会触发 R1/R2/R7。 |
| 「封面/歌词缺失」 | R6：导入读标只用 AVFoundation、不读嵌入歌词；每首必入补全；补全只改展示字段不取封面字节/歌词；无标签写死未知歌手+文件名，匹配易失。旧 f93a0f19/v2.4.75 的修法只继承了一小半。 |

---

## 9. 待老板拍板（按影响排序）

1. **系统选择器修法（最高优先，直接定 R0）**
   - A（推荐）：直接换回旧版真机验证过的 `UIKit UIDocumentPickerViewController(forOpeningContentTypes: audioTypes, asCopy: true)` 顶层 VC 模态适配器 + picker 阶段日志；`ImportSheet` 不再直接用 `.fileImporter`。代价：改一个 Platform 适配器；收益：旧版 2.4.49–2.4.51 已证可用，且可继续套「先抢后解析」。
   - B：先做 A/B（§7.4）再决定；若 `.fileImporter` 在某种配置下可用则保留 SwiftUI。代价：多一轮真机；收益：不误伤 SwiftUI。
   - C：若 A/B 都失败（系统/OS 层）：恢复 `CFBundleDocumentTypes` Open-In（共享到 JZ 音乐）+ App 内认领作为外部主路径，去掉/隐藏「点打开」的选择器；不要再让用户连点 5 次。
2. **旧版 27GB 曲库怎么进 v3（次高）**
   - A（推荐）：提前做 M9 的「旧版记录/文件就地认领」（读旧 `downloads.json` + 未记录文件扫描；0 复制、0 改名；保留旧文件名/旁车）。代价：M9 提前，工作量中高；收益：700 首一键回来。
   - B：保留手动「App 内已有音乐认领」（全选、就地、未认领过滤）作为过渡。代价：用户仍要进一次导入页点全选；需先修 R1/R7。
   - C：不做迁移，继续让用户用系统选择器选；风险：R2/R1/R3 下体验最差。
3. **「从 App 目录导入」定位**
   - A（推荐）：改为「App 内已有音乐认领」（不复制、只登记、未认领过滤、全选），主路径只留系统选择器；文案写清「外面来的用选择文件」。
   - B：保持两入口并列但都修好；容易继续让用户绕路（本次就是）。
   - C：若选 1-C（Open-In 主路径）：App 认领就是旧曲库/文件 App 放入的主入口，文案与全选必须做到位。
4. **支持格式范围**
   - A（推荐，对齐旧版）：可播 = mp3/m4a/aac/flac/wav/aiff/aif/caf/alac（+ 嗅探改后缀）；ape/ogg/wma 明确不支持并提示「iOS 不能播」；`aac` 保持 `.aac`。
   - B：保留 v3 现状 ape/ogg，但导入前校验可播性；不可播的文件明确标「仅归档/不可播放」或直接拒绝。代价：与「支持格式」文案/播放器行为要一致。
   - C：全支持（含 ape/ogg）并尝试转码？iOS 端无解码器，需引入第三方解码，成本高，不推荐。
5. **坏文件 / 读标失败策略**
   - A（推荐，对齐旧版 v2.4.47）：读不出标签/容器 → 拒绝并提示「不可读，未导入」；需同步改 `ImportEngineTests` 的 `testUnreadableFactsStillImportsFile`（`ImportEngineTests.swift:403-419`）与 `testMissingFieldsStillImportsAndEnqueuesCompletion` 的预期。
   - B：保留文件并标「不可读」，进补全/可手动编辑（v3 现状，测试 2b 已钉）；但需明确 UI 标不可读、不可播、且不假装成功。
6. **批量上限与分批**
   - A（推荐）：先抢后解析 + 每批 150–200 首自动/手动分批；超限给明确提示；可用空间预检。是否允许 700 首一次全选（自动分批串行）请拍板。
   - B：限制 200 首并直接拒绝超出；简单但 700 首要用户点 4 次。
7. **重复判定与音质替换**
   - A：字节指纹（同文件）+ 身份引擎（同一首）；同一首保留最高音质（旧版行为）；删除记录后重导可恢复。
   - B：只按身份跳过（v3 现状），不替换；实现简单但低音质会挡住高音质。
8. **iCloud 占位文件**
   - A（推荐）：识别未下载 → 明确提示「先在文件里下载到本机」；若选择器 asCopy 自动下载则直接成功。
   - B：导入时主动触发 iCloud 下载并等待（复杂、耗时、失败面大）。
9. **是否恢复「共享到 JZ 音乐」**
   - A：恢复 `CFBundleDocumentTypes` + file URL 接同一 acquire（旧版已验证的退路，成本低）；尤其若 1-C。
   - B：不恢复，只保留系统选择器/Open-In 拍板结果 + App 内认领。
10. **失败提示是否只放 ImportSheet**
    - A（推荐）：sheet 内报告 + 导入中禁止关闭（或下载页横幅保留结果）；取消不报错；picker 无回调 5s 超时提示。
    - B：允许关闭，结果只在下载页以横幅/入口保留。
11. **picker 无回调的判定口径**
    - 本次录屏 5 次按压无响应已被记录；建议产品口径：picker 打开后用户点「打开」≥2 次仍无收起/回调，或 5s 无回调 → 直接显示失败提示并记 `picker.no-callback`，不再让用户连点。是否接受？

---

## 10. 附录：证据与复现

### 10.1 录屏抽帧/按钮按压检测（可复现）

```powershell
# 144–156s 每 0.25s 抽帧（写系统临时目录，不写仓库）
python -c "import cv2,os; cap=cv2.VideoCapture('.tmp_m8_6/feedback_1221.mp4'); out=os.path.join(os.environ['TEMP'],'m86_import_frames'); os.makedirs(out,exist_ok=True); t=144.0
while t<=156.01:
    cap.set(cv2.CAP_PROP_POS_MSEC,t*1000); ok,fr=cap.read()
    if ok: cv2.imwrite(os.path.join(out,f'f{t:06.2f}.jpg'),fr)
    t+=0.25
cap.release()"

# 按钮按压检测（0.05s）：红色掩码 bbox；正常 (428,517,117,175)=89×58，按下可到 108×69
python -c "import cv2,numpy as np; cap=cv2.VideoCapture('.tmp_m8_6/feedback_1221.mp4')
for i in range(0,220):
    t=138.6+i*0.05; cap.set(cv2.CAP_PROP_POS_MSEC,t*1000); ok,f=cap.read()
    if not ok: continue
    reg=f[100:220,360:540]; b,g,r=reg[:,:,0].astype(int),reg[:,:,1].astype(int),reg[:,:,2].astype(int)
    m=(r>200)&(g>80)&(b<200)&(r-b>60); ys,xs=np.where(m)
    if len(xs)>30:
        w=xs.max()-xs.min(); h=ys.max()-ys.min()
        if w>=93: print('%.2f w=%d h=%d'%(t,w,h))
cap.release()"
```

- 结果（实测，w≥93）：140.50–140.65（峰 102×66）、142.85–143.00（102×66）、143.20–143.35（108×69）、143.75–143.80（99×65）、144.75–144.90（101×66）。146.7s 后无按压；147–148.5s 为标题菜单；149.1s 开始下拉；150.0s 回 sheet。
- 正常态 2s 关键帧：`.tmp_m8_6/frames/t030.0.jpg`（sheet 首屏 7 行 + 深色空胶囊）、`t034.0.jpg`（picker 根目录）、`t144.0.jpg` / `t146.0.jpg`（正常态按钮）、`t148.0.jpg`（标题菜单）、`t150.0.jpg`（回 sheet，无报告/无进度/空胶囊）、`t152.0.jpg`、`t154.0.jpg`（下载页 0 首）。
- 全帧按压样本：`p140.55`、`p143.30`（见审计过程临时目录；可自行从 mp4 按上面时间戳抽帧）；音频 RMS 全程 -180（录屏无声音），不能靠听音复现。

### 10.2 历史会话证据（已重新解析 v4 JSONL；`dump_session.py` 对当前格式读不到正文，需读 `data.message.content`）

| 会话 | 时间 | 关键结论 |
|---|---|---|
| `session-8c50a532-77b5-418e-9365-b29a441702a9` | 11-21 | 旧版按钮/选择器多轮；老板原话「**就是用系统选择器导成功的，改为系统层面的导入选择器**」；旧版最终用 UIKit `UIDocumentPicker(asCopy:true)`（`DocumentPickerPresenter`）；v2.4.46 加 App 浏览器/Open-In；v2.4.47 真实失败原因；v2.4.49 选择器回主入口 |
| `session-ff36d761-f47c-4cd6-ba51-2be66a3075fa` | 11-21 14:38–15:25 | 664 首/245 失败定案：两轮都在第 59 秒；前 444/419 首 0 失败、后全 ENOENT；空间剩 303GB；`asCopy` 临时副本约 60s 被清；fix = 先抢进 `ImportStaging` + 40s/5 ENOENT + 真实错误 + moveItem + 缓存清理（r167/v2.4.51） |
| `session-f93a0f19-f218-4775-944e-ef4326c1fd9c` | 11-21 22:17 | 封面 6/662、歌词 503/662：导入链路从没联网匹配；文件名兜底拆反（歌名-歌手）；猜值当真值；后续 v2.4.54/64/75 修（自有读标/嵌入歌词/不联网判据） |
| `session-153641d9-a033-4830-b28d-3b3dae208491` | 12-20 22:17–12-21 10:18 | 12-20 反馈第 5 条「下载页导入歌曲…旧版同样问题，无法导入」；该会话聚焦 UI 对齐，**未落导入修复**（`SESSION-LESSONS.md:778`） |
| `session-11fd9e01-50c4-4437-9808-cf523bd06a65` | 12-21 12:43– | 本轮 7 项反馈；读群/录屏；`feedback_1221.mp4`（303s）；当前审计所属 |

### 10.3 外部文档（Apple）

- `fileImporter(isPresented:allowedContentTypes:onCompletion:)`：提供 security-scoped URL；访问前调 `startAccessingSecurityScopedResource`，用完 `stopAccessingSecurityScopedResource`；**用户取消时 `isPresented` 置 false 且 `onCompletion` 不会被调用**。<https://developer.apple.com/documentation/swiftui/view/fileimporter(ispresented:allowedcontenttypes:oncompletion:)>
- `fileImporter(isPresented:allowedContentTypes:allowsMultipleSelection:onCompletion:onCancellation:)`：iOS 17.0+，提供 `onCancellation`；v3 当前用的是**不带 onCancellation** 的旧重载（`ImportSheet.swift:44-53`）。<https://developer.apple.com/documentation/swiftui/view/fileimporter(ispresented:allowedcontenttypes:allowsmultipleselection:oncompletion:oncancellation:)>
- `UIDocumentPickerViewController(forOpeningContentTypes:asCopy:)`：旧版最终用的 `asCopy:true` 副本模式；旧版 v2.4.51 真机两轮日志实证了 tmp 副本约 60s 清理。v3 `.fileImporter` 是否同机制未验；本次连回调都未到，尚未进入 asCopy 阶段。

### 10.4 关键代码/证物索引

- 录屏：`.tmp_m8_6/feedback_1221.mp4`；帧 `.tmp_m8_6/frames/`。
- A 轮真机：`evidence/v3-M5/device/import/a/manifest.json`（17/17 PASS）、`after-import.json`（`Download/Music` 700 文件/27,380,445,037 B；legacy 688；新记录 6；测试文件清单）。
- 夹具：`tools/dev/import-fixtures/`（mp3/flac/wav），工具：`tools/dev/device_push_import.py`、`device_import_evidence.py`、`device_download_files.py`。
- v3 计划：`docs/dev/v3-M5-plan.md:100`（picker 真机缺口 + A 轮 App 目录 5 首）、`:111`（S3-12 真机导入/写回冒烟）。
- 旧版证据：`CHANGELOG.md:5052-5074`（v2.4.75）、`:5446-5460`（v2.4.64）、`:5883-5912`（v2.4.54）、`:6052-6116`（v2.4.51）、`:6156-6198`（v2.4.49）、`:6346-6376`（v2.4.46）、`:6418-6432`（v2.4.45）、`:6519-6523`（v2.4.43）、`:6586-6598`（v2.4.42）、`PENDING-FIXES-2026-11-21.md:43-78`、`tools/dev/r167_mini_assertions.swift`、`SESSION-LESSONS.md:194-214,778`。
- 旧版代码：`ios/JZMusicHelper/Views/DownloadsTabView.swift:1831-2260`（ImportBrowserView / DocumentPickerPresenter）、`ios/JZMusicHelper/Services/DownloadManager.swift:2306-2565`（导入）、`:2612-2688`（扫描/展开）、`:2924-2965`（暂存/清理）、`ios/JZMusicHelper/Services/NameMatch.swift:746-760,812-858,948-991`、`ios/JZMusicHelper/Info.plist:54-75`。
- v3 代码：见 §2、§5.2 与各根因条目。

---

## 11. 一句话给老板（可直接转述）

> 12-21 录屏里，你确实点了「打开」——在 140.5–145s 之间连点了 5 次，按钮每次都有按下反应，但系统文件选择器就是没关、也没把文件交给 App；146.7s 你去点顶部「Music」标题才弹出路径菜单，之后下拉把选择器关了。这是旧版「点打开没反应」的**原样复发**：v3 又用回了旧版早已放弃的 SwiftUI `.fileImporter`，而旧版最后验证能用的是 UIKit `UIDocumentPickerViewController(asCopy: true)`。  
> 另外，你要的两首歌其实就在「从 App 目录导入」的前两行，只是「导入所选 0 首」按钮在深色下几乎看不见；盘上 27.38GB/700 首旧曲库还没迁进 v3（下载页 0 首）。  
> 只修选择器还不够：v3 还有 5 处把旧版的坑踩回去——App 内同名文件会被覆盖/取消时删原文件（R1）；700 首批量会撞 200 上限和 60 秒临时副本（R2）；外部文件安全作用域开得太晚（R3）；失败原因又变回黑箱、没有 picker/导入日志（R4）；读标只用 AVFoundation 不读歌词、补全不取封面/歌词（R6）。  
> 结构修法：① 先换回旧版验证过的 UIKit `asCopy:true` 选择器适配器（或先 A/B），并加 picker/导入日志；② 一套 `ImportEngine`：外部文件「先全抢再解析」，App 内旧文件「就地认领」（不复制/不改名/不删源/只列未认领/全选）；③ 重名同时查记录+盘上，`adopt` 禁止静默覆盖；④ 错误分类+真实错误落盘；⑤ 格式表与可播对齐；⑥ 读标用自有解析器并写歌词/封面；⑦ 提前做旧版 27GB 曲库就地认领。  
> 需要你拍板：① 选择器直接换 UIKit `asCopy:true`，还是先做 A/B；② 旧版 27GB 曲库是否提前做 M9 就地认领；③ App 目录是否改成「App 内已有音乐认领」；④ ape/ogg 是否按旧版明确不支持；⑤ 坏文件拒绝还是保留标不可读；⑥ 批量上限与同曲音质替换。
