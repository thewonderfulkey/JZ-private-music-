# 真机清理事故与恢复记录（2026-12-14 21:27）

> 如实留档，不轻描淡写。发生在走查收尾清理测试数据时，不影响代码与被验判据，但动到了老板旧版数据的两个旁车文件。

## 发生了什么

第一次手工清理测试数据时，把下面两个文件误当成「测试旁车」删除了：

- `Documents/Download/Lyrics/周杰伦 - 晴天.lrc`
- `Documents/Download/Cover/周杰伦 - 晴天.jpg`

它们实际是旧版导入歌曲 **《周杰伦 - 晴天.flac》**（旧 `Documents/downloads.json` 688 条记录之一，
`companionsNote = 歌词封面已存旁车`、`fileTruth.hasCoverSidecar = true`、`hasLyricsSidecar = true`）的旁车。
当时清理脚本只看到 C2 轮导入的《晴天》测试记录，误把同名旁车算成测试产物。

受影响范围：仅这两个旁车文件；旧 `downloads.json`、`Download/Music` 里的 688 首音频、其他 687 个封面 / 670 个歌词均未动。

## 恢复方式（已恢复，但无法证明与原文件逐字节相同）

- **歌词**（2,536 B，sha256 `f4c6742381f8b5f2b3bc53cc749f4234c64e24456dd5ee4ac467afd6397fb42c`）：
  从旧版 URLCache 里找回原响应——App 容器 `Library/Caches/com.jz.musichelper/Cache.db`，
  entry `52440`，请求 `https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg?songmid=0039MnYb0qxYhV&format=json&nobase64=1`
  （`0039MnYb0qxYhV` 正是旧记录 `song.meta.matchedID`，qq 平台）；取 `lyric` 按旧版
  `DownloadCompanion.lrcText` 的同一格式重排：`[ti:晴天][ar:周杰伦][al:][length:04:29]` + 63 行正文
  （`[mm:ss.cc]` 两位百分秒、按时间排序、去空行）。
- **封面**（44,112 B，sha256 `b5b0817cb1b3cbdeb68ec7dbc3f34b4764edc9663cd8b77c186e0f1df8d14efa`）：
  从《周杰伦 - 晴天.flac》内嵌 attached picture（mjpeg 300×300）原样提取写回。
- 恢复后核对：`Download/Cover` 回到 **688** 个、`Download/Lyrics` 回到 **671** 个（与走查前一致）；
  `Download/Music` 的旧版 688 首全在（`i/storage-after.json` 的 `legacy_files_present = 688 = legacy_record_count`）。

## 不能保证的部分

- 原歌词/封面文件没有备份，无法做逐字节比对：
  歌词是按旧缓存原文 + 旧版序列化格式重建；封面来自同一 FLAC 的内嵌图，可能与旧旁车（当时从在线封面地址另存）存在编码/尺寸差异。
- 若老板需要 100% 原样：这两项都可由旧版 App 的「补旁车」逻辑重新生成，或从 iCloud/本地备份找回。

## 另：`.Trash` 旧诊断包

第一次跑 I 轮「存储自检 → 清理」时，App 按产品语义清空了 `Documents/.Trash` 里旧版留下的 9 个诊断包
（`诊断.zip`、`诊断 2` 目录 13 个日志、`诊断 3..8.zip`，约 2.9MB）。这些本来就在「文件」App 的废纸篓里，
是旧版已删除的诊断日志；清理行为符合「废纸篓」类别定义。最终轮改为自造 `.Trash/zz-自检废纸篓-可删.txt` 取证。
