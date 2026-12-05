# -*- coding: utf-8 -*-
"""归档 v2.4.163 的 IPA 并写出包记录（CHANGELOG 保持 LF）。"""
import shutil

ROOT = r"D:\Projects\Private_music"
SRC = ROOT + r"\tools\notify\inbox\12-05_130827_JZ-Music-v2.4.163-6f09719-r349-ios-unsig.ipa"
DST = ROOT + r"\releases\JZ-Music-v2.4.163-6f09719-r349-ios-unsigned.ipa"
shutil.copyfile(SRC, DST)

ENTRY = """### v2.4.163 / 341 · 点歌手：歌里有几位就几行（未收录也占一行）

| 项 | 值 |
|---|---|
| 提交 | 6f09719 |
| CI | #349 ✅ |
| 产物 | JZ-Music-v2.4.163-6f09719-r349-ios-unsigned.ipa · 4,290,633 B · sha256 2246d087ad15090f… |
| 主二进制 | 16,284,096 B · sha256 f8231a82523daeb4…（上一版 64c7c34b0258726b…） |
| 包内版本 | 2.4.163 / 341 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r341_mini_assertions.swift` 10/10 通过；SelfTest 加 6 条（CI 跑） |

老板 12:49 录屏：`Aqu3ra/月見ヤチヨ (cv.早見沙織)/超かぐや姫！` 三位歌手，点播放页只弹 2 行。

**根因**：`openCurrentArtist` 是"查到档案才加一行"（`guard let best = bestMatch(...) else { continue }`），
查不到的歌手直接跳过 → 整行消失。第 3 位「超かぐや姫！」是企划名，酷我没有它的歌手档案
（酷我自己给这首歌挂的也只有「Aqu3ra&早見沙織」两位），于是列表只剩两行。

**改法：**

- 名单以**歌里写的歌手**为准（`uniqueTapNames`：繁简去重、保持顺序、上限 12），歌里有几位就几行。
- 卡片**先出、档案逐行补**（行尾转圈），不再让歌手名干等；查到就换成酷我那一份（真名/真头像/真曲目数）。
- 查不到的标「未收录」，头像按老板拍的口径：
  搜他的名字 → **优先他自己 solo 记录那张图** → 其次他参与的合唱记录 → 都没有就用
  **当前播放这首歌的封面** → 再没有就用名字首字。
  （只认确实挂他名字的记录：搜到的第一首如果没挂他，那张脸可能是别人的。）
- 点「未收录」那行走**搜索**（不进歌手大全）；点有档案的照旧进歌手页。

**待实机验证三条**
1. 《星降る海》点歌手：应出 **3 行**（Aqu3ra / 早見沙織 / 超かぐや姫！）。
2. 点「超かぐや姫！」那行：不进歌手大全，直接给搜索结果的页。
3. 普通两位歌手的歌（如「周杰伦、袁咏琳」）：照旧两行、都能进歌手页，没有多余的空行。

"""

PATH = ROOT + r"\CHANGELOG.md"
with open(PATH, "rb") as f:
    old = f.read().decode("utf-8")
assert not old.startswith("### v2.4.163"), "已经写过这一版"
with open(PATH, "wb") as f:
    f.write(ENTRY.encode("utf-8") + old.encode("utf-8"))
print("ok")
