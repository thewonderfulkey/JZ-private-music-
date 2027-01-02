# r73 候选包发飞书交付群记录（2027-01-02 14:41）

- 群：`oc_7415e1f3f566578d75b858996e5b39e8`（音乐软件开发 / IPA 交付群）
- 发送方式：`python tools/notify/lark.py --title "JZ 音乐 2.5.28 (35) r73 待测试包（iOS 未签名 IPA）" --body … --file <r73 IPA> --name "JZ-Music-v2.5.28-35-r73-ios-unsigned.ipa" --note`
- 本地文件：`evidence/v3-M8-26/ipa/fast-ipa-0c2c60e2/out/JZ-Music-v2.5.28-0c2c60e-r73-ios-unsigned.ipa`
  - 大小 10,790,229 B
  - sha256 `69521a00817136a6087553156576b17bffcc00ae165998364415abf7db555a1c`
  - `ipa-audit.json` 17/17，fast-ipa #73（run 53258937691）success
- 群里显示名：`JZ-Music-v2.5.28-35-r73-ios-unsigned.ipa`
- 发送结果（`lark.py` 输出）：file message `om_x100b7cbd8f8168a0b189917517299b7`，md5 `C4EE989089AFE3C6C4CBD9A3F305ED1C`；说明卡片 `om_x100b7cbd8f98c8acb18dc209f8d4407`（14:41:25）。
- 复核（`python tools/notify/lark_fetch.py oc_7415e1f3f566578d75b858996e5b39e8 --limit 4`）：
  - 01-02 14:41:24 file `JZ-Music-v2.5.28-35-r73-ios-unsigned.ipa`（10,790,229 B）
  - 01-02 14:41:25 interactive（卡片标题「✅ JZ 音乐 2.5.28 (35) r73 待测试包（iOS 未签名 IPA）」，含 T123/T124 测试要点、产品提交 0c2c60e2、sha256、manual-test-r73.md 指引）
- 说明：交接时 ui-targeted #114 仍在 running，先发候选包让老板可并行装机录制（产品提交 0c2c60e2 已过本地全量 2038/0 + verify-fast #126 + fast-ipa #73；UI #114 结果回来后再定最终收口）。
