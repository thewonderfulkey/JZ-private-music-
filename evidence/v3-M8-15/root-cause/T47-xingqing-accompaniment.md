# T47 根因：《星晴》信息对但播到伴奏——补源取了搜索第一个过闸候选 + 播放缓存 sidecar 用目标身份自证

- 来源：老板 2026-12-27 晚追加（第四轮反馈 T47）：播放周杰伦《星晴》，封面、歌名、歌手、专辑都对，但实际放出来是《星晴》伴奏。
- 基线包：r26（`9d277a5e`）；修复提交：`d36fd8bd`；最终包：r27。
- 知识库：`docs/knowledge/paths/KB-0033-playback-cache-provenance-and-rescue-preference.md`（T46：KB-0032）。

## 现象

- 只读快照（`.tmp-m815/t47/` → `device/t47/RecentPlays.json`、`PlaybackSnapshot.json`）：最近播放第一条 = 星晴 / 周杰伦 / album Jay / 259.4s / `id.platform=netease, raw=186149`；播放中 `duration=255.37s`（不是 259.4s）；点击后「音源详情」后端显示 `qq.luoyue`（NetEase 本平台失败，走了跨平台补源）。

## 取证（只读设备文件 + 本地 ffmpeg；未联网探测）

- 设备旧缓存 `Library/Caches/Media/netease_186149.mp3` = **4,086,431 B**，ffmpeg：**Duration 00:04:15.36 / 128 kbps / encoder Lavf56.41.100**（错版长度）；（旧文件存档 `device/t47/cache-netease_186149.mp3`）
- 同 key 旧 sidecar `netease_186149.json` = `{"artists":["周杰伦"],"title":"星晴","album":"Jay","versionClass":"studio","duration":259.4,"savedAt":"2026-12-27T13:22:10Z"}` —— **写的是目标曲的时长（259.4），不是实际音频的身份**（目标自证）。（存档 `device/t47/cache-netease_186149.json`）
- 只读删除缓存后重新点播（上一会话 `t47` 取证）：SourceSheet 后端 `qq.luoyue`、321 kbps MP3、时长 4:19.40；新缓存 10,378,741 B / LAME3.99r / 320 kbps / **4:19.40**（正确），与本地导入 `周杰伦 - 星晴 2.flac`（4:19.40）一致（`LocalAudioLocator` 按 TrackID 精确匹配，本地文件不命中 `netease:186149`）。
- 代码事实（修复前）：
  - `SearchRescue.rescueTargets` 按 `outcome.songs + alternates` 原顺序返回所有过闸候选（exactTitle/歌手/≤12s）；`StreamEngine.resolve` 逐个 `for alternate in targets`，**第一个 resolve 成功就 return**。259.4s 目标与 255.36s 伴奏候选差 4.04s，仍过 12s 补源闸，若排在搜索顺序前面就先成功。
  - `MediaCacheLive.store` 写 sidecar 用 `target.seed.recordingRef`（目标星晴 259.4s），不是实际候选的来源身份；缓存读取时 `IdentityEngine.verdict(target, sidecar)` 等于目标与自己比，永远通过。即使候选是 QQ/Kuwo 的错版，也会被永久洗成 `netease:186149` 的“正确缓存”。

## 根因

1. **跨平台补源没有按证据强度选候选**：只看“过了身份闸 + 谁先 resolve 成功”，不看时长差；同一首歌的伴奏/错版与正版元数据同名歌手，时长差 4s 仍在 12s 补源容差内。
2. **播放缓存把目标身份写进 sidecar**：缓存复用身份复核是自我指涉（目标 vs 目标），等于没有复核；一旦错源落盘，后续播放永远从缓存拿错音频；网络成功还把 `ResolvedAudio.identity` 硬编码为 `.same(.exactTitle)`，SourceSheet 的“同一录音”掩盖了来源。
3. 旧线教训（v2.4.117《众》串到《侧脸》）：身份排在音质/缓存前 + 缓存带真实匹配身份；v3 重写丢了这两道。

## 有效解法（已落码 `d36fd8bd`）

- **补源候选按证据排序（`SearchRescue`）**：在过 `IdentityEngine.verdict(..., tolerance: DurationTolerance.crossPlatformRescue)` 后，按候选与目标 `RecordingRef.duration` 的绝对差升序（无时长排最后）；相同时按身份证据强度 `exactTitle > albumDuration > containedTitle > similarTitle`；再按原搜索顺序稳定。`StreamEngine` 仍按排好序的 alternates 依次 resolve。
- **缓存记录真实来源（`MediaCacheSidecar` schema v2）**：
  - `ResolvedAudio` 新增 `sourceRecording`、`sourceTrack`；`StreamEngine` 本平台成功写本平台 seed 的来源身份，跨平台补源成功写**候选 alternate** 的来源身份/TrackID；`MediaCacheLive.store` 用 `audio.sourceRecording ?? target.seed.recordingRef`、`audio.backend`、`audio.sourceTrack?.key` 写 sidecar；
  - `SchemaVersion` 必填（`StreamPolicies.playbackCacheSidecarSchema = 2`）：旧版无来源身份的 sidecar 解码失败 → `cachedIdentity` 为 nil → 缓存不复用（`stream.cache-reject … reason=identity`；旧缓存失效是已知代价，需在线重解析）。
