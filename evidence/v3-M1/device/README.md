# M1 真机只读演练（v2.4.234 数据）

- 设备：iPhone（`iPhone15,4`），iOS **27.2.1**，App `com.jz.musichelper` **v2.4.234 (412)**
- 采集时间：2026-12-13 02:43–02:52（Asia/Shanghai）
- 采集方式：`tools/dev/device_pull_legacy.py`（只做 listdir / stat / pull / get_file_hash，**不写入、不删除、不改名**设备文件）
- 原始快照**不入库**（含用户数据），本目录只放：dry-run 报告 + 来源哈希

## 来源哈希（原件不入库，可核对未被替换）

| 文件 | 大小 | sha256 |
|---|---|---|
| 真机目录清单 `listing2/manifest.json`（2198 个文件条目） | 509,268 B | `1907c4fd81c5f3c9782530d333cfab9f6a403e50342a811a2db1c6042b750b99` |
| 真机 UserDefaults `com.jz.musichelper.plist`（45 键） | 179,404 B | `55fbe5c87409ca56c023f31ae735b9f85225520c5803c873ea16d9e978c7e436` |
| 本目录 `dryrun-real.json` | — | `9d9fb1582901157d196142398951c67119e523cd84d2b67ab1be34de9730cc92` |

## 怎么跑出来的（可复现命令）

```bash
swift run --package-path ios-v3/Packages/JZCoreKit MigrationDryRun \
  --root <容器快照根> \
  --listing <listing2/manifest.json> \
  --prefs <Library/Preferences/com.jz.musichelper.plist>
```

`--listing` 让 dry-run 能核对 26GB 音乐文件是否存在（不拉音乐本体，只读清单）。

## dry-run 计数（九类；需求原文「八类」= 除播放缓存外的八类必须无损）

| 类别 | 读到 | 文件在/应有 | 状态 |
|---|---|---|---|
| 收藏 | 252 | — | ok |
| 最近播放 | 50 | — | ok |
| 搜索历史 | 20 | — | ok |
| 识曲历史 | 36 | — | ok |
| 导入歌单 | 1 | — | ok |
| 下载记录 | 688 | **688 / 688** | ok |
| 设置 | 12 键 | — | ok |
| 封面/歌词旁车 | — | **1359 / 1359** | ok |
| 播放缓存 | 21 | **21 / 21** | ok |

指纹（本次数据）：`262755ae01a4db5`
