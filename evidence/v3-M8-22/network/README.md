# 证据：全源连通性（M8-22 / T74）

## 1 全源连通性实测（2026-12-29 14:26–14:38，顺序单次、同局域网）

- 结果文件（上一会话产出，保留在 v3-M8-21/network）：
  - `evidence/v3-M8-21/network/connectivity-2026-12-29-1426.json` / `.log`
  - `evidence/v3-M8-21/network/connectivity-2026-12-29-1426-detail.json` / `.log`
  - `evidence/v3-M8-21/network/verify-kuwo-yaohu-flac.json` / `.log`
  - 脚本：`connectivity_all_sources.py`、`connectivity_detail.py`、`verify_kuwo_yaohu_flac.py`
- 结论：4 平台搜索可达（QQ `002hwtIV2QWZNl` 248s、网易 `1462631921` 248.768s、酷狗 `9037dd…` 248s；酷我官方搜索无原唱）；12 条取流腿里**只有 `kuwo.yaohu` 返回真 FLAC**（50,615,674 B / 1633 kbps / STREAMINFO 48kHz 24bit 2ch 11,940,887 samples = 248.768s / `vipmusic.level=lossless` / 歌词一致）；其余可达腿只有 320k MP3、128k MP3、98k M4A 或故障（gdstudio HTTP 521、qq.luoyue code 500、kugou.xinghai 502 upstream 403）。

## 2 本轮补测：妖狐腿 https + 预算（2026-12-29 14:38，单次顺序）

- 文件：`verify-kuwo-yaohu-https.json`（脚本 `verify_kuwo_yaohu_https.py`，日志 `verify-kuwo-yaohu-https.log`）。
- 结果：`api_elapsed_s=3.49`；`vipmusic.level=lossless`；候选 URL 原为 `http://car-lv.kuwo.cn/...flac`，改 `https://` 后 Range 请求 **206**（`content_type=audio/x-flac`，`content_range=bytes 0-16383/50615674`，`bytes_read=16384`，`elapsed_s=3.27`），STREAMINFO 48kHz / 2ch / 24bit / 11,940,887 samples = 248.768s。
- 结论：
  - `StreamAdapterSupport.httpsURL()` 强制 https 不会挡住这条腿（https 可取真 FLAC）。
  - 3.49s / 3.27s 分别超过播放时间档案（单腿 3s / 单次尝试 1.5s / 嗅探 2s / 嗅探尝试 1s）→ 下载选档必须用独立时间档案（单腿 5s / 尝试 4s / 嗅探 5s / 嗅探尝试 4s；总 25s）。
- 身份字段：妖狐 `songtitle` 是长展示串（「别离开 — HENRY刘宪华 * 别离开 * 《征途》电影主题曲」），`name` 才是歌名「别离开」；用 `songtitle` 过唯一 `IdentityEngine` 会因 `containmentMinLength=4` / 相似度不足判 `.different`（本机单测实红）→ 适配器身份标题改取 `name`（`songtitle` 仅缺 `name` 时兜底）。

## 3 统计口径说明（功能裁判 FM3 更正）

- `evidence/v3-M8-21/network/connectivity-2026-12-29-1426.json` 的 `summary.lossless_found=[]` **只统计脚本标记 `lossless_request=true` 的取流腿**；按歌名搜索的酷我妖狐腿（`kuwo.yaohu_search`）在该脚本里标为 `lossless_request=false`，因此未进入该 summary（不是“没有无损”）。
- **结论依据**是该文件明细 `kuwo.yaohu_search`（`vipmusic.level=lossless`、url 指向 `.flac`、`api_elapsed_s=3.38`）（connectivity 明细 `kuwo.yaohu_search` 的 `elapsed_s=4.18`）以及 `verify-kuwo-yaohu-flac.json`（`api_elapsed_s=3.38`、`vipmusic.level=lossless`、Range 206 `fLaC`）/ 本轮 `verify-kuwo-yaohu-https.json` 对 FLAC 字节的 Range 实测：`fLaC` 头 + STREAMINFO 48kHz/24bit/2ch/11,940,887 samples=248.768s + 总长 50,615,674 B。历史 JSON 保持原样不改。
