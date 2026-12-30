# HANDOFF · M8-23 T82 曲风五类词表已拍板落码/CI/真机通过 + T81 #85 修复（2026-12-30 11:12，HEAD = fix/m811 最新 docs 提交）

## 0 一句话状态

本轮承接后完成：① T82 四口径老板拍板（曲风为主+多类补充；≥5 可验证才补不猜；四平台只参考词表不抓取；本地+iTunes+预留 Last.fm）并落码（提交 `695e743a`）；② T82/T81 CI 全绿：verify-fast #86（gates 66/66 + logic 1892/0 + adapters 47/0）、fast-ipa #43、ui-targeted #86（2/0，`testGenreChipAndSourceDetails` 通过）；③ 真机 r43：青花瓷自动 iTunes→`华语流行+2000年代`，五类分组编辑/配额/跨类选择/乐器类上限/保存同步关闭/强杀持久化/恢复自动回 `payload {}`；④ 修掉 ui-targeted #84/#85 的「保存后弹层未关」（保存按钮改同步 dismiss→异步写入，与 CHANGELOG 6019 一致）。T81/T82 标 done（残余见 §3）。T77/T78/T79 仍 doing（见各残余）；T80 只有需求/设计/A1；T76 未开始。设备装 r43（`695e743a`），App 已 force-kill，库 681 条未动，`GenreStore.json` 已恢复 `{"payload":{}}`。

## 1 本轮目标与非目标

- 要做：向老板确认 T82 四问 → 写需求/设计（含最小解预检）→ 落码（词表/Store/适配器/UI/测试）→ 本地判据 → 查 ui-targeted #85 → 修 #85 → 出 r43 → 真机取证 → 逐项更新 plan/台账/证据/KB。
- 明确不做：不逐首抓取网易/QQ/酷我/酷狗标签；不接 MusicBrainz/Discogs；不做音频识别付费 API；不改用户文件/库；不 `git add -A`；不做版本号/CHANGELOG/最终包/Release/双裁判（本轮无候选冻结）。

## 2 任务台账（逐项，不得省略）

- [未开始] **T76 无损升级** — 仍只有老板口径（无真无损保留不删，有身份确认才替换）。阻塞：触发方式、Wi-Fi、持久化、替换/删旧原子性。
- [已实现待验] **T77 下载完成自动内嵌/回填** — 落码 `a39cc068`；r40 真机新下载 Timber 即时写回通过（TIT2/TPE1/TALB/USLT/APIC），测试下载已删回 681。未验：旧缺项逐项清单、手动“写回所选”入口。
- [已实现待验] **T78 歌词质量闸 + seek** — 落码 `a39cc068` / `5cb67bf9`；助眠定时真机通过（`evidence/v3-M8-23/t78-seek/device-timer-2026-12-30-r40.md`）。未验：锁屏、来电/系统音频打断、耳机/蓝牙路由切换（无硬件条件，不伪造）。
- [已实现待验] **T79 缺失封面** — 与 T77 同链路；r40 新下载 Timber 即时补封面（APIC 306,340 B）。未验：旧缺项逐项清单。
- [未开始（需求门/设计完成；A1 已过）] **T80 助眠钢琴** — 需求/设计在 `docs/requirements/2026-12-29-助眠钢琴.md`、`docs/design/2026-12-29-助眠钢琴设计.md`；A1 只读探测网易/QQ 各 1 次匿名 GET 200。代码未动。
- [完成] **T81 播放页曲风标签** — r41/r42 真机（胶囊/编辑/锁定/音源详情）通过；ui-targeted #86 通过（保存同步 dismiss 修复 #84/#85 的 line 66 失败）；iTunes 兜底随 T82 落码并在真机验证。残余：本地文件 GENRE 真机可用样本（抽 4 首 MP3 无 TCON，Core 容器读取单测覆盖）；Last.fm key 未到（T82 已预留零请求）。
- [完成] **T82 曲风标签体系扩容与准确性** — 提交 `695e743a`；五类受控词表 162 词（曲风111/语言地区12/年代8/情绪场景20/乐器11；每类上限 曲风3/语言1/年代1/情绪2/乐器1、总8、目标线5不猜）；本地 GENRE+DATE/YEAR→年代（FLAC/ID3/MP4 只读）；GenreStore 外部补缺/TTL30天/会话去重/锁定阻断；iTunes 适配器（IdentityEngine 同录音、TW 店面、未知丢弃、429不重试）；Last.fm 适配器（无 key 零请求）；UI 五类分组编辑+胶囊 FlowLayout。证据 `evidence/v3-M8-23/t82-genre/README.md`（含 CI 与 device 8 图 + 3 JSON），KB-0043。残余：Last.fm key 未到；本地 GENRE 真机样本；其它歌曲 iTunes 命中率未抽查；全库批量补全按设计不做。
- [未开始] 收尾：版本号/CHANGELOG/最终出包/双裁判/Release/飞书群（本轮无候选冻结）。

