# T81 播放页曲风标签 · 最小切片真机证据（r41/r42，2026-12-30）

## 包与提交

- r41：fast-ipa #41（head `333455dc`，`JZ-Music-v2.5.22-333455d-r41-ios-unsigned.ipa`，7,108,312 B），09:11 安装。
- r42：fast-ipa #42（head `2af3926c`，`JZ-Music-v2.5.22-2af3926-r42-ios-unsigned.ipa`，7,110,035 B），09:43 安装；修复曲风胶囊命中区（`contentShape` + 44pt）与曲风编辑弹层底部保存按钮固定。
- 签名/安装日志：`evidence/v3-M8-23/device/install-r41-sign.log`、`install-r42-sign.log`。
- 设备：iPhone 15（`00008120-0014286E36C2601E`，iOS 27.2.1），USB；库 681 条未动；App 已 force-kill。

## 真机验证结果

| 项目 | 结果 | 证据（`device-shots` 同级图片） |
|---|---|---|
| 播放页封面下曲风胶囊（未知=未分类） | 通过：`未分类` 胶囊显示在歌名/歌手下；原 FLAC/码率/平台/无损/已下载技术胶囊消失 | `00-r41-player-unclassified.png`、`01-r42-player-genre-unclassified.png` |
| 点击胶囊打开编辑弹层 | r41 **失败**（设备点胶囊无响应）；r42 修复后通过：点击打开「编辑曲风」 | `02-r42-genre-sheet-open.png` |
| 受控词表多选（≤3）+ 保存锁定的 UI | 通过：选「流行」「民谣」→ 保存 → 弹层关闭，播放页显示两个胶囊 | `03-r42-player-two-tags-saved.png` |
| 持久化（强杀重启） | 通过：force-kill 后重新启动，同一曲目仍显示「流行」「民谣」；`Documents/Data/GenreStore.json` 记录 `source=user, locked=true` | `04-r42-persisted-after-relaunch.png` |
| 已锁定状态 + 恢复自动 | 通过：再次打开显示「当前：流行，民谣 · 手动锁定」与「恢复自动」；点恢复自动后回到「未分类」 | `05-r42-locked-sheet.png`、`06-r42-reset-auto.png` |
| 音源详情承接技术事实（平台/品质/已下载） | 通过（r41）：`后端 playbackCache / 容器 flac / 实测码率 876 kbps / 体积 25.0 MB / 解析方式 本地文件实测 / 身份结论 同一录音·歌名完全一致 / 来源平台 酷我 / 品质 无损 / 已下载 未下载`；曲风行 + 来源 + 编辑曲风入口 | `07-r41-source-tech-facts.png` |
| 音源详情内编辑曲风并保存 | 通过（r41）：保存后来源行显示 `曲风 流行 / 来源：手动锁定`，关闭音源详情后播放页胶囊同步为「流行」 | `08-r41-source-after-save.png`、`09-r41-source-edit-genre.png` |

## 清理与未做

- 测试记录（青花瓷《流行》手动锁定、晴天《流行/民谣》）均已通过「恢复自动」清掉；`Documents/Data/GenreStore.json` 当前为 `{"payload":{}}`（只含本特性产生的数据，无其它记录）。
- 测试中误触过一次收藏（青花瓷），已再次点击还原为未收藏；未改下载记录/库文件。测试期间正常播放更新了最近播放/历史（系统行为）。
- 未做/未验：
  - **外部补全（iTunes/Last.fm）未实现**（Last.fm key 未到）；当前自动来源只有本地文件 GENRE + 用户手改，所以本次未验证外部来源的准确度。
  - **本地 GENRE 读取**：设备上抽查 4 首已下载 MP3（那天下雨了/我的滑板鞋/跳楼机/在加纳共和国离婚）均无 TCON，未找到可用真机样本；该路径由 Core 单测覆盖（FLAC/ID3/MP4 GENRE 读取 + GenreStore）。
  - **UI 自动化**：ui-targeted #84（head `333455dc`）在 `testGenreChipAndSourceDetails` 保存后弹层未关闭（失败，原因是编辑弹层保存按钮在滚动区底部；r42 已固定到弹层底栏）；ui-targeted #85（head `2af3926c`）结果见 `evidence/v3-M8-23/ci/`。
  - 词表仍为首版 16 个受控词；老板 2026-12-30 反馈「标签定义太少、分配不准、每首最少 5 个，参考四大平台打标体系」——已登记为待拍板变更，未在本轮改词表/口径。
- CI：verify-fast #85（head `2af3926c`）success；fast-ipa #42（head `2af3926c`）success；verify-fast #84（head `a0e8501d`）success；ui-targeted #84（head `333455dc`）failure（见上）。
