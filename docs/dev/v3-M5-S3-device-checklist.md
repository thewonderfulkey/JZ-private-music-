# M5 片 3 真机走查清单（导入 / 编辑 / 写回 / 去重 / 补全队列 / 存储自检）

> 目标：用一台真机把 §1.6 判据表里「必须真机」的条目逐条取证。每轮 = 一个 mtc 场景 JSON + 截图 + 机器判据 + 只读拉回核对。
> 前置：`evidence/v3-M5/device/import/` 目录；被验包为 CI 出的包（记录在 `evidence/v3-M5/ipa/`）。
> 执行顺序固定 **A → B → Q → Q2 → C → D → E → F → G → H → I → C2 → cleanup**（顺序有依赖，别乱）：
> A 导入 5 首 → B 重启保留 → Q 补全队列跑一轮（attempts 1）→ Q2 杀进程重启后队列仍在
> → C 编辑+锁定 → D 对齐+以文件为准 → E 写回（ID3 字节级取证）→ F wav 只写旁车
> → G 批量写回 2 首 → H 本地/在线去重 → I 存储自检清理 → C2 真歌重新匹配 + 锁定 → 清理测试数据。
> 注意：C2 夹具 1.03MB，若在 I 轮前就推进 App 目录会被存储自检当「孤儿」清掉（它是测试源文件）；所以 C2 夹具在 I 之后才推。

## 真机走查发现（2026-12-14 19:40–21:20，均已修复并补回归）

1. **「⋯」是 SF Symbol 图标**，OCR 读不出「更多」→ 场景改坐标点 (0.925, 0.081)。
2. **App 目录里有老板几百首真实音频**（旧版遗留，Documents 根）→ 夹具推进 `Download/Music` 并用 `【AAA】` 前缀（中文标点排序最前），首屏可见。
3. **「导入所选」按钮原先在长列表末尾**（几百行之后 = 永远够不着）→ 挪到「从 App 目录导入」标题下方、列表之前。
4. **进度/导入报告原先也在长列表末尾** → 一并挪到 sheet 顶部（进度/报告 → 选择文件 → 目录列表）。
5. **flac 夹具文件名 OCR 把 `04` 读成 `0O4`** → A 轮第 4 行改用中文歌名「无损测试一」定位。
6. **`qn_sign.py` 杀 App 匹配错可执行文件名**（`JZMusicHelper` vs bundle id）→ 安装等 App 退出卡 14 分钟；已按 `/JZMusicHelper.app/` 杀，安装约 8 秒。
7. **ID3v2 UTF-16 解码按单字节剥尾 0**，把以英文/数字结尾的文本最后字符削掉（`导入测试一X` 回读成 `导入测试一`）→ 写回被回读校验拒绝（真机 E 轮失败根因）；改为只剥完整 16-bit NUL 码元，并加 ffmpeg 真夹具回归。
8. **只改歌名也会伪造封面旁车路径**（记录 coverURL 指向不存在的 `Download/Cover/*.jpg`，对齐误报「封面缺失」）→ 只有本次真写了新封面才落旁车路径。
9. **存储自检会误删旧版未迁移歌曲**：旧 `Documents/downloads.json` 有 688 条真实歌曲，新版记录只有 5 条；旧实现把这些歌全判「孤儿」→ 点清理会删掉 688 首。
   修复：旧版记录引用（音频+旁车）也计入「有人认领」；旧版记录存在却读不了时保守跳过孤儿判定；补 8 条 Domain 测试。
10. **存储自检扫不到 `.Trash` 与隐藏临时文件**（`skipsHiddenFiles` 把 `.Trash` 和 `.jz-tag-*.tmp` 都跳过）→ 去掉该选项；`.Trash` 纳入受检目录；`directoryBytes` 改为按受检目录归并（否则 `.Trash` 永远显示 0.0 MB）。
11. **批量写回原先只有入口，没有进度/停止/报告 UI** → 新增 `BatchWritebackSheet`（进度条、停止、停止后「已完成保留」、报告）；真机 G 轮实测 2 首写回成功。
12. **批量写回弹层内容没撑满宽度**（背景只在 0.38–0.63 竖条、两侧露白）→ VStack/ScrollView 加 `frame(maxWidth: .infinity)`，真机截图正常。
13. **删除测试记录不会自动清旁车/队列任务**（已知清理尾巴）：清理测试数据时同步删测试旁车与测试队列，避免污染下次走查。

## 0 准备（每次完整走查开始前）

