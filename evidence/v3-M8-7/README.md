# v3-M8-7 证据包（11 条真机反馈）

> 日期：2026-12-23；分支 `v3/m5-library`；修复提交 `ebf8898a`（主体）+ `cd641e66`（审查修复）+ `be7fa76`（编译修复/真机复核取反）+ `7077766`（选择器恢复 asCopy:true + 文案/G33）+ `a830952`（下载页离页弃焦点）+ `27a17d5`（裁判 M1/M2 闭合）+ `013bac30`（CI 两条失败修复：下载搜索回车收键盘/恢复页头；空下载页保留 List 头）；版本 v2.5.4 build 6。
> 需求：`docs/requirements/2026-12-23-播放歌词与界面反馈修复.md`；计划：`docs/dev/v3-M8-7-plan.md`；真机清单：`docs/dev/v3-M8-7-device-checklist.md`。
> 真机：iPhone 15（iOS 27.2.1，USB `00008120-0014286E36C2601E`）；手机与电脑同 Wi-Fi；全能签 `http://192.168.2.246:8080`。

## 1 状态

- [x] 静态闸（本地）29 道 + 29 考全绿
- [x] 本地 WSL `swift test` **1688 / 0 failures** + 适配器 14/0
- [x] 独立代码审查（reviewer）高把握项已逐条修复并复测
- [x] 真机 11 条逐条实测通过（2026-12-23 04:39–05:35；证据 `device/README.md`）
- [x] 主工作流 CI 四绿 / 最终 IPA：**run #127**（head `013bac30`，attempt 2）gates / logic / simulator / ipa **全绿**；simulator **150 UI / 0 失败 / 0 跳过**（日志 `simulator-r127/v3-uitest.log`；原先失败的 2 条已修并通过）。最终包 `ipa-r127/JZ-Music-v2.5.4-013bac3-r127-ios-unsigned.ipa`（6,651,335 B，sha256 `738e182e…`，audit 16/16）。过程：run #126 在 arm64 模拟器 150 条里 2 条失败（148 通过）→ `013bac30` 修 → #127 attempt 1 的 simulator 被 runner 容量**取消**（非测试失败）→ 只重跑 simulator（attempt 2）。
- [ ] 独立裁判最终 PASS（第三轮 `judge/judge-m8-7-r127.md`，待）
- [ ] 最终包发群（等裁判 PASS 后发）

## 2 真机结论（详见 `device/README.md`）

| # | 结果 | 关键证据 |
|---|---|---|
| 1 | ✅ App 内 688 全选一次处理（481 导入 / 207 重复 / 0 失败 / 0 溢出，无 200 截断）；选择器库外小批可用；系统 Files 887 全选为 iOS 限制 | `device/t1_import/`、`device/import.log`、`device/post-import/counts.json` |
| 2 | ✅ 收藏行与 B 站期数行同一整行亮带 | `device/t2_feedback/` |
| 3 | ✅ 联想从搜索框下沿向下展开 | `device/t3_search/` |
| 4 | ✅ 解析中无进度条下小菊花，中央键菊花保留 | `device/t4_resolve/` |
| 5 | ✅ 酷我/网易/Bili 三榜行间无横线 | `device/t5_charts/` |
| 6 | ✅ 大标题折叠 + 页头随列表滚走 + 搜索抽屉 | `device/t6_downloads/`、`device/t6_search/` |
| 7 | ✅ 文字分段 tab + 排序胶囊 + 方向感知左右滑 | `device/t7_square/` |
| 8 | ✅ 拖进度条后进度/歌词/时间一致并续播 | `device/t8_seek/` |
| 9 | ✅ 空白回封面；滚动高亮+时间；两步点击才 seek | `device/t9_lyrics/` |
| 10 | ✅ 录屏音频证明旧歌先停 0.65s 再起新歌（无重叠） | `device/t10_switch/` |
| 11 | ✅ 去「往期」，期数 pill 打开期数 sheet | `device/t11_bili/` |

## 3 包与安装

- 真机包（r7）：`device/install/` 有 `JZ-Music-v2.5.4-a830952-r7-ios-unsigned.ipa` 的签名安装日志；audit 见 `ipa-fast/ipa-audit-a830952.json`。
- 更早的 r5 包（`be7fa76`）用于 I2-Bili、I3、I5、I6 的结构/搜索聚焦折叠、I7、I8、I9、I10、I11 的证据；r7 用于 I1（App 内全选、选择器小批）、I2 收藏行、I4、I6 的 680 首/文案（两包产品代码差异见 `device/README.md` §0）。
- **最终包（run #127，head `013bac30`）**：`evidence/v3-M8-7/ipa-r127/JZ-Music-v2.5.4-013bac3-r127-ios-unsigned.ipa`（6,651,335 B，sha256 `738e182e26b3693868fe8a7fdbff393944ee8040e3d6c364f04b8c2cd61eb0f2`，主二进制 `2d6cc12d…` / 22,004,816 B，audit 16/16，v2.5.4 build 6）；与 r125 大小/主二进制均不同；三道出包闸通过（`ipa-r127/README.md`）。CI：run #127 四绿（`ci/run127-*.json`、`simulator-r127/`）。
- **已过期（过程包）**：主工作流 IPA（run #125，head `27a17d5`，不含 `013bac30`）：`evidence/v3-M8-7/ipa/out/JZ-Music-v2.5.4-27a17d5-r125-ios-unsigned.ipa`（6,649,752 B，sha256 `EA593C6F…`，audit 通过，v2.5.4 build 6）；06:47 曾签名安装到 iPhone 15（保留数据），smoke：`device/final-smoke/r125_*.png`（680 首/207 待认领）。仅作历史证据，**不再交付**。