## 3 未完成 / 阻塞 / 半成品（新会话先做）

1. **T80 最小切片（下一个优先）**：`SleepCategoryID.piano` + 1 个公开歌单源（网易/QQ 二选一，初始 3–5 歌单人工精选）+ TTL/缓存回退 + 与白噪音叠加（复用 SleepEngine/SleepMixerLive/PlaylistImportEngine）+ 只缓存当前/下一首；真机。需求/设计/A1 已就绪，代码未动。
2. **T76**：需求/设计（触发方式、Wi-Fi、持久化、身份闸、替换/删旧原子性）；需要老板口径。
3. **T81/T82 残余（非阻塞）**：本地文件 GENRE 真机样本（只读找设备上带 GENRE 的文件，或补/复用受控夹具）；Last.fm 等老板 key 到后从 Info.plist `LastFMAPIKey` 注入（适配器已实现并单测，无 key 零请求）；其它歌曲 iTunes 命中率可做人抽样（按需，别批量刷外部）。
4. **T77/T79 残余**：旧缺项逐项清单、手动“写回所选”入口。
5. **T78 残余**：锁屏（需机主解锁）、来电/系统音频打断、耳机/蓝牙路由（无硬件条件）；不要伪造。

## 4 当前分支 / worktree / 版本

- 分支 `fix/m811` @ 最新 HEAD（已 push；`git log` 为准）：代码/CI 被验 head = **`695e743a`**（T82 落码 + T81 #85 修复首包）；其后为 docs/evidence/HANDOFF 提交（`16cef2a3` + 其后仅 docs 同步）。更早 `fcaec6be` 为上一轮交接。
- 版本/构建：`2.5.22 (29)` 未改；未出最终候选/Release。r43 = `JZ-Music-v2.5.22-695e743-r43-ios-unsigned.ipa`（7,193,620 B，sha256 `A34BDCCF…`；`evidence/v3-M8-23/ipa/` + `audit-fast-ipa-43.json`），fast-ipa #43 success；签名包 `.tmp_t82/signed_r43/`，安装日志 `evidence/v3-M8-23/device/install-r43-sign.log`（10:52:50 安装成功）。
- 手机：iPhone 15 `00008120-0014286E36C2601E` 在线（USB，iOS 27.2.1）；App **已 force-kill**；库 681 条；`Documents/Data/GenreStore.json` 为 `{"payload":{},"savedAt":…,"schema":1}`（测试记录已恢复自动清除）；未改用户文件。

## 5 已验证据 / 判据

