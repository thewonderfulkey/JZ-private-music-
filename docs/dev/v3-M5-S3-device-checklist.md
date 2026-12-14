# M5 片 3 真机走查清单（导入 / 编辑 / 写回 / 存储自检）

> 目标：用一台真机把 §1.6 判据表里「必须真机」的条目逐条取证。每轮 = 一个 mtc 场景 JSON + 截图 + 机器判据。
> 前置：`evidence/v3-M5/device/import/` 目录；App 为 CI 出的包（`fb45a139` 之后）。
> 执行顺序固定 A→B→C→D→E→F→G→I（H 去重见「未覆盖」）。

## 真机走查发现（2026-12-14 19:40–20:00）

1. **「⋯」是 SF Symbol 图标**，OCR 读不出「更多」→ 场景改坐标点 (0.925, 0.081)。
2. **App 目录里有老板几百首真实音频**（旧版遗留，Documents 根），从 App 目录导入 会把它们全列出来；
   夹具按文件名排序默认排到很后面 → 推夹具到 Documents/Download/Music 并用 【AAA】 前缀（中文标点排序最前），首屏可见。
3. **「导入所选」按钮原先在长列表末尾**（几百行之后 = 永远够不着）→ 已挪到「从 App 目录导入」标题下方、列表之前（真机实测发现，UI 可用性问题）。
4. **进度/导入报告原先也在长列表末尾** → 一并挪到 sheet 顶部（进度/报告 → 选择文件 → 目录列表），否则导入完成看不到结果。
5. **flac 夹具的文件名 OCR 会把 `04` 读成 `0O4`** → A 轮第 4 行改用中文歌名「无损测试一」定位（文件名本身不变）。

## 0 准备（每轮开始前）

```powershell
# 1) 生成 5 个带标签的导入夹具（3s 正弦：3 mp3 / 1 flac / 1 wav）
py -3.14 tools/dev/make_import_fixtures.py

# 2) 推进 App 的「JZ 音乐」目录（Documents）
py -3.14 tools/dev/device_push_import.py --list
# 默认推到 Documents/Download/Music（排序靠前、不碰 Documents 根的几百首真实文件）
py -3.14 tools/dev/device_push_import.py --push tools/dev/import-fixtures/*.mp3 tools/dev/import-fixtures/*.flac tools/dev/import-fixtures/*.wav

# 3) 跑一轮
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M5/device/import/a `
  --case M5_IMP_A --lease lead-mtc --steps tools/dev/scenarios/mtc/M5_IMP_A.json
```

## 各轮

| 轮 | 目的（FR） | 操作要点 | 机器判据 | 取证 |
|---|---|---|---|---|
| **A 导入** | FR-LIB-001/002：目录浏览导入 5 首、读标签、进度、不残留 | 下载页 ⋯ → 导入本地音乐 → 刷新 → 全选 → 导入所选 | `导入 5 首`；关闭后下载页出现`导入测试一` | 截图 + manifest；AFC 确认 `Cache/ImportStaging` 为空 |
| **B 重启保留** | FR-LIB-001/008：记录落盘不丢 | 杀进程重启 → 下载页 | `导入测试一`、`已完成` | manifest |
| **C 编辑+锁定** | FR-LIB-003：手填保存生效、锁定不被覆盖 | 长按行 → 编辑信息 → 歌名末尾加 `X` → 锁定歌名 → 保存 → 重开 → 重新匹配 | `导入测试一X`（保存后 + rematch 后都在） | manifest |
| **D 对齐检查** | FR-LIB-004：逐字段一致 + 以文件为准 | 长按行 → 对齐检查 → 以文件为准 | `对齐检查`、`一致`（adopt 后仍一致） | manifest |
| **E 写回** | FR-LIB-005：标签写进文件、音频体一字节不改 | 长按行 → 编辑信息 → 写回文件 | `写入` 报告 | manifest + **AFC 拉回**：`device_verify_writeback.py` 比对音频体 sha256 + ffmpeg 读标签 |
| **F 旁车** | FR-LIB-006：wav 只写旁车并告知 | 滚到底 → 长按 wav 行 → 编辑 → 写回 | `只写旁车` | manifest |
| **G 批量** | FR-LIB-007：批量写回进度/停止 | 编辑模式勾 2 首 → ⋯ → 写回所选 | 写回结果出现 | manifest |
| **I 存储自检** | FR-DATA-004：四类垃圾 + 安全清理 | ⋯ → 存储自检 | `目录占用`、`可清理的垃圾`、`只删上面四类残留`；关闭后歌曲仍在 | manifest |

## E 轮的写回取证（关键，判据 S3-6）

```powershell
py -3.14 tools/dev/device_verify_writeback.py `
  --remote-name "测试歌手甲 - 导入测试一.mp3" `
  --fixture tools/dev/import-fixtures/jzimp-01-导入测试一.mp3 `
  --expect-title "导入测试一X" --expect-artist "测试歌手甲" `
  --out evidence/v3-M5/device/import/writeback-proof.json
```

判据：`audio_body_unchanged=true`（音频体 sha256 前后相等）+ `third_party_can_read=true` + `title_matches/artist_matches=true`。

## 未覆盖（诚实登记，写进交付汇报）

- **FR-LIB-008 去重（H 轮）**：需要「本地文件与某首已收藏/已下载在线歌是同一首」的素材，自动化造不出来（要一条真在线歌 + 同录音本地文件）；Domain 有 9 条 `LocalDedupeTests`，真机留手动或下一轮。
- **补全队列真机重启续跑**（FR-LIB-002 的真机分支）：需要导入字段全空的文件触发补全；fixtures 都带标签。Domain 有 12 条队列测试覆盖状态机，真机留下一轮。
- **完成通知**：S3 不涉及。
