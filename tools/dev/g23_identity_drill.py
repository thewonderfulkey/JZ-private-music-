#!/usr/bin/env python3
"""G23 变异演练（FR-HOME-009 红证；本机 WSL 执行，不接 CI）。

为什么要有它：G23 的考试证明「文本规则能抓样本」，但裁判还要看「把真实代码改坏，闸/单测真的会红」。
本脚本在真实源码上做 4 个受控变异（+1 个 Feature 队列变异），每个都：
  1. 备份原文件 → 写入变异 → 跑 G23（必须 exit 1 且报出预期规则/消息）→ 可选跑目标单测（必须失败）
     → 还原 → 校验 sha 与原文一致；
  2. 逐条写进 `build/g23-identity-drill.log`（开头/结尾带时间、git sha、环境；结尾 `G23 变异演练通过`）。

变异表：
  M1 `JZCore/Platform.swift`：给 `MusicPlatform` 加 `case bilibili`
     → G23 R1a 红（`MusicPlatform`/`bilibili`）；无单测（编译层若引用会直接炸）。
  M2 `JZDomain/Discover/BiliSeedRules.swift`：B 站行映射 `platform: .local` → `.kuwo`
     → G23 R2a 红（`.local`/`.kuwo`）；`BiliChartParsingTests` 的 `testDisplayedTrackMapping` 红。
  M3 `JZDomain/Playback/PlaybackEngine.swift`：`PlaybackTarget(display: display, seed: seed)` →
     `PlaybackTarget(display: display)`（去掉 seed 注入）
     → G23 R3e 红（`seed:`）；`PlaybackEngineTests.testBiliRowSeedResolvedWithoutRewritingDisplayIdentity` 红。
  M4 `JZDomain/Playback/PlaybackEngine.swift`：把 `display` 换成按 `seed` 重建的 `DisplayedTrack(...)`（展示字段改成解析结果）
     → G23 R2e 红（播放层不得造展示行）；`PlaybackEngineTests.testBiliRowSeedResolvedWithoutRewritingDisplayIdentity` 红。
  M5（可选，若 Feature 发现模型已落地）：在 `JZFeatures/Discover/**` 注入 `var resolvedRows: [DisplayedTrack]`
     → G23 R4 红（`resolvedRows`）；UI 队列用例由设计保证（不在本脚本跑 UI）。

用法（WSL，仓库根目录）：
    python3 tools/dev/g23_identity_drill.py                 # M1–M4 + 单测（M5 可选）
    python3 tools/dev/g23_identity_drill.py --gate-only      # 只跑 G23（无 swift 时；单测红另记）
    python3 tools/dev/g23_identity_drill.py --only M1,M3     # 只跑指定变异
    python3 tools/dev/g23_identity_drill.py --log build/g23-identity-drill.log
退出码 0 = 全部预期红且还原成功；1 = 有一条不符或前置缺失。
注意：脚本会临时改写真实文件（毫秒级），**运行期间不要有别人并发改这几个文件**；
      失败/被 Ctrl-C 时尽量自动还原（finally 里恢复备份）。
"""
from __future__ import annotations

import argparse
import hashlib
import os
import re
import shutil
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BUILD_ROOT = ROOT / "build"
DEFAULT_COPY_ROOT = BUILD_ROOT / "g23-drill"
GATE = ROOT / "tools/gates/g23_bili_identity.py"
PLATFORM = ROOT / "ios-v3/Packages/JZCoreKit/Sources/JZCore/Platform.swift"
BILI_RULES = ROOT / "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Discover/BiliSeedRules.swift"
PLAYBACK_ENGINE = ROOT / "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Playback/PlaybackEngine.swift"
FEATURES_DISCOVER = ROOT / "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Discover"
SWIFT_FALLBACK = "/home/zhou/swift/usr/bin/swift"
SWIFT_PATH_PREFIX = "/home/zhou/swift/usr/bin"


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


def _swift() -> str | None:
    found = shutil.which("swift")
    if found:
        return found
    candidate = Path(SWIFT_FALLBACK)
    return str(candidate) if candidate.is_file() else None


