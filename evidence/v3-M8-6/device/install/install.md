# 真机安装记录

- 设备：iPhone 15 / iOS 27.2.1 / `com.jz.musichelper`（UDID `00008120-0014286E36C2601E`）。
- 候选包：`evidence/v3-M8-6/ipa/JZ-Music-v2.5.3-78c41ae-r103-ios-unsigned.ipa`
  - 6,592,498 B；sha256 `483FEF89ADD8347C8F571498BC6483139FD775ECCC2BB4FDB0219CA958A1953A`；构建自 commit `78c41ae9`（CI run `50755964353` `ipa` job）。
- 签名/安装命令：`python tools/dev/qn_sign.py pipeline <unsigned.ipa> --out .tmp_signed_m86`
  - 16:11:03 首次安装并启动：`Installation succeed.` / `launched com.jz.musichelper`；签名包 `JZ 音乐_2.5.3_20261221161103.ipa`（6,774,544 B）。
  - 16:41:35 A/B 对照：安装 r102 未签名包（`evidence/v3-UI-S2/ipa/JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa`，签名输出 `.tmp_signed_r102`），启动并截图 `device/shots/72-ab-r102.png`。
  - 16:43:01 装回本包：`JZ 音乐_2.5.3_20261221164250.ipa`（6,774,543 B），启动后数据保留（`Data/ImportedPlaylists.json` 仍 4 个歌单；旧文件哈希不变）。
- 说明：签名后的 IPA 在本机 `.tmp_signed_*`（不入库）；入口包与二进制审计见 `evidence/v3-M8-6/ipa/`。
