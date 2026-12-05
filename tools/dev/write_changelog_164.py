# -*- coding: utf-8 -*-
"""归档 v2.4.164 的 IPA 并写出包记录（CHANGELOG 保持 LF）。"""
import shutil

ROOT = r"D:\Projects\Private_music"
SRC = ROOT + r"\tools\notify\inbox\12-05_133846_JZ-Music-v2.4.164-eb65618-r350-ios-unsig.ipa"
DST = ROOT + r"\releases\JZ-Music-v2.4.164-eb65618-r350-ios-unsigned.ipa"
shutil.copyfile(SRC, DST)

ENTRY = """### v2.4.164 / 342 · 搜索范围（综合/歌名/歌手/专辑）+ 同名歌手去重

| 项 | 值 |
|---|---|
| 提交 | eb65618 |
| CI | #350 ✅ |
| 产物 | JZ-Music-v2.4.164-eb65618-r350-ios-unsigned.ipa · 4,334,101 B · sha256 9716315f6cbd549e… |
| 主二进制 | 16,472,184 B · sha256 493a32206ee4f33d…（上一版 f8231a82523daeb4…） |
| 包内版本 | 2.4.164 / 342 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r342_mini_assertions.swift` 15/15 通过；SelfTest 加 11 条（CI 跑） |

老板 13:17 截屏 + 录屏，两件事。

**① 搜索只有综合档，`waka` 这种通用名搜出来一屏各国的同名歌手**

- 搜索页新增四档：**综合**（原样）/ **歌名**、**专辑**（本地按字段收窄，繁→简归一）/
  **歌手**（先认人再列内容）。
- 歌手档（老板拍板"唯一就直列歌，多位先选人"）：
  - 酷我档案**唯一命中** → 直接列他的歌（可播），列表上方一张他的卡片可进歌手页；
  - **多位同名** → 先给歌手卡片挑（和歌手大全同一套格子）；
  - **一位都没有** → 明说"酷我没查到这位"，并给「改用综合搜索」。
- 播放页「未收录」歌手点下去 → 搜索页以**歌手档**打开（`router.pendingSearchScope`）。
- 需求档案：`docs/requirements/2026-12-05-搜索范围.md`（结论 A 做；条件：歌手档必须"先认人"，
  否则同名不同人分不开，增量归零）。

**② 同一位歌手出现两行**

`R!N/Gemie` 是**双人组合的名字**（名字里天然带 `/`），按 `/` 拆成 `R!N`、`Gemie` 两段后
两段都解析到同一位歌手 → 两行同名同头像。现在按**解析出来的歌手 id 去重**
（名字段数 ≠ 人数；未收录行 id 为空，各自保留）。

**已知上限**：歌手档只认酷我档案。酷我没收录的歌手（很多日系）依然查不到人，
这时候只能退综合搜索 —— 下一版若要覆盖，再加网易的歌手搜索（`type=100`）。

**待实机验证四条**
1. 搜 `waka` 切「歌手」档：出歌手卡片或直列他的歌，不再是各国 Waka 混排。
2. 切「歌名」档搜同一词：每条歌名都含这个词；「专辑」档同理。
3. 《Saving Us》点歌手：只出两行（R!N/Gemie、SawanoHiroyuki[nZk]），不再重复。
4. 播放页点一位「未收录」歌手 → 搜索页以「歌手」档打开。

"""

PATH = ROOT + r"\CHANGELOG.md"
with open(PATH, "rb") as f:
    old = f.read().decode("utf-8")
assert not old.startswith("### v2.4.164"), "已经写过这一版"
with open(PATH, "wb") as f:
    f.write(ENTRY.encode("utf-8") + old.encode("utf-8"))
print("ok")
