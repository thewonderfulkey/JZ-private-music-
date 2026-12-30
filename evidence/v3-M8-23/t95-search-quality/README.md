# T95 搜索《甲乙丙丁》王俊凯版取证（2026-12-30 夜，设备 r54 / 2.5.22 (29) 2b1692aa）

## 现象与结论

- 用户搜索「甲乙丙丁 王俊凯」：目标行是酷狗《甲乙丙丁 (2026 当潮汐漫溢巡回演唱会贵阳站)》——2026 巡演现场录音，**M4A 实测 98 kbps**、无专辑、无封面；音频质量/封面/歌词缺失来自音源本身（现场录音、无官方封面与歌词），不是解析 bug。
- 四平台首屏各返回 20 条（QQ/网易/酷我/酷狗）。唯一王俊凯《甲乙丙丁》是上述酷狗现场录音；其余同名行是李佳薇/墨兮白/王白白/张碧晨与侯明昊/半糖记等其它版本；首屏未见王俊凯录音室版本。**按用户口径记录为资源限制/潜在优化点，不伪造。**
- 设备上首次点击即成功播放：该曲已在 playbackCache（用户此前重试成功后留下，`Library/Caches/Media/kugou_6254758f5343dbbbb27da1005458806a.m4a`，2.7 MB），因此本轮**未复现**“首次联网解析失败后手动重试成功”；T87/T91 的解析瞬态自动重试仍在。播放页音源详情：后端 playbackCache、M4A 98kbps、来源平台酷狗、未下载。
- 设备 Settings.json 实测 `play_mode=shuffle`（历史上列表随机写入模式的遗留；T93 已改为列表随机不再写模式）。
- 另一首王俊凯现场录音《特别的人 (2026 当…》在酷我同样无封面，属同类源侧限制。

## 落码（T95 本轮可修部分）

- `SearchMerge`：跨平台去重分组后，组内按信息完整度择优代表（可用封面 +4、非空专辑 +2、正时长 +1、有歌手 +1；同分保持排序在前），其余成员进 `alternates`（继续供补源与跨源封面回填）；组位置仍由该组排名最高的候选决定。排序器的 remix 惩罚（现场/演唱会/翻唱/live/纯音乐等）保持，原唱/录音室版本优先。
- 单测：`SearchEngineTests.testMergeKeepsMostCompleteRepresentativeAcrossPlatforms`。Core 1,960/0。
- 未做（已记录为潜在优化）：歌手页（酷我单源分页）跨源封面/信息补全；接入更多音源寻找演唱会录音的更好版本（需新增请求预算/来源）。

## 证据文件

- `device/t95-02-results.png`：搜索结果首屏（目标行无封面、酷狗 03:51）
- `device/t95-03-results2.png` / `t95-04-results3.png` / `t95-09-results4.png` / `t95-10-results5.png` / `t95-11-results6.png`：后续结果（其他版本/其他王俊凯歌曲）
- `device/t95-06-after-tap1.png` / `t95-07-after-tap10.png`：点击后播放页（未分类、M4A、98 kbps、酷狗、实测 98kbps、封面占位）
- `device/t95-08-source-sheet.png`：音源详情（playbackCache / 2.7 MB / 来源平台酷狗 / 未下载）
- `device/Settings-before.json`：play_mode=shuffle；`device/GenreStore-now.json`：设备曲风库快照
- 对应知识卡：`docs/knowledge/paths/KB-0051-search-dedupe-best-representative.md`
