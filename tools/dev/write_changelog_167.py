# -*- coding: utf-8 -*-
"""归档 v2.4.167 的 IPA 并写出包记录（CHANGELOG 保持 LF）。"""
import shutil

ROOT = r"D:\Projects\Private_music"
SRC = ROOT + r"\tools\notify\inbox\12-05_152557_JZ-Music-v2.4.167-5446163-r354-ios-unsig.ipa"
DST = ROOT + r"\releases\JZ-Music-v2.4.167-5446163-r354-ios-unsigned.ipa"
shutil.copyfile(SRC, DST)

ENTRY = """### v2.4.167 / 345 · 歌手档：名单精确匹配 + 区分大小写（只有搜索框这一处）

| 项 | 值 |
|---|---|
| 提交 | 5446163 |
| CI | #354 ✅ |
| 产物 | JZ-Music-v2.4.167-5446163-r354-ios-unsigned.ipa · 4,307,766 B · sha256 a20bde189f846cd3… |
| 主二进制 | 16,344,408 B · sha256 91159ee38f165d0b…（上一版 d8e21f49319e3e6d…） |
| 包内版本 | 2.4.167 / 345 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r342_mini_assertions.swift` 28/28 通过；SelfTest 同步（CI 跑） |

老板 15:12 录屏：歌手档里混进了 `星輝抵达`（鸣潮先约电台/bai…）、`SHINING LINE`（Raki, Aine…）、
`ダイヤモンド`（松永あかな、木…）；另有 `魔怔舔狗小曲 / Waka`（大写）也被当成同一个。

**三条口径（老板 15:12 + 15:33 拍板）：**

1. **不要求主歌手**：`Raki、Aine、waka` 这种他在名单里的歌要保留——他确实参与了。
2. **一个字母不一样都不通过，大小写也要判**：只做繁→简，不转小写、不转全角。
   `waka` / `Waka & X` / `Raki、Aine、waka` 通过；`Waka`（大写）、`ＷＡＫＡ`（全角）、
   `Waka Flocka` 不通过。
3. **只有搜索页「歌手」档这么比**：`ArtistSearchRules.fold`（繁→简 + 小写）保持原样，
   歌手大全、播放页点歌手、同名去重等全部不受影响。

> 关于 `Waka`：那是**同名的另一个账号**（唱中文梗曲），不是日本那位 waka。
> 以前把大小写折叠成同一个人，所以混了进来；现在大小写不同就判为不同。

**残留（说明清楚，不修）：** 两个**完全同名同大小写**的不同歌手仍然分不开——那只能靠平台给的
歌手 id（我们只有酷我的）。

**待实机验证三条**
1. 搜 `waka` 切「歌手」：`Waka`、`ＷＡＫＡ`、`Waka Flocka` 那些都不再出现；
   `Raki、Aine、waka` 这类他在名单里的保留。
2. 搜 `Waka`（大写）：只出大写那条。
3. 其他一切照旧：歌手大全搜「黄霄云」仍能出、播放页点歌手仍正常。

"""

PATH = ROOT + r"\CHANGELOG.md"
with open(PATH, "rb") as f:
    old = f.read().decode("utf-8")
assert not old.startswith("### v2.4.167"), "已经写过这一版"
with open(PATH, "wb") as f:
    f.write(ENTRY.encode("utf-8") + old.encode("utf-8"))
print("ok")