```powershell
# 0) 生成夹具（5 个基础 + 2 个专项：h1 去重 / c2 真歌重新匹配）
py -3.14 tools/dev/make_import_fixtures.py --special

# 1) 仅保留老板真实歌曲《你比从前快乐》，测试数据全清（详情见文末「清理」）
#    记录里应只剩 1 条；Download/Music 应只剩 688 首旧版歌 + 1 首真实下载 + 7 个夹具
py -3.14 tools/dev/device_storage_audit.py

# 2) 推 6 个夹具到 Documents/Download/Music（【AAA】前缀）：5 个基础 + h1 去重
#    c2 夹具（1.03MB）先不推，等 I 轮清理完再推（否则会被当孤儿清掉）
py -3.14 tools/dev/device_push_import.py --push `
  tools/dev/import-fixtures/jzimp-0*.mp3 tools/dev/import-fixtures/jzimp-0*.flac tools/dev/import-fixtures/jzimp-0*.wav `
  tools/dev/import-fixtures/jzimp-h1-你比从前快乐.mp3

# 3) 装 CI 出的未签名包（先杀 App 再装，约 8 秒）
py -3.14 tools/dev/qn_sign.py pipeline "evidence/v3-M5/ipa/<最终包>.ipa"
```

> 被验包必须来自**最终代码 commit** 的 CI run；每轮输出目录在 `evidence/v3-M5/device/import/<轮>/`。
> 共用 `--lease lead-mtc` 排队拿手机（设备操作串行）。

## 各轮

| 轮 | 目的（FR） | 场景 | 机器判据 | 只读拉回核对 / 证据 |
|---|---|---|---|---|
| **A 导入** | LIB-001/002：目录浏览导入 5 首、读标签、进度、不残留 | `M5_IMP_A.json` | 17 条：`导入所选 5 首`→`导入 5 首`→下载页出现`导入测试一` | `a/manifest.json` + 截图；`Cache/ImportStaging` 为空 |
| **B 重启保留** | LIB-001/008：记录落盘不丢 | `M5_IMP_B.json` | 3 条：重启后`导入测试一`、`已完成` | `b/manifest.json` + 截图 |
| **Q 补全队列** | LIB-002：队列有状态、一轮失败后仍 pending（假夹具在线无命中） | `M5_IMP_Q.json` | 4 条：菜单`补全进度 5`→跑一轮→仍 5 | `q/queue-before.json`（5 pending/attempts 0）→ `q/queue-after-run.json`（5 pending/attempts 1/no-match） |
| **Q2 重启续跑** | LIB-002：杀进程后队列仍在 | `M5_IMP_Q2.json` | 2 条：重启→菜单`补全进度 5` | `q/queue-after-relaunch.json`（仍 5 pending/attempts 1）+ `q2/manifest.json` |
| **C 编辑+锁定** | LIB-003：手填保存生效、锁定落盘 | `M5_IMP_C.json` | 18 条：歌名加 X → 锁定 → 保存 → 重开仍是 X；`重新匹配`（假歌无命中）后仍 X | `c/after-edit-record.json`：title=`导入测试一X`、locked 含 `title`、coverURL=null（不再伪造封面） |
| **D 对齐检查** | LIB-004：逐字段状态 + 以文件为准 | `M5_IMP_D.json` | 15 条：改「导入测试二」为 Y → 不一致 → 以文件为准 → 不一致消失、列表回到`导入测试二` | `d/manifest.json` + 截图（mismatch/after） |
| **E 写回** | LIB-005：写进文件、音频体一字节不改、第三方可读 | `M5_IMP_E.json` | `写入 1 首`、写回后对齐无`不一致` | `writeback-proof.json`（AFC 拉回 vs fixture：audio body sha256 相等 + ffmpeg 读到 title=`导入测试一X`）+ 截图 |
| **F 旁车** | LIB-006：wav 只写旁车并明确告知 | `M5_IMP_F.json` | 10 条：填歌词保存 → 写回 → `只写旁车 1 首` | `f/sidecar.json`（lrc 内容=`sidecar-lyric-test`）+ `f/wav-hash.json`（wav sha256 == fixture） |
| **G 批量** | LIB-007：批量写回进度/结果；已完成保留 | `M5_IMP_G.json` | 10 条：编辑态选 2 首 → ⋯ → `写回所选 2 首` → 弹层 → `写入 2 首` | `g/writeback-proof-2.json`、`g/writeback-proof-3.json`（两首均音频体不变、文件字节已变） |
| **H 去重** | LIB-008：本地与在线同一首去重 | `M5_IMP_H.json` | 11 条：导入与已下载在线歌《你比从前快乐》同元数据的本地文件 → `跳过重复 1 首`；记录数仍 6 首 | `h/records-after.json`（count=6，在线来源记录仍在） |
| **I 存储自检** | DATA-004：目录占用 + 四类垃圾 + 二次确认清理；不误删 | 先 `device_storage_audit.py --seed`，再 `M5_IMP_I.json` | 16 条：四类垃圾全列出 → 清理二次确认 → 四类归零 → 歌曲仍在 | `i/storage-before.json` / `i/storage-after.json`（旧版 688/688 仍在、新记录不变、只少 2MB 孤儿、废纸篓清空）+ 截图 |
| **C2 真歌重匹配** | LIB-003（关键）：自动匹配真的命中时，手填歌名仍不被覆盖 | 先 `device_push_import.py --push ...c2...`，再 `M5_IMP_C2.json` | 23 条：导入《晴天》→ 改 `晴天X` → 保存 → 重新匹配 → 重开仍 `晴天X` | `c2/after-rematch-record.json`：`source=auto-matched`、`matchedPlatform=qq`、`matchedID` 非空、`locked` 含 `title`、title 仍 `晴天X` |