- **取流成功可定位**：`stream.resolved target=… stage=platform|rescue backend=… source=… sourceDuration=… kbps=… container=… bytes=…`；缓存身份不通过 `stream.cache-reject … reason=identity`；SourceSheet 仍显示后端（补源时 `qq.luoyue` 等）。
- 不动 `LocalAudioLocator` 的 TrackID 精确匹配口径。

## 验证

- 单测（Core **1817/0**）：`SearchRescueTests.testRescuePrefersDurationClosestCandidateOverAccompanimentVariant`（255.36 伴奏排前仍选 259.4）、`StreamEngineTests.testRescueAudioCarriesAlternateSourceAndCacheStoresIt`（补源成功 audio 来源 = alternate 且缓存携带）。
- CI `verify-fast #51`（head `d36fd8bd`）success：gates 66/66、logic 1817/0、adapters 39/0；IPA #27 → r27，本地 audit 16/16。
- **真机 r27（d36fd8bd，2026-12-27 22:49:52 安装）**（`device/README.md` r27 段）：
  - 先把旧错版缓存（`device/t47/cache-netease_186149.mp3` 4:15.36 + 旧 sidecar）**放回**设备 `Library/Caches/Media/netease_186149.*`（22:51 前）。
  - 最近播放点《星晴》→ 播放页总时长 **4:19**（`r27-t47-02-after-tap-15s.png`、`r27-t47-03-playing.png` 0:08 / -4:12）；音源详情：后端 `qq.luoyue`、容器 mp3、321 kbps、9.9 MB、字节头嗅探、身份结论同一录音（`r27-t47-05-source-sheet.png`）。
  - 设备缓存被替换：`netease_186149.mp3` **10,378,741 B**，sha256 `9f4a6098…`，ffmpeg **4:19.40 / 320 kbps / LAME3.99r**；新 sidecar（`device/t47/r27-netease_186149.json`）：
    `{"schemaVersion":2,"duration":259,"title":"星晴","artists":["周杰伦"],"versionClass":"studio","savedAt":"2026-12-27T14:51:38Z","album":"Jay","sourceTrackKey":"qq_001Zi7Ly4ZtVQk","backend":"qq.luoyue"}`
  - 二次点播：`stream.cache netease_186149` 命中（`playback.resolve.ok … backend=playbackCache origin=playbackCache`），播放页仍 -4:13（`r27-t47-09-second-play.png`）。
  - 诊断导出 `device/diagnostics-r27-t47.json`（2026-12-27T14:55:54Z，28 条）：
    - `14:51:29 playback.resolve.start track=netease_186149 index=6 intent=userTap excluding=0`
    - `14:51:29 warning stream.cache-reject netease_186149 reason=identity`（旧 sidecar 被拒）
    - `14:51:34 info stream.resolved target=netease_186149 stage=rescue backend=qq.luoyue source=qq_001Zi7Ly4ZtVQk sourceDuration=259 kbps=321 container=mp3 bytes=10378741`
    - `14:51:34 playback.resolve.ok track=netease_186149 generation=2 backend=qq.luoyue origin=network` → `playback.load.start … origin=network backend=qq.luoyue`
    - `14:54:57 playback.resolve.start track=netease_186149 index=6 …` → `stream.cache netease_186149` → `playback.resolve.ok … backend=playbackCache origin=playbackCache`
- 旧错版缓存文件（4:15.36 / 128k / Lavf56.41.100）与旧 sidecar、新侧车与两份缓存音频都存档在 `device/t47/`；`r27-netease_186149.json` 与旧 sidecar 结构差异可直接对比。

## 残余 / 边界

- 若某源只返回「同名歌 + 歌手 + 时长也一致」的伴奏（内容错但元数据全对），时长排序/元数据身份仍无法识别，需要内容指纹/人声伴奏判别（本卡未做）。
- SourceSheet 的身份结论仍显示“同一录音·歌名完全一致”，未改 UI 文案（后端字段显示实际来源 `qq.luoyue`）。
- 旧 sidecar 全部失效（schema v2 必填）：离线旧缓存不能复用，需在线重解析（已写入 KB/CHANGELOG）。
