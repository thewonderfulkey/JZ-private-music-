"""UI 卫生检查（P5 打磨的门禁）。

这台机器没有 Xcode / 模拟器，Dynamic Type 与无障碍只能靠"规则 + 人工装机"两头夹。
这里只抓两类**能静态判定、而且一定会出问题**的写法：

R1 硬编码字号只能用在图标上：`Text(...)` 用 `.font(.system(size:))` 不会跟随 Dynamic Type，
   最大档（AX5）时别人的字号都放大了，它还是死的。
R2 含文字的块不许用固定高度：`.frame(height: 60)` 这类会在 AX5 下把两行字截掉，必须用 `minHeight`。
   （图标按钮 44×44、渐变遮罩 64 这类没有文字的块不受影响。）
R3 `swipeActions` 里的按钮必须显式 `.buttonStyle(.automatic)`：
   父视图上的 `buttonStyle`（本项目根级是 `.press`）会传染进去，左滑动作就整排失效。
   这条踩过三次（v2.4.172 / 175 / 185），每次都表现为"下载 tab 不能左滑改歌曲信息/删除"。
   `.plain`、`.borderless` 同样算自定义样式，救不了；只有显式 `.automatic` 还原成默认样式才行。
R4 **不许再出现"长按才有"的功能**（老板 2026-12-07："这个音乐软件不需要长按生效的功能，
   全部删掉，尽可能精简"）。`.contextMenu` 和 `onLongPressGesture` 一律不通过——
   下载/收藏都有看得见的按钮，删除歌单/助眠组合也改成了显式按钮。
R5 **列表行一律不许用行按压样式**（`.rowPress` / `.rowPressToPage`）：那套是"手指一落下就亮"，
   在可滚动列表里**上下滑动也会闪**（老板 2026-12-07："我的收藏和搜索结果界面上下滑动还是会触发
   短按反馈动画"）。而且它会给所在 `UIScrollView` 关掉 `delaysContentTouches`，左滑直接拖不动。
   现在统一改成 `.plain` + 行动作回放（`RowTapFlash.shared.flash(id)` / `.tapFlashRow(id)`），
   和下载页一模一样——手指落下不亮，点成功那一下才亮。

VoiceOver 的覆盖度没法静态判，靠 docs/ios/IOS-POLISH.md 里的逐页清单人工过。

用法（仓库根目录）：python tools/ios/check_ui_hygiene.py
退出码 0 = 通过。
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

VIEW_DIRS = [Path("ios/JZMusicHelper/Views"), Path("ios/JZWidgets")]
TEXT_LINE_LIMIT = 8


def swift_files() -> list[Path]:
    out: list[Path] = []
    for d in VIEW_DIRS:
        if d.exists():
            out.extend(sorted(d.rglob("*.swift")))
    return out


def _balanced_block(text: str, start: int) -> str:
    """从 start 之后的第一个 `{` 起，按花括号配平截出一段源码（跳过字符串里的括号）。"""
    i = text.find("{", start)
    if i < 0:
        return ""
    depth = 0
    in_str = False
    j = i
    while j < len(text):
        ch = text[j]
        if in_str:
            if ch == "\\":
                j += 2
                continue
            if ch == '"':
                in_str = False
        elif ch == '"':
            in_str = True
        elif ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return text[i: j + 1]
        j += 1
    return text[i:]


def main() -> int:
    problems: list[str] = []

    for path in swift_files():
        lines = path.read_text(encoding="utf-8").splitlines()
        source = "\n".join(lines)

        # R3 swipeActions 里的按钮必须显式 .buttonStyle(.automatic)
        for m in re.finditer(r"\.swipeActions\s*\(", source):
            block = _balanced_block(source, m.end())
            if not block:
                continue
            buttons = len(re.findall(r"\bButton\s*[\({]", block))
            resets = len(re.findall(r"\.buttonStyle\(\.automatic\)", block))
            if buttons > resets:
                line_no = source[: m.start()].count("\n") + 1
                problems.append(
                    f"{path}:{line_no} swipeActions 里有 {buttons} 个按钮，"
                    f"只有 {resets} 个显式 .buttonStyle(.automatic)"
                    f"（父级 buttonStyle 会传染进去，左滑会失效）")

        # R4 不许再有"长按才有"的功能
        for i, line in enumerate(lines):
            if line.lstrip().startswith("//"):
                continue
            if ".contextMenu" in line or "onLongPressGesture" in line:
                problems.append(
                    f"{path}:{i+1} 长按功能已全局下线（老板 2026-12-07），改成显式按钮：{line.strip()}")

        # R5 列表行不许用行按压样式（滑动会误闪 + 左滑拖不动）
        if path.name != "Components.swift":
            for i, line in enumerate(lines):
                if line.lstrip().startswith("//"):
                    continue
                if ".buttonStyle(.rowPress" in line:
                    problems.append(
                        f"{path}:{i+1} 列表行不许用行按压样式（滑动会误闪、左滑也拖不动），"
                        f"改用 .plain + RowTapFlash/tapFlashRow：{line.strip()}")

        for i, line in enumerate(lines):
            # R1 硬编码字号只允许在图标上
            if ".font(.system(size:" in line:
                window = "\n".join(lines[max(0, i - 3): i + 1])
                if "Image(systemName:" not in window and "Image(uiImage:" not in window:
                    problems.append(
                        f"{path}:{i+1} 文本用了硬编码字号（不跟随 Dynamic Type）：{line.strip()}")

            # R2 含文字的块不许固定高度
            m = re.search(r"\.frame\(height:\s*([0-9]+)\)", line)
            if not m:
                continue
            height = int(m.group(1))
            if height < 30:
                continue
            window = "\n".join(lines[max(0, i - TEXT_LINE_LIMIT): i + 1])
            if "Text(" in window:
                problems.append(
                    f"{path}:{i+1} 含文字的块用了固定高度 {height}（AX5 会截断，改 minHeight）：{line.strip()}")

    if problems:
        print("❌ UI 卫生检查未通过：")
        for p in problems:
            print("  -", p)
        return 1

    print(f"✅ UI 卫生检查通过：{len(swift_files())} 个界面文件")
    return 0


if __name__ == "__main__":
    sys.exit(main())
