#!/usr/bin/env python3
"""G28/G29 变异演练（M8-S1 系统面红证；本机执行，不接 CI）。

为什么要有它：G28/G29 的考试证明「文本规则能抓样本」，但裁判还要看「把真实代码改坏，闸真的会红」。
本脚本把「进行中的工作树」复制到 `build/g28-g29-system-drill/`（不碰真实文件；其他 Agent 可继续写），
在副本里对 G28 与 G29 各做 2 个受控变异（共 4 个），每个都：
  1. 备份原文件 → 写入变异 → 跑目标闸（必须 exit 1 且报出预期规则/消息/文件行）；
  2. 跑另一个闸（必须 exit 0，证明两闸职责隔离、互不误伤）；
  3. 还原 → 校验 sha 与原文一致；
  4. 逐条写进日志（默认 `evidence/v3-M8/g28-g29-system-drill.log`，开头/结尾带时间、git sha、环境；
     含 `HEAD=<sha>`、`真实仓库 G28：exit=0（…）`/`真实仓库 G29：exit=0（…）`、`✔ M1`…`✔ M4`、
     `✔ G28 红（exit=1；…）`/`✔ G29 红（exit=1；…）`、末行 `✅ G28/G29 变异演练通过（…；用时 X.Xs）`）。

变异表（对应 M8-S1 计划 §4 G28 R1/R5、G29 R2/R4）：
  M1（G28）`App/JZIntents.swift` 的 `PlayFavoritesIntent.perform` 直接 `PlayerModel()` +
            `player.playAll(...)`（Intent 绕过 Inbox 直连播放器）→ G28 R1 红；G29 保持绿。
  M2（G29）`JZDomain/Settings/DiagnosticsExportBuilder.swift` 追加 `Date()`（builder 不纯，时间不注入）
            → G29 R2 红；G28 保持绿。
  M3（G28）`App/Resources/Info.plist` 的 `CFBundleURLSchemes` 从 `jzmusic` 改成 `jzmusic2`
            （Info.plist 与 AppLinkPolicy 的 scheme 不再单一源）→ G28 R5 红；G29 保持绿。
  M4（G29）`JZDomain/Settings/DiagnosticsExporter.swift` 追加 `"favorites-"` 前缀与
            `"Data/Favorites.json"` 写入路径（诊断导出混收藏/写数据目录）→ G29 R4 红；G28 保持绿。

用法（仓库根目录）：
    python tools/dev/g28_g29_system_drill.py                 # M1–M4 + 真实仓库 0 命中
    python tools/dev/g28_g29_system_drill.py --only M1,M4
    python tools/dev/g28_g29_system_drill.py --log evidence/v3-M8/g28-g29-system-drill.log
退出码 0 = 真实仓库 0 命中、全部预期红且还原成功；1 = 有一条不符或前置缺失。
注意：脚本只改副本；失败/被 Ctrl-C 时在 finally 里恢复副本内备份；不需要 git 写权限（只读 `rev-parse`），
不 commit/push、不联网、不碰设备。
"""
from __future__ import annotations

import argparse
import hashlib
import shutil
import subprocess
import sys
import time
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BUILD_ROOT = ROOT / "build"
DEFAULT_COPY_ROOT = BUILD_ROOT / "g28-g29-system-drill"
DEFAULT_LOG = ROOT / "evidence/v3-M8/g28-g29-system-drill.log"

GATES = {
    "G28": ROOT / "tools/gates/g28_system_single_source.py",
    "G29": ROOT / "tools/gates/g29_diagnostics_export.py",
}

# 变异目标（相对仓库根；真实文件内容变化时只需更新对应锚点/追加文本）。
T_INTENTS = "ios-v3/App/JZIntents.swift"
T_BUILDER = "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Settings/DiagnosticsExportBuilder.swift"
T_INFO = "ios-v3/App/Resources/Info.plist"
T_EXPORTER = "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Settings/DiagnosticsExporter.swift"


def _iso_now() -> str:
    return datetime.now(tz=timezone.utc).isoformat(timespec="seconds")


