# M4 真机歌词冒烟记录（iPhone 15 · iOS 27.2.1 · USB）

## 设备与包

| 项 | 值 |
|---|---|
| 设备 | `iPhone15,4`（iPhone 15），UDID `00008120-0014286E36C2601E`，iOS 27.2.1 |
| 被验包 | `v2.5.0` / commit **`22354227`** / **CI run #28 四 job 全绿** |
| 安装方式 | CI 未签名壳包 → 全能签（`tools/dev/qn_sign.py pipeline`）→ `pymobiledevice3 apps install --developer` |
| 操作通道 | `tools/dev/mtc_runner.py`（HID 真点击 / OCR 判据 / 真截图） |
| 场景 | `tools/dev/scenarios/mtc/M4_LYR_EVIDENCE.json`（8 条判据） |
| 结果 | `PASS (8/8)`，逐条在 `manifest.json` 的 `results` 里 |

> 全部截图时间 **21:36–21:37**，晚于 `22354227` 的 commit 时间（21:29）。

## 三条判据与证据

| 判据（架构 §12 M4 / 计划 C21） | 怎么测 | 证据 | 结论 |
|---|---|---|---|
| 逐字歌 | 搜索「你比从前快乐」→ 点网易行「吴宗宪」→ 迷你条开播放页 → 点封面进歌词 | [m4-05-lyrics-wordlevel.png](lyrics/m4-05-lyrics-wordlevel.png)：`来源：网易 · 逐字`，10 行歌词 | **通过**（LYR-003） |
| 普通歌（行级） | 返回结果 → 点 QQ 行「陈默之」→ 开播放页 → 点封面进歌词 | [m4-12-lyrics-plain.png](lyrics/m4-12-lyrics-plain.png)：`来源：QQ`（无「逐字」），10 行歌词 | **通过**（LYR-003） |
| 点行 seek / 回到当前 | 点歌词行「泪也小心翼翼的流」→ 上滑 → 点「回到当前」 | [m4-06-seek.png](lyrics/m4-06-seek.png)：位置 `00:14 → 00:41`、该行变当前行；[m4-07-back-to-current.png](lyrics/m4-07-back-to-current.png)：出现「回到当前」；[m4-08-back-current.png](lyrics/m4-08-back-current.png)：点后回到当前行 | **通过**（LYR-004） |

## 本轮真机走查发现并修掉的问题

1. **播放页根视图挂了 accessibilityIdentifier，把子控件全部改名**（`51cf9c0f` 修复；CI run #28 验证）
   - 现象：模拟器 UI 用例 4 条播放页用例全红，报「没有更多按钮 / 没有播放列表按钮 / 没有封面」。
   - 根因：从 xcresult 里解出无障碍树，播放页所有子元素的 `identifier` 都被根容器的 `player.screen` 覆盖（`player.close` / `player.more` / `player.cover` 在树里不存在）。
   - 修法：根视图不再挂 identifier；`playerIsOpen` 改用 `player.title` 兜底。
2. **歌词滚动区同样挂了容器 identifier**（`22354227` 修复；CI run #28 验证）
   - 根因：`ScrollView` 上的 `player.lyrics` 会把 `player.lyricLine.N` 和「回到当前」一起改名。
   - 修法：标识挪到标题叶子节点；用例改用整屏滑动。
