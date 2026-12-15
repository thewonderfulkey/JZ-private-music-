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
from datetime import date, datetime, timedelta, timezone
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
        matches = list(re.finditer(needle, text))
        if not matches:
            continue
        found = matches[-1]
        lineno = text[:found.start()].count("\n") + 1
        raw = lines[lineno - 1].strip() if 0 < lineno <= len(lines) else ""
        matched.append({"pattern": needle, "line": lineno, "text": raw[:200]})
    executed = re.findall(r"Executed (\d+) tests?, with (\d+) failures", text)
    result = {
        "id": name,
        "command": command,
        "ok": not missing,
        "missing_result_lines": missing,
        "matched_result_lines": matched,
        "log": str(path.relative_to(root)),
        "log_sha256": sha256(path),
        "log_mtime": iso(path.stat().st_mtime),
    }
    if executed:
        result["executed"] = int(executed[-1][0])
        result["failures"] = int(executed[-1][1])
    return result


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


def device_downloads_entry(root: Path, evidence: Path) -> dict:
    """M5 片 2 真机下载冒烟：A/B/C/D/E/F/G 七轮 + 删除后文件消失 + 锁屏后台完成时间线。

    - 每轮 manifest 必须 verdict=PASS，判据条数达下限，且没有 ok=false；
    - F 轮 after-delete.json：左滑删除后文件真的不在了、记录 0 条（判「删除含文件」）；
    - E 轮 background-progress.json：锁屏期轮询记录。要求「下载中」与「完成」两个样本都
      落在 shot50（锁屏前的确认弹窗截图）与 shot51（唤醒后的锁屏截图）之间 ——
      即进度前进与完成发生在锁屏区间内；
    - G 轮：搜索结果长按 → 下载入口（四入口之一）。
    """
    base = evidence / "device" / "downloads"
    issues: list[str] = []
    runs: dict[str, dict] = {}
    for name, minimum in (("a", 12), ("b", 3), ("c", 6), ("d", 8),
                          ("e", 5), ("f", 3), ("g", 6)):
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
        if failed:
            issues.append(f"{name} 轮有 {len(failed)} 条判据没过")

    # 断网播本地：机主录屏（飞行模式 + 无 Wi-Fi/蜂窝，音频连续 30s+）
    offline_dir = base / "offline-playback"
    offline: dict = {}
    if not offline_dir.is_dir():
        issues.append("缺 offline-playback/（真机断网播本地录屏证据）")
    else:
        summary_path = offline_dir / "summary.json"
        recording = offline_dir / "recording.mov"
        if not summary_path.is_file():
            issues.append("缺 offline-playback/summary.json")
        elif not recording.is_file():
            issues.append("缺 offline-playback/recording.mov")
        else:
            try:
                payload = json.loads(summary_path.read_text(encoding="utf-8"))
            except Exception as exc:  # noqa: BLE001
                payload = {}
                issues.append(f"offline-playback/summary.json 解析失败：{exc}")
            network = payload.get("network_state_observed") or {}
            offline = {
                "recording": str(recording.relative_to(root)),
                "recording_sha256": sha256(recording),
                "summary_sha256": sha256(summary_path),
                "duration_seconds": payload.get("duration_seconds"),
                "audible_total_seconds": payload.get("audible_total_seconds"),
                "first_audible_seconds": payload.get("first_audible_seconds"),
                "network_state_observed": network,
                "statusbars_png": payload.get("statusbars_png"),
                "how": "tools/dev/device_offline_recording.py 重算：ffmpeg 抽帧 + 8k 单声道 RMS 包络",
            }
            if payload.get("ok") is not True:
                issues.append("offline-playback summary ok != true")
            if sha256(recording) != payload.get("source_sha256"):
                issues.append("offline-playback 录屏 sha256 与 summary 不符")
            if float(payload.get("audible_total_seconds") or 0) < 20.0:
                issues.append("offline-playback 有声总时长 < 20s")
            if network.get("airplane_mode") is not True:
                issues.append("offline-playback 未见飞行模式")

    # F：删除含文件（HouseArrest 只读 dump）
    after_delete = base / "f" / "after-delete.json"
    if not after_delete.is_file():
        issues.append("缺 f/after-delete.json（删除后文件/记录核查）")
    else:
        try:
            payload = json.loads(after_delete.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001
            payload = {}
            issues.append(f"f/after-delete.json 解析失败：{exc}")
        if payload.get("ok") is not True:
            issues.append("after-delete ok != true")
        if payload.get("file_exists") is not False:
            issues.append("删除后文件仍在（file_exists != false）")
        if payload.get("records_count") != 0:
            issues.append(f"删除后记录没清空（records_count={payload.get('records_count')}）")

    # E：锁屏期间进度前进 → 完成
    progress_path = base / "e" / "background-progress.json"
    shot_before = base / "e" / "m5dl-50-lower-quality-asks.png"
    shot_after = base / "e" / "m5dl-51-locked-done.png"
    background: dict = {}
    if not progress_path.is_file():
        issues.append("缺 e/background-progress.json（锁屏期进度时间线）")
    elif not shot_before.is_file() or not shot_after.is_file():
        issues.append("缺 e 轮锁屏前后截图（m5dl-50 / m5dl-51）")
    else:
        try:
            payload = json.loads(progress_path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001
            payload = {}
            issues.append(f"e/background-progress.json 解析失败：{exc}")
        samples = payload.get("samples") or []
        lower = shot_before.stat().st_mtime
        upper = shot_after.stat().st_mtime
        downloading = None
        completed = None
        for sample in samples:
            for record in sample.get("records") or []:
                if record.get("status") == "downloading" and downloading is None:
                    downloading = sample
                if record.get("status") == "completed" and completed is None:
                    completed = (sample, record)
        background = {"samples": len(samples),
                      "lock_shot_before": iso(lower), "lock_shot_after": iso(upper),
                      "shot_before": str(shot_before.relative_to(root)),
                      "shot_after": str(shot_after.relative_to(root))}
        if downloading is None:
            issues.append("锁屏期时间线里没有「下载中」样本")
        else:
            background["downloading_at"] = downloading.get("host_time")
        if completed is None:
            issues.append("锁屏期时间线里没有「完成」样本")
        else:
            sample, record = completed
            background["completed_at"] = sample.get("host_time")
            background["receivedBytes"] = record.get("receivedBytes")
            background["expectedBytes"] = record.get("expectedBytes")
            if record.get("receivedBytes") != record.get("expectedBytes"):
                issues.append("完成样本 receivedBytes != expectedBytes")
            stamp = datetime.fromisoformat(sample["host_time"]).timestamp()
            if not (lower <= stamp <= upper):
                issues.append("完成样本不在锁屏前后两张截图之间（不能证明锁屏期完成）")
        if downloading is not None and completed is not None:
            started = datetime.fromisoformat(downloading["host_time"]).timestamp()
            finished = datetime.fromisoformat(completed[0]["host_time"]).timestamp()
            if started > finished:
                issues.append("进度时间线顺序异常：下载中晚于完成")

    shots = sorted(base.rglob("*.png"))
    if len(shots) < 24:
        issues.append(f"真机下载截图少于 24 张（实际 {len(shots)}）")
    ok = not issues
    favorites = base / "f" / "after-delete.json"
    return {
        "id": "device/downloads",
        "command": ("python tools/dev/mtc_runner.py --case M5_DL_A/B/C/D/E/F/G"
                    "（HID 真点击 + OCR 判据 + 真截图）；删除后/锁屏期用 HouseArrest 只读 dump"),
        "ok": ok,
        "runs": runs,
        "after_delete": {"json": str(favorites.relative_to(root)) if favorites.is_file() else None,
                         "sha256": sha256(favorites) if favorites.is_file() else None},
        "background": background,
        "offline_playback": offline,
        "notification_observed": False,
        "notification_note": "锁屏截图未见 App 完成通知；需求口径「通知权限可拒不影响」，"
                            "完成以记录时间线为准，不因通知缺失判红",
        "shots": [str(path.relative_to(root)) for path in shots],
        "missing_result_lines": issues,
    }


def device_import_entry(root: Path, evidence: Path) -> dict:
    """M5 片 3 真机导入/写回冒烟（FR-LIB-001~008 + FR-DATA-004）。

    - 每轮 manifest 必须 verdict=PASS，判据条数达下限，且没有 ok=false；
    - writeback-proof.json：真机写回后 AFC 拉回的文件，音频体 sha256 与写回前 fixture
      **逐字节相等**，且第三方解码器（ffmpeg）能读出写进去的歌名/歌手/专辑；
    - 截图数量下限（防止只跑判据不留图）。
    """
    base = evidence / "device" / "import"
    issues: list[str] = []
    runs: dict[str, dict] = {}
    minimums = (("a", 10), ("b", 3), ("q", 4), ("q2", 2), ("c", 5), ("d", 5), ("e", 5),
                ("f", 2), ("g", 4), ("h", 3), ("i", 4), ("c2", 10))
    for name, minimum in minimums:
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
        if failed:
            issues.append(f"{name} 轮有 {len(failed)} 条判据没过")

    proof_path = base / "writeback-proof.json"
    proof: dict = {}
    if not proof_path.is_file():
        issues.append("缺 writeback-proof.json（真机写回后 AFC 拉回的音频体/第三方读标签取证）")
    else:
        try:
            payload = json.loads(proof_path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001
            payload = {}
            issues.append(f"writeback-proof.json 解析失败：{exc}")
        checks = payload.get("checks") or {}
        body = payload.get("audio_body") or {}
        tags = payload.get("third_party_tags") or {}
        proof = {
            "verdict": payload.get("verdict"),
            "audio_body_unchanged": body.get("unchanged"),
            "fixture_sha256": body.get("fixture_sha256"),
            "writeback_sha256": body.get("writeback_sha256"),
            "third_party_tool": tags.get("tool"),
            "third_party_title": tags.get("title"),
            "third_party_artist": tags.get("artist"),
            "checks": checks,
            "sha256": sha256(proof_path),
        }
        if payload.get("verdict") != "PASS":
            issues.append("writeback-proof verdict != PASS")
        if not checks.get("audio_body_unchanged"):
            issues.append("写回后音频体与写回前不相等")
        if not checks.get("third_party_can_read"):
            issues.append("第三方解码器读不了写回后的文件")
        if not (checks.get("title_matches") and checks.get("artist_matches")):
            issues.append("第三方读到的歌名/歌手与写回值不一致")

    shots = sorted(base.rglob("*.png"))
    if len(shots) < 15:
        issues.append(f"真机导入截图少于 15 张（实际 {len(shots)}）")

    # ── 存储自检清理前后（旧版未迁移 688 首不得被误删）──
    storage: dict = {}
    before_path = base / "i" / "storage-before.json"
    after_path = base / "i" / "storage-after.json"
    if not (before_path.is_file() and after_path.is_file()):
        issues.append("缺 i/storage-before.json 或 i/storage-after.json")
    else:
        try:
            before = json.loads(before_path.read_text(encoding="utf-8"))
            after = json.loads(after_path.read_text(encoding="utf-8"))
            orphan_bytes = 2 * 1024 * 1024
            checks = {
                "seeds_before_present": all(before.get("seeds_present", {}).values()),
                "seeds_after_gone": not any(after.get("seeds_present", {}).values()),
                "legacy_before_intact": before.get("legacy_files_present") == before.get(
                    "legacy_record_count") and (before.get("legacy_record_count") or 0) >= 100,
                "legacy_after_intact": after.get("legacy_files_present") == before.get(
                    "legacy_record_count"),
                "new_records_kept": after.get("new_record_count") == before.get(
                    "new_record_count") and after.get("new_record_titles") == before.get(
                    "new_record_titles"),
                "trash_cleared": (before.get("trash_bytes") or 0) > 0 and after.get(
                    "trash_bytes") == 0,
                "only_orphan_removed": (before.get("music_file_count", 0) - after.get(
                    "music_file_count", 0)) == 1,
                "music_bytes_delta_only_orphan": (
                    before.get("directory_bytes", {}).get("Download/Music", 0)
                    - after.get("directory_bytes", {}).get("Download/Music", 0)) == orphan_bytes,
            }
            storage = {
                "checks": checks,
                "before": {k: before.get(k) for k in
                           ("music_file_count", "legacy_record_count", "legacy_files_present",
                            "new_record_count", "trash_bytes")},
                "after": {k: after.get(k) for k in
                          ("music_file_count", "legacy_record_count", "legacy_files_present",
                           "new_record_count", "trash_bytes")},
                "sha256_before": sha256(before_path),
                "sha256_after": sha256(after_path),
            }
            for name, ok in checks.items():
                if not ok:
                    issues.append(f"存储自检安全检查未过：{name}")
        except Exception as exc:  # noqa: BLE001
            issues.append(f"存储自检快照解析失败：{exc}")

    # ── 真歌重新匹配：自动匹配命中 + 手填歌名锁定未被覆盖 ──
    rematch: dict = {}
    c2_path = base / "c2" / "after-rematch-record.json"
    if not c2_path.is_file():
        issues.append("缺 c2/after-rematch-record.json（真歌重新匹配后的记录）")
    else:
        try:
            record = json.loads(c2_path.read_text(encoding="utf-8"))
            checks = {
                "title_locked": record.get("title") == "晴天X",
                "auto_matched": record.get("source") == "auto-matched",
                "has_matched_id": bool(record.get("matchedID")),
                "lock_contains_title": "title" in (record.get("locked") or []),
                "matched_platform_recognized": record.get("matchedPlatform") in (
                    "qq", "kugou", "kuwo", "netease"),
            }
            rematch = {"checks": checks, "record": record, "sha256": sha256(c2_path)}
            for name, ok in checks.items():
                if not ok:
                    issues.append(f"真歌重新匹配锁定检查未过：{name}")
        except Exception as exc:  # noqa: BLE001
            issues.append(f"c2/after-rematch-record.json 解析失败：{exc}")

    # ── 批量写回两首（G 轮）：两首都被写回且音频体不变 ──
    batch: list[dict] = []
    batch_fixtures = {2: "jzimp-02-导入测试二.mp3", 3: "jzimp-03-导入测试三.mp3"}
    for index in (2, 3):
        proof_file = base / "g" / f"writeback-proof-{index}.json"
        if not proof_file.is_file():
            issues.append(f"缺 g/writeback-proof-{index}.json")
            continue
        try:
            payload = json.loads(proof_file.read_text(encoding="utf-8"))
            checks = payload.get("checks") or {}
            fixture_path = root / "tools" / "dev" / "import-fixtures" / batch_fixtures[index]
            fixture_size = fixture_path.stat().st_size if fixture_path.is_file() else 0
            remote_size = (payload.get("file") or {}).get("bytes") or 0
            file_rewritten = fixture_size > 0 and remote_size > 0 and remote_size != fixture_size
            ok = (payload.get("verdict") == "PASS"
                  and checks.get("audio_body_unchanged")
                  and checks.get("third_party_can_read")
                  and checks.get("title_matches")
                  and checks.get("artist_matches")
                  and checks.get("album_matches")
                  and file_rewritten)
            batch.append({"index": index, "ok": bool(ok), "title": payload.get(
                "third_party_tags", {}).get("title"), "fixture_bytes": fixture_size,
                "writeback_bytes": remote_size, "sha256": sha256(proof_file)})
            if not ok:
                issues.append(f"g/writeback-proof-{index}.json 未证明批量写回成功/音频体不变/文件已重写")
        except Exception as exc:  # noqa: BLE001
            issues.append(f"g/writeback-proof-{index}.json 解析失败：{exc}")

    # ── 补全队列真机重启续跑（Q 轮）──
    completion: dict = {}
    try:
        q_before = json.loads((base / "q" / "queue-before.json").read_text(encoding="utf-8"))
        q_run = json.loads((base / "q" / "queue-after-run.json").read_text(encoding="utf-8"))
        q_relaunch = json.loads((base / "q" / "queue-after-relaunch.json").read_text(
            encoding="utf-8"))
        checks = {
            "before_5_pending_attempt0": len(q_before) == 5 and all(
                t.get("stage") == "pending" and t.get("attempts") == 0 for t in q_before),
            "after_run_5_pending_attempt1": len(q_run) == 5 and all(
                t.get("stage") == "pending" and t.get("attempts") == 1 for t in q_run),
            "after_relaunch_persisted": len(q_relaunch) == 5 and all(
                t.get("stage") == "pending" and t.get("attempts") == 1 for t in q_relaunch),
        }
        completion = {"checks": checks,
                      "sha256_before": sha256(base / "q" / "queue-before.json"),
                      "sha256_run": sha256(base / "q" / "queue-after-run.json"),
                      "sha256_relaunch": sha256(base / "q" / "queue-after-relaunch.json")}
        for name, ok in checks.items():
            if not ok:
                issues.append(f"补全队列重启续跑检查未过：{name}")
    except Exception as exc:  # noqa: BLE001
        issues.append(f"补全队列快照缺失/解析失败：{exc}")

    # ── C 轮：编辑后记录里锁定已落盘且不再伪造封面旁车 ──
    edit_lock: dict = {}
    c_path = base / "c" / "after-edit-record.json"
    if c_path.is_file():
        try:
            record = json.loads(c_path.read_text(encoding="utf-8"))
            checks = {
                "title_edited": record.get("title") == "导入测试一X",
                "title_locked": "title" in (record.get("locked") or []),
                "cover_not_fabricated": record.get("coverURL") is None,
            }
            edit_lock = {"checks": checks, "sha256": sha256(c_path)}
            for name, ok in checks.items():
                if not ok:
                    issues.append(f"编辑/锁定检查未过：{name}")
        except Exception as exc:  # noqa: BLE001
            issues.append(f"c/after-edit-record.json 解析失败：{exc}")

    # ── F 轮：wav 只写旁车 + wav 文件本身 sha256 不变 ──
    wav_sidecar: dict = {}
    f_sidecar = base / "f" / "sidecar.json"
    f_hash = base / "f" / "wav-hash.json"
    fixture_wav = root / "tools" / "dev" / "import-fixtures" / "jzimp-05-旁车测试一.wav"
    if not (f_sidecar.is_file() and f_hash.is_file()):
        issues.append("缺 f/sidecar.json 或 f/wav-hash.json")
    else:
        try:
            sidecar = json.loads(f_sidecar.read_text(encoding="utf-8"))
            hashes = json.loads(f_hash.read_text(encoding="utf-8"))
            remote_wav = hashes.get("Download/Music/未知歌手 - 【AAA】jzimp-jzimp-05-旁车测试一.wav") or {}
            checks = {
                "sidecar_written": "sidecar-lyric-test" in (sidecar.get("text") or ""),
                "wav_unchanged": bool(fixture_wav.is_file()
                                      and remote_wav.get("sha256") == sha256(fixture_wav)),
            }
            wav_sidecar = {"checks": checks, "sidecar_sha256": sidecar.get("sha256"),
                           "remote_wav": remote_wav,
                           "fixture_wav_sha256": sha256(fixture_wav)
                           if fixture_wav.is_file() else None}
            for name, ok in checks.items():
                if not ok:
                    issues.append(f"wav 旁车取证未过：{name}")
        except Exception as exc:  # noqa: BLE001
            issues.append(f"wav 旁车取证解析失败：{exc}")

    # ── H 轮：本地与在线同一首去重（已有在线来源的记录，导入同歌被跳过，记录数不变）──
    dedupe: dict = {}
    h_records_path = base / "h" / "records-after.json"
    if not h_records_path.is_file():
        issues.append("缺 h/records-after.json")
    else:
        try:
            payload = json.loads(h_records_path.read_text(encoding="utf-8"))
            checks = {
                "record_count_stays_6": payload.get("count") == 6,
                "existing_online_song_kept": "你比从前快乐" in (payload.get("titles") or []),
                "existing_song_is_network_origin": "你比从前快乐" in (
                    payload.get("network_origin_titles") or []),
            }
            dedupe = {"checks": checks, "count": payload.get("count"),
                      "sha256": sha256(h_records_path)}
            for name, ok in checks.items():
                if not ok:
                    issues.append(f"本地去重取证未过：{name}")
        except Exception as exc:  # noqa: BLE001
            issues.append(f"h/records-after.json 解析失败：{exc}")

    # ── A 轮：导入后暂存目录为空（不残留）──
    staging_clean: dict = {}
    a_snap = base / "a" / "after-import.json"
    if a_snap.is_file():
        try:
            snap = json.loads(a_snap.read_text(encoding="utf-8"))
            ok = snap.get("directory_files", {}).get("Cache/ImportStaging") == 0
            staging_clean = {"staging_files": snap.get("directory_files", {}).get(
                "Cache/ImportStaging"), "ok": ok, "sha256": sha256(a_snap)}
            if not ok:
                issues.append("A 轮导入后 Cache/ImportStaging 仍有残留")
        except Exception as exc:  # noqa: BLE001
            issues.append(f"a/after-import.json 解析失败：{exc}")

    return {
        "id": "device/import",
        "command": ("python tools/dev/mtc_runner.py --case M5_IMP_A/B/Q/Q2/C/D/E/F/G/H/I/C2"
                    "（HID 真点击 + OCR 判据 + 真截图）；写回/去重/队列/存储自检用 HouseArrest 只读拉回核对"),
        "ok": not issues,
        "runs": runs,
        "import_staging": staging_clean,
        "writeback_proof": proof,
        "batch_writeback_proofs": batch,
        "storage_audit": storage,
        "real_song_rematch": rematch,
        "completion_queue": completion,
        "edit_lock": edit_lock,
        "wav_sidecar": wav_sidecar,
        "dedupe": dedupe,
        "shots": [str(path.relative_to(root)) for path in shots],
        "missing_result_lines": issues,
    }


DISCOVER_SECTION_FILES = {
    "artists": "section-artists.json",
    "newReleases": "section-newReleases.json",
    "kuwoHot": "section-kuwoHot.json",
    "playlistSquare": "section-playlistSquare.json",
}


def device_discover_entry(root: Path, evidence: Path) -> dict:
    """M6 片 1 发现页真机走查（FR-HOME-001~014 的 S1 部分 / S1-1~S1-14 / S1-17）。"""
    base = evidence / "device" / "discover"
    issues: list[str] = []
    runs: dict[str, dict] = {}
    minimums = {
        "probe": 0, "d1": 8, "d2": 8, "d3": 5, "d3b": 5, "d4": 5, "d4b": 5,
        "d5_offline": 5, "d5_online": 5, "d6": 6, "d7": 6, "d8": 10, "d9": 10,
        "d10": 8, "d11": 7, "cleanup": 4,
    }
    for name, minimum in minimums.items():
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
        if failed:
            issues.append(f"{name} 轮有 {len(failed)} 条判据没过：{failed[0].get('id')}")

    def snap(relative: str) -> dict:
        path = base / relative
        if not path.is_file():
            issues.append(f"缺 device/discover/{relative}")
            return {}
        try:
            return json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001
            issues.append(f"device/discover/{relative} 解析失败：{exc}")
            return {}

    pre = snap("pre/snapshot.json")
    d1 = snap("d1/snapshot.json")
    d2 = snap("d2/snapshot.json")
    d3 = snap("d3/snapshot.json")
    d3b = snap("d3b/snapshot.json")
    d4_before = snap("d4/before.json")
    d4_after = snap("d4/after.json")
    d4b = snap("d4b/snapshot.json")
    rewrite = snap("d5/rewrite.json")
    d5_offline = snap("d5_offline/snapshot.json")
    d5_online = snap("d5_online/snapshot.json")
    d6_cmp = snap("d6/source-compare-kuwoHot.json")
    d7_cmp = snap("d7/source-compare-latest.json")
    kuwo_meta = snap("source/kuwoHot-meta.json")
    latest_meta = snap("source/latest-meta.json")
    d8 = snap("d8/snapshot.json")
    d9 = snap("d9/snapshot.json")
    d10 = snap("d10/snapshot.json")
    d11 = snap("d11/snapshot.json")
    cleanup = snap("cleanup/clean-cache.json")
    post = snap("post/snapshot.json")

    def cache(s: dict) -> dict:
        return s.get("discover_cache") or {}

    def sections(s: dict) -> dict:
        return s.get("sections") or {}

    def section(s: dict, key: str) -> dict:
        item = sections(s).get(key)
        return item if isinstance(item, dict) else {}

    def images(s: dict) -> dict:
        return s.get("images_cache") or {}

    def url_cache(s: dict) -> dict:
        return s.get("url_cache") or {}

    def data(s: dict) -> dict:
        return s.get("data") or {}

    def fav(s: dict) -> list[str]:
        return sorted(((data(s).get("favorites") or {}).get("titles") or []))

    def recent_count(s: dict):
        return (data(s).get("recent_plays") or {}).get("count")

    def search_count(s: dict):
        return (data(s).get("search_history") or {}).get("count")

    def appearance(s: dict):
        return data(s).get("appearance")

    def legacy(s: dict) -> dict:
        return s.get("legacy") or {}

    def sec_sha(s: dict, key: str):
        return section(s, key).get("sha256")

    def sec_saved(s: dict, key: str):
        return section(s, key).get("saved_at")

    def sec_day(s: dict, key: str):
        return section(s, key).get("day")

    def sec_count(s: dict, key: str):
        return section(s, key).get("count")

    keys = tuple(DISCOVER_SECTION_FILES.keys())
    pre_fav = fav(pre)
    pre_legacy = legacy(pre)
    files_d8 = [str(f.get("name", "")) for f in (cache(d8).get("files") or []) if isinstance(f, dict)]
    files_d9 = [str(f.get("name", "")) for f in (cache(d9).get("files") or []) if isinstance(f, dict)]
    today = str(d5_offline.get("host_today") or d5_online.get("host_today") or "")
    yesterday = (date.fromisoformat(today) - timedelta(days=1)).isoformat() if today else ""
    rewrite_shas = {str(item.get("name")): item.get("new_sha256")
                    for item in (rewrite.get("files") or []) if isinstance(item, dict)}

    checks = {
        # 基线
        "pre_no_discover_cache": pre and not cache(pre).get("exists"),
        "pre_no_image_cache": pre and not images(pre).get("exists"),
        "pre_no_url_cache": pre and not url_cache(pre).get("exists"),
        # D1 断网无缓存：不写缓存、不造假数据、旧数据未动
        "d1_no_cache_written": bool(d1) and not cache(d1).get("exists")
        and not images(d1).get("exists"),
        "d1_data_unchanged": bool(d1) and fav(d1) == pre_fav
        and recent_count(d1) == 0 and search_count(d1) == 0,
        "d1_no_url_cache": bool(d1) and not url_cache(d1).get("exists"),
        "d1_legacy_unchanged": bool(d1) and legacy(d1) == pre_legacy,
        # D2 在线首载：四块今日缓存 + 真实条数 + 图片落盘
        "d2_all_sections_today": bool(d2) and cache(d2).get("all_sections_today") is True,
        "d2_counts": bool(d2) and sec_count(d2, "kuwoHot") == 100
        and sec_count(d2, "newReleases") == 100
        and sec_count(d2, "artists") == 30
        and sec_count(d2, "playlistSquare") == 30,
        "d2_images_loaded": bool(d2) and (images(d2).get("file_count") or 0) > 0,
        "d2_no_url_cache": bool(d2) and not url_cache(d2).get("exists"),
        "d2_data_unchanged": bool(d2) and fav(d2) == pre_fav
        and legacy(d2) == pre_legacy,
        # D3 同日第二启：缓存没被重写（零请求）
        "d3_sections_not_rewritten": bool(d3) and all(
            sec_sha(d3, key) == sec_sha(d2, key) and sec_saved(d3, key) == sec_saved(d2, key)
            for key in keys),
        "d3_all_sections_today": bool(d3) and cache(d3).get("all_sections_today") is True,
        # D3B 同日离线第二启：仍用缓存、不重写
        "d3b_offline_uses_cache": bool(d3b) and cache(d3b).get("all_sections_today") is True
        and all(sec_sha(d3b, key) == sec_sha(d2, key) for key in keys),
        # D4 下拉刷新：强制重取（四块 savedAt 均变）、条数稳定
        "d4_refresh_rewrote_all": bool(d4_before) and bool(d4_after) and all(
            sec_saved(d4_after, key) != sec_saved(d4_before, key) for key in keys),
        "d4_counts_stable": bool(d4_before) and bool(d4_after) and all(
            sec_count(d4_after, key) == sec_count(d4_before, key) for key in keys),
        # D4B 离线刷新失败：失败不重写缓存
        "d4b_failure_kept_cache": bool(d4b) and all(
            sec_sha(d4b, key) == sec_sha(d4_after, key) for key in keys),
        # D5 跨天：旧日缓存注入 → 离线保留旧内容（day 仍昨日、sha 未变）→ 在线重取回今日
        "d5_rewrite_ok": bool(rewrite.get("ok")) and rewrite.get("new_day") == yesterday
        and yesterday != "",
        "d5_offline_old_day": bool(d5_offline) and all(
            sec_day(d5_offline, key) == yesterday
            and sec_sha(d5_offline, key) == rewrite_shas.get(DISCOVER_SECTION_FILES[key])
            for key in keys),
        "d5_online_refetched": bool(d5_online) and cache(d5_online).get("all_sections_today") is True
        and all(sec_saved(d5_online, key) != sec_saved(d5_offline, key) for key in keys),
        # D6/D7 源顺序对照
        "source_meta_ok": bool(kuwo_meta.get("ok")) and bool(latest_meta.get("ok")),
        "d6_kuwo_order_equal": bool(d6_cmp.get("order_equal"))
        and (d6_cmp.get("compared") or 0) >= 21 and (d6_cmp.get("actual_count") or 0) == 100,
        "d7_latest_order_equal": bool(d7_cmp.get("order_equal"))
        and (d7_cmp.get("compared") or 0) >= 21 and (d7_cmp.get("actual_count") or 0) == 100,
        # D8/D9 详情缓存
        "d8_detail_cache": any(name.startswith("playlist-") for name in files_d8)
        and any(name.startswith("square-new") for name in files_d8)
        and cache(d8).get("all_sections_today") is True,
        "d9_artist_caches": any(name.startswith("artists-") for name in files_d9)
        and any(name.startswith("artist-") for name in files_d9),
        "d9_category_caches": len([
            name for name in files_d9
            if name.startswith("artists-") and name.endswith("-hot-p1.json")
            and name not in ("artists-all-hot-p1.json",)]) >= 5,
        "d9_z_prefix_cache": "artists-all-Z-p1.json" in files_d9,
        # D10/D11 最近清空、搜索历史、外观复原
        "d10_recent_cleared": bool(d10) and recent_count(d10) == 0,
        "d10_search_recorded": bool(d10) and (search_count(d10) or 0) >= 1,
        "d10_favorites_unchanged": bool(d10) and fav(d10) == pre_fav,
        "d11_appearance_system": bool(d11) and appearance(d11) == "system",
        # 清理与收尾
        "cleanup_cache_removed": bool(cleanup.get("ok")),
        "post_cache_absent": bool(post) and not cache(post).get("exists")
        and not images(post).get("exists"),
        "post_recent_clear": bool(post) and recent_count(post) == 0,
        "post_search_clear": bool(post) and search_count(post) == 0,
        "post_favorites_unchanged": bool(post) and fav(post) == pre_fav,
        "post_legacy_unchanged": bool(post) and legacy(post) == pre_legacy,
        "post_appearance_system": bool(post) and appearance(post) == "system",
    }
    for name, ok in checks.items():
        if not ok:
            issues.append(f"发现页真机检查未过：{name}")

    shots = sorted(base.rglob("*.png"))
    if len(shots) < 40:
        issues.append(f"真机发现页截图少于 40 张（实际 {len(shots)}）")

    captured = [run["captured_at"] for run in runs.values() if run.get("captured_at")]
    return {
        "id": "device/discover",
        "command": "tools/dev/mtc_runner.py（M6_DISC_*）+ device_discover_evidence.py（HouseArrest 只读/受控全缓存）",
        "ok": not issues,
        "issues": issues,
        "runs": runs,
        "checks": checks,
        "source_compare": {"kuwoHot": d6_cmp, "latest": d7_cmp},
        "source_meta": {"kuwoHot": kuwo_meta, "latest": latest_meta},
        "cache": {"d2": cache(d2), "d3": cache(d3), "d5_online": cache(d5_online)},
        "pre": {"favorites": pre_fav, "legacy": pre_legacy, "host_today": today},
        "post": {"favorites": fav(post), "legacy": legacy(post),
                 "recent": recent_count(post), "search": search_count(post),
                 "appearance": appearance(post)},
        "first_captured_at": min(captured) if captured else None,
        "last_captured_at": max(captured) if captured else None,
        "shots": [str(path.relative_to(root)) for path in shots],
    }


def device_settings_entry(root: Path, evidence: Path) -> dict:
    """M5 片 4 真机设置页走查（FR-SET-001~014 / FR-APP-011 / FR-PLAY-011 / FR-SET-004）。"""
    base = evidence / "device" / "settings"
    issues: list[str] = []
    runs: dict[str, dict] = {}
    minimums = (("a", 30), ("b1", 8), ("b2", 8), ("c1", 6), ("c2", 14),
                ("d1", 15), ("d2", 3), ("d3", 12), ("e1", 10), ("e2", 1),
                ("f1", 6), ("f2", 4), ("f3", 4))
    for name, minimum in minimums:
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
        if failed:
            issues.append(f"{name} 轮有 {len(failed)} 条判据没过")

    def snap(name: str) -> dict:
        path = base / name / "snapshot.json"
        if not path.is_file():
            issues.append(f"缺 {name}/snapshot.json")
            return {}
        try:
            return json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001
            issues.append(f"{name}/snapshot.json 解析失败：{exc}")
            return {}

    def values(snapshot: dict) -> dict:
        return ((snapshot.get("settings") or {}).get("values") or {})

    def launch(snapshot: dict) -> dict:
        return ((snapshot.get("launch_state") or {}).get("payload") or {})

    def fav_titles(snapshot: dict) -> list[str]:
        return sorted((snapshot.get("favorites") or {}).get("titles") or [])

    def cache_entries(snapshot: dict) -> list[str]:
        return ((snapshot.get("playback_cache") or {}).get("files") or [])

    pre, post = snap("pre"), snap("post")
    b1, b2 = snap("b1"), snap("b2")
    c1, c2 = snap("c1"), snap("c2")
    d1, d2, d3 = snap("d1"), snap("d2"), snap("d3")
    e1, e2 = snap("e1"), snap("e2")
    f1, f2 = snap("f1"), snap("f2")

    pre_fav = fav_titles(pre)
    pre_legacy = pre.get("legacy") or {}
    post_legacy = post.get("legacy") or {}
    pre_export_names = {
        str(item.get("name", "")) for item in (pre.get("exports") or [])
        if isinstance(item, dict) and item.get("name")}
    e1_export_names = {
        str(item.get("name", "")) for item in (e1.get("exports") or [])
        if isinstance(item, dict) and item.get("name")}
    post_export_names = {
        str(item.get("name", "")) for item in (post.get("exports") or [])
        if isinstance(item, dict) and item.get("name")}
    pre_existing_exports = {
        name for name in pre_export_names if not name.startswith("favorites-")}
    c1_files = cache_entries(c1)
    checks = {
        "b1_appearance_dark_persisted": values(b1).get("appearance") == "dark",
        "b1_home_is_clean": launch(b1).get("cleanExit") is True
        and launch(b1).get("stage") == "ready",
        "b2_appearance_system_restored": values(b2).get("appearance") == "system",
        "c1_playback_cache_written": len([f for f in c1_files if not f.endswith(".json")]) >= 1
        and len([f for f in c1_files if f.endswith(".json")]) >= 1,
        "c1_lyrics_cache_written": (c1.get("lyrics_cache") or {}).get("count", 0) >= 1,
        "c2_playback_cache_cleared": cache_entries(c2) == [],
        "c2_lyrics_cache_cleared": (c2.get("lyrics_cache") or {}).get("count") == 0,
        "c2_font_restored_system": values(c2).get("lyricFont") == "system",
        "d1_switches_and_recognize_written": (
            values(d1).get("carAutoPlay") is False
            and values(d1).get("wifiOnlyDownload") is False
            and values(d1).get("backgroundDownload") is False
            and values(d1).get("recognizeSeconds") == 20),
        "d2_switches_and_recognize_restored": (
            values(d2).get("carAutoPlay") is True
            and values(d2).get("wifiOnlyDownload") is True
            and values(d2).get("backgroundDownload") is True
            and values(d2).get("recognizeSeconds") == 12),
        "d3_data_cleared": (
            (d3.get("search_history") or {}).get("count") == 0
            and (d3.get("recent_plays") or {}).get("count") == 0
            and (d3.get("recognize_history") or {}).get("count") == 0),
        "d3_favorites_untouched": fav_titles(d3) == pre_fav,
        "e1_icloud_off_persisted": values(e1).get("iCloudBackup") is False,
        "e1_favorite_added": (
            len(fav_titles(e1)) == len(pre_fav) + 1
            and all(title in fav_titles(e1) for title in pre_fav)),
        "e1_export_created": any(
            str(item.get("name", "")).startswith("favorites-")
            and str(item.get("name", "")) not in pre_export_names
            for item in (e1.get("exports") or []) if isinstance(item, dict)),
        "e1_existing_exports_kept": all(
            name in e1_export_names for name in pre_existing_exports),
        "e2_favorites_restored": fav_titles(e2) == pre_fav,
        "f1_normal_background_is_clean": launch(f1).get("cleanExit") is True
        and launch(f1).get("stage") == "ready",
        "f2_after_relaunch_is_not_clean": launch(f2).get("cleanExit") is False
        and launch(f2).get("stage") == "ready",
    }
    for name, ok in checks.items():
        if not ok:
            issues.append(f"设置页真机检查未过：{name}")

    proof_path = base / "e1" / "export-proof.json"
    proof: dict = {}
    if not proof_path.is_file():
        issues.append("缺 e1/export-proof.json（导出收藏 vs Data/Favorites.json 逐字节核对）")
    else:
        try:
            payload = json.loads(proof_path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001
            payload = {}
            issues.append(f"e1/export-proof.json 解析失败：{exc}")
        proof = {"ok": payload.get("ok"), "export_name": payload.get("export_name"),
                 "bytes_equal": payload.get("bytes_equal"),
                 "sha256_equal": payload.get("sha256_equal"),
                 "source": payload.get("source"), "export": payload.get("export"),
                 "sha256": sha256(proof_path)}
        if not (payload.get("ok") and payload.get("bytes_equal")
                and payload.get("sha256_equal")):
            issues.append("导出收藏数据与 Data/Favorites.json 不是逐字节相等")

    cleanup_checks = {
        "post_favorites_restored": fav_titles(post) == pre_fav,
        "post_search_recent_recognize_zero": (
            (post.get("search_history") or {}).get("count") == 0
            and (post.get("recent_plays") or {}).get("count") == 0
            and (post.get("recognize_history") or {}).get("count") == 0),
        "post_caches_empty": cache_entries(post) == []
        and (post.get("lyrics_cache") or {}).get("count") == 0,
        "post_exports_cleaned": all(
            not name.startswith("favorites-") for name in post_export_names)
        and post_export_names == pre_existing_exports,
        "post_settings_defaults": (
            values(post).get("appearance") == "system"
            and values(post).get("lyricFont") == "system"
            and values(post).get("recognizeSeconds") == 12
            and values(post).get("wifiOnlyDownload") is True
            and values(post).get("backgroundDownload") is True
            and values(post).get("carAutoPlay") is True
            and values(post).get("iCloudBackup") is False),
        "legacy_downloads_unchanged": (
            pre_legacy.get("downloads_sha256") is not None
            and pre_legacy.get("downloads_sha256") == post_legacy.get("downloads_sha256")),
        "legacy_files_unchanged": (
            (pre_legacy.get("file_counts") or {}).get("Download/Music")
            == (post_legacy.get("file_counts") or {}).get("Download/Music")
            and ((pre_legacy.get("file_counts") or {}).get("Download/Music") or 0) >= 100),
    }
    for name, ok in cleanup_checks.items():
        if not ok:
            issues.append(f"走查清理/旧数据安全未过：{name}")

    shots = sorted(base.rglob("*.png"))
    if len(shots) < 20:
        issues.append(f"真机设置页截图少于 20 张（实际 {len(shots)}）")

    return {
        "id": "device/settings",
        "command": "tools/dev/mtc_runner.py（M5_SET_*）+ device_settings_evidence.py（HouseArrest 只读）",
        "ok": not issues,
        "issues": issues,
        "runs": runs,
        "checks": {**checks, **cleanup_checks},
        "export_proof": proof,
        "pre": {"favorites": pre_fav, "legacy": pre_legacy,
                "appearance": values(pre).get("appearance"),
                "heartbeat_old_share": values(pre).get("heartbeatOldShare")},
        "post": {"favorites": fav_titles(post), "legacy": post_legacy,
                 "settings": values(post)},
        "shots": [str(path.relative_to(root)) for path in shots],
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--round", required=True)
    parser.add_argument("--root", default=str(Path(__file__).resolve().parents[2]))
    parser.add_argument("--ci-run-json")
    parser.add_argument("--ci-jobs-json")
    parser.add_argument("--code-sha", default=None,
                        help="被验代码的 commit（默认 HEAD）；证据提交在代码之后时用它对齐 ci.head_sha")
    parser.add_argument("--device-slices", default="",
                        help="只收这些真机证据子目录（逗号分隔：favorites,downloads）；"
                             "空 = 全收。片 1 的收藏真机证据已在 judge.md 审过，"
                             "片 2 证据包只收 downloads，否则时间顺序闸会把它判成旧证据")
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
    slices = {item.strip() for item in args.device_slices.split(",") if item.strip()}

    def want(slice_name: str) -> bool:
        return not slices or slice_name in slices

    if (evidence / "device").is_dir():
        if (evidence / "device" / "dryrun-real.json").is_file() and want("dryrun"):
            criteria.append(device_dryrun_entry(root, evidence))
        if (evidence / "device" / "pull" / "snapshot-summary.json").is_file() and want("smoke"):
            criteria.append(device_smoke_entry(root, evidence))
        if (evidence / "device" / "lyrics").is_dir() and want("lyrics"):
            criteria.append(device_lyrics_entry(root, evidence))
        if (evidence / "device" / "favorites").is_dir() and want("favorites"):
            criteria.append(device_favorites_entry(root, evidence))
        if (evidence / "device" / "downloads").is_dir() and want("downloads"):
            criteria.append(device_downloads_entry(root, evidence))
        if (evidence / "device" / "import").is_dir() and want("import"):
            criteria.append(device_import_entry(root, evidence))
        if (evidence / "device" / "settings").is_dir() and want("settings"):
            criteria.append(device_settings_entry(root, evidence))
        if (evidence / "device" / "discover").is_dir() and want("discover"):
            criteria.append(device_discover_entry(root, evidence))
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
