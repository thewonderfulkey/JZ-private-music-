# KB-0010 · 歌曲行统一 `SongRow`：下载行 / 识曲“其他版本”行不得自绘

- **类型**：rule
- **领域**：列表 / 歌曲行 / 下载 / 识曲
- **关键词**：SongRow, 歌曲行, 行高, 80, 52, 20, 下载行, 识曲其他版本, 自绘, 48pt, 44/72, footer, List inset, 心形, 整行亮带, 统一行契约, DownloadRow, RecognizeVersionRow
- **状态**：active
- **首次发现**：2026-12-24（M8-8 / v2.5.5；M8-6 行契约）
- **来源**：`CHANGELOG.md` v2.5.5 根因；`docs/dev/v3-M8-8-plan.md`；`evidence/v3-M8-8/README.md` 第 40–41 行；`tools/gates/g34_m8_8_contracts.py` R3、G33 行契约
- **关联**：commit `d69986b3`；G34 R3、G33；单测/UI `RecognizeUITests`（80 高，M8-8 run #5）

## 现象（用户可观察）

- 下载页歌曲行与收藏页“长得不一样”：封面/高度/边距/心形位置/底部多一行“下载完成/音质体积”；识曲“其他版本”行更矮（44/72 自绘），点击反馈/心形/整行亮带都与标准歌曲行不同；
- 同一个“歌曲行”在不同页面像 2–3 套组件。

## 取证（怎么确认为真）

- `CHANGELOG.md` v2.5.5 根因：**下载行自绘 48pt + 恒定 footer + List 默认 inset；识曲版本行自绘 44/72**；
- M8-8 修复后：下载行改 `SongRow`（52 封面 / 80 高 / 20 inset / 整屏亮带 / 平台胶囊 / 时长 / 心形）；完成行无「下载完成」/音质体积行；进行中/失败/文件丢失保留 footer；状态/音质体积进长按菜单 + 无障碍；清 List inset/分隔线；注入 FavoriteModel；`RecognizeUITests` 80 高断言通过（M8-8 run #5）。

## 根因（为什么）

- 调用点自己画行（自定高度/自定 inset/自定 footer/自定反馈）→ 行契约分叉；
- List 默认 inset/分隔线没清零 → 不同页面行高差 8–16pt；自绘行不接统一的 `JZRowShell` 反馈/心形。

## 有效解法（现在怎么做）

- 所有歌曲列表共用 `SongRow`（收藏/下载/最近播放/搜索/发现各榜/歌手歌曲/歌单详情/识曲其他版本）；行契约：52 封面、80 总高、内容 inset 20、心形 44 命中、整行亮带（`JZRowShell(feedback: .diffuse)`，见 KB-0001）、`.listRowInsets(EdgeInsets())`/`.listRowBackground(Color.clear)`/`.listRowSeparator(.hidden)`；
- 下载行 `DownloadRow` 只做“包一层 SongRow + footer/选择态/状态”，不得自绘封面/行高；识曲版本行同理；
- 下载完成行的“状态/音质体积”进长按菜单与无障碍，不再占 footer；只有进行中/失败/文件丢失保留 footer；
- 行内不嵌套 Button：心形是 `JZRowShell` 的 accessory 兄弟层（点它不触发行/亮带）。

## 防再犯（闸 / 结构约束）

- G34 R3：下载行 / 识曲其他版本必须走 `SongRow`，不得自己再画 `TrackArtwork`/`JZRowButton`（考试：下载行回退 `JZRowButton` 必红、识曲版本行回退必红）；
- G33 行对齐契约（行高/inset/心形/亮带/`.plain` 白名单等）；
- G36 R1（只有 SongRow 的 `JZRowShell(feedback: .diffuse)` 用扩散亮带，非歌曲行标准按压）。

## 检索提示（下次遇到什么先看这张）

- “下载行和收藏行不一样高/不一样宽”“识曲版本行太矮/没心形/点击反馈不一样”“行多出一行字”“List 行有缩进/分隔线”“新页面要画歌曲行”。
- 新加任何歌曲列表：先找 `SongRow`，不要自绘；需要额外能力就加 `SongRow` 参数（默认不改变既有调用点视觉）。
