# -*- coding: utf-8 -*-
"""归档 v2.4.166 的 IPA 并写出包记录（CHANGELOG 保持 LF）。"""
import shutil

ROOT = r"D:\Projects\Private_music"
SRC = ROOT + r"\tools\notify\inbox\12-05_144418_JZ-Music-v2.4.166-e3716bb-r353-ios-unsig.ipa"
DST = ROOT + r"\releases\JZ-Music-v2.4.166-e3716bb-r353-ios-unsigned.ipa"
shutil.copyfile(SRC, DST)

ENTRY = """### v2.4.166 / 344 · 歌手档严格匹配 + 修「再次跳转落到空白搜索页」

| 项 | 值 |
|---|---|
| 提交 | e3716bb（含 c74eed6 的代码） |
| CI | #353 ✅（#352 因 SelfTest 两条旧期望值红了一次，已修） |
| 产物 | JZ-Music-v2.4.166-e3716bb-r353-ios-unsigned.ipa · 4,307,179 B · sha256 cf37f8a03ec194ed… |
| 主二进制 | 16,344,128 B · sha256 d8e21f49319e3e6d…（上一版 dc1782689f86065d…） |
| 包内版本 | 2.4.166 / 344 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r342_mini_assertions.swift` 23/23 通过；SelfTest 同步（CI 跑） |

**① 歌手档从"包含"改成"严格"**（老板 14:09 截屏：`Mia Martina/Waka Flocka` 靠名字里含 waka 混进来）

- 歌手串按 `/ & 、` 拆开，任一段**等于**关键词才算；繁→简 + 大小写归一。
- 歌名 / 专辑**保持包含**（`ルナ` 与 `ルナ (月亮)` 是同一首歌的两个平台版本，严格会把后者筛掉）。
- 综合保持模糊。文案改成「只看歌手是「waka」的 · N 首」。

**② 「在搜索页时再次跳转却跳出来了」**（老板 14:12 录屏）

根因：**发现页和搜索页都在监听 `pendingSearch`**。播放页点歌手走兜底时
`searchForArtistName` 写 `pendingSearch` → 发现页 `openSearchIfIntentAsked()`
立刻 `showSearch = true`，**又推了一个全新的搜索页**（新实例 `@State` 全空）；
旧搜索页同时也收到了这个词并消费掉。播放页一收，露出来的就是那个空白新页 —— 看起来像"被弹出来了"。

- 加 `AppRouter.searchPageDepth`：搜索页 `onAppear` +1 / `onDisappear` -1，
  发现页只在 `searchPageDepth == 0` 时才程序化 push。
- 兜底：记 `AppRouter.lastArtistJump`，万一还是开了新实例，8 秒内把关键词 + 范围还原
  （`SearchJumpRules.window`），不会再停在搜索首页。
- 过了窗口就不还原——用户自己重新打开搜索，不该复活旧词。

**待实机验证三条**
1. 搜 `waka` 切「歌手」：`Mia Martina/Waka Flocka` 不再出现，只剩真叫 waka 的。
2. 在搜索结果页点一首歌 → 播放页点歌手（走兜底）→ 收起播放页：应回到**同一条搜索**（歌手档、还是那个词），不再是空白搜索页。
3. 歌名/专辑档不受影响（`ルナ` 仍能搜到 `ルナ (月亮)`）。

"""

PATH = ROOT + r"\CHANGELOG.md"
with open(PATH, "rb") as f:
    old = f.read().decode("utf-8")
assert not old.startswith("### v2.4.166"), "已经写过这一版"
with open(PATH, "wb") as f:
    f.write(ENTRY.encode("utf-8") + old.encode("utf-8"))
print("ok")
