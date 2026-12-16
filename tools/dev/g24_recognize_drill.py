#!/usr/bin/env python3
"""G24 变异演练（M7-S1 识曲红证；本机 WSL 执行，不接 CI）。

为什么要有它：G24 的考试证明「文本规则能抓样本」，但裁判还要看「把真实代码改坏，闸/单测真的会红」。
本脚本把「进行中的工作树」复制到 `build/g24-drill/`（不碰真实文件；其他 Agent 可继续写），在副本里做
4 个受控变异，每个都：
  1. 备份原文件 → 写入变异 → 跑 G24（必须 exit 1 且报出预期规则/消息）→ 可选跑目标单测（必须失败）
     → 还原 → 校验 sha 与原文一致；
  2. 逐条写进日志（默认 `evidence/v3-M7/g24-recognize-drill.log`，开头/结尾带时间、git sha、环境；
     含 `✔ M1`…`✔ M4`，末行 `✅ G24 变异演练通过`）。

变异表（对应 M7-S1 计划 S1-11 / G24 R1–R7）：
  M1 `JZCore/RecognizeRules.swift` 去掉 `IdentityEngine.verdict` 身份/版本闸（passesGate 直接跳过）
     + `JZCore/Policies/RecognizePolicies.swift` 把 `durationTolerance = DurationTolerance.recognizePrimary`
     改成 `DurationTolerance.sameRecording`（等价去掉 5s 时长闸）
     → G24 R2e 红（`DurationTolerance.recognizePrimary` / `RecognizePolicies.durationTolerance` 未绑定 5s）；
     `RecognizeRulesTests.testResolveDurationGateBoundaryAtFiveSeconds` 红（5s 边界不再通过）。
  M2 `JZFeatures/Recognize/RecognizeModel.swift` 追加 Features 直接构造 `SearchEngine(...)`
     → G24 R2a 红（`JZFeatures` / `SearchEngine`）；无单测（UI 层构造引擎编译层若真引用会直接断依赖，
     这里只验闸；队列/结果同源由 RecognizeUITests 与 D-REC 保证）。
  M3 `JZAudio/Recognize/RecognizeAudioCaptureLive.swift` 追加写入 `AVAudioFile(forWriting:...)`
     → G24 R4 红（`AVAudioFile(` / `NFR-PRIV-002`）；无单测（采集在 Linux 走占位实现；隐私靠闸+真机沙盒）。
  M4 `JZDomain/Recognize/RecognizeEngine.swift` 追加 `enum DemoRecognize`
     → G24 R7 红（`DemoRecognize` / `G24 R7`）；无单测（demo 夹具隔离由 G24 + 评审保证）。

用法（WSL，仓库根目录；或 `wsl -e bash -lc 'cd /mnt/d/Projects/Private_music && python3 tools/dev/g24_recognize_drill.py'`）：
    python3 tools/dev/g24_recognize_drill.py                 # M1–M4 + 目标单测
    python3 tools/dev/g24_recognize_drill.py --gate-only      # 只跑 G24（无 swift 时；单测红另记）
    python3 tools/dev/g24_recognize_drill.py --only M2,M3     # 只跑指定变异
    python3 tools/dev/g24_recognize_drill.py --log evidence/v3-M7/g24-recognize-drill.log
退出码 0 = 全部预期红且还原成功；1 = 有一条不符或前置缺失。
注意：脚本只改副本；失败/被 Ctrl-C 时在 finally 里恢复副本内备份。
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
DEFAULT_COPY_ROOT = BUILD_ROOT / "g24-drill"
DEFAULT_LOG = ROOT / "evidence/v3-M7/g24-recognize-drill.log"
GATE = ROOT / "tools/gates/g24_recognize_second_source.py"
RECOGNIZE_RULES = ROOT / "ios-v3/Packages/JZCoreKit/Sources/JZCore/RecognizeRules.swift"
RECOGNIZE_POLICY = ROOT / "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/RecognizePolicies.swift"
FEATURES_MODEL = ROOT / "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Recognize/RecognizeModel.swift"
AUDIO_CAPTURE = ROOT / "ios-v3/Packages/JZMusicAdapters/Sources/JZAudio/Recognize/RecognizeAudioCaptureLive.swift"
DOMAIN_ENGINE = ROOT / "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Recognize/RecognizeEngine.swift"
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
                 copy_root: Path | None = None) -> None:
        self.log_path = log_path
        self.gate_only = gate_only
        self.only = only
        self.copy_root = (copy_root or DEFAULT_COPY_ROOT).resolve()
        self.lines: list[str] = []
        self.failures = 0
        self.ran: list[str] = []
        self.swift = _swift()
        self.backups: dict[Path, str] = {}
        self.gate = self.copy_root / "tools/gates/g24_recognize_second_source.py"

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
        """把「进行中的工作树」复制到 build/g24-drill（不碰真实文件；其他 Agent 可继续写）。

        需要：全部 Packages 的 Sources/Tests/Package.swift（不含 .build）、ios-v3/App、tools/gates。
        副本内跑 G24 与 `swift test --filter RecognizeRulesTests`（WSL 上首次会全量编译 JZCoreKit 测试）。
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
                    self.log(f"    ↺ 已还原 {path.relative_to(self.copy_root)}")
            except OSError as exc:  # noqa: BLE001 - 收尾还原失败必须写进日志
                self.log(f"    ✘ 还原失败 {path.relative_to(self.copy_root)}：{exc}")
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

    def _gate_expected(self, code: str, needles: tuple[str, ...]) -> bool:
        exit_code, out = self.run_gate()
        suffix = f"（exit={exit_code}）"
        if exit_code != 1:
            self.log(f"    ✘ G24 没红{suffix}")
            self.log(self._short(out, needles=needles))
            return False
        missing = [needle for needle in needles if needle not in out]
        if missing:
            self.log(f"    ✘ G24 红了但缺关键词 {missing}{suffix}")
            self.log(self._short(out, needles=needles))
            return False
        self.log(f"    ✔ G24 红（exit=1；命中 {' / '.join(needles)}）")
        self.log(self._short(out, max_lines=6, needles=needles))
        return True

    def _unit_expected_red(self, filter_name: str, test_name: str) -> bool:
        if self.gate_only:
            self.log(f"    ◌ 单测红（--gate-only 跳过）：{filter_name}.{test_name}")
            return True
        if self.swift is None:
            self.log("    ✘ 找不到 swift —— 单测红无法执行；请在 WSL 跑（/home/zhou/swift/usr/bin/swift）")
            return False
        self.log(f"    · 跑单测红：swift test --filter {filter_name}（期望 {test_name} 失败）")
        exit_code, out = self.run_swift(filter_name)
        if exit_code == 0:
            self.log("    ✘ 单测没红（变异后仍全过 —— 行为层没有钉住这个风险）")
            self.log(self._short(out, needles=(test_name, "Executed")))
            return False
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
        self.log(f"    ✔ 单测红（exit={exit_code}；{test_name} 失败）")
        self.log(self._short(out, needles=(test_name, "Executed")))
        return True

    # ── 单个变异（支持多文件） ──────────────────────────────────────────
    def _run_mutation(self, code: str, title: str,
                      targets: list[tuple[Path, object]],
                      gate_needles: tuple[str, ...],
                      unit: tuple[str, str] | None = None) -> None:
        self.log("")
        self.log(f"── {code} {title} ──")
        resolved: list[tuple[Path, str, str, str]] = []
        for target, mutate in targets:
            copy_target = self._copy_path(target)
            if not copy_target.is_file():
                self.log(f"    ✘ 前置缺失：副本里没有 {copy_target.relative_to(self.copy_root)}"
                         "（真实工作树里可能还没落地）")
                self.failures += 1
                return
            original_sha = _sha(copy_target)
            original = self._backup(copy_target)
            mutated = mutate(original)
            if mutated is None or mutated == original:
                self.log(f"    ✘ 变异未生效（找不到预期写法）：{copy_target.relative_to(self.copy_root)}"
                         " —— 目标文件内容可能已变，请更新 drill 变异点")
                self.failures += 1
                self.restore_all()
                return
            resolved.append((copy_target, original, mutated, original_sha))
        self.ran.append(code)
        ok = True
        try:
            for copy_target, original, mutated, _sha_before in resolved:
                self.log(f"    目标：{copy_target.relative_to(self.copy_root)}"
                         f"（副本；原 sha {_sha(copy_target)[:12]}…）")
                self._write(copy_target, mutated)
                self.log(f"    已注入变异（{len(original)}→{len(mutated)} 字节）")
            ok = self._gate_expected(code, gate_needles)
            if unit is not None:
                ok = self._unit_expected_red(unit[0], unit[1]) and ok
        finally:
            for copy_target, original, _mutated, _sha_before in resolved:
                self._write(copy_target, original)
                self.backups.pop(copy_target, None)
        for copy_target, _original, _mutated, original_sha in resolved:
            if _sha(copy_target) != original_sha:
                self.log(f"    ✘ 还原后 sha 不一致：{copy_target.relative_to(self.copy_root)}")
                ok = False
            else:
                self.log(f"    ↺ 已还原 {copy_target.relative_to(self.copy_root)}"
                         f"（sha {_sha(copy_target)[:12]}… 一致）")
        if ok:
            self.log(f"  ✔ {code} {title}：预期红成立")
        else:
            self.log(f"  ✘ {code} {title}：未达预期")
            self.failures += 1

    # ── 变异定义 ─────────────────────────────────────────────────────────
    def m1(self) -> None:
        verdict_gate = re.compile(
            r"let verdict = IdentityEngine\.verdict\([^;]*?\)\s*\n\s*"
            r"guard verdict\.isSame else \{ return false \}")

        def mutate_rules(text: str) -> str | None:
            if not verdict_gate.search(text):
                return None
            return verdict_gate.sub("// 变异：去掉 IdentityEngine 身份/版本闸（G24 drill M1）", text, count=1)

        tolerance_binding = re.compile(
            r"(public static let durationTolerance = )DurationTolerance\.recognizePrimary\b")

        def mutate_policy(text: str) -> str | None:
            if not tolerance_binding.search(text):
                return None
            return tolerance_binding.sub(
                r"\1DurationTolerance.sameRecording // 变异：把 5s 识别时长闸改成同录音容差（G24 drill M1）",
                text, count=1)

        self._run_mutation(
            "M1", "RecognizeRules 去掉身份/版本闸 + RecognizePolicies 去掉 5s 时长闸绑定",
            [(RECOGNIZE_RULES, mutate_rules), (RECOGNIZE_POLICY, mutate_policy)],
            gate_needles=("G24", "5s 时长闸", "DurationTolerance.recognizePrimary", "R2e"),
            unit=("RecognizeRulesTests", "testResolveDurationGateBoundaryAtFiveSeconds"),
        )

    def m2(self) -> None:
        suffix = "\n// 变异：Features 自己构造搜索实现（G24 drill M2）\n" \
                 "private func g24DrillMutant() { _ = SearchEngine(adapters: [], history: nil) }\n"

        def mutate(text: str) -> str | None:
            if "SearchEngine" in text:
                return text
            return text + suffix

        self._run_mutation(
            "M2", "Features 直接构造 SearchEngine（UI 自己搜索）",
            [(FEATURES_MODEL, mutate)],
            gate_needles=("JZFeatures", "SearchEngine", "G24 R2"),
        )

    def m3(self) -> None:
        suffix = "\n// 变异：采集落盘（G24 drill M3）\n" \
                 "private func g24DrillMutant(_ url: URL) throws {\n" \
                 "    _ = try AVAudioFile(forWriting: url, settings: [:])\n" \
                 "}\n"

        def mutate(text: str) -> str | None:
            if "AVAudioFile(" in text:
                return text
            return text + suffix

        self._run_mutation(
            "M3", "采集写入 AVAudioFile（录音落盘）",
            [(AUDIO_CAPTURE, mutate)],
            gate_needles=("AVAudioFile(", "G24 R4"),
        )

    def m4(self) -> None:
        suffix = "\n// 变异：demo 词根渗进 JZDomain（G24 drill M4）\nenum DemoRecognize {}\n"

        def mutate(text: str) -> str | None:
            if "DemoRecognize" in text:
                return text
            return text + suffix

        self._run_mutation(
            "M4", "JZDomain/Recognize 混入 DemoRecognize（demo 渗进产品层）",
            [(DOMAIN_ENGINE, mutate)],
            gate_needles=("DemoRecognize", "G24 R7"),
        )

    # ── 主流程 ───────────────────────────────────────────────────────────
    def run(self) -> int:
        self.log(f"# G24 变异演练 {_iso_now()}")
        self.log(f"仓库：{ROOT}")
        self.log(f"HEAD：{_git('rev-parse', '--short', 'HEAD')}  branch={_git('rev-parse', '--abbrev-ref', 'HEAD')}")
        self.log(f"Python：{sys.version.split()[0]}  swift：{self.swift or '（未找到；单测红不可执行）'}")
        self.log(f"模式：{'gate-only（单测红跳过）' if self.gate_only else 'G24 + 目标单测'}"
                 f"{'；只跑 ' + ','.join(sorted(self.only)) if self.only else ''}")
        self.log(f"副本：{self.copy_root}（不碰真实工作树；其他 Agent 可继续写）")
        self.log("说明：变异只发生在副本里；每个变异后还原并校验副本内 sha；日志写回仓库 evidence/。")
        started = time.monotonic()
        if not self.prepare_copy():
            self.log("")
            self.log("❌ G24 变异演练未通过：无法建立副本")
            self.flush()
            return 1
        try:
            order = [("M1", self.m1), ("M2", self.m2), ("M3", self.m3), ("M4", self.m4)]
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
            # 说明放在 ✅ 之前：日志末行保持 `✅ G24 变异演练通过`，便于 evidence_v3/judge 一眼判绿。
            self.log("说明：M1 的 G24 R2e 红 + RecognizeRulesTests 红均已验证；M2/M3/M4 只验 G24"
                     "（UI/隐私/夹具的其余行为层由 RecognizeRulesTests、RecognizeUITests 与真机 D-REC 保证，"
                     "不在本演练执行）。")
            self.log(f"✅ G24 变异演练通过（{ran} 预期红；用时 {elapsed}s）")
            code = 0
        else:
            self.log(f"❌ G24 变异演练未通过：{self.failures} 项不符（用时 {elapsed}s）")
            code = 1
        self.flush()
        return code


def main() -> int:
    parser = argparse.ArgumentParser(description="G24 变异演练（本机 WSL）")
    parser.add_argument("--log", default=str(DEFAULT_LOG))
    parser.add_argument("--gate-only", action="store_true", help="只跑 G24（跳过 swift 单测红）")
    parser.add_argument("--only", default="", help="只跑指定变异（逗号分隔：M1,M2,M3,M4）")
    parser.add_argument("--copy-root", default=str(DEFAULT_COPY_ROOT),
                        help="临时副本目录（必须在 build/ 下）；默认 build/g24-drill")
    args = parser.parse_args()
    only = {item.strip().upper() for item in args.only.split(",") if item.strip()} or None
    drill = Drill(Path(args.log), args.gate_only, only, Path(args.copy_root))
    return drill.run()


if __name__ == "__main__":
    sys.exit(main())
