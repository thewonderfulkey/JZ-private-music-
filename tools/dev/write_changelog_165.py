# -*- coding: utf-8 -*-
"""归档 v2.4.165 的 IPA 并写出包记录（CHANGELOG 保持 LF）。"""
import shutil

ROOT = r"D:\Projects\Private_music"
SRC = ROOT + r"\tools\notify\inbox\12-05_135613_JZ-Music-v2.4.165-dc7b0c2-r351-ios-unsig.ipa"
DST = ROOT + r"\releases\JZ-Music-v2.4.165-dc7b0c2-r351-ios-unsigned.ipa"
shutil.copyfile(SRC, DST)

ENTRY = """### v2.4.165 / 343 · 搜索三档统一成同款列表（歌手档按歌手字段筛）

| 项 | 值 |
|---|---|
| 提交 | dc7b0c2 |
| CI | #351 ✅ |
| 产物 | JZ-Music-v2.4.165-dc7b0c2-r351-ios-unsigned.ipa · 4,301,700 B · sha256 ca40d75ad6becd77… |
| 主二进制 | 16,324,600 B · sha256 dc1782689f86065d…（上一版 493a32206ee4f33d…） |
| 包内版本 | 2.4.165 / 343 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r342_mini_assertions.swift` 17/17 通过；SelfTest 同步改口径（CI 跑） |

老板 13:45 截屏：搜 `waka` 切「歌手」，出来 **24 个完全不相干的人**（播客号「鸣潮先约电台」、
说唱歌手、Manga 头像）——酷我对"查不到这个名字"会退回一堆模糊歌手，比歌曲列表更让人迷路。

**按老板口径改（原话：「只要歌手有 waka 就展示，无论歌名是什么；展示结果和综合的样式一样」）：**

- 四档**长得一模一样**：都是同一款歌曲列表，只是筛的字段不同。
- 歌手档：歌手字段含关键词就留下；歌名/专辑档：分别筛歌名/专辑名（繁→简 + 大小写归一）。
- 删掉上一版的「歌手卡片 / 唯一命中直列歌」那套（真机上更难用）。
- 播放页「未收录」跳搜索仍然落到歌手档，现在看到的就是"歌手名含这个名字"的歌。

**代价（已确认并写进 docs/requirements/2026-12-05-搜索范围.md）：**
同名不同人分不开——同一个名字下的不同歌手会一起出现。换来的是四档样式一致、结果一定是歌、能直接播。

**待实机验证三条**
1. 搜 `waka` 切「歌手」：每条结果的歌手字段都含 waka，样式和综合档一样，不再是头像墙。
2. 「歌名」「专辑」档同理，各筛各的字段。
3. 播放页点「未收录」歌手 → 搜索页以歌手档打开，看到"歌手名含这个名字"的歌。

"""

PATH = ROOT + r"\CHANGELOG.md"
with open(PATH, "rb") as f:
    old = f.read().decode("utf-8")
assert not old.startswith("### v2.4.165"), "已经写过这一版"
with open(PATH, "wb") as f:
    f.write(ENTRY.encode("utf-8") + old.encode("utf-8"))
print("ok")
