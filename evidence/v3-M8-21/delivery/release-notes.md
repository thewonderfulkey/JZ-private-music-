# JZ 音乐 2.5.21（build 28）· r34 最终包

**v2.5.21（build 28）** · 2026-12-29 · 产品提交 `4ce077c8`

| 项 | 值 |
|---|---|
| 版本 | 2.5.21 / 28 |
| 文件 | `JZ-Music-v2.5.21-4ce077c-r34-ios-unsigned.ipa`（本 Release 唯一资产） |
| 大小 | 6,983,910 B |
| SHA-256 | `6fc55871e69ae0d8180e698221efbf37d0c799c640c02691d9092ab3a254f6c3` |
| 构建 | ipa #34（CI run 52457218287）· 包内核验 16/16 |
| 平台 | iPhone / iOS 17+（未签名 IPA，需自签） |

## 本版改了什么（老板 2026-12-29 群录屏三项下载反馈）

1. **下载弹窗第二版（T70）**：对齐播放页多歌手选择弹层——上方页面被 0.45 遮罩压暗但可见（点空白关闭），下载面板全宽贴底、仅上圆角、面板区域完全不透明；三档按钮重做成「选择音质」分组列表（128K / 320K / FLAC 徽标 + 档位名 + 一句说明 + 下载箭头）。
2. **下载无损取档（T68）**：选「无损」时按同一身份跨平台补源取所选档，低于所选档的本地/播放缓存不再复用；并修复「同一平台多条腿时只验前 3 条候选、真无损在第 4 条被截断」。《别离开》HENRY 刘宪华（QQ 只有 128k）现在直接下载网易 gdstudio 真 FLAC（86,414,121 B，`fLaC`），不再弹「只有标准/只有高品」。在线播放口径不变。
3. **下载 Tab 展示时机（T69）**：还没真正开始下载（排队/解析中/等待降档确认）的歌不再出现在下载 Tab、也不计入底栏角标；开始下载（进行中）与已完成才显示，失败仍保留可重试。

## 验证

- **CI**：verify-fast #75（run `52457218435`，head `4ce077c8`）success——33 道闸 + 33 场考试 66/66、Core/Domain `Executed 1842 tests, with 0 failures`、适配器 39/0；ipa #34（run `52457218287`）success；ui-targeted #77（run `52449424568`，head `c2712b01`，UI 代码与最终包相同）DownloadsUITests 15/0 + PlayerUITests/testEveryPanelOpens 通过 = 16 条 TEST SUCCEEDED。
- **真机**（iPhone 15 / iOS 27.2.1，全能签）：
  - 弹窗 v2（半遮盖/贴底/不透明/分组列表 + 遮罩/关闭/下拉把手关闭）与下载 Tab（等待确认不显示/无角标 → 继续下载后出现在「进行中」+ 角标 1）在 r30 真机验证；
  - 《别离开》选无损在 r32 真机约 16s 下载完成，`Downloads.json`：`quality=lossless`、`actualQualityRaw=lossless`、`backendName=netease.gdstudio`、`containerRaw=flac`、`receivedBytes=86414121`；拉回文件头 `66 4c 61 43` = `fLaC`、sha256 `ac05a3ac3419ab84fe2c052997da2ce8b18e67759e016f2cf84d42f97b5fede0`。
- 证据与双裁判记录：`evidence/v3-M8-21/`（manifest / README / device / judge）。
- 说明：最终包 r34 相对 r32（已真机验证无损 FLAC）只改「在线播放补源首个成功即返回（功能裁判 F1）」与 G06 文件组织，下载选档路径逐行等价；r34 真机重验无损时上游 gdstudio API 返回 HTTP 521（2026-12-29 13:46），详见 `evidence/v3-M8-21/device/r34-upstream-outage.txt`。

## 安装

见仓库 [docs/QUICKSTART.md](https://github.com/thewonderfulkey/JZ-private-music-/blob/main/docs/QUICKSTART.md)。Release 只包含这一个未签名 IPA；Android / Windows 不发布。
