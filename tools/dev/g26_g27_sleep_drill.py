#!/usr/bin/env python3
"""G26/G27 变异演练（M7-S3 助眠红证；本机执行，不接 CI）。

为什么要有它：G26/G27 的考试证明「文本规则能抓样本」，但裁判还要看「把真实代码改坏，闸真的会红」。
本脚本把「进行中的工作树」复制到 `build/g26-g27-sleep-drill/`（不碰真实文件；其他 Agent 可继续写），
在副本里对 G26 与 G27 各做 4 个受控变异，每个都：
  1. 备份原文件 → 写入变异 → 跑目标闸（必须 exit 1 且报出预期规则/消息/文件行）；
  2. 跑另一个闸（必须 exit 0，证明两闸职责隔离、互不误伤）；
  3. 还原 → 校验 sha 与原文一致；
  4. 逐条写进日志（默认 `evidence/v3-M7/g26-g27-sleep-drill.log`，开头/结尾带时间、git sha、环境；
     含 `## G26` / `## G27`、`✔ M1`…`✔ M4`、末行 `✅ G26/G27 变异演练通过`）。

变异表（对应 M7-S3 计划 §9.4 / G26 R1–R9、G27 R1–R4）：
  G26 M1  `JZFeatures/Sleep/SleepModel.swift` 追加 `SleepSound(` + `SleepCatalog.all`（Features 自己列目录）
          → G26 R1 红；G27 保持绿。
  G26 M2  同上文件追加 `moodist.mvze.net`（Features 写源域名）→ G26 R2 红；G27 绿。
  G26 M3  `JZDomain/Sleep/SleepEngine.swift` 追加 `Timer` + `FileManager`（Domain 里计时/文件）
          → G26 R3（+ FileManager 同时 R6）红；G27 绿。
  G26 M4  `JZDomain/Sleep/SleepModels.swift` 追加 `enum DemoSleepProbe` + `"JZ_SLEEP_OFFLINE"`
          → G26 R9 红；G27 绿。
  G27 M1  `JZDomain/Sleep/SleepEngine.swift` 追加第二套 `AudioOwnerArbitrating` conformance
          → G27 R1 红；G26 绿。
  G27 M2  `JZAudio/Sleep/SleepMixerLive.swift` 追加 `AVAudioSession` + `setCategory` + `setActive`
          → G27 R2 红；G26 绿。
  G27 M3  `JZFeatures/Sleep/SleepModel.swift` 追加 `NowPlayingCenter(` 构造（Feature 造锁屏）
          → G27 R3 红；G26 绿。
  G27 M4  `JZDomain/Sleep/SleepEngine.swift` 追加 `isSleeping` 标志（跨模块反模式）
          → G27 R3 红；G26 绿。

用法（仓库根目录）：
    python tools/dev/g26_g27_sleep_drill.py                 # G26 M1–M4 + G27 M1–M4 + 真实仓库 0 命中
    python tools/dev/g26_g27_sleep_drill.py --only G26M1,G27M4
    python tools/dev/g26_g27_sleep_drill.py --log evidence/v3-M7/g26-g27-sleep-drill.log
退出码 0 = 真实仓库 0 命中、全部预期红且还原成功；1 = 有一条不符或前置缺失。
注意：脚本只改副本；失败/被 Ctrl-C 时在 finally 里恢复副本内备份。
"""
from __future__ import annotations

import argparse
import hashlib
import shutil
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BUILD_ROOT = ROOT / "build"
DEFAULT_COPY_ROOT = BUILD_ROOT / "g26-g27-sleep-drill"
DEFAULT_LOG = ROOT / "evidence/v3-M7/g26-g27-sleep-drill.log"

GATES = {
    "G26": ROOT / "tools/gates/g26_sleep_second_source.py",
    "G27": ROOT / "tools/gates/g27_audio_owner.py",
}

# 变异点（相对仓库根；真实文件内容变化时只需更新对应 append 文本/needles）。
TARGETS = {
    "feature_model": "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Sleep/SleepModel.swift",
    "domain_engine": "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Sleep/SleepEngine.swift",
    "domain_models": "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Sleep/SleepModels.swift",
    "audio_mixer": "ios-v3/Packages/JZMusicAdapters/Sources/JZAudio/Sleep/SleepMixerLive.swift",
}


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