def _sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _git(*args: str) -> str:
    try:
        proc = subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True,
                              text=True, encoding="utf-8", errors="replace", timeout=20)
        return proc.stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return ""


def _run(cmd: list[str], timeout: float = 180) -> tuple[int, str]:
    try:
        proc = subprocess.run(cmd, cwd=str(ROOT), capture_output=True, text=True,
                              encoding="utf-8", errors="replace", timeout=timeout)
        return proc.returncode, (proc.stdout or "") + (proc.stderr or "")
    except subprocess.TimeoutExpired as exc:
        out = (exc.stdout or "") + (exc.stderr or "")
        if isinstance(out, bytes):
            out = out.decode("utf-8", errors="replace")
        return -9, out + f"\n[超时 {timeout}s]"
    except OSError as exc:
        return -1, f"[执行失败] {exc}"


@dataclass
class Mutation:
    code: str
    title: str
    rel: str
    target_gate: str
    needles: tuple[str, ...]
    mode: str  # "replace_once" | "append"
    old: str = ""
    new: str = ""


MUTATIONS: tuple[Mutation, ...] = (
    Mutation(
        code="M1",
        title="App/JZIntents.swift 的 perform 直连 PlayerModel（G28 R1）",
        rel=T_INTENTS,
        target_gate="G28",
        needles=("G28 R1", "PlayerModel", "JZIntents.swift:"),
        mode="replace_once",
        old="        await IntentInbox.shared.post(.playFavorites)\n",
        new=(
            "        let player = PlayerModel()\n"
            "        await player.playAll([], origin: .favorites)\n"
            "        await IntentInbox.shared.post(.playFavorites)\n"
        ),
    ),
    Mutation(
        code="M2",
        title="DiagnosticsExportBuilder.swift 写 Date()（G29 R2：builder 不纯）",
        rel=T_BUILDER,
        target_gate="G29",
        needles=("G29 R2", "Date()", "DiagnosticsExportBuilder.swift:"),
        mode="append",
        new=(
            "\n\n// 变异：builder 自己取当前时间（不纯；G29 drill M2）\n"
            "private let g29DrillNow = Date()\n"
        ),
    ),
    Mutation(
        code="M3",
        title="Info.plist 的 scheme 改成 jzmusic2（G28 R5：scheme 不再单一源）",
        rel=T_INFO,
        target_gate="G28",
        needles=("G28 R5", "jzmusic2", "Info.plist:"),
        mode="replace_once",
        old="<string>jzmusic</string>",
        new="<string>jzmusic2</string>",
    ),
    Mutation(
        code="M4",
        title="DiagnosticsExporter.swift 混收藏前缀/写 Data/（G29 R4）",
        rel=T_EXPORTER,
        target_gate="G29",
        needles=("G29 R4", "favorites-", "Data/Favorites.json", "DiagnosticsExporter.swift:"),
        mode="append",
        new=(
            "\n\n// 变异：诊断导出混收藏前缀与 Data/ 写入路径（G29 drill M4）\n"
            "private enum G29DrillFavProbe {\n"
            "    static let prefix = \"favorites-\"\n"
            "    static let dataPath = \"Data/Favorites.json\"\n"
            "}\n"
        ),
    ),
)


