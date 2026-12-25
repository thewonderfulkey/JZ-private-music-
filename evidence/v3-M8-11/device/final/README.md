# 历史候选 r11（2.5.8 (11) / `717d7b1e`）真机证据 —— 非最终包

> **历史说明（2026-12-26）**：本目录是 **r11 候选**（应用代码 `717d7b1e`）的真机证据，**未交付**。
> r11 的 UI targeted run `51798604949`（6 类 44 条）= 44 tests / 1 failure（`SystemSurfaceUITests.testOpenArtistOpensArtistSongSheet`，一次断言失败 76.148s、未重试）；
> 根因是单歌手也经过透明解析弹层 → 展示动画中 dismiss，后续详情 sheet 被吞（KB-0022）；`5c796aec` 做结构修复（单歌手静默解析后直接弹详情），并通过 r12 真机与最终 UI 验证。
> 之后 r12（`5c796aec`）的 UI run `51810139959` 44/45（`DownloadsUITests.testEditModeMultiDeleteNeedsConfirm` 慢 runner 测试时序）由测试-only `2963792b` 修复并重出 r13；**最终交付是 `2963792b` / r13**（见 `../final-r13/README.md`；r12 与 r13 主二进制逐字节相同，见 `../final-r12/README.md`）。
> 本目录的 T1–T8 真机证据仍有效作为**历史/同代码路径参考**（T2/T3/T4/T6/T7 代码路径在 `717d7b1e` 之后未改），但**不得**把本目录当作最终 r13 包的真机证据。

## 内容

- `40-final-launch.png`（T8 发现标题）
- `41/42-final-favorites*.png`、`43/44-final-downloads*.png`（T1 收藏/下载行）
- `45/46-final-lyrics-auto*.png`、`47-final-lyrics-manual.png`、`48-final-lyrics-back.png`（T6）
- `49–52-final-picker/dl-*.png`（T2 下载歌手筛选）
- `53-final-dl-located.png`、`65/66-final-recent-*.png`（T3 定位）
- `54–57-final-search-*.png`（T7 键盘外收键盘）
- `59/63-final-artists-*.png`（T4 歌手大全）
- `64-final-artist-detail.png`（T5 单歌手完整歌手页，r11）
- `t5-more-artist2.png`（r11 真机「更多→查看歌手」→ 陈壹千完整歌手页；KB-0022 取证）
- `67–72-*.png`（发现榜单/歌单广场/B 站榜）
- `final_*_row.mp4`、`final_lyrics_manual.mp4`、`analysis/`（30fps 逐帧：收藏/下载/B站行亮带中心先暗边缘后暗；发现页榜单行无亮带；歌词中央白底恒定）
- `install.log`、`app-version-before/after.json`、`before/after-install-state.json`（r11 安装、版本、数据快照：2712 files / 54,518,880,827 B）

设备：iPhone15,4（iPhone 15）/ iOS 27.2.1，UDID `00008120-0014286E36C2601E`。
