# KB-0011 · 本地导入歌词走唯一 `LyricsEngine`：LocalLyricsAdapter + SidecarLocalLyricsProvider

- **类型**：bug
- **领域**：歌词 / 本地导入 / 播放页
- **关键词**：本地歌词, 暂无歌词, 导入歌词, 本地导入, m4a, flac, 内嵌歌词, 旁车, .lrc, Sidecar, LocalLyricsAdapter, SidecarLocalLyricsProvider, LyricsEngine, 来源本地, 网络词缓存, 旧能力未迁移
- **状态**：active
- **首次发现**：2026-12-25（M8-9 / v2.5.6）
- **来源**：`CHANGELOG.md` v2.5.6；`docs/dev/v3-M8-9-plan.md` 第 46–47 行；`tools/gates/g35_local_lyrics.py`；`evidence/v3-M8-9/`
- **关联**：commit `992882c0`（2.5.6 r5）；闸 G35（19 红 + 2 绿，共 21 例）；Core `LocalLyricsTests` 5 条；Core 1706/0

## 现象（用户可观察）

- 本地导入的歌曲（m4a/flac/mp3）在播放页显示“暂无歌词”，即使文件带内嵌歌词或 `Documents/Download/Lyrics/<基名>.lrc` 旁车词；
- 同一首歌，旧版（`ios/` 旧线）能显示本地歌词，重写后的 v3 不能 —— 属于“旧能力未迁移”。

## 取证（怎么确认为真）

- `docs/dev/v3-M8-9-plan.md` 第 46 行：§0-B 查重 → 旧线 `DownloadManager.localLyrics` + `AudioPlayer`“本地歌词优先”（`4e9b09d9`）有；v3 M4 `LyricsEngine` 只有网络词源；归类 = 同类变体（旧能力未迁移）；
- 修复后真机：Maria 60 行·本地；`你还要我怎样` 38 行·本地（来源显示「本地」）；`evidence/v3-M8-9/`。

## 根因（为什么）

- v3 `LyricsEngine` 只接了网络词源；本地文件的词（内嵌/旁车 `.lrc`）没有适配器接进引擎；
- “本地歌词”被当成另一种歌词路径，没有走唯一 `LyricsEngine`（一套引擎原则）→ 播放页拿不到；若在视图层另写本地读词则会成为第二套词源。

## 有效解法（现在怎么做）

- 在唯一 `LyricsEngine` 上接 `LocalLyricsAdapter`（内嵌歌词：m4a/mp3/flac 的歌词标签）+ `SidecarLocalLyricsProvider`（共享旁车 `Lyrics/<基名>.lrc`）；
- 播放页来源显示「本地」；**绕过且不写网络词缓存**（不与网络词缓存混用）；
- 本地词作为引擎的一个 provider（同源、同选择/回退口径），不在视图层直接读文件；读不到再落网络词源。

## 防再犯（闸 / 结构约束）

- G35「本地导入歌词源契约」：要求 `LyricsEngine` 接本地 provider/适配器；禁止在视图层另读；禁止本地词写网络缓存；考试 19 红 + 2 绿（21 例）；
- `LocalLyricsTests` 5 条（M8-9 时 Core 1706/0）；
- 交付证据：真机本地歌词行数 + 来源「本地」（`evidence/v3-M8-9/`）。

## 检索提示（下次遇到什么先看这张）

- “本地导入的歌没有歌词 / 播放页暂无歌词 / 内嵌歌词不显示 / .lrc 旁车不读 / 来源不是本地 / 离线歌没词 / 旧版有重写后没了”。
- 任何“旧版有的能力重写后没接上”：先查旧线实现，再把能力接进唯一引擎（不要另起第二套）。