### 每轮取证命令

```powershell
# 跑一轮
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M5/device/import/<轮> `
  --case M5_IMP_<轮> --lease lead-mtc --steps tools/dev/scenarios/mtc/M5_IMP_<轮>.json

# E 写回：AFC 拉回文件 + 音频体 sha256 + ffmpeg 读标签
py -3.14 tools/dev/device_verify_writeback.py `
  --remote-name "测试歌手甲 - 导入测试一.mp3" `
  --fixture "tools/dev/import-fixtures/jzimp-01-导入测试一.mp3" `
  --expect-title "导入测试一X" --expect-artist "测试歌手甲" --expect-album "导入专辑" `
  --out evidence/v3-M5/device/import/writeback-proof.json

# G 批量写回：两首都拉回核对
py -3.14 tools/dev/device_verify_writeback.py `
  --remote-name "测试歌手乙 - 导入测试二.mp3" `
  --fixture "tools/dev/import-fixtures/jzimp-02-导入测试二.mp3" `
  --expect-title "导入测试二" --expect-artist "测试歌手乙" --expect-album "导入专辑" `
  --out evidence/v3-M5/device/import/g/writeback-proof-2.json
py -3.14 tools/dev/device_verify_writeback.py `
  --remote-name "测试歌手丙 - 导入测试三.mp3" `
  --fixture "tools/dev/import-fixtures/jzimp-03-导入测试三.mp3" `
  --expect-title "导入测试三" --expect-artist "测试歌手丙" --expect-album "导入专辑" `
  --out evidence/v3-M5/device/import/g/writeback-proof-3.json

# 记录 / 队列 / 旁车只读取证（device_import_evidence.py）
py -3.14 tools/dev/device_import_evidence.py --queue-json evidence/v3-M5/device/import/q/queue-before.json
#  ... 在 Q 各节点分别落盘 queue-after-run / queue-after-relaunch
py -3.14 tools/dev/device_import_evidence.py --record-json evidence/v3-M5/device/import/c/after-edit-record.json --title "导入测试一X"
py -3.14 tools/dev/device_import_evidence.py --record-json evidence/v3-M5/device/import/c2/after-rematch-record.json --title "晴天X"
py -3.14 tools/dev/device_import_evidence.py --records-json evidence/v3-M5/device/import/h/records-after.json
py -3.14 tools/dev/device_import_evidence.py --text-json evidence/v3-M5/device/import/f/sidecar.json --path "Download/Lyrics/未知歌手 - 【AAA】jzimp-jzimp-05-旁车测试一.lrc"
py -3.14 tools/dev/device_import_evidence.py --file-hashes-json evidence/v3-M5/device/import/f/wav-hash.json --paths "Download/Music/未知歌手 - 【AAA】jzimp-jzimp-05-旁车测试一.wav"
```

## I 存储自检：造垃圾与两段证据

```powershell
py -3.14 tools/dev/device_storage_audit.py --seed
py -3.14 tools/dev/device_storage_audit.py --snapshot evidence/v3-M5/device/import/i/storage-before.json
# 跑 M5_IMP_I.json（列出四类 → 清理 → 二次确认 → 归零 → 返回下载页）
py -3.14 tools/dev/device_storage_audit.py --snapshot evidence/v3-M5/device/import/i/storage-after.json
```

- 测试垃圾四类各一份：`Download/Music/zz-自检孤儿-可删.mp3`（2MB，唯一孤儿）、
  `Cache/ImportStaging/zz-自检暂存-可删.mp3`、`Cache/Audio/zz-自检临时-可删.tmp`、
  `.Trash/zz-自检废纸篓-可删.txt`（代码 `.Trash` 隐藏目录也扫得到）。
- 安全判据（机器核）：清理后 `Download/Music` 只少 2MB（孤儿）且文件数只少 1；旧版 688 首全在；新记录数与标题不变；四类垃圾归零、废纸篓清空。
- 走查首次跑 I 轮时，App 的「清理」把 `.Trash` 里旧版留下的 9 个旧诊断包（2.9MB，本来就在废纸篓）一并清掉；
  最终轮改为上面自造的 `.Trash/zz-自检废纸篓-可删.txt` 取证。

## 清理（走查结束）

```powershell
# 1) 两阶段删 6 条测试记录（见 M5_IMP_cleanup.json；先 5 条可见的，再 1 条）
py -3.14 tools/dev/mtc_runner.py --outdir work/cleanup --case M5_IMP_cleanup --lease lead-mtc `
  --steps tools/dev/scenarios/mtc/M5_IMP_cleanup.json
# 2) 手动删测试旁车 / 测试队列（App 删除记录不会回收它们；只按测试文件名精确匹配！）
#    Download/Lyrics/未知歌手 - 【AAA】jzimp-jzimp-05-旁车测试一.lrc
#    Data/MetadataQueue.json (+ .bak)

# 3) 清理 App 目录里的 7 个【AAA】jzimp- 夹具源文件（只删这个前缀）
py -3.14 tools/dev/device_push_import.py --clean
```

