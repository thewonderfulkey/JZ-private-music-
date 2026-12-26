# v3-M8-12 · T21 复验（r15 = 2.5.9 (12) build 82913a46，2026-12-26 15:18）

- 设备/签名同 r14；r15 IPA：`evidence/v3-M8-12/ipa/JZ-Music-v2.5.9-82913a4-r15-ios-unsigned.ipa`
  （6,797,131 B，sha256 02906724b16babe115ffd6a58b5d4e2c9ec629cf58b3ec317efc85bdf4af1a37；
  主二进制 a196f5cc85b46583d0a18df0510d65c682680bdf420ac3636e0a81326a8a2e95，22,565,496 B，≠ r14 3dc523fb…；
  本地 audit 16/16；CI IPA #15 run 51912965485 success；安装日志 `install.log`，全能签 `Installation succeed`）。
- 变更（相对 r14）：仅 `DiscoverCacheKey.neteasePlaylistDetail` → `netease-playlist-v2-<id>`（+ 注释/测试/闸/文档）；app 代码其余相同。
- 复验：装 r15 后（未下拉刷新、未手动清缓存）进发现页 BANNER 首张网易歌单：
  - `r15-01-t21-playlist.png`：meta「20 首 · 网易歌单 · 网易云音乐 / 10.9 亿次播放」，**没有「已载入 10 首 / 共 20 首」**；
  - `r15-02-t21-bottom.png`：滚到底可见第 20 首《不然算了吧》，全部 20 首已载入。
- 说明：r14 首次复现到「已载入 10 首 / 共 20 首」是因为当天旧版写下的 v1 详情缓存被复用（`08-t21-banner-playlist.png`），
  下拉刷新后 20/20（`09/10`）；r15 缓存键升级后首次即全量，问题闭合。
