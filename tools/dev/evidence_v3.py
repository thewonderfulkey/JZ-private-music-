"""v3 证据包生成器（架构 §10.6）：只收"机器能核的事实"，不收自述。

产物：`evidence/<round>/manifest.json`
  git        commit / commit_time / branch / 改动文件
  criteria   每条判据：命令、退出码或可解析结果、日志路径 + sha256
  screenshots 每张图：path / bytes / sha256 / captured_at
  ci         CI run 的 run.json + jobs.json 解析结果（4 个 job 的结论）
  declarations 产出方自述（裁判一律打折）

设计原则：
  - 本脚本**不运行**耗时命令（swift test / xcodebuild）；它只核**已经落盘的日志**，
    并检查日志里必须出现的正向结果行（防"提前退出"式假绿）。
  - 任何一项"文件不存在 / 结果行缺失"，都写成 `ok=false`，不抛异常、不猜测。
  - 时间戳一律 ISO8601；screenshots 的 captured_at 用文件 mtime（下载/生成时刻）。

用法：
  python tools/dev/evidence_v3.py --round v3-M0
  python tools/dev/evidence_v3.py --round v3-M0 \
      --ci-run-json evidence/v3-M0/ci/run.json --ci-jobs-json evidence/v3-M0/ci/jobs.json
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path


def iso(ts: float) -> str:
    return datetime.fromtimestamp(ts, tz=timezone.utc).isoformat(timespec="seconds")


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def git(root: Path, *args: str) -> str:
    try:
        proc = subprocess.run(
            ["git", "-C", str(root), "-c", "core.quotepath=false", *args],
            capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=30)
    except (OSError, subprocess.TimeoutExpired):
        return ""
    return proc.stdout.strip()


def log_entry(root: Path, evidence: Path, name: str, command: str, required: list[str]) -> dict:
    path = evidence / name
    if not path.is_file():
        return {"id": name, "command": command, "ok": False,
                "reason": f"日志不存在：{path.relative_to(root)}"}
    text = path.read_text(encoding="utf-8", errors="replace")
    lines = text.splitlines()
    missing = [needle for needle in required if not re.search(needle, text)]
    matched: list[dict] = []
    for needle in required:
        found = re.search(needle, text)
        if not found:
            continue
        lineno = text[:found.start()].count("\n") + 1
        raw = lines[lineno - 1].strip() if 0 < lineno <= len(lines) else ""
        matched.append({"pattern": needle, "line": lineno, "text": raw[:200]})
    return {
        "id": name,
        "command": command,
        "ok": not missing,
        "missing_result_lines": missing,
        "matched_result_lines": matched,
        "log": str(path.relative_to(root)),
        "log_sha256": sha256(path),
        "log_mtime": iso(path.stat().st_mtime),
    }


def parse_ci(run_json: Path, jobs_json: Path) -> dict:
    if not run_json.is_file() or not jobs_json.is_file():
        return {"ok": False, "reason": "缺 CI run.json / jobs.json"}
    run = json.loads(run_json.read_text(encoding="utf-8"))
    jobs = json.loads(jobs_json.read_text(encoding="utf-8")).get("jobs", [])
    rows = [{"name": job.get("name"), "status": job.get("status"),
             "conclusion": job.get("conclusion"),
             "started_at": job.get("started_at"), "completed_at": job.get("completed_at")}
            for job in jobs]
    ok = bool(rows) and all(row["conclusion"] == "success" for row in rows)
    return {"ok": ok, "workflow": run.get("name"), "run_number": run.get("run_number"),
            "run_url": run.get("html_url"), "head_sha": run.get("head_sha"),
            "conclusion": run.get("conclusion"), "jobs": rows}


def collect_screenshots(root: Path, evidence: Path) -> list[dict]:
    shots = []
    roots = [evidence / "simulator", evidence / "device"]
    for base in roots:
        if not base.is_dir():
            continue
        for path in sorted(base.rglob("*.png")):
            shots.append({"path": str(path.relative_to(root)), "bytes": path.stat().st_size,
                          "sha256": sha256(path), "captured_at": iso(path.stat().st_mtime)})
    return shots


def device_smoke_entry(root: Path, evidence: Path) -> dict:
    """M3 真机冒烟：播放快照摘要 + 至少 3 张真机截图，缺一即红。"""
    device = evidence / "device"
    summary = device / "pull" / "snapshot-summary.json"
    shots_dir = device / "mtc-final"
    issues: list[str] = []
    payload: dict = {}
    if not summary.is_file():
        issues.append("缺 device/pull/snapshot-summary.json")
    else:
        try:
            payload = json.loads(summary.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001 - 坏文件要报红，不静默
            issues.append(f"快照摘要 JSON 解析失败：{exc}")
        if float(payload.get("position") or 0) < 3:
            issues.append("快照 position < 3s（不满足恢复条件 FR-PLAY-012）")
        if int(payload.get("queue_size") or 0) < 2:
            issues.append("快照队列 < 2（不是整列队列 FR-PLAY-003）")
        if not (payload.get("current") or {}).get("title"):
            issues.append("快照当前曲标题为空")
        if not float(payload.get("duration") or 0) > 0:
            issues.append("快照时长 <= 0")
    shots = sorted(shots_dir.glob("*.png")) if shots_dir.is_dir() else []
    if len(shots) < 3:
        issues.append(f"真机截图少于 3 张（实际 {len(shots)}）")
    ok = not issues
    return {
        "id": "device/pull/snapshot-summary.json",
        "command": ("python tools/dev/device_m3_evidence.py（HouseArrest 只读）"
                    " + tools/dev/phone_driver.py（HID 真点击/真截图）"),
        "ok": ok,
        "log": str(summary.relative_to(root)) if summary.is_file() else None,
        "log_sha256": sha256(summary) if summary.is_file() else None,
        "log_mtime": iso(summary.stat().st_mtime) if summary.is_file() else None,
        "snapshot": {key: payload.get(key) for key in
                     ("index", "position", "duration", "mode", "queue_size", "current")},
        "shots": [str(path.relative_to(root)) for path in shots],
        "missing_result_lines": issues,
    }


def device_dryrun_entry(root: Path, evidence: Path) -> dict:
    path = evidence / "device" / "dryrun-real.json"
    issues: list[str] = []
    counts: dict[str, dict] = {}
    ok = False
    if not path.is_file():
        issues.append("缺少 device/dryrun-real.json")
    else:
        try:
            report = json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001 - 坏文件要报红，不静默
            report = {}
            issues.append(f"JSON 解析失败：{exc}")
        categories = report.get("categories", [])
        names = ["favorites", "recentPlays", "searchHistory", "recognizeHistory",
                 "importedPlaylists", "downloadRecords", "settings", "companions", "playbackCache"]
        by_name = {item.get("category"): item for item in categories}
        for name in names:
            if name not in by_name:
                issues.append(f"缺类别 {name}")
        if len(categories) != len(names):
            issues.append(f"类别数 {len(categories)} != {len(names)}")
        if any(item.get("status") != "ok" for item in categories):
            issues.append("有类别 status != ok")
        downloads = by_name.get("downloadRecords", {})
        if downloads.get("filesExpected") != downloads.get("filesPresent"):
            issues.append("下载记录数 != 实际文件数")
        counts = {name: {"read": by_name.get(name, {}).get("read", 0),
                         "filesPresent": by_name.get(name, {}).get("filesPresent", 0),
                         "filesExpected": by_name.get(name, {}).get("filesExpected", 0)}
                  for name in names}
        ok = not issues
    return {
        "id": "device/dryrun-real.json",
        "command": ("swift run --package-path ios-v3/Packages/JZCoreKit MigrationDryRun "
                    "--root <v2.4.234 真机快照> --listing <真机目录清单> --prefs <真机 UserDefaults plist>"),
        "ok": ok,
        "exit_code": 0 if ok else 1,
        "log": str(path.relative_to(root)) if path.is_file() else None,
        "sha256": sha256(path) if path.is_file() else None,
        "counts": counts,
        "missing_result_lines": issues,
    }


def device_lyrics_entry(root: Path, evidence: Path) -> dict:
    """M4 真机歌词冒烟：三条正向结果（逐字/普通/点行回当前）+ 至少 3 张截图。"""
    device = evidence / "device" / "lyrics"
    summary = device / "lyrics-result.json"
    issues: list[str] = []
    payload: dict = {}
    if not summary.is_file():
        issues.append("缺 device/lyrics/lyrics-result.json")
    else:
        try:
            payload = json.loads(summary.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001 - 坏文件要报红，不静默
            issues.append(f"lyrics-result JSON 解析失败：{exc}")
        for key, label in (("wordLevel", "逐字歌"), ("plain", "普通歌"),
                           ("seekBackToCurrent", "点行 seek / 回到当前")):
            if payload.get(key) is not True:
                issues.append(f"{label} 没有正向结果（{key} != true）")
        for key in ("wordLevelLines", "plainLines"):
            if int(payload.get(key) or 0) <= 0:
                issues.append(f"{key} <= 0（没数到歌词行）")
    shots = sorted(device.glob("*.png")) if device.is_dir() else []
    if len(shots) < 3:
        issues.append(f"真机歌词截图少于 3 张（实际 {len(shots)}）")
    ok = not issues
    return {
        "id": "device/lyrics/lyrics-result.json",
        "command": ("python tools/dev/mtc_runner.py --case M4-LYR（HID 真点击 + 截图 + OCR 判据）"),
        "ok": ok,
        "log": str(summary.relative_to(root)) if summary.is_file() else None,
        "log_sha256": sha256(summary) if summary.is_file() else None,
        "log_mtime": iso(summary.stat().st_mtime) if summary.is_file() else None,
        "lyrics": payload,
        "shots": [str(path.relative_to(root)) for path in shots],
        "missing_result_lines": issues,
    }


def device_favorites_entry(root: Path, evidence: Path) -> dict:
    """M5 片 1 真机收藏冒烟：收藏/取消/重启保留 + 最近播放 + 两份数据文件。"""
    base = evidence / "device" / "favorites"
    issues: list[str] = []
    runs: dict[str, dict] = {}
    for name, minimum in (("a", 8), ("b", 2)):
        path = base / name / "manifest.json"
        if not path.is_file():
            issues.append(f"缺 {name}/manifest.json")
            continue
        try:
            payload = json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001 - 坏文件要报红，不静默
            issues.append(f"{name}/manifest.json 解析失败：{exc}")
            continue
        results = payload.get("results", [])
        failed = [row for row in results if not row.get("ok")]
        runs[name] = {"verdict": payload.get("verdict"),
                      "passed": len(results) - len(failed), "total": len(results),
                      "captured_at": payload.get("captured_at")}
        if payload.get("verdict") != "PASS":
            issues.append(f"{name} 轮 verdict != PASS")
        if len(results) < minimum:
            issues.append(f"{name} 轮判据少于 {minimum} 条（实际 {len(results)}）")
    favorites = base / "Favorites.json"
    recent = base / "RecentPlays.json"
    for path, label in ((favorites, "Favorites.json"), (recent, "RecentPlays.json")):
        if not path.is_file():
            issues.append(f"缺 {label}")
            continue
        try:
            payload = json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001
            issues.append(f"{label} 解析失败：{exc}")
            continue
        items = payload.get("payload") or []
        if not isinstance(items, list) or not items:
            issues.append(f"{label} payload 为空")
    shots = sorted(base.rglob("*.png"))
    if len(shots) < 4:
        issues.append(f"真机截图少于 4 张（实际 {len(shots)}）")
    ok = not issues
    return {
        "id": "device/favorites",
        "command": ("python tools/dev/mtc_runner.py --case M5_FAV_A / M5_FAV_B"
                    "（HID 真点击 + OCR 判据 + 真截图）；Favorites/RecentPlays 用 HouseArrest 只读 dump"),
        "ok": ok,
        "runs": runs,
        "log": str(favorites.relative_to(root)) if favorites.is_file() else None,
        "log_sha256": sha256(favorites) if favorites.is_file() else None,
        "log_mtime": iso(favorites.stat().st_mtime) if favorites.is_file() else None,
        "shots": [str(path.relative_to(root)) for path in shots],
        "missing_result_lines": issues,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--round", required=True)
    parser.add_argument("--root", default=str(Path(__file__).resolve().parents[2]))
    parser.add_argument("--ci-run-json")
    parser.add_argument("--ci-jobs-json")
    parser.add_argument("--code-sha", default=None,
                        help="被验代码的 commit（默认 HEAD）；证据提交在代码之后时用它对齐 ci.head_sha")
    args = parser.parse_args()

    root = Path(args.root).resolve()
    evidence = root / "evidence" / args.round
    evidence.mkdir(parents=True, exist_ok=True)

    head = git(root, "rev-parse", "HEAD")
    commit = args.code_sha or head
    commit_time = git(root, "log", "-1", "--format=%cI", commit) if commit else ""
    branch = git(root, "rev-parse", "--abbrev-ref", "HEAD")
    changed = [line for line in git(root, "diff", "--name-only", "origin/main...HEAD").splitlines() if line]

    criteria = [
        log_entry(root, evidence, "local-verify.txt",
                  "bash tools/dev/verify.sh",
                  [r"✔ 1/2", r"✔ 2/2", r"判据全过"]),
        log_entry(root, evidence, "gates.txt",
                  "python tools/gates/run_all.py && python tools/ios/check_pbxproj_v3.py",
                  [r"全绿：\d+ 道闸 \+ \d+ 场考试", r"pbxproj 检查通过"]),
        log_entry(root, evidence, "swift-test.txt",
                  "swift test --package-path ios-v3/Packages/JZCoreKit",
                  [r"Executed [0-9]+ tests?, with 0 failures",
                   r"Test Suite 'All tests' passed"]),
        log_entry(root, evidence / "simulator", "build/a1-drill-result.log",
                  "bash tools/dev/a1_dependency_drill.sh（CI simulator job）",
                  [r"✔ A 跨包", r"✔ B 同包", r"✔ C 同包", r"✔ D 系统框架",
                   r"A-1 演练通过"]),
    ]
    uitest = log_entry(root, evidence / "simulator", "build/v3-uitest.log",
                       "xcodebuild test（CI simulator job，全部 UI 用例 0 失败）",
                       [r"Executed [0-9]+ tests?, with 0 failures", r"TEST SUCCEEDED"])
    if args.round.startswith("v3-M2") or "log" in uitest:
        criteria.append(uitest)
    if (evidence / "device").is_dir():
        if (evidence / "device" / "dryrun-real.json").is_file():
            criteria.append(device_dryrun_entry(root, evidence))
        if (evidence / "device" / "pull" / "snapshot-summary.json").is_file():
            criteria.append(device_smoke_entry(root, evidence))
        if (evidence / "device" / "lyrics").is_dir():
            criteria.append(device_lyrics_entry(root, evidence))
        if (evidence / "device" / "favorites").is_dir():
            criteria.append(device_favorites_entry(root, evidence))
    swift = (evidence / "swift-test.txt")
    if swift.is_file():
        text = swift.read_text(encoding="utf-8", errors="replace")
        matches = re.findall(r"Executed (\d+) tests, with (\d+) failures", text)
        if matches:
            executed, failures = matches[-1]
            criteria[2]["executed"] = int(executed)
            criteria[2]["failures"] = int(failures)

    # 时间顺序铁律：日志晚于被验 commit 才算证据（防 zip DOS 时间被当本地时间，−8h 静默通过）。
    if commit_time:
        commit_dt = datetime.fromisoformat(commit_time)
        for criterion in criteria:
            stamp = criterion.get("log_mtime")
            if not stamp:
                continue
            try:
                stamp_dt = datetime.fromisoformat(stamp)
            except ValueError:
                continue
            if stamp_dt < commit_dt:
                criterion["ok"] = False
                criterion.setdefault("missing_result_lines", []).append(
                    f"日志时间 {stamp} 早于 code commit {commit_time}")

    manifest = {
        "round": args.round,
        "generated_at": iso(datetime.now(tz=timezone.utc).timestamp()),
        "git": {"commit": commit, "commit_time": commit_time, "branch": branch,
                "changed_files": changed},
        "criteria": criteria,
        "screenshots": collect_screenshots(root, evidence),
        "declarations": {
            "note": "自述，裁判一律打折：本包由 tools/dev/evidence_v3.py 生成，"
                    "只记录落盘日志/文件的哈希与正向后判据；不运行耗时命令。",
        },
    }
    if args.ci_run_json and args.ci_jobs_json:
        manifest["ci"] = parse_ci(Path(args.ci_run_json), Path(args.ci_jobs_json))

    out = evidence / "manifest.json"
    out.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"写入 {out.relative_to(root)}")
    for criterion in criteria:
        print(f"  · {criterion['id']}: ok={criterion['ok']}")
    if "ci" in manifest:
        print(f"  · ci: ok={manifest['ci']['ok']}")
    print(f"  · screenshots: {len(manifest['screenshots'])} 张")
    return 0 if all(item["ok"] for item in criteria) and manifest.get("ci", {}).get("ok", True) else 1


if __name__ == "__main__":
    sys.exit(main())