- 本地：`verify.sh --core-only` 1892/0（基线 1880，+12）；`--adapters-only` 47/0（基线 40，+7）；`--gates-only` 66/66（日志 `.tmp_t82-gates2.log`、`build/verify-logic.log`、`build/adapter-tests.log`）。
- CI（head `695e743a`）：verify-fast **#86 success**（gates 66/66 + logic 1892/0 + adapters 47/0；run 52663798326）、fast-ipa **#43 success**（run 52663802240）、ui-targeted **#86 success**（`PlayerUITests/testGenreChipAndSourceDetails` 134.096s passed + `testEveryPanelOpens` passed = 2/0 TEST SUCCEEDED；run 52663805475）。归档 `evidence/v3-M8-23/ci/{verify-fast-86,fast-ipa-43,ui-targeted-86}-*`。
- 真机 r43：`evidence/v3-M8-23/t82-genre/README.md` §5 + `device/` 8 张截图 + 3 个 GenreStore JSON（自动 iTunes 补全、五类编辑、跨类选择/类上限、保存同步关闭、强杀持久化、恢复自动回 `payload {}`）。
- 独立裁判：未做（无最终候选/无最终包）。

## 5b 本轮 KB

- **KB 本轮：已更新 KB-0043**（新增：五类受控词表、每首≤8/目标线5不猜、四平台只参考不抓取、iTunes TW 店面）；`python tools/dev/kb.py check` 通过（43 张）。T81 #85 的 dismiss 根因未单独写卡（仅在设备修复/CI 通过后记录在证据与本交接；未做受控单因素实验，按“未验证的猜测不进 KB”的从宽原则不固化）。

## 6 允许改 / 未动文件 / 风险

- 允许改：`ios-v3`（曲风相关词表/Store/适配器/UI/测试/装配）、`tools/dev/test_baseline.txt`、`docs/**`、`evidence/v3-M8-23/**`。未动：旧线 `ios/`、`android/`、`desktop/`、用户库/文件；未 `git add -A`；未改版本号/CHANGELOG。
- 风险与未知（每条带建议）：
  1. **外部补全覆盖有限**：目前只有 iTunes（仅 genre+年份，多数歌 1–2 个标签），达不到“每首 5 个”；这是老板拍板的“可验证才补、不足不猜”的结果。建议：等 Last.fm key 到后接上（多标签/情绪/乐器覆盖更高），别用猜测补足。
  2. **iTunes 店面 TW**：CN 探测 0 结果、TW 有结果；TW 店面的覆盖/限流未做长期统计。建议：抽样其它歌曲看命中率，遇 429 立即停。
  3. **Last.fm 适配器未真网验证**（key 未到，单测覆盖解析/零请求）。建议：key 到后加 `LastFMAPIKey` 到 Info.plist 再真机小样本验证。
  4. **本地 GENRE 真机样本缺失**（Core 单测覆盖 FLAC/ID3/MP4 读取）。建议：找/造一个受控只读夹具文件验证。
  5. **T81 #85 dismiss 根因未做单因素实验**：改法是同步 dismiss（与历史保存页口径一致），CI #86 通过、真机通过；建议后续别在 await 后再依赖 sheet dismiss。
  6. **当前工作区旧未跟踪项与 `ios-v3/README.md` 旧修改**，不要整目录 add。

## 7 新会话第一件事（≤3 条，可直接执行）

1. 读本文 §2/§3 与 `docs/dev/v3-M8-23-plan.md` §16；确认旧会话无 active goal（本会话 `get_goal` 为 null）。
2. 先做 **T80 最小切片**（SleepCategoryID.piano + 1 个公开歌单源 + TTL/缓存回退 + 与白噪音叠加 + 只缓存当前/下一首），或按老板新指令；T76 需老板口径；T81/T82 残余（本地 GENRE 样本 / Last.fm key）小项可先做。
3. 逐项更新 plan/台账/证据/KB；上下文 >80% 再按 §13 交接；真机操作排队串行，不伪造证据。

## 8 旧会话 goal 状态

- 本会话 `get_goal`：无 goal（null）；无 active goal 自动续跑。更早 `goal-a2249367-1e1a-4b7d-a7b9-8f03ddf8271a` 已 paused（上一轮）。
