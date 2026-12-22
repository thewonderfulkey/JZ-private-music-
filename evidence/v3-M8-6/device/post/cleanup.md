# 真机测试数据清理（2026-12-21 22:00–22:03 执行；r106）

> 老板 20:44 重新接手机后完成 r106 真机复验，并按老板指示「全部测试完成之后清楚干净，只给手机安装最新干净版，包括 JZ-test.ipa 等，只保留旧版全部数据」执行清理。
> **已清理**；清理后校验旧数据哈希与 `../pre/data-snapshot.json` 全同、`Download/Music` 688、`ImportedPlaylists` 1 个（网易 733）。

## 清理动作（真机 r106；截图见 `../shots_r106/`）

| 项 | 清理前 | 清理后 | 证据 |
|---|---|---|---|
| 测试导入歌单 | 5 个：酷狗 gcid 418、QQ `2001-2010` 102、酷狗 `5988470` 83、酷我 `1082685104` 329、网易 733 | **1 个**：网易《我喜欢的音乐》733（旧歌单迁移，保留） | `40-import-list-cleanup.png` → `44-playlists-clean.png`（逐条垃圾桶+确认） |
| 测试导入下载 | 2 首（无损测试一 FLAC、导入测试一 MP3；`Download/Music` 690） | **0 首**；`Download/Music` **688**（旧文件全保留） | `45`→`46`（左滑删除）→`48-downloads-empty.png`（空态） |
| 设备上的 test ipa | `Documents/JZ-test.ipa` | 已删 | `verify_clean.py`：`exists=False` |
| 测试夹具 | `Documents/M86测试/` + 根目录 `M86-test-01.mp3`、`M86-test-02.flac` | 已删 | 同上 |
| 诊断/日志 | `Documents/诊断`（26 项，含 2 次 favorites 导出）、`Documents/.Trash` | 已删 | 同上 |
| 播放缓存 | `Documents/Cache`（播放缓存 15 首·97MB；歌词缓存） | 已删 | 同上 |
| 新 App 测试状态 | `Data` 下 Favorites/RecentPlays/SearchHistory/Downloads/PlaybackSnapshot/MetadataQueue/RecognizeHistory/HeartbeatState/LyricsCache/LaunchState（含 `.bak`） | 已删；保留 `ImportedPlaylists`（733）、`Settings`、`SleepPresets` | 清理后 `Data` 仅 6 个文件（3 组 json+bak） |
| 播放状态 | 停在下载页、mini player 残留已删的「无损测试一」 | 重启后：**无 mini player、无残留播放**；发现页干净（`50-clean-home.png`） | `50-clean-home.png` |

## 清理后旧数据校验（`post-cleanup-snapshot.json` ↔ `../pre/data-snapshot.json`）

| 旧文件 | 条数 | sha256（清理后 = 清理前） |
|---|---|---|
| `downloads.json` | 688 | `cd4827913fb89abe110549964288a064d0ed0a2f4f39502963e0cd4d6337af5b` |
| `favorites.json` | 252 | `3ea294fdb9ba841c249ecd94f19f64fbbb8be6e5bf6e2d4161cb4aff9a4dbca8` |
| `recent_songs.json` | 50 | `30bbcca32e2707bf046f02e129686ff18dd4a0b98743d8ea3ee93fdbff0d025e` |
| `my_playlists.json` | 733 | `72e8e9dd299ff9e35b73127d5b9ada7e34d75f62aaa6f35ce9604fe3cbdda1be` |
| `search_history.json` | 20 | `3f15545c6af560380e5495f2d18cbd5bc7d2e7a87bd29314117732c27b2ec529` |

- `Download/Music`：688 个旧音频（清理前 690，2 首测试导入已删）；`ImportStaging` 不存在；旧文件哈希全同。
- 旧 `my_playlists.json` 保留只读；旧收藏/最近/下载/搜索历史未迁移（留 M9），旧文件未动。
- 实测「清空已导入歌单」按钮未按（保留 733）；逐条删除测试歌单 + 左滑删测试下载；`M86测试`/诊断/`JZ-test.ipa` 用 HouseArrest 删除（只动本 App 容器）。
- App 已重新启动于「发现」首页、无播放；**23:03 重新安装干净 r106 包**（`JZ-Music-v2.5.3-7526070-r106-ios-unsigned.ipa`，保留旧数据）→ `51-final-clean-install.png`：发现页干净、我的歌单 1 个（网易 733）、无 mini player、下载 0、收藏 0、最近 0；手机只留旧数据 + r106 干净包。
- 本地已删 `.tmp_signed*` 签名副本与 r103/r104/r105 旧 IPA，只保留 r106 IPA + 审计 JSON。

## 保留的旧版数据（未动）

`downloads.json`（688）、`favorites.json`（252）、`recent_songs.json`（50）、`my_playlists.json`（733）、`search_history.json`（20）、`favorite_fingerprints.json`、`favorite_dates.json`、`favorite_aliases.json`、`favorite_backfill_state.json`、`heartbeat_events.json`、`resolved_songs.json`、`recognize_history.json`、`search_dates.json`、`Download/Music` 688 首、`Download/Cover` 旧封面（如存在）。
