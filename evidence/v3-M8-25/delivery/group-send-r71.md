# r71 候选包发飞书交付群记录（2027-01-02 09:16）

- 群：`oc_7415e1f3f566578d75b858996e5b39e8`（音乐软件开发 / IPA 交付群）
- 发送方式：`python tools/notify/lark.py --title "JZ 音乐 2.5.27 (34) r71 待测试包（iOS 未签名 IPA）" --body … --file <r71 IPA> --name "JZ-Music-v2.5.27-34-r71-ios-unsigned.ipa" --note`
- 本地文件：`evidence/v3-M8-25/ipa/fast-ipa-7d007fbb/out/JZ-Music-v2.5.27-1df3606-r71-ios-unsigned.ipa`
  - 大小 10,754,376 B
  - sha256 `3bdeb0572f7fe86c5d3f1edc9fa85d61fa35c08d0c79fabb248e789f77e4bfbf`
- 群里显示名：`JZ-Music-v2.5.27-34-r71-ios-unsigned.ipa`（文件名未带 sha，正文/卡片写了产品提交 1df36063 与 sha256）
- 发送结果（`lark.py` 输出）：file message `om_x100b7cb0b173b8a0b13add6cdc5e71e`，md5 `FCE8C46582A765020094FC4C5357DC54`；说明卡片 `om_x100b7cb0b10844a0b4a6512cb3ff542`（09:16:44）。
- 复核（`python tools/notify/lark_fetch.py oc_7415e1f3f566578d75b858996e5b39e8 --limit 3`）：
  - 01-02 09:16:44 interactive（卡片标题「✅ JZ 音乐 2.5.27 (34) r71 待测试包（iOS 未签名 IPA）」）
  - 01-02 09:16:44 file `JZ-Music-v2.5.27-34-r71-ios-unsigned.ipa`（10,754,376 B）
- 包内容/版本：2.5.27 (34)，audit 17/17，见 `evidence/v3-M8-25/ipa/fast-ipa-7d007fbb/build/ipa-audit.json`。
