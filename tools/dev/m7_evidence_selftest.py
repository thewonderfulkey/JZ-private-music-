#!/usr/bin/env python3
"""M7-S1 `evidence_v3.device_recognize_entry` 自测（不碰设备/不联网/不写 evidence/v3-M7）。

用法（仓库根）：`py -3.14 tools/dev/m7_evidence_selftest.py`

做法：
1. 在 `tempfile` 合成完整 `evidence/v3-M7/device/recognize/**` 夹具：
   - 轮次 manifest **直接由 `tools/dev/scenarios/mtc/M7_REC_*.json` 的判据步骤生成** ——
     evidence 里引用的每个 result id 都必须真实存在于场景里（场景↔证据 一一对应，缺 id 就红）；
   - 快照用 `device_recognize_evidence.py --snapshot-json` 的真实形状（`audio_files.present: false`、
     `recognize_history.present` 显式布尔、`caches` 等），不是缩水 dict；
   - 含 probe / r7 两份 ui-diff / r3c+r4 手动报告 / 60+ 张截图。
2. 断言：checks 全 true、optional_rounds.ran/skipped 正确、issue 为空。
3. 坏例必红：删 r2 / verdict FAIL / 历史不增 / 新增意外音频 / 搜索历史增长 / pre≠post /
   r6a 历史不增 / r3c 报告缺 expect / r7 图标态未变 / r4 手动手册 forbid 命中 / r8 四模式缺 /
   pre 扫描报错 / probe 缺快照 / 可选 dark、d16 计入 ran / 时间链早于 commit。
4. 通过 `evidence_v3.py --root <tmp> --device-slices recognize` 真跑 `main()`：
   - 合成 v3-M7 证据包生成 `manifest.json`，`device/recognize` ok=true 且 checks 全 true；
   - `criteria[2]` 仍是 `swift-test.txt`（新增 criteria 只 append）；
   - 把 captured_at 改到 commit 之前 → `device/recognize` 被时间链判红（ok=false）。
5. 真实仓库：M6 `device/discover`、`device/discover-s2` 仍 ok（本改动不破坏既有 entry）；
   真实 `evidence/v3-M7/device/recognize/pre/snapshot.json` 存在则必须 ok，尚未存在则如实跳过。
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "dev"))
import evidence_v3 as ev  # noqa: E402

SCENARIOS = ROOT / "tools" / "dev" / "scenarios" / "mtc"
EVIDENCE_REL = "evidence/v3-M7"
RECORDING_TYPES = {
    "tap_text", "tap_text_optional", "scroll_to", "expect_text", "expect_no_text",
    "expect_var", "remember_var", "tap_row", "tap_var", "tap_longest", "scan_rows",
    "scan_issues", "mark_region", "expect_new_rows", "expect_keyboard", "tap_key",
}
ROUND_SCENARIOS = {
    "probe": "M7_REC_PROBE.json",
    "r1": "M7_REC_R1.json",
    "r2": "M7_REC_R2.json",
    "r3a_nomatch": "M7_REC_R3A.json",
    "r3b_silent": "M7_REC_R3B.json",
    "r4": "M7_REC_R4.json",
    "r5": "M7_REC_R5.json",
    "r6a_history": "M7_REC_R6A.json",
    "r6b_clear": "M7_REC_R6B.json",
    "r7": "M7_REC_R7.json",
    "r8": "M7_REC_R8.json",
    "cleanup": "M7_REC_CLEANUP.json",
    "dark": "M7_REC_DARK.json",
    "d16": "M7_REC_D16.json",
}
ROUND_VARS = {
    "r1": {"rectitle": "晴天", "recartist": "周杰伦"},
    "r2": {"rectitle": "晴天", "recartist": "周杰伦", "otherfirst": "晴天 (Live)", "otherrow": "晴天 (伴奏)"},
    "r5": {"rectitle": "晴天"},
    "r6a_history": {"newtitle": "稻香", "oldtitle": "晴天", "histrow": "04:30"},
    "r7": {"favsong": "你比从前快乐"},
    "r8": {"favsong": "你比从前快乐"},
}
PRE_FAV = ["你比从前快乐"]
LEGACY = {
    "downloads_present": True, "downloads_bytes": 4096, "downloads_sha256": "legacy-sha256",
    "legacy_record_count": 688,
    "file_counts": {"Download/Music": 688, "Download/Cover": 688, "Download/Lyrics": 688},
    "parse_error": None,
}
# 固定时间戳：夹具 captured_at=GOOD_TS，合成 git commit=COMMIT_TS（分开两次 main() 验证时间链绿/红）
COMMIT_TS = "2026-12-16T00:00:00+00:00"
GOOD_TS = "2026-12-16T01:00:00+00:00"
BAD_TS = "2026-12-15T23:00:00+00:00"


def write_json(root: Path, rel: str, payload) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def make_audio(present: bool = False, unexpected=None, recording_only=None, scan_errors=None) -> dict:
    unexpected = unexpected or []
    return {
        "extensions": [".pcm", ".wav", ".caf", ".m4a", ".mp3", ".flac", ".aac"],
        "recording_only_extensions": [".pcm", ".caf", ".aif", ".aiff"],
        "scanned_roots": ["/Documents", "/tmp", "/Library/Caches"],
        "excluded_prefixes": ["/Documents/Download/Music", "/Library/Caches/Media"],
        "scan_errors": scan_errors or [],
        "unexpected": unexpected,
        "unexpected_count": len(unexpected),
        "present": present,
        "truncated": False,
        "recording_only_in_known": recording_only or [],
        "known_audio": {
            "download_music": {"path": "/Documents/Download/Music", "present": True,
                               "readable": True, "count": 688, "audio_count": 688},
            "playback_cache_media": {"path": "/Library/Caches/Media", "present": True,
                                     "readable": True, "count": 2, "audio_count": 2,
                                     "extensions": {".mp3": 2}},
        },
        "scanned_files": 12,
        "dirs_visited": 9,
    }


def make_snap(*, captured_at: str, count: int = 0, titles=None, present=None,
              seconds: int = 12, appearance: str = "system", fav=None, keywords=None,
              recent: int = 0, audio_section: dict | None = None,
              caches: dict | None = None, legacy: dict | None = None,
              history_present=None) -> dict:
    titles = list(titles or [])
    fav = list(PRE_FAV if fav is None else fav)
    if present is None:
        present = history_present if history_present is not None else count > 0
    return {
        "captured_at": captured_at,
        "tool": "device_recognize_evidence.py",
        "bundle": "com.jz.musichelper",
        "host_today": "2026-12-16",
        "settings": {
            "present": True, "exists": True, "path": "Data/Settings.json",
            "raw_bytes": 816, "raw_sha256": "settings-sha",
            "values": {"appearance": appearance, "recognizeSeconds": seconds},
            "recognize_seconds": seconds, "appearance": appearance, "parse_error": None,
        },
        "recognize_history": {
            "present": present, "exists": present, "path": "Data/RecognizeHistory.json",
            "raw_bytes": 100 if present else None, "sha256": "rec-sha" if present else None,
            "count": count, "titles": titles,
            "items": [{"id": f"track-{i}", "title": title, "artists": ["歌手"],
                       "album": "专辑", "duration": 240, "platform": "kugou"}
                      for i, title in enumerate(titles)],
            "parse_error": None,
        },
        "search_history": {
            "present": True, "exists": True, "path": "Data/SearchHistory.json",
            "raw_bytes": 80, "sha256": "search-sha", "count": len(keywords or []),
            "keywords": list(keywords or []), "parse_error": None,
        },
        "favorites": {
            "present": True, "exists": True, "path": "Data/Favorites.json",
            "raw_bytes": 200, "sha256": "fav-sha", "count": len(fav),
            "titles": fav, "parse_error": None,
        },
        "recent_plays": {
            "present": True, "exists": True, "path": "Data/RecentPlays.json",
            "raw_bytes": 120, "sha256": "recent-sha", "count": recent,
            "titles": [], "items": [], "parse_error": None,
        },
        "legacy": dict(LEGACY if legacy is None else legacy),
        "audio_files": audio_section if audio_section is not None else make_audio(),
        "caches": caches if caches is not None else {
            "discover": {"path": "/Library/Caches/Discover", "present": False, "file_count": 0},
            "images": {"path": "/Library/Caches/Images", "present": False, "file_count": 0},
            "media": {"path": "/Library/Caches/Media", "present": True, "file_count": 2},
            "url_cache": {"path": "/Library/Caches/com.jz.musichelper", "present": False,
                          "db_files": [], "data_file_count": 0},
        },
    }


def results_from_scenario(scenario_name: str, overrides: dict | None = None) -> list[dict]:
    """把场景 JSON 的判据步骤转成 mtc_runner 同结构 results（id 一一对应）。"""
    overrides = overrides or {}
    steps = json.loads((SCENARIOS / scenario_name).read_text(encoding="utf-8"))
    rows: list[dict] = []
    for step in steps:
        kind = step.get("t")
        if kind not in RECORDING_TYPES:
            continue
        rid = step.get("id")
        if not rid:
            raise AssertionError(f"{scenario_name}: 判据步骤缺 id：{step}")
        if kind == "remember_var":
            var = step["var"]
            value = overrides.get(var, "示例歌")
            detail = f"{var} = {value}"
        elif kind == "expect_var":
            detail = f"期望「{step['var']}」→ 比「示例」，命中"
        elif kind == "expect_text":
            detail = f"屏幕上有「{step['text']}」"
        elif kind == "expect_no_text":
            detail = f"屏幕上没有「{step['text']}」"
        elif kind == "tap_text":
            detail = f"OCR「{step['text']}」@(0.500,0.500)"
        elif kind == "tap_text_optional":
            detail = f"「{step['text']}」未出现（可忽略）"
        elif kind == "scroll_to":
            detail = f"第 0 屏找到「{step['text']}」@y=0.50"
        else:
            detail = "ok"
        rows.append({"id": rid, "step": step, "ok": True, "detail": detail})
    return rows


def manual_manifest(expects, forbids, captured_at: str) -> dict:
    rows = [{"id": "manual.video", "ok": True, "detail": "12 帧 / 40.0s"}]
    rows += [{"id": f"manual.expect:{text}", "ok": True, "detail": "3 帧命中：t0001.png"}
             for text in expects]
    rows += [{"id": f"manual.forbid:{text}", "ok": True, "detail": "0 帧命中"}
             for text in forbids]
    return {"case": "MANUAL", "captured_at": captured_at, "device": "", "verdict": "PASS",
            "results": rows, "files": []}


def manual_report(expects, forbids, captured_at: str, ok: bool = True) -> dict:
    return {
        "ok": ok, "captured_at": captured_at, "video": "manual/clip.mov",
        "expect": {text: ["t0001.png"] for text in expects},
        "forbid": {text: [] for text in forbids},
        "expect_ok": True, "forbid_ok": True,
    }


def make_manifest(rows: list[dict], captured_at: str) -> dict:
    return {"case": "M7", "captured_at": captured_at, "device": "phone", "verdict": "PASS",
            "results": rows, "files": []}


def diff_payload(captured_at: str, changed: bool = True, note: str = "") -> dict:
    return {"kind": "ui-diff", "ok": changed, "changed": changed,
            "changed_ratio": 0.18 if changed else 0.0, "changed_pixels": 1800 if changed else 0,
            "total_pixels": 10000, "mean_abs_diff": 9.5 if changed else 0.0, "threshold": 0.02,
            "region": [0.74, 0.82, 0.90, 0.94], "shot_a": "a.png", "shot_b": "b.png",
            "size": [1179, 2556], "note": note, "captured_at": captured_at}


def png_shots(root: Path, round_name: str, count: int) -> None:
    directory = root / EVIDENCE_REL / "device" / "recognize" / round_name
    directory.mkdir(parents=True, exist_ok=True)
    for index in range(count):
        (directory / f"{round_name}-shot-{index:02d}.png").write_bytes(
            b"\x89PNG\r\n\x1a\n" + bytes([index % 251]))


def build_fixture(root: Path, *, captured: str = GOOD_TS, probe: bool = True,
                  dark: bool = False, d16: bool = False) -> Path:
    """合成完整 evidence/v3-M7/device/recognize/** 夹具；返回 evidence 根。"""
    ev_root = root / EVIDENCE_REL
    base = ev_root / "device" / "recognize"
    legacy_clean = {"discover": {"path": "/Library/Caches/Discover", "present": False, "file_count": 0},
                    "images": {"path": "/Library/Caches/Images", "present": False, "file_count": 0},
                    "media": {"path": "/Library/Caches/Media", "present": True, "file_count": 2},
                    "url_cache": {"path": "/Library/Caches/com.jz.musichelper", "present": False,
                                  "db_files": [], "data_file_count": 0}}
    r8_caches = dict(legacy_clean)
    r8_caches["discover"] = {"path": "/Library/Caches/Discover", "present": True, "file_count": 3}

    # ── 快照（pre / 各轮 / post） ────────────────────────────────────────────────
    write_json(root, f"{EVIDENCE_REL}/device/recognize/pre/snapshot.json",
               make_snap(captured_at=captured, count=0, titles=[], recent=0))
    if probe:
        write_json(root, f"{EVIDENCE_REL}/device/recognize/probe/snapshot.json",
                   make_snap(captured_at=captured, count=1, titles=["晴天"], recent=0))
    write_json(root, f"{EVIDENCE_REL}/device/recognize/r1/snapshot.json",
               make_snap(captured_at=captured, count=1, titles=["晴天"], recent=1))
    write_json(root, f"{EVIDENCE_REL}/device/recognize/r2/snapshot.json",
               make_snap(captured_at=captured, count=1, titles=["晴天"], recent=2))
    write_json(root, f"{EVIDENCE_REL}/device/recognize/r3a_nomatch/snapshot.json",
               make_snap(captured_at=captured, count=1, titles=["晴天"], recent=2))
    write_json(root, f"{EVIDENCE_REL}/device/recognize/r3b_silent/snapshot.json",
               make_snap(captured_at=captured, count=1, titles=["晴天"], recent=2))
    write_json(root, f"{EVIDENCE_REL}/device/recognize/r3c_offline/snapshot.json",
               make_snap(captured_at=captured, count=1, titles=["晴天"], recent=2))
    write_json(root, f"{EVIDENCE_REL}/device/recognize/r4/snapshot.json",
               make_snap(captured_at=captured, count=1, titles=["晴天"], recent=2))
    write_json(root, f"{EVIDENCE_REL}/device/recognize/r5/snapshot.json",
               make_snap(captured_at=captured, count=1, titles=["晴天"], recent=2))
    write_json(root, f"{EVIDENCE_REL}/device/recognize/r6a_history/before.json",
               make_snap(captured_at=captured, count=1, titles=["晴天"], recent=2))
    write_json(root, f"{EVIDENCE_REL}/device/recognize/r6a_history/snapshot.json",
               make_snap(captured_at=captured, count=2, titles=["稻香", "晴天"], recent=3))
    write_json(root, f"{EVIDENCE_REL}/device/recognize/r6b_clear/snapshot.json",
               make_snap(captured_at=captured, count=0, titles=[], present=True, recent=3))
    write_json(root, f"{EVIDENCE_REL}/device/recognize/r7/snapshot.json",
               make_snap(captured_at=captured, count=0, titles=[], present=True, recent=5))
    write_json(root, f"{EVIDENCE_REL}/device/recognize/r8/snapshot.json",
               make_snap(captured_at=captured, count=0, titles=[], present=True, recent=6,
                         caches=r8_caches))
    write_json(root, f"{EVIDENCE_REL}/device/recognize/post/snapshot.json",
               make_snap(captured_at=captured, count=0, titles=[], present=True, recent=0))

    # ── 自动轮 manifest（判据 id 直接来自场景 JSON） ─────────────────────────────
    auto_rounds = ["r1", "r2", "r3a_nomatch", "r3b_silent", "r4", "r5",
                   "r6a_history", "r6b_clear", "r7", "r8", "cleanup"]
    if probe:
        auto_rounds.append("probe")
    if dark:
        auto_rounds.append("dark")
    if d16:
        auto_rounds.append("d16")
    for round_name in auto_rounds:
        rows = results_from_scenario(ROUND_SCENARIOS[round_name], ROUND_VARS.get(round_name))
        write_json(root, f"{EVIDENCE_REL}/device/recognize/{round_name}/manifest.json",
                   make_manifest(rows, captured))

    # ── r3c 离线（机主录屏手动轮）：manifest + manual-report + frames ──────────────
    write_json(root, f"{EVIDENCE_REL}/device/recognize/r3c_offline/manifest.json",
               manual_manifest(ev.R3C_EXPECTS, ev.R3C_FORBIDS, captured))
    write_json(root, f"{EVIDENCE_REL}/device/recognize/r3c_offline/manual-report.json",
               manual_report(ev.R3C_EXPECTS, ev.R3C_FORBIDS, captured))
    # ── r4 手动报告（机主录屏；auto manifest 已在上方生成） ──────────────────────
    write_json(root, f"{EVIDENCE_REL}/device/recognize/r4/manual-report.json",
               manual_report(ev.R4_MANUAL_EXPECTS, ev.R4_MANUAL_FORBIDS, captured))

    # ── r7 ui-diff（MiniPlayer 暂停/恢复图标态） ────────────────────────────────
    write_json(root, f"{EVIDENCE_REL}/device/recognize/r7/mini-toggle-pause.json",
               diff_payload(captured, True, "播放中→采集暂停：暂停图标→播放图标"))
    write_json(root, f"{EVIDENCE_REL}/device/recognize/r7/mini-toggle-resume.json",
               diff_payload(captured, True, "采集取消后→再播：播放图标→暂停图标"))

    # ── cleanup clean-cache ──────────────────────────────────────────────────────
    write_json(root, f"{EVIDENCE_REL}/device/recognize/cleanup/clean-cache.json",
               {"captured_at": captured, "removed": ["/Library/Caches/Discover/section-x.json"], "ok": True})

    # ── 可选 dark / d16 快照 ─────────────────────────────────────────────────────
    if dark:
        write_json(root, f"{EVIDENCE_REL}/device/recognize/dark/snapshot.json",
                   make_snap(captured_at=captured, count=2, titles=["晴天", "稻香"], recent=4))
    if d16:
        write_json(root, f"{EVIDENCE_REL}/device/recognize/d16/snapshot.json",
                   make_snap(captured_at=captured, count=2, titles=["晴天", "稻香"], recent=4))

    # ── 截图（65 张 ≥ 50；probe 未做时 61 张仍 ≥ 50） ────────────────────────────
    shot_plan = {"r1": 10, "r2": 10, "r5": 8, "r7": 8, "r8": 10, "r3a_nomatch": 2,
                 "r3b_silent": 2, "r3c_offline": 2, "r4": 2, "r6a_history": 3,
                 "r6b_clear": 2, "cleanup": 2}
    if probe:
        shot_plan["probe"] = 4
    if dark:
        shot_plan["dark"] = 6
    if d16:
        shot_plan["d16"] = 4
    for round_name, count in shot_plan.items():
        png_shots(root, round_name, count)
    return ev_root


def load(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def mutate_json(path: Path, fn) -> None:
    payload = load(path)
    fn(payload)
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def base_rel(round_name: str, filename: str) -> str:
    return f"{EVIDENCE_REL}/device/recognize/{round_name}/{filename}"


def run_entry(tmp: Path) -> dict:
    return ev.device_recognize_entry(tmp, tmp / EVIDENCE_REL)


def write_logs(ev_root: Path) -> None:
    (ev_root / "local-verify.txt").write_text(
        "✔ 1/2 gates 全绿\n✔ 2/2 判据全过\n", encoding="utf-8")
    (ev_root / "gates.txt").write_text(
        "全绿：20 道闸 + 20 场考试\npbxproj 检查通过\n", encoding="utf-8")
    (ev_root / "swift-test.txt").write_text(
        "Executed 900 tests, with 0 failures\nTest Suite 'All tests' passed\n", encoding="utf-8")
    sim = ev_root / "simulator" / "build"
    sim.mkdir(parents=True, exist_ok=True)
    (sim / "a1-drill-result.log").write_text(
        "✔ A 跨包\n✔ B 同包\n✔ C 同包\n✔ D 系统框架\nA-1 演练通过\n", encoding="utf-8")
    (sim / "v3-uitest.log").write_text(
        "Executed 86 tests, with 0 failures\nTEST SUCCEEDED\n", encoding="utf-8")
    (ev_root / "g24-recognize-drill.log").write_text(
        "# G24 变异演练（合成夹具）\n"
        "  ✔ M1 RecognizeRules 去掉身份/版本闸 + RecognizePolicies 去掉 5s 时长闸绑定：预期红成立\n"
        "  ✔ M2 Features 直接构造 SearchEngine：预期红成立\n"
        "  ✔ M3 采集写入 AVAudioFile（录音落盘）：预期红成立\n"
        "  ✔ M4 JZDomain/Recognize 混入 DemoRecognize：预期红成立\n"
        "✅ G24 变异演练通过（M1,M2,M3,M4 预期红）\n", encoding="utf-8")


def git_commit(root: Path) -> None:
    env = dict(os.environ)
    env.update({
        "GIT_AUTHOR_NAME": "selftest", "GIT_AUTHOR_EMAIL": "selftest@example.invalid",
        "GIT_COMMITTER_NAME": "selftest", "GIT_COMMITTER_EMAIL": "selftest@example.invalid",
        "GIT_AUTHOR_DATE": COMMIT_TS, "GIT_COMMITTER_DATE": COMMIT_TS,
    })
    subprocess.run(["git", "-C", str(root), "init", "-q"], check=True, env=env)
    (root / "README.md").write_text("m7 selftest\n", encoding="utf-8")
    subprocess.run(["git", "-C", str(root), "add", "README.md"], check=True, env=env)
    subprocess.run(["git", "-C", str(root), "commit", "-q", "-m", "selftest code"], check=True, env=env)


def run_main(root: Path) -> tuple[int, dict]:
    proc = subprocess.run(
        [sys.executable, str(ROOT / "tools" / "dev" / "evidence_v3.py"),
         "--round", "v3-M7", "--root", str(root), "--device-slices", "recognize"],
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120)
    manifest_path = root / EVIDENCE_REL / "manifest.json"
    manifest = load(manifest_path) if manifest_path.is_file() else {}
    if proc.returncode not in (0, 1):
        raise AssertionError(f"evidence_v3 main 异常退出 {proc.returncode}：{proc.stderr[-800:]}")
    return proc.returncode, manifest


def main() -> int:
    failures: list[str] = []

    def check(name: str, cond: bool, detail: str = "") -> None:
        print(f"  {'PASS' if cond else 'FAIL'} {name}{(' — ' + detail) if detail else ''}")
        if not cond:
            failures.append(name)

    print("M7 evidence selftest：合成夹具")
    with tempfile.TemporaryDirectory() as raw:
        tmp = Path(raw)
        build_fixture(tmp)
        result = run_entry(tmp)
        false_checks = [key for key, value in result["checks"].items() if not value]
        print(f"  entry ok={result['ok']} checks={len(result['checks'])} runs={len(result['runs'])} "
              f"shots={result['screenshots_count']} issues={len(result['issues'])}")
        check("synthetic-all-green", result["ok"] is True and not false_checks and not result["issues"],
              f"false={false_checks} issues={result['issues'][:4]}")
        check("synthetic-optional-skipped",
              result["optional_rounds"] == {"ran": ["probe"], "skipped": ["d16", "dark"]},
              str(result["optional_rounds"]))
        check("synthetic-required-20-checks", all(
            name in result["checks"] for name in (
                "pre_baseline", "pre_no_audio_files", "r1_history_added", "r1_no_audio_files",
                "r1_search_history_unchanged", "r1_data_unchanged", "r2_queue_origin",
                "r2_current_is_primary", "r2_alternatives_queue", "r3_no_match_no_play",
                "r3_silent_copy", "r3_no_fake_result", "r4_permission_guidance",
                "r5_countdown_20", "r6_history_tap_play", "r6_history_cleared",
                "r7_paused", "r7_leave_stops", "r8_data_unchanged", "cleanup_post_equal_pre")))
        check("synthetic-counts", len(result["checks"]) == 38,
              f"checks={len(result['checks'])}")  # 20 必选 + 17 附加 + probe 可选检查（未做 dark/d16: +2）
        check("synthetic-time-chain",
              result["first_captured_at"] is not None and result["last_captured_at"] is not None
              and result["first_captured_at"] <= result["last_captured_at"]
              and result["log_mtime"] == result["first_captured_at"])
        check("synthetic-run-counts",
              result["runs"]["r1"]["passed"] == 28 and result["runs"]["r8"]["passed"] == 38
              and result["runs"]["cleanup"]["passed"] == 25,
              f"r1={result['runs']['r1']['passed']} r8={result['runs']['r8']['passed']} "
              f"cleanup={result['runs']['cleanup']['passed']}")
        # 可选轮 ran：dark / d16
        with tempfile.TemporaryDirectory() as raw_opt:
            opt = Path(raw_opt)
            build_fixture(opt, dark=True, d16=True)
            res_opt = run_entry(opt)
            check("optional-dark-d16-ran",
                  res_opt["ok"] is True
                  and res_opt["optional_rounds"] == {"ran": ["d16", "dark", "probe"], "skipped": []}
                  and res_opt["checks"].get("dark_readable") is True
                  and res_opt["checks"].get("d16_single_channel_degraded") is True,
                  str(res_opt["optional_rounds"]) + f" issues={res_opt['issues'][:3]}")

    print("M7 evidence selftest：坏例必红")

    def bad_case(name: str, mutate, expect_check: str | None = None, issue_part: str | None = None,
                 build_kwargs: dict | None = None) -> None:
        with tempfile.TemporaryDirectory() as raw_bad:
            bad = Path(raw_bad)
            build_fixture(bad, **(build_kwargs or {}))
            mutate(bad)
            res = run_entry(bad)
            ok = res["ok"] is False
            if expect_check is not None:
                ok = ok and res["checks"].get(expect_check) is False
            if issue_part is not None:
                ok = ok and any(issue_part in item for item in res["issues"])
            detail = f"ok={res['ok']} check={expect_check}={res['checks'].get(expect_check)}"
            if not ok:
                detail += f" issues={res['issues'][:4]}"
            check(name, ok, detail)

    bad_case("bad-missing-r2", lambda b: (b / base_rel("r2", "manifest.json")).unlink(),
             issue_part="r2", expect_check="r2_queue_origin")
    bad_case("bad-verdict-fail",
             lambda b: mutate_json(b / base_rel("r5", "manifest.json"),
                                   lambda m: m.update({"verdict": "FAIL"})),
             issue_part="r5 轮 verdict != PASS")
    bad_case("bad-r1-history-not-added",
             lambda b: mutate_json(b / base_rel("r1", "snapshot.json"),
                                   lambda s: s.update({"recognize_history": {**s["recognize_history"],
                                                                             "present": False, "count": 0, "titles": []}})),
             expect_check="r1_history_added")
    bad_case("bad-r1-audio-file",
             lambda b: mutate_json(b / base_rel("r1", "snapshot.json"),
                                   lambda s: s.update({"audio_files": make_audio(
                                       present=True,
                                       unexpected=[{"path": "/tmp/record.pcm", "bytes": 16000, "ext": ".pcm"}])})),
             expect_check="r1_no_audio_files")
    bad_case("bad-r1-audio-scan-error",
             lambda b: mutate_json(b / base_rel("r1", "snapshot.json"),
                                   lambda s: s.update({"audio_files": make_audio(
                                       scan_errors=[{"root": "/tmp", "error": "listdir-failed"}])})),
             expect_check="r1_no_audio_files")
    bad_case("bad-r1-search-grew",
             lambda b: mutate_json(b / base_rel("r1", "snapshot.json"),
                                   lambda s: s.update({"search_history": {**s["search_history"],
                                                                          "count": 1, "keywords": ["晴天"]}})),
             expect_check="r1_search_history_unchanged")
    bad_case("bad-post-fav-changed",
             lambda b: mutate_json(b / base_rel("post", "snapshot.json"),
                                   lambda s: s.update({"favorites": {**s["favorites"], "count": 1, "titles": ["别的歌"]}})),
             expect_check="cleanup_post_equal_pre")
    bad_case("bad-post-history-not-zero",
             lambda b: mutate_json(b / base_rel("post", "snapshot.json"),
                                   lambda s: s.update({"recognize_history": {**s["recognize_history"],
                                                                             "present": True, "count": 1, "titles": ["晴天"]}})),
             expect_check="cleanup_post_equal_pre")
    bad_case("bad-r6a-history-not-added",
             lambda b: mutate_json(b / base_rel("r6a_history", "snapshot.json"),
                                   lambda s: s.update({"recognize_history": {**s["recognize_history"],
                                                                             "count": 1, "titles": ["晴天"]}})),
             expect_check="r6_history_tap_play")
    bad_case("bad-post-parse-error",
             lambda b: mutate_json(b / base_rel("post", "snapshot.json"),
                                   lambda s: s["recognize_history"].update(
                                       {"present": False, "count": 0, "titles": [], "parse_error": "pull-failed"})),
             expect_check="cleanup_post_equal_pre")
    bad_case("bad-r1-history-parse-error",
             lambda b: mutate_json(b / base_rel("r1", "snapshot.json"),
                                   lambda s: s["recognize_history"].update(
                                       {"present": False, "count": None, "titles": [], "parse_error": "pull-failed"})),
             expect_check="r1_history_added")
    bad_case("bad-r3c-report-missing-expect",
             lambda b: mutate_json(b / base_rel("r3c_offline", "manual-report.json"),
                                   lambda r: r["expect"].pop("识别没成功", None)),
             expect_check="r3_offline_failure_copy")
    bad_case("bad-r4-report-forbid-hit",
             lambda b: mutate_json(b / base_rel("r4", "manual-report.json"),
                                   lambda r: r["forbid"].update({"识别没成功": ["t0002.png"]})),
             expect_check="r4_manual_recovered")
    bad_case("bad-r7-pause-diff-unchanged",
             lambda b: mutate_json(b / base_rel("r7", "mini-toggle-pause.json"),
                                   lambda d: d.update({"ok": False, "changed": False, "changed_ratio": 0.0})),
             expect_check="r7_paused")
    bad_case("bad-r8-mode-missing",
             lambda b: mutate_json(b / base_rel("r8", "manifest.json"),
                                   lambda m: [row.update({"ok": False}) for row in m["results"]
                                              if row["id"] == "r8-mode-4"]),
             expect_check="r8_regression")
    bad_case("bad-pre-scan-error",
             lambda b: mutate_json(b / base_rel("pre", "snapshot.json"),
                                   lambda s: s.update({"audio_files": make_audio(
                                       scan_errors=[{"root": "/Library/Caches", "error": "listdir-failed"}])})),
             expect_check="pre_no_audio_files")
    bad_case("bad-probe-missing-snapshot",
             lambda b: (b / base_rel("probe", "snapshot.json")).unlink(),
             issue_part="probe/snapshot.json")
    bad_case("bad-r3b-silent-copy-missing",
             lambda b: mutate_json(b / base_rel("r3b_silent", "manifest.json"),
                                   lambda m: [row.update({"ok": False}) for row in m["results"]
                                              if row["id"] == "r3b-silent"]),
             expect_check="r3_silent_copy")

    print("M7 evidence selftest：evidence_v3 main() 合成 manifest + 时间链")
    with tempfile.TemporaryDirectory() as raw_main:
        root = Path(raw_main)
        ev_root = build_fixture(root, captured=GOOD_TS)
        write_logs(ev_root)
        git_commit(root)
        code, manifest = run_main(root)
        criteria = manifest.get("criteria", [])
        device = next((item for item in criteria if item.get("id") == "device/recognize"), {})
        false_checks = [key for key, value in (device.get("checks") or {}).items() if not value]
        print(f"  main rc={code} criteria={[c['id'] for c in criteria]} "
              f"device.ok={device.get('ok')} checks={len(device.get('checks') or {})} "
              f"shots={len(manifest.get('screenshots', []))}")
        check("main-synthetic-manifest", code == 0 and bool(manifest)
              and device.get("ok") is True and device.get("id") == "device/recognize"
              and not false_checks and device.get("issues") == [],
              f"rc={code} false={false_checks} issues={device.get('issues')}")
        check("main-criteria-append-only",
              len(criteria) == 7 and criteria[2].get("id") == "swift-test.txt"
              and criteria[2].get("executed") == 900
              and criteria[-2].get("id") == "g24-recognize-drill.log"
              and criteria[-2].get("ok") is True
              and criteria[-1].get("id") == "device/recognize",
              f"ids={[c['id'] for c in criteria]}")
        check("main-device-meta",
              device.get("first_captured_at") == GOOD_TS and device.get("last_captured_at") == GOOD_TS
              and device.get("screenshots_count") == len(manifest.get("screenshots", []))
              and device.get("optional_rounds") == {"ran": ["probe"], "skipped": ["d16", "dark"]}
              and "pre" in device and "post" in device and "audio_scan" in device,
              f"first={device.get('first_captured_at')} shots={device.get('screenshots_count')}")
        check("main-cleanup-cache-noted",
              (device.get("cleanup") or {}).get("clean_cache_ok") is True
              and (device.get("r7_diffs") or {}).get("pause", {}).get("changed") is True)

    with tempfile.TemporaryDirectory() as raw_bad_time:
        root = Path(raw_bad_time)
        ev_root = build_fixture(root, captured=BAD_TS)
        write_logs(ev_root)
        git_commit(root)
        code, manifest = run_main(root)
        device = next((item for item in manifest.get("criteria", [])
                       if item.get("id") == "device/recognize"), {})
        missing = device.get("missing_result_lines") or []
        print(f"  bad-time rc={code} device.ok={device.get('ok')} missing={missing[:2]}")
        check("bad-time-chain-red", code == 1 and device.get("ok") is False
              and device.get("log_mtime") == BAD_TS
              and any("早于 code commit" in line for line in missing),
              f"rc={code} ok={device.get('ok')} missing={missing[:2]}")

    print("M7 evidence selftest：真实仓库既有 entry 不受影响")
    real_g24 = ROOT / "evidence" / "v3-M7" / "g24-recognize-drill.log"
    if real_g24.is_file():
        g24_entry = ev.log_entry(
            ROOT, ROOT / "evidence" / "v3-M7", "g24-recognize-drill.log",
            "python3 tools/dev/g24_recognize_drill.py（本机 WSL；变异 M1–M4 预期红）",
            [r"✔ M1", r"✔ M2", r"✔ M3", r"✔ M4", r"G24 变异演练通过"])
        check("real-g24-drill-log-ok", g24_entry.get("ok") is True,
              f"ok={g24_entry.get('ok')} missing={g24_entry.get('missing_result_lines')}")
    else:
        print("  SKIP 真实 evidence/v3-M7/g24-recognize-drill.log 尚未落盘")
    m6 = ROOT / "evidence" / "v3-M6"
    if (m6 / "device" / "discover" / "s2_pre" / "snapshot.json").is_file():
        s1 = ev.device_discover_entry(ROOT, m6)
        s2 = ev.device_discover_s2_entry(ROOT, m6)
        check("real-m6-s1-still-ok", s1["ok"] is True and len(s1["checks"]) == 39,
              f"ok={s1['ok']} checks={len(s1['checks'])}")
        check("real-m6-s2-still-ok", s2["ok"] is True and len(s2["checks"]) == 77,
              f"ok={s2['ok']} checks={len(s2['checks'])} issues={s2['issues'][:3]}")
    else:
        print("  SKIP 真实 evidence/v3-M6 不存在")
    real_m7 = ROOT / "evidence" / "v3-M7" / "device" / "recognize" / "pre" / "snapshot.json"
    if real_m7.is_file():
        real = ev.device_recognize_entry(ROOT, ROOT / "evidence" / "v3-M7")
        check("real-v3-m7-entry-ok", real["ok"] is True,
              f"ok={real['ok']} checks={len(real['checks'])} issues={real['issues'][:4]}")
    else:
        print("  SKIP 真实 evidence/v3-M7/device/recognize 尚未落盘（真机段生成后再跑本项）")

    print(f"selftest: {'OK' if not failures else 'FAIL'}（{len(failures)} 项失败）")
    for name in failures:
        print(f"  ✘ {name}")
    return 0 if not failures else 1


if __name__ == "__main__":
    raise SystemExit(main())
