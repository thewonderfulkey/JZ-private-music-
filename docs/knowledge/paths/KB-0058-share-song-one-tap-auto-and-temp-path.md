# KB-0058 · 分享歌曲一键自动（跟播放同口径）+ 播放缓存复制临时副本 + URL.standardizedFileURL 存在/不存在路径不一致的 out-of-root 坑

- **类型**：solution
- **领域**：分享 / 下载 / 文件路径
- **关键词**：分享歌曲, 发歌曲, 一键分享, 三档, 低档确认, 播放缓存, 临时副本, JZShare, shareTemp, out-of-root, standardizedFileURL, /var, /private/var, 已下载直发, 临时文件清理, Downloads.json
- **状态**：active
- **首次发现**：2026-12-31（T108）
- **关联**：`ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform/DownloadEngine+Share.swift`（runShareResolve/startShareTransfer）、`ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Share/ShareModel.swift`、`ShareSheet.swift`、`ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/ShareCardTests.swift`、`JZDomainTests/ShareDownloadTests.swift`、`evidence/v3-M8-25/device/r59-diag-share-cache.txt`、`r65-share-songsent.png`、`r65-share-new-1.png`；T108/T106

## 现象（用户可观察）

- 老板 2026-12-31 19:23 口径变更（T108）：发布歌曲取消 128K/320K/FLAC 三档手选与低档确认，只留一个「分享歌曲」按钮：
  - 已下载任意档 → 直接用已下载文件分享，不删、不比较档位、不重复下载；
  - 未下载 → 与播放同一取流口径（本地/播放缓存优先，本平台先到先用、跨平台先到先用，不召回全部源按音质排序），取到什么音质分享什么；当前播放缓存命中 → 直接复用缓存副本、不重新取流；
  - 临时文件（网络下载或播放缓存复制品）必须内嵌封面/歌名/歌手/专辑；缺封面/写不进要提示；临时文件在分享完成/取消后自动删；用户下载与播放缓存永不删、不改写。
- r59 真机：播放缓存的歌点「分享歌曲」报「文件不见了」（诊断 `share.copy-outside-root`），换了网络取流正常。

## 取证（怎么确认为真）

- r59 诊断 `evidence/v3-M8-25/device/r59-diag-share-cache.txt`：`share.copy-outside-root`；`r59-cache-sidecar.json` 记录缓存旁车。
- 修法提交 `f6eae8a0`：`shareTempRoot/isInsideShareTempRoot/remove` 守卫从 `standardizedFileURL` 改为词法 `.standardized`。
- r65 真机（f573e776）：已下载 FLAC《爱情转移·2023》→ ⋯ → 分享 → 歌曲 → 分享歌曲 → 系统分享面板出现 `刘大拿_SipSu小口… 录音 · 47.7 MB`（`evidence/v3-M8-25/device/r65-share-songsent.png`）；分享面板（卡片模式）见 `r65-share-new-1.png`。
- 单测：`ShareDownloadTests`（已下载直发/缓存命中复制/临时清理/缺封面提示）、`ShareCardTests`。

## 根因（为什么）

- **out-of-root**：`URL.standardizedFileURL` 对**存在的目录**会把 `/var` 解析成 `/private/var`，对**尚不存在的目标文件**不解析——同一个根目录与目标路径前缀一长一短，`isInside` 前缀判断误判越界。
- 缓存命中路径：播放缓存文件在缓存目录（用户的），不能直接内嵌改写 → 必须先复制到独立 `JZShare` 临时目录再写标签；复制前判断目标在临时根之内时踩了上面的坑。
- 取流口径：分享必须复用 `StreamServing.resolve(intent:)` + `TimeBudget.firstAudio`（与播放同一个入口/预算），不能另写“最高音质扫描”。

## 有效解法

1. `ShareSongServing.beginShareDownload(_:)` 无档位参数：先查已下载（`.useExisting`，不删）→ 播放缓存命中 `.playbackCache`（复制到 `JZShare/requestID/` 临时副本）→ 否则 `.network` 走与播放一致取流并临时下载；`.localFile` 就地分享（不改写、不删）。
2. 临时文件内嵌标签（`embedShareMetadata`）失败（`missingCover`/`sidecarOnly`/`failed`）明确提示并清理；不改写用户文件。
3. 路径守卫统一**词法** `.standardized`（不触磁盘解析符号链接差异）；临时根只允许 `Documents/tmp/JZShare`（不写下载目录、不进 Downloads.json）。
4. 分享完成/取消（`presentationFinished`）→ `finishShareDownload` 清理临时项；`ShareModel.close()`/切歌取消；删除只针对临时项。

## 防再犯（闸 / 结构约束）

- 单测：`ShareDownloadTests`、`ShareCardTests`（临时根越界/清理/缓存不删/任一档直发）；G36 分享锚点/红例（见 `tools/gates`）。
- 分享不得再引入档位选择/低档确认（T108 口径；`ShareSheet` 只留一个「分享歌曲」按钮）。
- 临时分享目录独立于下载目录；Downloads.json 不得出现分享临时文件（真机/单测核对）。

## 检索提示（下次遇到什么先看这张）

- 「分享歌曲 / 发歌曲 / 三档 / 播放缓存分享 文件不见了 / out-of-root / standardizedFileURL / JZShare 临时 / 分享后删除」→ 先看这张。
- 相关：KB-0008（一套引擎）、KB-0037（下载跨平台补源）、KB-0057（真机时序）。