def _run(cmd: list[str], timeout: float, env: dict | None = None,
         cwd: Path | None = None) -> tuple[int, str]:
    try:
        proc = subprocess.run(cmd, cwd=str(cwd or ROOT), capture_output=True, text=True,
                              encoding="utf-8", errors="replace", timeout=timeout, env=env)
        return proc.returncode, (proc.stdout or "") + (proc.stderr or "")
    except subprocess.TimeoutExpired as exc:
        out = (exc.stdout or "") + (exc.stderr or "")
        if isinstance(out, bytes):
            out = out.decode("utf-8", errors="replace")
        return -9, out + f"\n[超时 {timeout}s]"
    except OSError as exc:
        return -1, f"[执行失败] {exc}"


class Drill:
    def __init__(self, log_path: Path, gate_only: bool, only: set[str] | None,
                 unit_filter: str | None, copy_root: Path | None = None) -> None:
        self.log_path = log_path
        self.gate_only = gate_only
        self.only = only
        self.unit_filter = unit_filter
        self.copy_root = (copy_root or DEFAULT_COPY_ROOT).resolve()
        self.lines: list[str] = []
        self.failures = 0
        self.ran: list[str] = []
        self.swift = _swift()
        self.backups: dict[Path, str] = {}
        self.gate = self.copy_root / "tools/gates/g23_bili_identity.py"

    def _copy_path(self, real_path: Path) -> Path:
        """把真实工作树路径映射到副本里的同一相对路径（副本内路径原样返回）。"""
        resolved = real_path.resolve()
        if resolved == self.copy_root or self.copy_root in resolved.parents:
            return resolved
        try:
            rel = resolved.relative_to(ROOT.resolve())
        except ValueError:
            rel = Path(real_path.name)
        return self.copy_root / rel

    def prepare_copy(self) -> bool:
        """把「进行中的工作树」复制到 build/g23-drill（不碰真实文件；其他 Agent 可继续写）。

        需要：全部 Packages 的 Sources/Tests/Package.swift（不含 .build）、ios-v3/App、tools/gates。
        副本内跑 G23 与 `swift test --filter …`（WSL 上首次会全量编译 JZCoreKit 测试，约 1–3 分钟）。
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
            (self.copy_root / "ios-v3").mkdir(parents=True, exist_ok=True)
            ignore = shutil.ignore_patterns(".build", ".swiftpm", "DerivedData", "*.xcresult")
            packages_src = ROOT / "ios-v3/Packages"
            for package in sorted(packages_src.iterdir()):
                if not package.is_dir():
                    continue
                shutil.copytree(package, self.copy_root / "ios-v3/Packages" / package.name,
                                ignore=ignore)
            shutil.copytree(ROOT / "ios-v3/App", self.copy_root / "ios-v3/App", ignore=ignore)
            shutil.copytree(ROOT / "tools/gates", self.copy_root / "tools/gates", ignore=ignore)
        except OSError as exc:
            self.log(f"    ✘ 建副本失败：{exc}")
            return False
        return True

    def log(self, text: str = "") -> None:
        self.lines.append(text)
        print(text, flush=True)

    def flush(self) -> None:
        self.log_path.parent.mkdir(parents=True, exist_ok=True)
        self.log_path.write_text("\n".join(self.lines) + "\n", encoding="utf-8")

    # ── 文件变异/还原 ────────────────────────────────────────────────────
    def _backup(self, path: Path) -> str:
        text = path.read_text(encoding="utf-8")
        if path not in self.backups:
            self.backups[path] = text
        return text

    def _write(self, path: Path, text: str) -> None:
        path.write_text(text, encoding="utf-8")

    def restore_all(self) -> None:
        for path, original in list(self.backups.items()):
            try:
                if path.read_bytes() != original.encode("utf-8"):
                    path.write_text(original, encoding="utf-8")
                    self.log(f"    ↺ 已还原 {path.relative_to(ROOT)}")
            except OSError as exc:  # noqa: BLE001 - 收尾还原失败必须写进日志
                self.log(f"    ✘ 还原失败 {path.relative_to(ROOT)}：{exc}")
        self.backups.clear()

    # ── 运行闸 / 单测（在副本里） ────────────────────────────────────────
    def run_gate(self) -> tuple[int, str]:
        return _run([sys.executable, str(self.gate), "--root", str(self.copy_root)], timeout=60)

    def run_swift(self, filter_name: str, timeout: float = 900) -> tuple[int, str]:
        assert self.swift is not None
        env = dict(os.environ)
        env["PATH"] = SWIFT_PATH_PREFIX + os.pathsep + env.get("PATH", "")
        return _run(
            [self.swift, "test", "--package-path", "ios-v3/Packages/JZCoreKit",
             "--filter", filter_name],
            timeout=timeout, env=env, cwd=self.copy_root,
        )

    @staticmethod
    def _short(out: str, max_lines: int = 12, needles: tuple[str, ...] = ()) -> str:
        lines = out.splitlines()
        picked: list[str] = []
        for line in lines:
            if any(needle in line for needle in needles):
                picked.append(line.strip())
        if not picked:
            picked = [line.strip() for line in lines[-max_lines:] if line.strip()]
        return "\n".join("      " + line for line in picked[:max_lines])

    def _gate_expected(self, name: str, needles: tuple[str, ...]) -> bool:
        code, out = self.run_gate()
        suffix = f"（exit={code}）"
        if code != 1:
            self.log(f"    ✘ G23 没红{suffix}")
            self.log(self._short(out, needles=needles))
            return False
        missing = [needle for needle in needles if needle not in out]
        if missing:
            self.log(f"    ✘ G23 红了但缺关键词 {missing}{suffix}")
            self.log(self._short(out, needles=needles))
            return False
        self.log(f"    ✔ G23 红（exit=1；命中 {' / '.join(needles)}）")
        self.log(self._short(out, max_lines=6, needles=needles))
        return True

    def _unit_expected_red(self, name: str, filter_name: str, test_name: str) -> bool:
        if self.gate_only:
            self.log(f"    ◌ 单测红（--gate-only 跳过）：{filter_name}.{test_name}")
            return True
        if self.swift is None:
            self.log("    ✘ 找不到 swift —— 单测红无法执行；请在 WSL 跑（/home/zhou/swift/usr/bin/swift）")
            return False
        self.log(f"    · 跑单测红：swift test --filter {filter_name}（期望 {test_name} 失败）")
        code, out = self.run_swift(filter_name)
        if code == 0:
            self.log("    ✘ 单测没红（变异后仍全过 —— 行为层没有钉住这个风险）")
            self.log(self._short(out, needles=(test_name, "Executed")))
            return False
        # XCTest 失败行通常含 test 名 + failed；编译错误也可能让测试不跑：要区分。
        if test_name not in out:
            self.log(f"    ✘ 单测退出非 0，但输出里没有 {test_name}（可能编译失败/别的测试先炸）")
            self.log(self._short(out, max_lines=14, needles=("error:", "failed", "Executed")))
            return False
        failed_marker = re.search(rf"{re.escape(test_name)}.*(?:failed|FAILED)", out) or \
            re.search(rf"(?:failed|FAILED).*{re.escape(test_name)}", out)
        if not failed_marker:
            self.log(f"    ✘ 单测非 0，但没有看到 {test_name} 的 failed 行")
            self.log(self._short(out, max_lines=14, needles=(test_name, "error:", "Executed")))
            return False
        self.log(f"    ✔ 单测红（exit={code}；{test_name} 失败）")
        self.log(self._short(out, needles=(test_name, "Executed")))
        return True

    # ── 单个变异 ─────────────────────────────────────────────────────────
    def _run_mutation(self, code: str, title: str, target: Path, mutate,
                      gate_needles: tuple[str, ...],
                      unit: tuple[str, str] | None = None) -> None:
        self.log("")
        self.log(f"── {code} {title} ──")
        target = self._copy_path(target)
        if not target.is_file():
            self.log(f"    ✘ 前置缺失：副本里没有 {target.relative_to(self.copy_root)}（真实工作树里可能还没落地）")
            self.failures += 1
            return
        original_sha = _sha(target)
        original = self._backup(target)
        mutated = mutate(original)
        if mutated is None or mutated == original:
            self.log("    ✘ 变异未生效（找不到预期写法）—— 目标文件内容可能已变，请更新 drill 变异点")
            self.failures += 1
            return
        self.log(f"    目标：{target.relative_to(self.copy_root)}（副本；原 sha {original_sha[:12]}…）")
        self.ran.append(code)
        try:
            self._write(target, mutated)
            self.log(f"    已注入变异（{len(original)}→{len(mutated)} 字节）")
            ok = self._gate_expected(code, gate_needles)
            if unit is not None:
                ok = self._unit_expected_red(code, unit[0], unit[1]) and ok
        finally:
            self._write(target, original)
            del self.backups[target]
        if _sha(target) != original_sha:
            self.log("    ✘ 还原后 sha 不一致！")
            ok = False
        else:
            self.log(f"    ↺ 已还原（sha {_sha(target)[:12]}… 一致）")
        if ok:
            self.log(f"  ✔ {code} {title}：预期红成立")
        else:
            self.log(f"  ✘ {code} {title}：未达预期")
            self.failures += 1

    # ── 变异定义 ─────────────────────────────────────────────────────────
    def m1(self) -> None:
        def mutate(text: str) -> str | None:
            match = re.search(r"(\n[ \t]*case local(?:[ \t]*=[ \t]*\"local\")?[ \t]*\n)", text)
            if not match:
                return None
            return text[:match.end()] + "    case bilibili\n" + text[match.end():]
        self._run_mutation(
            "M1", "给 MusicPlatform 加 case bilibili", PLATFORM, mutate,
            gate_needles=("MusicPlatform", "bilibili"),
        )

    def m2(self) -> None:
        def mutate(text: str) -> str | None:
            if "platform: .local" not in text:
                return None
            return text.replace("platform: .local", "platform: .kuwo", 1)
        self._run_mutation(
            "M2", "B 站行映射 platform: .local → .kuwo", BILI_RULES, mutate,
            gate_needles=(".local", ".kuwo", "B 站榜行"),
            unit=("BiliPeriodRulesTests", "testRowMappingFromHotFirstRow"),
        )

    def m3(self) -> None:
        pattern = re.compile(r"PlaybackTarget\(\s*display:\s*display\s*,\s*seed:\s*seed\s*\)")

        def mutate(text: str) -> str | None:
            if not pattern.search(text):
                return None
            return pattern.sub("PlaybackTarget(display: display)", text, count=1)
        self._run_mutation(
            "M3", "PlaybackEngine 去掉 seed 注入（PlaybackTarget(display: display)）",
            PLAYBACK_ENGINE, mutate,
            gate_needles=("seed:", "TrackSeedProviding"),
            unit=("PlaybackEngineTests", "testBiliRowSeedResolvedWithoutRewritingDisplayIdentity"),
        )

    def m4(self) -> None:
        pattern = re.compile(r"PlaybackTarget\(\s*display:\s*display\s*,\s*seed:\s*seed\s*\)")
        rebuilt = (
            "PlaybackTarget(display: DisplayedTrack(id: seed.trackID, title: seed.title, "
            "artists: seed.artists, album: seed.album, duration: seed.duration, "
            "coverURL: seed.coverURL, platform: seed.platform), seed: seed)"
        )

        def mutate(text: str) -> str | None:
            if not pattern.search(text):
                return None
            return pattern.sub(lambda _m: rebuilt, text, count=1)
        self._run_mutation(
            "M4", "PlaybackEngine 用 seed 重建展示行（展示字段改成解析结果）",
            PLAYBACK_ENGINE, mutate,
            gate_needles=("DisplayedTrack", "播放"),
            unit=("PlaybackEngineTests", "testBiliRowSeedResolvedWithoutRewritingDisplayIdentity"),
        )

    def m5(self) -> None:
        """可选：在 Feature 发现模型注入 resolvedRows（若 UI 模型已落地）。"""
        features_discover = self._copy_path(FEATURES_DISCOVER)
        if not features_discover.is_dir():
            self.log("")
            self.log("── M5（可选）Feature resolvedRows 队列变异 ──")
            self.log("    ◌ 跳过：副本里没有 JZFeatures/Discover")
            return
        candidates = sorted(
            path for path in features_discover.rglob("*.swift")
            if any(part in path.name for part in ("Bili", "Chart", "Model", "Square", "Playlist"))
            and "display" in path.read_text(encoding="utf-8", errors="replace").lower()
            and "play(from:" in path.read_text(encoding="utf-8", errors="replace")
        )
        if not candidates:
            self.log("")
            self.log("── M5（可选）Feature resolvedRows 队列变异 ──")
            self.log("    ◌ 跳过：UI 发现模型还没落地（或没有 play(from:) 的文件）；不记失败")
            return
        target = candidates[0]

        def mutate(text: str) -> str | None:
            match = re.search(r"(\n(?:@MainActor\n)?(?:final )?(?:class|struct|actor) [A-Za-z_][A-Za-z0-9_]*[^\n]*\{\n)", text)
            if not match:
                return None
            inject = "    var resolvedRows: [DisplayedTrack] = []\n"
            return text[:match.end()] + inject + text[match.end():]
        self._run_mutation(
            "M5", "Feature 发现层注入 resolvedRows（按解析结果筛队列的写法）", target, mutate,
            gate_needles=("resolvedRows", "Feature 发现层"),
        )

    # ── 主流程 ───────────────────────────────────────────────────────────
    def run(self) -> int:
        self.log(f"# G23 变异演练 {_iso_now()}")
        self.log(f"仓库：{ROOT}")
        self.log(f"HEAD：{_git('rev-parse', '--short', 'HEAD')}  branch={_git('rev-parse', '--abbrev-ref', 'HEAD')}")
        self.log(f"Python：{sys.version.split()[0]}  swift：{self.swift or '（未找到；单测红不可执行）'}")
        self.log(f"模式：{'gate-only（单测红跳过）' if self.gate_only else 'G23 + 目标单测'}"
                 f"{'；只跑 ' + ','.join(sorted(self.only)) if self.only else ''}")
        self.log(f"副本：{self.copy_root}（不碰真实工作树；其他 Agent 可继续写）")
        self.log("说明：变异只发生在副本里；每个变异后还原并校验副本内 sha；日志写回 build/。")
        started = time.monotonic()
        if not self.prepare_copy():
            self.log("")
            self.log("❌ G23 变异演练未通过：无法建立副本")
            self.flush()
            return 1
        try:
            order = [("M1", self.m1), ("M2", self.m2), ("M3", self.m3), ("M4", self.m4), ("M5", self.m5)]
            for code, fn in order:
                if self.only is not None and code not in self.only:
                    continue
                fn()
        finally:
            self.restore_all()
        elapsed = round(time.monotonic() - started, 1)
        self.log("")
        if self.failures == 0:
            ran = ",".join(self.ran) if self.ran else "（无）"
            self.log(f"✅ G23 变异演练通过（{ran} 预期红；用时 {elapsed}s）")
            self.log("说明：M1 无单测（编译层）；M2/M3/M4 的 G23 红 + 目标单测红均已验证；"
                     "M5 只验 G23（UI 红由 DiscoverUITests 设计保证，不在本演练执行）。")
            code = 0
        else:
            self.log(f"❌ G23 变异演练未通过：{self.failures} 项不符（用时 {elapsed}s）")
            code = 1
        self.flush()
        return code


def main() -> int:
    parser = argparse.ArgumentParser(description="G23 变异演练（本机 WSL）")
    parser.add_argument("--log", default=str(ROOT / "build" / "g23-identity-drill.log"))
    parser.add_argument("--gate-only", action="store_true", help="只跑 G23（跳过 swift 单测红）")
    parser.add_argument("--only", default="", help="只跑指定变异（逗号分隔：M1,M2,M3,M4,M5）")
    parser.add_argument("--unit-filter", default=None, help="（保留）覆盖单测 filter")
    parser.add_argument("--copy-root", default=str(DEFAULT_COPY_ROOT),
                        help="临时副本目录（必须在 build/ 下）；默认 build/g23-drill")
    args = parser.parse_args()
    only = {item.strip().upper() for item in args.only.split(",") if item.strip()} or None
    drill = Drill(Path(args.log), args.gate_only, only, args.unit_filter, Path(args.copy_root))
    return drill.run()


if __name__ == "__main__":
    sys.exit(main())