> **清理事故与恢复（2026-12-14 21:27，必须如实记录）**：第一次手工清理时，误把旧版
> `Download/Lyrics/周杰伦 - 晴天.lrc` 与 `Download/Cover/周杰伦 - 晴天.jpg` 当成测试旁车删了
> ——它们其实是老板旧版导入歌曲《周杰伦 - 晴天.flac》（旧 `downloads.json` 688 条之一，`companion=歌词封面已存旁车`）的旁车。
> 已恢复：
> - 歌词：从旧版 URLCache（`Library/Caches/com.jz.musichelper/Cache.db`，entry 52440，
>   QQ 歌词接口 songmid=`0039MnYb0qxYhV`）取回原响应，按旧版 `DownloadCompanion.lrcText` 格式
>   重建为 68 行 LRC（`[ti:晴天][ar:周杰伦][al:][length:04:29]` + 63 行正文，2536B）；
> - 封面：从该 FLAC 内嵌 attached picture 原样提取（44,112B JPEG）写回 `Download/Cover/周杰伦 - 晴天.jpg`。
> - 恢复后 `Download/Cover`=688、`Download/Lyrics`=671，回到走查前数量；`Download/Music` 688 首旧歌全在。
> - **无法保证与原旁车逐字节一致**（原文件无备份）：歌词按旧缓存重建、封面取自同一 FLAC 内嵌图。
>   歌曲音频本体与旧 `downloads.json` 未动。

## 未覆盖 / 诚实登记

- **系统「选择文件」选择器**：真机只走了「从 App 目录导入」；模拟器 UI 用例只断言入口按钮存在（`import.pickFile`），未实际点开系统选择器/选文件；真机也未选文件。
- **批量写回的「停止」按钮**：真机 2 首小文件在界面反应过来前已写完，截不到进行中态；
  停止语义（不再开始下一首、已完成保留）由 Domain 单测 `WritebackBatchTests.testStopKeepsCompletedItemsAndDoesNotStartRemaining` 证明；
  进度条/停止按钮的 SwiftUI 投影由同一弹层代码承载，真机只截到结果态。
- **补全队列的在线自动匹配**：假夹具元数据在线上无命中（Q 轮 5 条 attempts=1/no-match），
  所以 Q 只证明「有状态、重启续跑、落盘」；真歌自动匹配+锁定由 C2 轮单独证明。
- **相册选封面**：Domain 支持（`WritebackBatchTests` 覆盖新封面落旁车），真机未点系统相册。
- **通知**：S3 不涉及。
- 清理测试数据后，App 里只剩老板真实下载《你比从前快乐》；旧版 688 首音频全在（`legacy 688/688`）；
  两个旧版旁车曾误删并已恢复（见「清理事故与恢复」）：最终 `Download/Cover=688`、`Download/Lyrics=671`。