def _run(cmd: list[str], timeout: float = 120) -> tuple[int, str]:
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
        """把「进行中的工作树」复制到 build/g26-g27-sleep-drill（不碰真实文件；其他 Agent 可继续写）。

        只需要闸扫描范围：ios-v3/Packages（不含 .build/.swiftpm/DerivedData）、ios-v3/App、tools/gates。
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
                                            "__pycache__")
            shutil.copytree(ROOT / "ios-v3/Packages", self.copy_root / "ios-v3/Packages", ignore=ignore)
            shutil.copytree(ROOT / "ios-v3/App", self.copy_root / "ios-v3/App", ignore=ignore)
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
        return _run([sys.executable, str(gate), "--root", str(root)], timeout=90)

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

    # ── 真实仓库 / 副本基线检查 ─────────────────────────────────────────
    def check_real_repo(self) -> None:
        self.log("── 真实仓库基线（不注入变异；期望 G26/G27 均 0 命中）──")
        for key in ("G26", "G27"):
            code, out = self.run_gate(key, ROOT)
            hits = self._hit_count(out, key)
            self.real_hits[key] = hits
            detail = next((line.strip() for line in out.splitlines() if "扫描" in line), "")
            extra = f"；{detail}" if detail else ""
            self.log(f"  真实仓库 {key}：exit={code}（{hits} 命中{extra}）")
            if code != 0 or hits != 0:
                self.log(self._short(out, needles=(f"[{key}]",)))
                self.failures += 1
        self.log("")

    def check_copy_baseline(self) -> None:
        self.log("── 副本基线（未注入；期望 G26/G27 均 0 命中）──")
        for key in ("G26", "G27"):
            code, out = self.run_gate(key, self.copy_root)
            hits = self._hit_count(out, key)
            self.copy_baseline[key] = hits
            detail = next((line.strip() for line in out.splitlines() if "扫描" in line), "")
            extra = f"；{detail}" if detail else ""
            self.log(f"  副本 {key}：exit={code}（{hits} 命中{extra}）")
            if code != 0 or hits != 0:
                self.log(self._short(out, needles=(f"[{key}]",)))
                self.failures += 1
        self.log("")

    # ── 单个变异 ────────────────────────────────────────────────────────
    def _run_mutation(self, code: str, title: str, target_key: str,
                      append_text: str, target_gate: str, needles: tuple[str, ...]) -> None:
        self.log("")
        self.log(f"── {code} {title} ──")
        rel = TARGETS[target_key]
        copy_target = self.copy_root / rel
        if not copy_target.is_file():
            self.log(f"    ✘ 前置缺失：副本里没有 {rel}（真实工作树里可能还没落地/改名）")
            self.failures += 1
            return
        original = self._backup(copy_target)
        original_sha = _sha(copy_target)
        # 保留原文件的换行风格：追加文本统一按换行归一后的原文拼接（还原仍用原始 bytes）。
        mutated = original.rstrip("\r\n") + "\n\n" + append_text.strip("\n") + "\n"
        if mutated == original:
            self.log(f"    ✘ 变异未生效：{rel}")
            self.failures += 1
            return
        self.ran.append(code)
        other_gate = "G27" if target_gate == "G26" else "G26"
        ok = True
        try:
            self.log(f"    目标：{rel}（副本；原 sha {original_sha[:12]}…）")
            self._write(copy_target, mutated)
            self.log(f"    已注入变异（{len(original)}→{len(mutated)} 字节）")
            exit_code, out = self.run_gate(target_gate, self.copy_root)
            if exit_code != 1:
                self.log(f"    ✘ {target_gate} 没红（exit={exit_code}）")
                self.log(self._short(out, needles=needles))
                ok = False
            else:
                missing = [needle for needle in needles if needle not in out]
                if missing:
                    self.log(f"    ✘ {target_gate} 红了但缺关键词 {missing}（exit=1）")
                    self.log(self._short(out, needles=needles))
                    ok = False
                else:
                    self.log(f"    ✔ {target_gate} 红（exit=1；命中 {' / '.join(needles)}）")
                    self.log(self._short(out, max_lines=6, needles=needles))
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
            self.log(f"    ✘ 还原后 sha 不一致：{rel}")
            ok = False
        else:
            self.log(f"    ↺ 已还原 {rel}（sha {_sha(copy_target)[:12]}… 一致）")
        if ok:
            self.log(f"  ✔ {code} {title}：预期红成立")
        else:
            self.log(f"  ✘ {code} {title}：未达预期")
            self.failures += 1

    # ── 变异定义 ─────────────────────────────────────────────────────────
    def g26_m1(self) -> None:
        self._run_mutation(
            "M1", "Features 自己列 soundID / 引用 SleepCatalog",
            "feature_model",
            '// 变异：Features 自己列 soundID / 引用 SleepCatalog（G26 drill M1）\n'
            'enum G26DrillCatalogProbe {\n'
            '    static let sound = SleepSound(id: "g26-drill", name: "drill", english: "drill",\n'
            '                                  category: .rain, symbol: "x",\n'
            '                                  path: "/relative/drill.mp3", fileExtension: "mp3")\n'
            '    static let all = SleepCatalog.all\n'
            '}\n',
            "G26", ("G26 R1", "SleepSound(", "SleepCatalog", "SleepModel.swift:"),
        )

    def g26_m2(self) -> None:
        self._run_mutation(
            "M2", "Features 写源域名 moodist.mvze.net",
            "feature_model",
            '// 变异：Features 写源域名（G26 drill M2）\n'
            'enum G26DrillSourceProbe {\n'
            '    static let host = "moodist.mvze.net"\n'
            '}\n',
            "G26", ("G26 R2", "moodist.mvze.net", "SleepModel.swift:"),
        )

    def g26_m3(self) -> None:
        self._run_mutation(
            "M3", "Domain/Sleep 里 Timer + FileManager",
            "domain_engine",
            '// 变异：Domain/Sleep 混入 Timer/FileManager（G26 drill M3）\n'
            'enum G26DrillDomainProbe {\n'
            '    static func probe() {\n'
            '        Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in }\n'
            '        _ = FileManager.default\n'
            '    }\n'
            '}\n',
            "G26", ("G26 R3", "G26 R6", "Timer", "FileManager", "SleepEngine.swift:"),
        )

    def g26_m4(self) -> None:
        self._run_mutation(
            "M4", "产品包混入 DemoSleep / JZ_SLEEP_",
            "domain_models",
            '// 变异：产品包混入 DemoSleep/JZ_SLEEP_（G26 drill M4）\n'
            'enum DemoSleepProbe {\n'
            '    static let env = "JZ_SLEEP_OFFLINE"\n'
            '}\n',
            "G26", ("G26 R9", "DemoSleep", "JZ_SLEEP_", "SleepModels.swift:"),
        )

    def g27_m1(self) -> None:
        self._run_mutation(
            "M1", "第二套 arbiter/owner 实现（AudioOwnerArbitrating）",
            "domain_engine",
            '// 变异：第二套 arbiter/owner 实现（G27 drill M1）\n'
            'actor G27DrillSecondArbiter: AudioOwnerArbitrating {\n'
            '    private var owner: AudioOwner?\n'
            '    func acquire(_ owner: AudioOwner) async { self.owner = owner }\n'
            '    func release(_ owner: AudioOwner) async { if self.owner == owner { self.owner = nil } }\n'
            '    func currentOwner() async -> AudioOwner? { owner }\n'
            '    func registerYielder(_ owner: AudioOwner,\n'
            '                         _ handler: @escaping @Sendable () async -> Void) async {}\n'
            '}\n',
            "G27", ("G27 R1", "AudioOwnerArbitrating", "SleepEngine.swift:"),
        )

    def g27_m2(self) -> None:
        self._run_mutation(
            "M2", "SleepMixer 自己配 AVAudioSession/setCategory",
            "audio_mixer",
            '// 变异：SleepMixerLive 自己配 session（G27 drill M2）\n'
            '#if canImport(AVFoundation)\n'
            'extension SleepMixerLive {\n'
            '    func g27DrillConfigureSession() {\n'
            '        let session = AVAudioSession.sharedInstance()\n'
            '        try? session.setCategory(.playback)\n'
            '        try? session.setActive(true)\n'
            '    }\n'
            '}\n'
            '#endif\n',
            "G27", ("G27 R2", "AVAudioSession", "setCategory", "SleepMixerLive.swift:"),
        )

    def g27_m3(self) -> None:
        self._run_mutation(
            "M3", "Feature 构造 NowPlayingCenter",
            "feature_model",
            '// 变异：Feature 构造 NowPlayingCenter（G27 drill M3）\n'
            'enum G27DrillNowPlayingProbe {\n'
            '    static func make() -> NowPlayingCenter { NowPlayingCenter() }\n'
            '}\n',
            "G27", ("G27 R3", "NowPlayingCenter", "SleepModel.swift:"),
        )

    def g27_m4(self) -> None:
        self._run_mutation(
            "M4", "写跨模块 isSleeping 标志",
            "domain_engine",
            '// 变异：跨模块 isSleeping 标志（G27 drill M4）\n'
            'enum G27DrillOwnerFlagProbe {\n'
            '    static var isSleeping = false\n'
            '}\n',
            "G27", ("G27 R3", "isSleeping", "SleepEngine.swift:"),
        )

    # ── 主流程 ───────────────────────────────────────────────────────────
    def run(self) -> int:
        g26 = ("G26M1", "G26M2", "G26M3", "G26M4")
        g27 = ("G27M1", "G27M2", "G27M3", "G27M4")

        def selected(code: str) -> bool:
            return self.only is None or code in self.only

        self.log(f"# G26/G27 变异演练 {_iso_now()}")
        self.log(f"仓库：{ROOT}")
        self.log(f"HEAD：{_git('rev-parse', '--short', 'HEAD')}  branch={_git('rev-parse', '--abbrev-ref', 'HEAD')}")
        self.log(f"Python：{sys.version.split()[0]}")
        self.log(f"模式：{'仅 ' + ','.join(sorted(self.only)) if self.only else 'G26 M1–M4 + G27 M1–M4'}")
        self.log(f"副本：{self.copy_root}（不碰真实工作树；其他 Agent 可继续写）")
        self.log("说明：变异只发生在副本里；每个变异后还原并校验副本内 sha；日志写回仓库 evidence/。")
        started = time.monotonic()

        for key, path in GATES.items():
            if not path.is_file():
                self.log(f"    ✘ 前置缺失：真实工作树没有 {path.relative_to(ROOT)}")
                self.log("")
                self.log("❌ G26/G27 变异演练未通过：闸还没落地")
                self.flush()
                return 1

        self.check_real_repo()
        if not self.prepare_copy():
            self.log("")
            self.log("❌ G26/G27 变异演练未通过：无法建立副本")
            self.flush()
            return 1
        try:
            self.check_copy_baseline()
            if self.failures == 0:
                self.log("## G26 助眠第二源（M1–M4）")
                for code, fn in zip(g26, (self.g26_m1, self.g26_m2, self.g26_m3, self.g26_m4)):
                    if selected(code):
                        fn()
                    else:
                        self.log("")
                        self.log(f"── {code} 未选，跳过 ──")
                self.log("")
                self.log("## G27 音频 owner/NowPlaying（M1–M4）")
                for code, fn in zip(g27, (self.g27_m1, self.g27_m2, self.g27_m3, self.g27_m4)):
                    if selected(code):
                        fn()
                    else:
                        self.log("")
                        self.log(f"── {code} 未选，跳过 ──")
            else:
                self.log("副本基线不干净（或有真实仓库命中）：未执行变异注入；先修到 G26/G27 0 命中再跑演练。")
        finally:
            self.restore_all()

        elapsed = round(time.monotonic() - started, 1)
        self.log("")
        if self.failures == 0:
            if self.only is None and self.ran == ["M1", "M2", "M3", "M4", "M1", "M2", "M3", "M4"]:
                ran = "G26 M1–M4 + G27 M1–M4"
            else:
                ran = ",".join(self.ran) if self.ran else "（无）"
            self.log("说明：G26 M1–M4 只验 G26（目录/源地址/混音调度/Demo 隔离），G27 M1–M4 只验 G27"
                     "（唯一仲裁/会话配置/NowPlaying/反模式）；每个变异同时验证另一闸保持绿（职责隔离）。"
                     "真实仓库 0 命中已在上方记录。")
            self.log(f"✅ G26/G27 变异演练通过（{ran} 预期红；真实仓库 G26 {self.real_hits.get('G26', -1)} 命中 / "
                     f"G27 {self.real_hits.get('G27', -1)} 命中；用时 {elapsed}s）")
            code = 0
        else:
            self.log(f"❌ G26/G27 变异演练未通过：{self.failures} 项不符（用时 {elapsed}s）")
            code = 1
        self.flush()
        return code


def main() -> int:
    parser = argparse.ArgumentParser(description="G26/G27 变异演练（本机）")
    parser.add_argument("--log", default=str(DEFAULT_LOG))
    parser.add_argument("--only", default="",
                        help="只跑指定变异（逗号分隔：G26M1,G26M2,G26M3,G26M4,G27M1,G27M2,G27M3,G27M4）")
    parser.add_argument("--copy-root", default=str(DEFAULT_COPY_ROOT),
                        help="临时副本目录（必须在 build/ 下）；默认 build/g26-g27-sleep-drill")
    args = parser.parse_args()
    only = {item.strip().upper() for item in args.only.split(",") if item.strip()} or None
    if only is not None:
        valid = {"G26M1", "G26M2", "G26M3", "G26M4", "G27M1", "G27M2", "G27M3", "G27M4"}
        unknown = sorted(only - valid)
        if unknown:
            print(f"未知变异：{', '.join(unknown)}（可选：{', '.join(sorted(valid))}）")
            return 2
    drill = Drill(Path(args.log), only, Path(args.copy_root))
    return drill.run()


if __name__ == "__main__":
    sys.exit(main())