class Drill:
    def __init__(self, log_path: Path, only: set[str] | None,
                 copy_root: Path | None = None) -> None:
        self.log_path = log_path
        self.only = only
        self.copy_root = (copy_root or DEFAULT_COPY_ROOT).resolve()
        self.lines: list[str] = []
        self.failures = 0
        self.ran: list[str] = []
        self.backups: dict[Path, bytes] = {}
        self.real_hits: dict[str, int] = {}
        self.copy_baseline: dict[str, int] = {}

    def log(self, text: str = "") -> None:
        self.lines.append(text)
        print(text, flush=True)

    def flush(self) -> None:
        self.log_path.parent.mkdir(parents=True, exist_ok=True)
        self.log_path.write_text("\n".join(self.lines) + "\n", encoding="utf-8")

    # ── 副本 ────────────────────────────────────────────────────────────
    def prepare_copy(self) -> bool:
        """把「进行中的工作树」复制到 build/g28-g29-system-drill（不碰真实文件；其他 Agent 可继续写）。

        只需要 G28/G29 扫描范围：ios-v3/Packages（不含 .build/.swiftpm/DerivedData）、ios-v3/App、
        ios-v3/Widget、ios-v3/JZMusicHelper.xcodeproj、tools/gates。
        """
        build_root = BUILD_ROOT.resolve()
        if build_root != self.copy_root and build_root not in self.copy_root.parents:
            self.log(f"    ✘ 拒绝使用 {self.copy_root}：副本必须位于 {build_root} 下（防止误删）")
            return False
        if self.copy_root == build_root:
            self.log("    ✘ 拒绝把 build/ 本身当副本")
            return False
        try:
            if self.copy_root.exists():
                shutil.rmtree(self.copy_root)
            self.copy_root.mkdir(parents=True, exist_ok=True)
            ignore = shutil.ignore_patterns(".build", ".swiftpm", "DerivedData", "*.xcresult",
                                            "__pycache__", "*.pyc")
            shutil.copytree(ROOT / "ios-v3/Packages", self.copy_root / "ios-v3/Packages", ignore=ignore)
            shutil.copytree(ROOT / "ios-v3/App", self.copy_root / "ios-v3/App", ignore=ignore)
            shutil.copytree(ROOT / "ios-v3/Widget", self.copy_root / "ios-v3/Widget", ignore=ignore)
            shutil.copytree(ROOT / "ios-v3/JZMusicHelper.xcodeproj",
                            self.copy_root / "ios-v3/JZMusicHelper.xcodeproj", ignore=ignore)
            shutil.copytree(ROOT / "tools/gates", self.copy_root / "tools/gates", ignore=ignore)
        except OSError as exc:
            self.log(f"    ✘ 建副本失败：{exc}")
            return False
        return True

    # ── 文件变异 / 还原 ──────────────────────────────────────────────────
    # 用 bytes 备份/还原：Windows 上部分源文件是 CRLF，read_text/write_text 会把换行归一化，
    # 导致「还原后 sha 不一致」的假失败；按字节读写才能保证还原逐字节一致。
    def _backup(self, path: Path) -> str:
        data = path.read_bytes()
        if path not in self.backups:
            self.backups[path] = data
        return data.decode("utf-8")

    def _write(self, path: Path, text: str) -> None:
        path.write_bytes(text.encode("utf-8"))

    def restore_all(self) -> None:
        for path, original in list(self.backups.items()):
            try:
                if path.read_bytes() != original:
                    path.write_bytes(original)
                    self.log(f"    ↺ 已还原 {path.relative_to(self.copy_root)}")
            except OSError as exc:  # noqa: BLE001 - 收尾还原失败必须写进日志
                self.log(f"    ✘ 还原失败 {path.relative_to(self.copy_root)}：{exc}")
        self.backups.clear()

    # ── 运行闸 ──────────────────────────────────────────────────────────
    def run_gate(self, key: str, root: Path) -> tuple[int, str]:
        gate = root / "tools/gates" / GATES[key].name
        return _run([sys.executable, str(gate), "--root", str(root)], timeout=120)

    @staticmethod
    def _short(out: str, max_lines: int = 8, needles: tuple[str, ...] = ()) -> str:
        lines = out.splitlines()
        picked: list[str] = []
        for line in lines:
            if any(needle in line for needle in needles):
                picked.append(line.strip())
        if not picked:
            picked = [line.strip() for line in lines[-max_lines:] if line.strip()]
        return "\n".join("      " + line for line in picked[:max_lines])

    @staticmethod
    def _hit_count(out: str, key: str) -> int:
        return out.count(f": [{key}]")

    @staticmethod
    def _detail(out: str, key: str) -> str:
        for line in out.splitlines():
            if f"[{key}]" in line and "扫描" in line and line.rstrip().endswith("）") and "（" in line:
                return line[line.rfind("（") + 1:-1]
        return ""

    # ── 真实仓库 / 副本基线检查 ─────────────────────────────────────────
    def _check_baseline(self, label: str, root: Path, hits_store: dict[str, int]) -> None:
        self.log(f"── {label}基线（未注入变异；期望 G28/G29 均 0 命中）──")
        for key in ("G28", "G29"):
            code, out = self.run_gate(key, root)
            hits = self._hit_count(out, key)
            hits_store[key] = hits
            detail = self._detail(out, key)
            extra = f"{detail}" if detail else "—"
            self.log(f"  {label} {key}：exit={code}（{hits} 命中；{extra}）")
            if code != 0 or hits != 0:
                self.log(self._short(out, needles=(f"[{key}]",)))
                self.failures += 1
        self.log("")

    # ── 单个变异 ────────────────────────────────────────────────────────
    def _run_mutation(self, mutation: Mutation) -> None:
        code = mutation.code
        self.log("")
        self.log(f"── {code} {mutation.title} ──")
        copy_target = self.copy_root / mutation.rel
        if not copy_target.is_file():
            self.log(f"    ✘ 前置缺失：副本里没有 {mutation.rel}（真实工作树里可能还没落地/改名）")
            self.failures += 1
            return
        original = self._backup(copy_target)
        original_sha = _sha(copy_target)
        if mutation.mode == "replace_once":
            if mutation.old not in original:
                self.log(f"    ✘ 锚点缺失：{mutation.rel} 里找不到 {mutation.old!r}")
                self.failures += 1
                return
            mutated = original.replace(mutation.old, mutation.new, 1)
        else:
            mutated = original.rstrip("\r\n") + mutation.new
        if mutated == original:
            self.log(f"    ✘ 变异未生效：{mutation.rel}")
            self.failures += 1
            return
        self.ran.append(code)
        target_gate = mutation.target_gate
        other_gate = "G29" if target_gate == "G28" else "G28"
        ok = True
        try:
            self.log(f"    目标：{mutation.rel}（副本；原 sha {original_sha[:12]}…）")
            self._write(copy_target, mutated)
            self.log(f"    已注入变异（{len(original)}→{len(mutated)} 字节）")
            exit_code, out = self.run_gate(target_gate, self.copy_root)
            if exit_code != 1:
                self.log(f"    ✘ {target_gate} 没红（exit={exit_code}）")
                self.log(self._short(out, needles=mutation.needles))
                ok = False
            else:
                missing = [needle for needle in mutation.needles if needle not in out]
                if missing:
                    self.log(f"    ✘ {target_gate} 红了但缺关键词 {missing}（exit=1）")
                    self.log(self._short(out, needles=mutation.needles))
                    ok = False
                else:
                    self.log(f"    ✔ {target_gate} 红（exit=1；命中 {' / '.join(mutation.needles)}）")
                    self.log(self._short(out, max_lines=6, needles=mutation.needles))
            other_exit, other_out = self.run_gate(other_gate, self.copy_root)
            if other_exit != 0:
                self.log(f"    ✘ 隔离失败：{other_gate} 也红了（exit={other_exit}）")
                self.log(self._short(other_out, needles=(f"[{other_gate}]",)))
                ok = False
            else:
                self.log(f"    （隔离）{other_gate} 绿（exit=0）")
        finally:
            self._write(copy_target, original)
            self.backups.pop(copy_target, None)
        if _sha(copy_target) != original_sha:
            self.log(f"    ✘ 还原后 sha 不一致：{mutation.rel}")
            ok = False
        else:
            self.log(f"    ↺ 已还原 {mutation.rel}（sha {_sha(copy_target)[:12]}… 一致）")
        if ok:
            self.log(f"  ✔ {code} {mutation.title}：预期红成立")
        else:
            self.log(f"  ✘ {code} {mutation.title}：未达预期")
            self.failures += 1

    # ── 主流程 ───────────────────────────────────────────────────────────
    def run(self) -> int:
        def selected(item: Mutation) -> bool:
            return self.only is None or item.code in self.only

        head_sha = _git("rev-parse", "--short", "HEAD") or "（无 git）"
        branch = _git("rev-parse", "--abbrev-ref", "HEAD") or "（无）"
        self.log(f"# G28/G29 变异演练 {_iso_now()}")
        self.log(f"仓库：{ROOT}")
        self.log(f"HEAD={head_sha}  branch={branch}")
        self.log(f"Python：{sys.version.split()[0]}")
        self.log(f"模式：{'仅 ' + ','.join(sorted(self.only)) if self.only else 'G28 M1/M3 + G29 M2/M4'}")
        self.log(f"副本：{self.copy_root}（不碰真实工作树；其他 Agent 可继续写）")
        self.log("说明：变异只发生在副本里；每个变异后按字节还原并校验副本内 sha；日志写回仓库 evidence/。")
        started = time.monotonic()

        for key, path in GATES.items():
            if not path.is_file():
                self.log(f"    ✘ 前置缺失：真实工作树没有 {path.relative_to(ROOT)}")
                self.log("")
                self.log("❌ G28/G29 变异演练未通过：闸还没落地")
                self.flush()
                return 1

        self._check_baseline("真实仓库", ROOT, self.real_hits)
        if not self.prepare_copy():
            self.log("")
            self.log("❌ G28/G29 变异演练未通过：无法建立副本")
            self.flush()
            return 1
        try:
            self._check_baseline("副本", self.copy_root, self.copy_baseline)
            if self.failures == 0:
                for mutation in MUTATIONS:
                    if selected(mutation):
                        self._run_mutation(mutation)
                    else:
                        self.log("")
                        self.log(f"── {mutation.code} 未选，跳过 ──")
            else:
                self.log("基线不干净（真实仓库或副本有命中）：未执行变异注入；先修到 G28/G29 0 命中再跑演练。")
        finally:
            self.restore_all()

        elapsed = round(time.monotonic() - started, 1)
        self.log("")
        if self.failures == 0:
            expected_order = ["M1", "M2", "M3", "M4"]
            if self.only is None and self.ran == expected_order:
                ran = "G28 M1/M3 + G29 M2/M4"
            else:
                ran = ",".join(self.ran) if self.ran else "（无）"
            self.log("说明：G28 M1/M3 只验 G28（Intent 直连 / scheme 单一源），G29 M2/M4 只验 G29"
                     "（builder 纯 / 不混收藏+不写 Data/）；每个变异同时验证另一闸保持绿（职责隔离）。"
                     "真实仓库 0 命中已在上方记录。")
            self.log(f"✅ G28/G29 变异演练通过（{ran} 预期红；真实仓库 G28 "
                     f"{self.real_hits.get('G28', -1)} 命中 / G29 {self.real_hits.get('G29', -1)} 命中；"
                     f"用时 {elapsed}s）")
            code = 0
        else:
            self.log(f"❌ G28/G29 变异演练未通过：{self.failures} 项不符（用时 {elapsed}s）")
            code = 1
        self.flush()
        return code


def main() -> int:
    parser = argparse.ArgumentParser(description="G28/G29 变异演练（本机）")
    parser.add_argument("--log", default=str(DEFAULT_LOG))
    parser.add_argument("--only", default="", help="只跑指定变异（逗号分隔：M1,M2,M3,M4）")
    parser.add_argument("--copy-root", default=str(DEFAULT_COPY_ROOT),
                        help="临时副本目录（必须在 build/ 下）；默认 build/g28-g29-system-drill")
    args = parser.parse_args()
    only = {item.strip().upper() for item in args.only.split(",") if item.strip()} or None
    if only is not None:
        valid = {mutation.code for mutation in MUTATIONS}
        unknown = sorted(only - valid)
        if unknown:
            print(f"未知变异：{', '.join(unknown)}（可选：{', '.join(sorted(valid))}）")
            return 2
    drill = Drill(Path(args.log), only, Path(args.copy_root))
    return drill.run()


if __name__ == "__main__":
    sys.exit(main())
