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


DISCOVER_S2_SECTION_FILES = {
    "banner": "section-banner.json",
    "artists": "section-artists.json",
    "newReleases": "section-newReleases.json",
    "kuwoHot": "section-kuwoHot.json",
    "neteaseHot": "section-neteaseHot.json",
    "bilibiliChart": "section-bilibiliChart.json",
    "playlistSquare": "section-playlistSquare.json",
}
# 必选轮最小判据条数（场景定稿后按实际锁定，只增不减）。
DISCOVER_S2_ROUND_MINIMUMS = {
    "d12": 8, "d13a": 8, "d13b": 8, "d13c": 8, "d14a": 10, "d14b": 8,
    "d15a": 8, "d15b": 8, "d16": 8, "d17": 10, "d18": 10, "s2_cleanup": 4,
}
# 可选轮：目录存在才校验（D15c/D15d 单源失败替代、D16b Reduce Motion、probe2 校准）。
DISCOVER_S2_OPTIONAL_MINIMUMS = {"d15c": 8, "d15d": 6, "d16b": 2, "probe2": 0}
DISCOVER_S2_SOURCE_METAS = ("neteaseHot", "neteasePlaylists", "banner", "biliHot", "biliCreation")
DISCOVER_S2_REQUIRED_FILES = (
    "s2_pre/snapshot.json", "s2_post/snapshot.json", "s2_cleanup/clean-cache.json",
    "d15a/manual-report.json", "d15b/manual-report.json",
    "d14b/bili-identity.json", "d16/banner-rotation.json", "d16/banner-identity.json",
    "d12/source-compare-neteaseHot.json", "d12/source-compare-neteasePlaylists.json",
    "d12/source-compare-banner.json", "d14a/source-compare-biliHot.json",
    "d14a/source-compare-biliCreation.json",
    "s2-source/neteaseHot-meta.json", "s2-source/neteasePlaylists-meta.json",
    "s2-source/banner-meta.json", "s2-source/biliHot-meta.json",
    "s2-source/biliCreation-meta.json",
)
# S2 轮次目录里要求有截图的子集（只数这些目录，避免把 S1 的 387 张算进来）。
DISCOVER_S2_SHOT_ROUNDS = ("d12", "d13a", "d13b", "d13c", "d14a", "d14b",
                           "d15a", "d15b", "d16", "d17", "d18", "d15c", "d15d", "d16b")


def device_discover_s2_entry(root: Path, evidence: Path) -> dict:
    """M6 片 2 发现页真机走查（FR-HOME-001~014 的 S2 部分 / S2-1~S2-12 / §6）。

    与 S1 `device/discover` 并存：S1 的 `pre/d1..d11/post/source` 不动；S2 轮次在
    `device/discover/{s2_pre,s2-source,d12,d13a/b/c,d14a/b,d15a/b,[d15c/d15d],d16,[d16b],d17,d18,s2_cleanup,s2_post}`。
    """
    base = evidence / "device" / "discover"
    issues: list[str] = []
    runs: dict[str, dict] = {}
    manifests: dict[str, dict] = {}
    round_names = list(DISCOVER_S2_ROUND_MINIMUMS) + list(DISCOVER_S2_OPTIONAL_MINIMUMS)
    for name in round_names:
        minimum = DISCOVER_S2_ROUND_MINIMUMS.get(name, DISCOVER_S2_OPTIONAL_MINIMUMS.get(name, 0))
        optional = name in DISCOVER_S2_OPTIONAL_MINIMUMS
        path = base / name / "manifest.json"
        if not path.is_file():
            if not optional:
                issues.append(f"缺 {name}/manifest.json")
            continue
        try:
            payload = json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001 - 坏文件要报红，不静默
            issues.append(f"{name}/manifest.json 解析失败：{exc}")
            continue
        manifests[name] = payload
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

    def snap_file(relative: str) -> dict:
        """可选文件：不存在返回 None（不记 issues）；存在则解析并要求由调用方纳入 checks。"""
        path = base / relative
        if not path.is_file():
            return {}
        try:
            return json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001
            issues.append(f"device/discover/{relative} 解析失败：{exc}")
            return {}

    required_files = {relative: snap(relative) for relative in DISCOVER_S2_REQUIRED_FILES}

    pre = required_files["s2_pre/snapshot.json"]
    post = required_files["s2_post/snapshot.json"]
    cleanup = required_files["s2_cleanup/clean-cache.json"]
    d15a = snap_file("d15a/snapshot.json")
    d12 = snap_file("d12/snapshot.json")
    d13a = snap_file("d13a/snapshot.json")
    d13b = snap_file("d13b/snapshot.json")
    d13c = snap_file("d13c/snapshot.json")
    d14a = snap_file("d14a/snapshot.json")
    d14b = snap_file("d14b/snapshot.json")
    d15b_before = snap_file("d15b/before.json")
    d15b = snap_file("d15b/snapshot.json")
    d16 = snap_file("d16/snapshot.json")
    d16b = snap_file("d16b/snapshot.json")
    d17 = snap_file("d17/snapshot.json")
    d18 = snap_file("d18/snapshot.json")
    d15c = snap_file("d15c/snapshot.json")
    d15d = snap_file("d15d/snapshot.json")
    bili_identity = required_files["d14b/bili-identity.json"]
    banner_identity = required_files["d16/banner-identity.json"]
    banner_rotation = required_files["d16/banner-rotation.json"]
    banner_rotation_rm = snap_file("d16b/banner-rotation.json")
    d15c_before = snap_file("d15c/before.json")
    d15d_before = snap_file("d15d/before.json")
    source_meta = {name: required_files[f"s2-source/{name}-meta.json"]
                   for name in DISCOVER_S2_SOURCE_METAS}
    compare = {
        "neteaseHot": required_files["d12/source-compare-neteaseHot.json"],
        "neteasePlaylists": required_files["d12/source-compare-neteasePlaylists.json"],
        "banner": required_files["d12/source-compare-banner.json"],
        "biliHot": required_files["d14a/source-compare-biliHot.json"],
        "biliCreation": required_files["d14a/source-compare-biliCreation.json"],
    }
    def cache(s: dict) -> dict:
        return s.get("discover_cache") or {}

    def files(s: dict) -> list[dict]:
        return [item for item in (cache(s).get("files") or []) if isinstance(item, dict)]

    def file_entry(s: dict, name: str) -> dict:
        for item in files(s):
            if item.get("name") == name:
                return item
        return {}

    def files_by_prefix(s: dict, prefix: str) -> list[dict]:
        return [item for item in files(s) if str(item.get("name", "")).startswith(prefix)]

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

    def caches_empty(s: dict) -> bool:
        return (bool(s) and not cache(s).get("exists") and not images(s).get("exists")
                and not url_cache(s).get("exists"))

    def res_ok(round_name: str, result_id: str) -> bool:
        payload = manifests.get(round_name) or {}
        for row in payload.get("results", []):
            if row.get("id") == result_id:
                return bool(row.get("ok"))
        return False

    def res_detail(round_name: str, result_id: str) -> str:
        payload = manifests.get(round_name) or {}
        for row in payload.get("results", []):
            if row.get("id") == result_id:
                return str(row.get("detail") or "")
        return ""

    keys = tuple(DISCOVER_S2_SECTION_FILES.keys())
    today = str(d12.get("host_today") or pre.get("host_today") or "")
    pre_fav = fav(pre)
    pre_legacy = legacy(pre)
    bili_section_list_id = section(d12, "bilibiliChart").get("list_id")
    bili_section_period = section(d12, "bilibiliChart").get("period")
    bili_hot_periods = file_entry(d12, "bili-periods-hot.json")
    bili_hot_chart_expected = f"bili-chart-{bili_section_list_id}.json" if bili_section_list_id else ""
    bili_hot_chart = file_entry(d12, bili_hot_chart_expected) if bili_hot_chart_expected else {}
    creation_periods = file_entry(d14a, "bili-periods-creation.json")
    creation_list_id = creation_periods.get("latest_list_id")
    creation_chart_expected = f"bili-chart-{creation_list_id}.json" if creation_list_id else ""
    creation_chart = file_entry(d14a, creation_chart_expected) if creation_chart_expected else {}
    bili_identity_ok_payload = bool(bili_identity.get("ok"))
    bili_identity_rows = bili_identity.get("rows") or []
    bili_identity_queue = bili_identity.get("queue") or {}
    bili_identity_mini = bili_identity.get("mini") or {}
    pre_search = search_count(pre)
    pre_recent = recent_count(pre)
    # 可选 D15C/D15D 在 D16 之后（清单顺序：D16→[D16B]→D17→D18→[D15C/D15D]→cleanup）；
    # 数据不变以最近一轮已完成快照为基准（D18→D17→D16），避免把 D13/D14 的 recent 增量误判成变化。
    optional_base = d18 or d17 or d16

    def detail_files(s: dict) -> dict[str, str]:
        out: dict[str, str] = {}
        for item in files(s):
            name = str(item.get("name", ""))
            if (name.startswith("bili-") or name.startswith("netease-playlist-")
                    or name.startswith("square-netease-")):
                out[name] = str(item.get("sha256") or "")
        return out

    def sections_not_rewritten_against(s: dict, baseline: dict) -> bool:
        return bool(s) and bool(baseline) and all(
            sec_sha(s, key) == sec_sha(baseline, key) for key in keys)

    checks: dict[str, bool] = {
        # ── pre（S1 收尾后基线；确认无 S2 缓存） ─────────────────────────────
        "s2_pre_no_cache": caches_empty(pre) and not files(pre),
        "s2_pre_baseline_recorded": bool(pre) and pre_fav != [] and pre_legacy != {},
        # ── D15a 离线无缓存（机主录屏；无缓存写入、数据未动） ────────────────
        "d15a_no_cache_written": caches_empty(d15a),
        "d15a_data_unchanged": bool(d15a) and fav(d15a) == pre_fav
        and recent_count(d15a) == pre_recent and search_count(d15a) == pre_search
        and legacy(d15a) == pre_legacy,
        # D15A 手动 OCR：子行失败行出现（紧跟 playlistSquare 失败行）+ 点 × 后消失；Banner/B 站隐藏。
        # 关闭按钮可见为 ×，a11y 文案「关闭这一行」不可 OCR；用 vanish/keep-after 验证关闭生效。
        "d15a_subrow_failure_row": res_ok("d15a", "manual.expect:网易歌单暂时取不到")
        and res_ok("d15a", "manual.expect:重试")
        and res_ok("d15a", "manual.vanish:网易歌单暂时取不到")
        and res_ok("d15a", "manual.keep_after:网络不可用")
        and res_ok("d15a", "manual.forbid:Bilibili")
        and res_ok("d15a", "manual.forbid:网易热歌"),
        # ── D12 在线首载（7 section 今日 + 计数 + S2 缓存 + 源对照） ───────────
        "d12_all_sections_today": bool(d12) and cache(d12).get("all_sections_today") is True,
        "d12_counts": bool(d12) and (sec_count(d12, "banner") or 0) >= 1
        and sec_count(d12, "artists") == 30 and sec_count(d12, "newReleases") == 100
        and sec_count(d12, "kuwoHot") == 100 and sec_count(d12, "neteaseHot") == 100
        and (sec_count(d12, "bilibiliChart") or 0) >= 20
        and sec_count(d12, "playlistSquare") == 30,
        "d12_bili_period_matches_chart": bool(d12) and sec_day(d12, "bilibiliChart") == today
        and section(d12, "bilibiliChart").get("chart_kind") == 1
        and bili_section_list_id is not None and bili_section_period is not None
        and bool(bili_hot_periods) and bili_hot_periods.get("day") == today
        and bili_hot_periods.get("latest_list_id") == bili_section_list_id
        and bili_hot_periods.get("latest_period") == bili_section_period
        and bool(bili_hot_chart) and bili_hot_chart.get("day") == today
        and bili_hot_chart.get("list_id") == bili_section_list_id
        and bili_hot_chart.get("count") == sec_count(d12, "bilibiliChart"),
        "d12_netease_playlists_cache": bool(d12)
        and file_entry(d12, "square-netease-p1.json").get("day") == today
        and file_entry(d12, "square-netease-p1.json").get("count") == 30,
        "d12_images_loaded": bool(d12) and (images(d12).get("file_count") or 0) > 0,
        "d12_no_url_cache": bool(d12) and not url_cache(d12).get("exists"),
        "d12_data_unchanged": bool(d12) and fav(d12) == pre_fav and legacy(d12) == pre_legacy
        and recent_count(d12) == pre_recent and search_count(d12) == pre_search,
        "d12_source_meta_ok": all(
            bool(source_meta[name].get("ok")) for name in DISCOVER_S2_SOURCE_METAS),
        "d12_netease_order_equal": bool(compare["neteaseHot"].get("order_equal"))
        and (compare["neteaseHot"].get("compared") or 0) >= 21
        and compare["neteaseHot"].get("actual_count") == 100
        and (compare["neteaseHot"].get("mismatch_count") or 0) == 0,
        "d12_netease_playlists_order_equal": bool(compare["neteasePlaylists"].get("order_equal"))
        and (compare["neteasePlaylists"].get("compared") or 0) >= 21
        and compare["neteasePlaylists"].get("actual_count") == 30,
        "d12_banner_identity_ok": bool(compare["banner"].get("ok"))
        and (compare["banner"].get("cache_count") or 0) >= 1
        and (compare["banner"].get("source_usable_count") or 0) >= 1,
        # ── D13a 网易热歌整页 ────────────────────────────────────────────────
        "d13a_netease_cache_intact": bool(d13a) and sec_day(d13a, "neteaseHot") == today
        and sec_sha(d13a, "neteaseHot") == sec_sha(d12, "neteaseHot"),
        "d13a_source_compare": bool(compare["neteaseHot"].get("order_equal"))
        and compare["neteaseHot"].get("actual_count") == 100,
        "d13a_recent_added": bool(d13a) and (recent_count(d13a) or 0) >= 1,
        "d13a_search_history_unchanged": bool(d13a) and search_count(d13a) == pre_search,
        "d13a_favorites_unchanged": bool(d13a) and fav(d13a) == pre_fav,
        # ── D13b 网易歌单详情 ────────────────────────────────────────────────
        "d13b_detail_cache": bool(d13b) and any(
            item.get("day") == today and 1 <= (item.get("count") or 0) <= 100
            and item.get("playlist_id") is not None
            for item in files_by_prefix(d13b, "netease-playlist-")),
        "d13b_recent_added": bool(d13b) and (recent_count(d13b) or 0) >= 1,
        "d13b_favorites_unchanged": bool(d13b) and fav(d13b) == pre_fav,
        "d13b_search_history_unchanged": bool(d13b) and search_count(d13b) == pre_search,
        # ── D13c 广场来源切换 ────────────────────────────────────────────────
        "d13c_square_netease_intact": bool(d13c)
        and file_entry(d13c, "square-netease-p1.json").get("sha256")
        == file_entry(d12, "square-netease-p1.json").get("sha256"),
        "d13c_square_kuwo_intact": bool(d13c)
        and sec_sha(d13c, "playlistSquare") == sec_sha(d12, "playlistSquare"),
        "d13c_recent_added": bool(d13c) and (recent_count(d13c) or 0) >= 1,
        "d13c_favorites_unchanged": bool(d13c) and fav(d13c) == pre_fav,
        "d13c_search_history_unchanged": bool(d13c) and search_count(d13c) == pre_search,
        # ── D14a B 站整页（热歌/二创/往期/心形） ─────────────────────────────
        "d14a_creation_cache": bool(d14a) and bool(creation_periods)
        and creation_periods.get("day") == today
        and creation_periods.get("latest_list_id") is not None
        and bool(creation_chart) and creation_chart.get("day") == today
        and (creation_chart.get("count") or 0) >= 20
        and sec_sha(d14a, "bilibiliChart") == sec_sha(d12, "bilibiliChart"),
        "d14a_bili_hot_order_equal": bool(compare["biliHot"].get("order_equal"))
        and bool(compare["biliHot"].get("fields_equal"))
        and (compare["biliHot"].get("compared") or 0) >= 20
        and (compare["biliHot"].get("actual_count") or 0) >= 20,
        "d14a_bili_creation_order_equal": bool(compare["biliCreation"].get("order_equal"))
        and bool(compare["biliCreation"].get("fields_equal"))
        and (compare["biliCreation"].get("compared") or 0) >= 20
        and (compare["biliCreation"].get("actual_count") or 0) >= 20,
        "d14a_period_switch_cache": bool(d14a)
        and len(files_by_prefix(d14a, "bili-chart-")) >= 3,
        "d14a_recent_added": bool(d14a) and (recent_count(d14a) or 0) >= 1,
        "d14a_search_history_unchanged": bool(d14a) and search_count(d14a) == pre_search,
        # D14a 末尾点心形（收藏 +1，B 站行 TrackID platform="bilibili" 可落盘）；D14b 开头取消并复原。
        "d14a_favorite_roundtrip": bool(d14a) and bool(d14b)
        and len(fav(d14a)) == len(pre_fav) + 1
        and all(t in fav(d14a) for t in pre_fav)
        and any(t not in pre_fav for t in fav(d14a))
        and fav(d14b) == pre_fav,
        # ── D14b B 站展示身份（行/播放页/队列/MiniPlayer 对照 + E7） ──────────
        "d14b_identity_ok": bool(bili_identity.get("ok"))
        and (bili_identity.get("rows_checked") or 0) >= 3
        and (bili_identity.get("cover_scored_rows") or 0) >= 2
        and bool(bili_identity.get("all_title_match"))
        and bool(bili_identity.get("all_singer_match"))
        and bool(bili_identity.get("all_cover_ok"))
        and (bili_identity.get("flip_count") or 0) == 0
        and bool(bili_identity_queue.get("origin_ok"))
        and bool(bili_identity_queue.get("current_title_ok"))
        and bool(bili_identity_mini.get("title_ok")),
        "d14b_no_search_history_growth": bool(d14b) and search_count(d14b) == pre_search,
        "d14b_recent_added": bool(d14b) and (recent_count(d14b) or 0) >= 1,
        "d14b_favorites_unchanged": bool(d14b) and fav(d14b) == pre_fav,
        "d14b_sections_not_rewritten": sections_not_rewritten_against(d14b, d12),
        # ── D15b 离线刷新失败：旧内容+提示、不重写缓存 ──────────────────────
        "d15b_sections_not_rewritten": sections_not_rewritten_against(d15b, d15b_before),
        "d15b_detail_caches_intact": bool(d15b) and bool(d15b_before)
        and detail_files(d15b) == detail_files(d15b_before),
        "d15b_data_unchanged": bool(d15b) and bool(d15b_before)
        and fav(d15b) == fav(d15b_before) and recent_count(d15b) == recent_count(d15b_before)
        and search_count(d15b) == search_count(d15b_before)
        and legacy(d15b) == legacy(d15b_before),
        # D15B 手动 OCR：旧块保留 + 提示；不是无缓存失败文案。子行 stale 的「无 ×」由帧
        # 人工核对 + UI testStaleContentKeepsBlocksWithNotice（discover.neteasePlaylist.close 不存在）覆盖。
        "d15b_stale_notice": res_ok("d15b", "manual.expect:刚才没刷新成功")
        and res_ok("d15b", "manual.expect:Bilibili全站音乐榜")
        and res_ok("d15b", "manual.forbid:网络不可用")
        and res_ok("d15b", "manual.forbid:网易歌单暂时取不到"),
        # ── D16 Banner（轮播/点卡→网易歌单详情） ──────────────────────────────
        "d16_banner_rotation": bool(banner_rotation.get("ok"))
        and banner_rotation.get("banner_count") == sec_count(d12, "banner"),
        "d16_banner_identity_ok": bool(banner_identity.get("ok"))
        and banner_identity.get("cache_count") == sec_count(d12, "banner"),
        "d16_netease_detail_cache": bool(d16) and any(
            item.get("day") == today for item in files_by_prefix(d16, "netease-playlist-")),
        "d16_sections_not_rewritten": sections_not_rewritten_against(d16, d12),
        "d16_favorites_unchanged": bool(d16) and fav(d16) == pre_fav,
        "d16_search_history_unchanged": bool(d16) and search_count(d16) == pre_search,
        # ── D17 10 模块顺序 + 我的歌单不出现（D-09；同日零请求） ──────────────
        "d17_order_sequence": all(res_ok("d17", rid) for rid in (
            "d17-order-artists", "d17-order-recent", "d17-order-new",
            "d17-order-kuwoHot", "d17-order-neteaseHot", "d17-order-bilibili",
            "d17-order-square")),
        "d17_recent_present": res_ok("d17", "d17-recent-module")
        and bool(d17) and (recent_count(d17) or 0) >= 1,
        "d17_my_playlists_absent": all(res_ok("d17", rid) for rid in (
            "d17-no-myplaylists", "d17-no-myplaylists-top", "d17-no-myplaylists-mid",
            "d17-no-guess", "d17-no-guess-top", "d17-no-editor", "d17-no-editor-top"))
        and bool(d17) and not file_entry(d17, "section-myPlaylists.json")
        and "myPlaylists" not in sections(d17),
        "d17_sections_not_rewritten": sections_not_rewritten_against(d17, d12),
        "d17_favorites_unchanged": bool(d17) and fav(d17) == pre_fav,
        "d17_search_history_unchanged": bool(d17) and search_count(d17) == pre_search,
        # ── D18 深色 + 相邻面 + 搜索键盘 ──────────────────────────────────────
        "d18_appearance_system": bool(d18) and appearance(d18) == "system",
        "d18_favorites_unchanged": bool(d18) and fav(d18) == pre_fav,
        "d18_search_recorded": bool(d18) and (search_count(d18) or 0) >= 1,
        "d18_recent_present": bool(d18) and (recent_count(d18) or 0) >= 1,
        "d18_legacy_unchanged": bool(d18) and legacy(d18) == pre_legacy,
        # ── cleanup / post（复原） ────────────────────────────────────────────
        "s2_cleanup_cache_removed": bool(cleanup.get("ok")),
        "s2_post_cache_absent": caches_empty(post),
        "s2_post_recent_clear": bool(post) and recent_count(post) == 0,
        "s2_post_search_clear": bool(post) and search_count(post) == 0,
        "s2_post_favorites_unchanged": bool(post) and fav(post) == pre_fav,
        "s2_post_legacy_unchanged": bool(post) and legacy(post) == pre_legacy,
        "s2_post_appearance_system": bool(post) and appearance(post) == "system",
    }

    # 可选轮 checks：只有目录存在才纳入（不要求机主一定做）。
    if "d16b" in runs:
        checks["d16b_banner_rotation"] = bool(banner_rotation_rm.get("ok")) \
            and banner_rotation_rm.get("reduce_motion") is True \
            and banner_rotation_rm.get("changed") is False \
            and (banner_rotation_rm.get("banner_count") or 0) >= 2
        checks["d16b_sections_not_rewritten"] = sections_not_rewritten_against(d16b, d12)
        checks["d16b_data_unchanged"] = bool(d16b) and fav(d16b) == pre_fav \
            and search_count(d16b) == pre_search
    if "d15c" in runs:
        # D15c：删 section-bilibiliChart + bili-* + square-netease-p1（其他 section 保留）→ 离线：
        # B 站模块隐藏（无缓存失败）、网易子行失败行+重试+关闭；失败不写缓存。
        checks["d15c_no_fake_cache"] = bool(d15c) \
            and not files_by_prefix(d15c, "bili-chart-") \
            and not files_by_prefix(d15c, "bili-periods-") \
            and not file_entry(d15c, "square-netease-p1.json") \
            and not section(d15c, "bilibiliChart").get("present") \
            and bool(section(d15c, "playlistSquare").get("present"))
        # 关闭可见为 ×（a11y「关闭这一行」不可 OCR）：失败行消失且歌单广场仍在（不是滚走）。
        checks["d15c_subrow_close"] = res_ok("d15c", "manual.expect:酷我热歌榜") \
            and res_ok("d15c", "manual.expect:网易歌单暂时取不到") \
            and res_ok("d15c", "manual.expect:重试") \
            and res_ok("d15c", "manual.vanish:网易歌单暂时取不到") \
            and res_ok("d15c", "manual.keep_after:歌单广场") \
            and res_ok("d15c", "manual.forbid:Bilibili") \
            and res_ok("d15c", "manual.forbid:我的歌单") \
            and res_ok("d15c", "manual.forbid:猜你喜欢")
        checks["d15c_data_unchanged"] = bool(d15c) and bool(optional_base) \
            and fav(d15c) == pre_fav \
            and recent_count(d15c) == recent_count(optional_base) \
            and search_count(d15c) == search_count(optional_base) \
            and legacy(d15c) == pre_legacy
    if "d15d" in runs:
        checks["d15d_no_fake_cache"] = bool(d15d) \
            and not files_by_prefix(d15d, "bili-chart-") \
            and not files_by_prefix(d15d, "bili-periods-") \
            and bool(section(d15d, "bilibiliChart"))
        checks["d15d_page_failure"] = res_ok("d15d", "manual.expect:重试") \
            and res_ok("d15d", "manual.expect:Bilibili全站音乐榜") \
            and res_ok("d15d", "manual.forbid:我的歌单")
        checks["d15d_data_unchanged"] = bool(d15d) and bool(optional_base) \
            and fav(d15d) == pre_fav \
            and recent_count(d15d) == recent_count(optional_base) \
            and search_count(d15d) == search_count(optional_base) \
            and legacy(d15d) == pre_legacy

    # S2 轮次截图数（只数 S2 目录；S1 的 387 张不算）
    s2_shots: list[Path] = []
    for name in DISCOVER_S2_SHOT_ROUNDS:
        directory = base / name
        if directory.is_dir():
            s2_shots.extend(sorted(directory.rglob("*.png")))
    checks["s2_shots_present"] = len(s2_shots) >= 50

    for name, ok in checks.items():
        if not ok:
            issues.append(f"发现页 S2 真机检查未过：{name}")
    if len(s2_shots) < 50:
        issues.append(f"S2 真机截图少于 50 张（实际 {len(s2_shots)}）")

    captured = [run["captured_at"] for run in runs.values() if run.get("captured_at")]
    optional_ran = {name: True for name in DISCOVER_S2_OPTIONAL_MINIMUMS if name in manifests}
    skipped = [name for name in DISCOVER_S2_OPTIONAL_MINIMUMS if name not in manifests]
    return {
        "id": "device/discover-s2",
        "command": ("tools/dev/mtc_runner.py（M6_DISC_D12…D18 / S2_CLEANUP）+ "
                    "tools/dev/discover_manual_verify.py（D15A/D15B/[D15C/D15D] 机主录屏）+ "
                    "tools/dev/device_discover_evidence.py（快照/对照/bili-identity/banner-rotation/定向清缓存）+ "
                    "tools/dev/discover_source_snapshot.py（s2-source 7 GET 顺序只读）"),
        "ok": not issues,
        "issues": issues,
        "runs": runs,
        "optional_rounds": {"ran": sorted(optional_ran), "skipped": skipped},
        "checks": checks,
        "source_compare": compare,
        "source_meta": source_meta,
        "bili_identity": {"ok": bool(bili_identity.get("ok")),
                          "rows_checked": bili_identity.get("rows_checked"),
                          "cover_scored_rows": bili_identity.get("cover_scored_rows"),
                          "flip_count": bili_identity.get("flip_count"),
                          "scanned_titles": bili_identity.get("scanned_titles"),
                          "historical_sample_present": bili_identity.get("historical_sample_present"),
                          "queue": bili_identity.get("queue"),
                          "mini": bili_identity.get("mini")},
        "banner": {"identity": {"ok": banner_identity.get("ok"),
                                "cache_count": banner_identity.get("cache_count"),
                                "source_usable_count": banner_identity.get("source_usable_count"),
                                "cache_titles": banner_identity.get("cache_titles")},
                   "rotation": banner_rotation},
        "cache": {"d12": cache(d12), "d14a": cache(d14a), "d16": cache(d16),
                  "d15b_before": cache(d15b_before), "d15b": cache(d15b)},
        "pre": {"favorites": pre_fav, "legacy": pre_legacy,
                "host_today": pre.get("host_today")},
        "post": {"favorites": fav(post), "legacy": legacy(post),
                 "recent": recent_count(post), "search": search_count(post),
                 "appearance": appearance(post)},
        "first_captured_at": min(captured) if captured else None,
        "last_captured_at": max(captured) if captured else None,
        "shots": [str(path.relative_to(root)) for path in s2_shots],
        "s2_optional_ran": sorted(optional_ran),
    }


# ── M7 片 1 识曲真机证据（device/recognize） ─────────────────────────────────────
# 轮次/目录与清单 `docs/dev/v3-M7-S1-device-checklist.md` §1/§5 一一对应：
#   pre → probe? → r1 → r2 → r3a_nomatch → r3b_silent → r3c_offline(手动) → r4 → r5
#   → r6a_history → r6b_clear → r7 → r8 → cleanup → post；可选 dark / d16。
# 必选轮最小结果条数（场景定稿后锁定；只增不减；全部结果必须 ok=True）。
RECOGNIZE_ROUND_MINIMUMS = {
    "r1": 24, "r2": 24, "r3a_nomatch": 10, "r3b_silent": 10, "r3c_offline": 8,
    "r4": 9, "r5": 21, "r6a_history": 16, "r6b_clear": 12,
    "r7": 22, "r8": 32, "cleanup": 20,
}
# 可选轮：目录存在即算 ran（须有 manifest 且 PASS）；不存在算 skipped。
RECOGNIZE_OPTIONAL_MINIMUMS = {"probe": 6, "dark": 10, "d16": 12}
# 必选快照（全部含 captured_at；音频扫描字段 `audio_files` 显式 present）。
RECOGNIZE_REQUIRED_SNAPSHOTS = (
    "pre/snapshot.json", "r1/snapshot.json", "r2/snapshot.json",
    "r3a_nomatch/snapshot.json", "r3b_silent/snapshot.json", "r3c_offline/snapshot.json",
    "r4/snapshot.json", "r5/snapshot.json", "r6a_history/before.json", "r6a_history/snapshot.json",
    "r6b_clear/snapshot.json", "r7/snapshot.json", "r8/snapshot.json", "post/snapshot.json",
)
RECOGNIZE_REQUIRED_REPORTS = ("r3c_offline/manual-report.json", "r4/manual-report.json")
RECOGNIZE_REQUIRED_DIFFS = ("r7/mini-toggle-pause.json", "r7/mini-toggle-resume.json")
RECOGNIZE_REQUIRED_OTHER = ("cleanup/clean-cache.json",)
# 真机截图下限（含 probe / 手动轮 frames / 可选轮；只数 device/recognize 下 PNG）。
RECOGNIZE_MIN_SHOTS = 50

# r3c 离线（机主录屏）expect/forbid 关键词；r4 手动部分同理。改关键词必须同步清单 §2。
R3C_EXPECTS = ("识别没成功", "酷狗通道", "网易通道", "检查网络", "再试一次")
R3C_FORBIDS = ("听出来了", "识别依据", "其他版本", "播放这首歌")
R4_MANUAL_EXPECTS = ("需要麦克风权限", "去设置", "麦克风", "听出来了", "识别依据")
R4_MANUAL_FORBIDS = ("识别没成功", "这次没听出来", "几乎没听到声音")


def _norm_title(text) -> str:
    """OCR 标题 / 历史标题归一：去空格、标点，截断省略号；用于宽松相等（识别结果不写死歌名）。"""
    value = str(text or "")
    for cut in ("…", "..."):
        value = value.split(cut)[0]
    for ch in " \t\r\n\u3000《》「」『』\"'“”‘’,，。.、·-—_:：;；!！?？()（）[]【】":
        value = value.replace(ch, "")
    return value.lower()


def _titles_match(ocr_title, actual_title) -> bool:
    """OCR 读到的标题与落盘标题是否同一首（双向包含；容忍 OCR 截断/丢空格标点）。"""
    left, right = _norm_title(ocr_title), _norm_title(actual_title)
    if len(left) < 2 or len(right) < 2:
        return False
    return left in right or right in left


def _hb_ocr_titles_match(ocr_title, actual_title) -> bool:
    """标题 OCR 1 字容错：正常走 _titles_match；等长且仅 1 字之差也认（真机 h7 出现《三暝三日》→“三嘎三日”）。
    h6 的 up1/up2 仍必须与队列新增的末两首对应，功能判据不放松（h6 实际 up1/up2=窗外/屋顶，OCR 正常）。"""
    if _titles_match(ocr_title, actual_title):
        return True
    left, right = _norm_title(ocr_title), _norm_title(actual_title)
    if len(left) != len(right) or len(left) < 4:
        return False
    return sum(1 for a, b in zip(left, right) if a != b) <= 1


def _parse_captured(value):
    """解析 ISO8601 captured_at（mtc 用 +0800、快照用 +00:00；统一转 UTC 比较）。"""
    if not isinstance(value, str) or not value.strip():
        return None
    try:
        parsed = datetime.fromisoformat(value.strip())
    except ValueError:
        return None
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=timezone.utc)
    return parsed.astimezone(timezone.utc)


def device_recognize_entry(root: Path, evidence: Path) -> dict:
    """M7 片 1 识曲真机走查（FR-REC-001~011 / S1-14 / §6；清单 `v3-M7-S1-device-checklist.md`）。

    轮次在 `device/recognize/{pre,probe?,r1,r2,r3a_nomatch,r3b_silent,r3c_offline,r4,r5,
    r6a_history,r6b_clear,r7,r8,cleanup,post,[dark],[d16]}`；checks 名与清单 §1/§5 一一对应。
    时间链：`first_captured_at`（全部轮次/快照/报告/manifest/diff 的最早 captured_at）同时挂到
    `log_mtime`，由 `main()` 的时间顺序铁律强制要求 ≥ code commit_time。
    """
    base = evidence / "device" / "recognize"
    issues: list[str] = []
    runs: dict[str, dict] = {}
    manifests: dict[str, dict] = {}
    required_rounds = list(RECOGNIZE_ROUND_MINIMUMS)
    optional_rounds = list(RECOGNIZE_OPTIONAL_MINIMUMS)

    for name in required_rounds + optional_rounds:
        optional = name in RECOGNIZE_OPTIONAL_MINIMUMS
        minimum = RECOGNIZE_ROUND_MINIMUMS.get(name, RECOGNIZE_OPTIONAL_MINIMUMS.get(name, 0))
        path = base / name / "manifest.json"
        if not path.is_file():
            if optional:
                if (base / name).is_dir():
                    issues.append(f"可选轮 {name} 目录存在但缺 manifest.json（ran/skipped 须与目录一致）")
                continue
            issues.append(f"缺 {name}/manifest.json")
            continue
        try:
            payload = json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001 - 坏文件要报红，不静默
            issues.append(f"{name}/manifest.json 解析失败：{exc}")
            continue
        manifests[name] = payload
        results = payload.get("results", [])
        failed = [row for row in results if not row.get("ok")]
        runs[name] = {"verdict": payload.get("verdict"),
                      "passed": len(results) - len(failed), "total": len(results),
                      "captured_at": payload.get("captured_at"),
                      "optional": optional}
        if payload.get("verdict") != "PASS":
            issues.append(f"{name} 轮 verdict != PASS")
        if len(results) < minimum:
            issues.append(f"{name} 轮判据少于 {minimum} 条（实际 {len(results)}）")
        if failed:
            issues.append(f"{name} 轮有 {len(failed)} 条判据没过：{failed[0].get('id')}")
        if _parse_captured(payload.get("captured_at")) is None:
            issues.append(f"{name}/manifest.json 缺可解析的 captured_at")

    def snap_file(relative: str, required: bool = True) -> dict:
        path = base / relative
        if not path.is_file():
            if required:
                issues.append(f"缺 device/recognize/{relative}")
            return {}
        try:
            payload = json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001
            issues.append(f"device/recognize/{relative} 解析失败：{exc}")
            return {}
        if required and _parse_captured(payload.get("captured_at")) is None:
            issues.append(f"device/recognize/{relative} 缺可解析的 captured_at")
        return payload

    required_snaps = {relative: snap_file(relative) for relative in RECOGNIZE_REQUIRED_SNAPSHOTS}
    probe_manifest = "probe" in manifests
    probe_snap = snap_file("probe/snapshot.json", required=False)
    if probe_manifest and not probe_snap:
        issues.append("probe 轮已做（manifest 存在）但缺 probe/snapshot.json（无法解释 r1 历史去重）")
    dark_manifest = "dark" in manifests
    dark_snap = snap_file("dark/snapshot.json", required=dark_manifest)
    d16_manifest = "d16" in manifests
    d16_snap = snap_file("d16/snapshot.json", required=d16_manifest)

    reports = {relative: snap_file(relative) for relative in RECOGNIZE_REQUIRED_REPORTS}
    diffs = {relative: snap_file(relative) for relative in RECOGNIZE_REQUIRED_DIFFS}
    other_files = {relative: snap_file(relative) for relative in RECOGNIZE_REQUIRED_OTHER}
    r3c_report = reports["r3c_offline/manual-report.json"]
    r4_report = reports["r4/manual-report.json"]
    pause_diff = diffs["r7/mini-toggle-pause.json"]
    resume_diff = diffs["r7/mini-toggle-resume.json"]
    clean_cache = other_files["cleanup/clean-cache.json"]

    pre = required_snaps["pre/snapshot.json"]
    r1 = required_snaps["r1/snapshot.json"]
    r2 = required_snaps["r2/snapshot.json"]
    r3a = required_snaps["r3a_nomatch/snapshot.json"]
    r3b = required_snaps["r3b_silent/snapshot.json"]
    r3c = required_snaps["r3c_offline/snapshot.json"]
    r4 = required_snaps["r4/snapshot.json"]
    r5 = required_snaps["r5/snapshot.json"]
    r6a_before = required_snaps["r6a_history/before.json"]
    r6a = required_snaps["r6a_history/snapshot.json"]
    r6b = required_snaps["r6b_clear/snapshot.json"]
    r7 = required_snaps["r7/snapshot.json"]
    r8 = required_snaps["r8/snapshot.json"]
    post = required_snaps["post/snapshot.json"]

    def res_ok(round_name: str, result_id: str) -> bool:
        payload = manifests.get(round_name) or {}
        for row in payload.get("results", []):
            if row.get("id") == result_id:
                return bool(row.get("ok"))
        return False

    def res_detail(round_name: str, result_id: str) -> str:
        payload = manifests.get(round_name) or {}
        for row in payload.get("results", []):
            if row.get("id") == result_id:
                return str(row.get("detail") or "")
        return ""

    def record_title(round_name: str, result_id: str) -> str:
        """`remember_var` 结果 detail 形如 `rectitle = 晴天`；取回 OCR 标题。"""
        detail = res_detail(round_name, result_id)
        return detail.split(" = ", 1)[1].strip() if " = " in detail else ""

    def setting(snapshot: dict, key: str):
        return ((snapshot.get("settings") or {}).get("values") or {}).get(key)

    def audio(snapshot: dict) -> dict:
        return snapshot.get("audio_files") or {}

    def audio_paths(snapshot: dict) -> set[str]:
        return {str(item.get("path")) for item in (audio(snapshot).get("unexpected") or [])
                if isinstance(item, dict) and item.get("path")}

    def audio_clean(snapshot: dict) -> bool:
        """无意外音频、无录音专属扩展名落入已知目录、扫描无失败（显式 present，不靠 dict 真值）。"""
        section = audio(snapshot)
        return (bool(snapshot) and section.get("present") is False
                and not (section.get("unexpected") or [])
                and int(section.get("unexpected_count") or 0) == 0
                and not (section.get("recording_only_in_known") or [])
                and not (section.get("scan_errors") or []))

    def section_errors(snapshot: dict) -> list[str]:
        """关键数据文件解析/拉取失败清单（`parse_error` 非空即不健康；不静默当「空/0」）。"""
        out: list[str] = []
        for key in ("settings", "recognize_history", "search_history",
                    "favorites", "recent_plays", "legacy"):
            error = (snapshot.get(key) or {}).get("parse_error")
            if error:
                out.append(f"{key}:{error}")
        return out

    def rec_healthy(snapshot: dict) -> bool:
        return (snapshot.get("recognize_history") or {}).get("parse_error") is None

    def rec_count(snapshot: dict):
        return (snapshot.get("recognize_history") or {}).get("count")

    def rec_titles(snapshot: dict) -> list[str]:
        return list((snapshot.get("recognize_history") or {}).get("titles") or [])

    def rec_present(snapshot: dict) -> bool:
        return (snapshot.get("recognize_history") or {}).get("present") is True

    def fav(snapshot: dict) -> list[str]:
        return sorted((snapshot.get("favorites") or {}).get("titles") or [])

    def search_keywords(snapshot: dict) -> list[str]:
        return list((snapshot.get("search_history") or {}).get("keywords") or [])

    def search_count(snapshot: dict):
        return (snapshot.get("search_history") or {}).get("count")

    def recent_count(snapshot: dict):
        return (snapshot.get("recent_plays") or {}).get("count")

    def legacy(snapshot: dict) -> dict:
        return snapshot.get("legacy") or {}

    def report_ok(report: dict, expects: tuple[str, ...], forbids: tuple[str, ...]) -> bool:
        """机主录屏报告（discover_manual_verify.py）：ok=true 且 expect 命中 / forbid 0 命中。"""
        if not report or report.get("ok") is not True:
            return False
        exp = report.get("expect") or {}
        forb = report.get("forbid") or {}
        return (all(bool(exp.get(text)) for text in expects)
                and all(text in forb and not forb.get(text) for text in forbids))

    pre_fav = fav(pre)
    pre_search = search_keywords(pre)
    pre_search_count = search_count(pre)
    pre_recent = recent_count(pre)
    pre_legacy = legacy(pre)
    pre_count = rec_count(pre)
    pre_seconds = setting(pre, "recognizeSeconds")
    pre_appearance = setting(pre, "appearance")
    pre_paths = audio_paths(pre)
    probe_count = rec_count(probe_snap) if probe_snap else 0

    r1_title = record_title("r1", "r1-remember-title")
    r1_count = rec_count(r1)
    r2_count = rec_count(r2)
    r6_new_title = record_title("r6a_history", "r6a-remember-title")
    r6a_count = rec_count(r6a)
    r6a_before_count = rec_count(r6a_before)
    r6a_titles = rec_titles(r6a)

    checks: dict[str, bool] = {
        # ── pre：基线（识曲历史 0 / 最近 0 / 搜索 0 / 12 秒 / system / 收藏+旧版已记） ──
        "pre_baseline": bool(pre) and not section_errors(pre)
        and pre_count == 0 and search_count(pre) == 0
        and recent_count(pre) == 0 and pre_seconds == 12 and pre_appearance == "system"
        and (pre.get("settings") or {}).get("present") is True
        and pre_fav != [] and bool(pre_legacy.get("downloads_sha256")),
        "pre_no_audio_files": audio_clean(pre),
        # ── r1：成功识别 / 结果卡 / 播放同源 / 早命中（只酷狗）/ 历史+1 / 搜索不增 / 数据不变 ──
        "r1_result_card": res_ok("r1", "r1-result-title")
        and res_ok("r1", "r1-result-evidence") and res_ok("r1", "r1-result-versions")
        and res_ok("r1", "r1-play-visible") and res_ok("r1", "r1-remember-title")
        and res_ok("r1", "r1-remember-artist") and res_ok("r1", "r1-no-nomatch")
        and res_ok("r1", "r1-no-channelfail") and res_ok("r1", "r1-no-silent"),
        "r1_playback_consistent": res_ok("r1", "r1-tap-play")
        and res_ok("r1", "r1-mini-title") and res_ok("r1", "r1-mini-artist")
        and res_ok("r1", "r1-player-open") and res_ok("r1", "r1-player-title")
        and res_ok("r1", "r1-player-artist"),
        "r1_early_hit": res_ok("r1", "r1-early-hit") and res_ok("r1", "r1-diag-early"),
        "r1_diag_kugou": res_ok("r1", "r1-diag-kugou")
        and res_ok("r1", "r1-diag-no-netease"),
        "r1_history_added": bool(r1) and rec_healthy(r1) and res_ok("r1", "r1-remember-title")
        and pre_count == 0 and r1_count is not None and r1_count >= 1
        and r1_count >= probe_count and r1_count <= probe_count + 1
        and bool(rec_titles(r1)) and _titles_match(r1_title, rec_titles(r1)[0]),
        "r1_no_audio_files": audio_clean(r1) and not (audio_paths(r1) - pre_paths),
        "r1_search_history_unchanged": bool(r1)
        and (r1.get("search_history") or {}).get("parse_error") is None
        and search_count(r1) == pre_search_count and search_keywords(r1) == pre_search,
        "r1_data_unchanged": bool(r1) and not section_errors(r1) and not section_errors(pre)
        and fav(r1) == pre_fav and legacy(r1) == pre_legacy,
        # ── r2：主结果队列=主+其它版本（当前=主）/ 点其它版本行=其它版本整列 ──────────
        "r2_queue_origin": res_ok("r2", "r2-tap-play")
        and res_ok("r2", "r2-mini-primary") and res_ok("r2", "r2-open-queue")
        and res_ok("r2", "r2-queue-origin") and res_ok("r2", "r2-queue-primary"),
        "r2_current_is_primary": res_ok("r2", "r2-player-open")
        and res_ok("r2", "r2-player-title") and res_ok("r2", "r2-player-artist")
        and res_ok("r2", "r2-queue-primary") and res_ok("r2", "r2-mini-primary"),
        "r2_alternatives_queue": res_ok("r2", "r2-other-section")
        and res_ok("r2", "r2-remember-other-first")
        and res_ok("r2", "r2-remember-other-second")
        and res_ok("r2", "r2-mini-other") and res_ok("r2", "r2-alt-player-title")
        and res_ok("r2", "r2-alt-open-queue") and res_ok("r2", "r2-alt-queue-origin")
        and res_ok("r2", "r2-alt-queue-current") and res_ok("r2", "r2-alt-queue-first"),
        "r2_history_sane": bool(r1) and bool(r2) and rec_healthy(r1) and rec_healthy(r2)
        and r2_count is not None
        and r1_count is not None and r2_count in (r1_count, r1_count + 1)
        and bool(rec_titles(r1)) and bool(rec_titles(r2))
        and rec_titles(r1)[0] in rec_titles(r2),
        "r2_data_unchanged": bool(r2) and not section_errors(r2) and fav(r2) == pre_fav
        and search_keywords(r2) == pre_search and legacy(r2) == pre_legacy
        and audio_clean(r2),
        # ── r3a 非音乐声→没听出来 / r3b 遮麦→几乎没听到声音 / r3c 离线→通道失败 ──
        "r3_no_match_no_play": res_ok("r3a_nomatch", "r3a-no-match")
        and res_ok("r3a_nomatch", "r3a-retry-visible") and res_ok("r3a_nomatch", "r3a-detail")
        and res_ok("r3a_nomatch", "r3a-no-result-title")
        and res_ok("r3a_nomatch", "r3a-no-evidence") and res_ok("r3a_nomatch", "r3a-no-play")
        and res_ok("r3a_nomatch", "r3a-no-channelfail")
        and res_ok("r3a_nomatch", "r3a-no-silent"),
        "r3_silent_copy": res_ok("r3b_silent", "r3b-silent")
        and res_ok("r3b_silent", "r3b-retry-visible") and res_ok("r3b_silent", "r3b-detail")
        and res_ok("r3b_silent", "r3b-no-result-title")
        and res_ok("r3b_silent", "r3b-no-evidence") and res_ok("r3b_silent", "r3b-no-play")
        and res_ok("r3b_silent", "r3b-no-channelfail")
        and res_ok("r3b_silent", "r3b-no-nomatch")
        and res_ok("r3b_silent", "r3b-diag-capture")
        and res_ok("r3b_silent", "r3b-diag-early")
        and res_ok("r3b_silent", "r3b-diag-skip-silent")
        and res_ok("r3b_silent", "r3b-diag-no-kugou")
        and res_ok("r3b_silent", "r3b-diag-no-netease"),
        "r3_no_fake_result": res_ok("r3a_nomatch", "r3a-no-result-title")
        and res_ok("r3a_nomatch", "r3a-no-evidence")
        and res_ok("r3a_nomatch", "r3a-no-play")
        and res_ok("r3b_silent", "r3b-no-result-title")
        and res_ok("r3b_silent", "r3b-no-evidence")
        and res_ok("r3b_silent", "r3b-no-play")
        and res_ok("r3c_offline", "manual.forbid:听出来了")
        and res_ok("r3c_offline", "manual.forbid:识别依据")
        and res_ok("r3c_offline", "manual.forbid:其他版本")
        and res_ok("r3c_offline", "manual.forbid:播放这首歌"),
        "r3_offline_failure_copy": report_ok(r3c_report, R3C_EXPECTS, R3C_FORBIDS)
        and all(res_ok("r3c_offline", f"manual.expect:{text}") for text in R3C_EXPECTS)
        and all(res_ok("r3c_offline", f"manual.forbid:{text}") for text in R3C_FORBIDS)
        and bool(r3c) and rec_healthy(r3c) and rec_count(r3c) == r2_count,
        "r3_data_unchanged": bool(r2) and bool(r3a) and bool(r3b) and bool(r3c)
        and not section_errors(r2) and not section_errors(r3a)
        and not section_errors(r3b) and not section_errors(r3c)
        and rec_count(r3a) == r2_count and rec_count(r3b) == r2_count
        and rec_count(r3c) == r2_count
        and fav(r3a) == pre_fav and fav(r3b) == pre_fav and fav(r3c) == pre_fav
        and search_keywords(r3a) == pre_search and search_keywords(r3b) == pre_search
        and search_keywords(r3c) == pre_search
        and legacy(r3a) == pre_legacy and legacy(r3b) == pre_legacy
        and legacy(r3c) == pre_legacy
        and audio_clean(r3a) and audio_clean(r3b) and audio_clean(r3c),
        # ── r4：无权限引导 + 去设置（自动）+ 开启后回 App 可识别（机主录屏） ──────
        "r4_permission_guidance": res_ok("r4", "r4-tab")
        and res_ok("r4", "r4-idle-copy") and res_ok("r4", "r4-permission-title")
        and res_ok("r4", "r4-open-settings-visible") and res_ok("r4", "r4-retry-visible")
        and res_ok("r4", "r4-permission-detail") and res_ok("r4", "r4-not-listening")
        and res_ok("r4", "r4-no-result") and res_ok("r4", "r4-tap-open-settings")
        and res_ok("r4", "r4-system-settings-mic")
        and bool(r4_report) and r4_report.get("ok") is True
        and all(bool((r4_report.get("expect") or {}).get(text))
                for text in ("需要麦克风权限", "去设置", "麦克风")),
        "r4_manual_recovered": report_ok(r4_report, R4_MANUAL_EXPECTS, R4_MANUAL_FORBIDS),
        "r4_data_unchanged": bool(r4) and bool(r2) and not section_errors(r4)
        and fav(r4) == pre_fav
        and search_keywords(r4) == pre_search and legacy(r4) == pre_legacy
        and audio_clean(r4) and rec_count(r4) is not None and r2_count is not None
        and r2_count <= rec_count(r4) <= r2_count + 1,
        # ── r5：设置 20 秒→听 20 秒；外部声源晚 3s→早问未中→满 20s→酷狗+网易都请求 ──
        "r5_countdown_20": res_ok("r5", "r5-settings-recognize")
        and res_ok("r5", "r5-tap-20") and res_ok("r5", "r5-idle-copy")
        and res_ok("r5", "r5-duration-label") and res_ok("r5", "r5-listening"),
        "r5_dual_channels": res_ok("r5", "r5-result-title")
        and res_ok("r5", "r5-result-evidence") and res_ok("r5", "r5-no-early")
        and res_ok("r5", "r5-no-nomatch") and res_ok("r5", "r5-no-channelfail")
        and res_ok("r5", "r5-remember-title")
        and res_ok("r5", "r5-diag-early") and res_ok("r5", "r5-diag-kugou")
        and res_ok("r5", "r5-diag-netease"),
        "r5_duration_restored": res_ok("r5", "r5-tap-12")
        and res_ok("r5", "r5-restored-12")
        and bool(r5) and setting(r5, "recognizeSeconds") == 12,
        "r5_data_unchanged": bool(r5) and bool(r4) and not section_errors(r5)
        and fav(r5) == pre_fav
        and search_keywords(r5) == pre_search and legacy(r5) == pre_legacy
        and audio_clean(r5) and rec_count(r5) is not None and rec_count(r4) is not None
        and rec_count(r4) <= rec_count(r5) <= rec_count(r4) + 1,
        # ── r6a：识曲历史 +1（换第 2 首）/ 首条=最新 / 点第 2 条→队列=历史整列 ──
        "r6_history_tap_play": res_ok("r6a_history", "r6a-history-section-before")
        and res_ok("r6a_history", "r6a-history-not-empty")
        and res_ok("r6a_history", "r6a-remember-old-first")
        and res_ok("r6a_history", "r6a-result-title")
        and res_ok("r6a_history", "r6a-result-evidence")
        and res_ok("r6a_history", "r6a-remember-title")
        and res_ok("r6a_history", "r6a-history-section")
        and res_ok("r6a_history", "r6a-history-first")
        and res_ok("r6a_history", "r6a-tap-history-second")
        and res_ok("r6a_history", "r6a-mini-history")
        and res_ok("r6a_history", "r6a-player-history")
        and res_ok("r6a_history", "r6a-open-queue")
        and res_ok("r6a_history", "r6a-queue-origin")
        and res_ok("r6a_history", "r6a-queue-first")
        and res_ok("r6a_history", "r6a-queue-current")
        and bool(r6a) and bool(r6a_before) and bool(r6b) and bool(r5)
        and rec_healthy(r6a) and rec_healthy(r6a_before) and rec_healthy(r5)
        and r6a_before_count == rec_count(r5)
        and r6a_count is not None and r6a_before_count is not None
        and r6a_count == r6a_before_count + 1 and r6a_count >= 2
        and bool(r6a_titles) and _titles_match(r6_new_title, r6a_titles[0])
        and fav(r6a) == pre_fav and search_keywords(r6a) == pre_search
        and legacy(r6a) == pre_legacy and audio_clean(r6a),
        # ── r6b：设置→数据 清空识曲历史→0 首 + 识曲页空态 ──────────────────────────
        "r6_history_cleared": res_ok("r6b_clear", "r6b-tap-clear-recognize")
        and res_ok("r6b_clear", "r6b-confirm-title")
        and res_ok("r6b_clear", "r6b-tap-confirm")
        and res_ok("r6b_clear", "r6b-zero")
        and res_ok("r6b_clear", "r6b-still-listed")
        and res_ok("r6b_clear", "r6b-history-section")
        and res_ok("r6b_clear", "r6b-history-empty-title")
        and res_ok("r6b_clear", "r6b-history-tip")
        and res_ok("r6b_clear", "r6b-no-result")
        and bool(r6b) and rec_healthy(r6b) and rec_count(r6b) == 0
        and not section_errors(r6b)
        and fav(r6b) == pre_fav and search_keywords(r6b) == pre_search
        and legacy(r6b) == pre_legacy and audio_clean(r6b),
        # ── r7：播放中进识曲自动暂停 / 取消·切 Tab·开播放页自动停 / 恢复后可再播 ──────
        "r7_paused": res_ok("r7", "r7-favorites-title")
        and res_ok("r7", "r7-remember-song") and res_ok("r7", "r7-mini-before")
        and res_ok("r7", "r7-idle-copy") and res_ok("r7", "r7-mini-idle")
        and res_ok("r7", "r7-listening-1") and res_ok("r7", "r7-mini-listening")
        and bool(pause_diff) and pause_diff.get("ok") is True
        and pause_diff.get("changed") is True,
        "r7_leave_stops": res_ok("r7", "r7-listening-1")
        and res_ok("r7", "r7-cancelled-idle") and res_ok("r7", "r7-cancel-no-listening")
        and res_ok("r7", "r7-cancel-no-resolving") and res_ok("r7", "r7-cancel-no-result")
        and res_ok("r7", "r7-listening-2") and res_ok("r7", "r7-tap-leave-fav")
        and res_ok("r7", "r7-leave-idle") and res_ok("r7", "r7-leave-no-listening")
        and res_ok("r7", "r7-leave-no-resolving") and res_ok("r7", "r7-leave-no-result")
        and res_ok("r7", "r7-listening-3") and res_ok("r7", "r7-player-open")
        and res_ok("r7", "r7-player-return-idle")
        and res_ok("r7", "r7-player-return-no-listening")
        and res_ok("r7", "r7-player-return-no-result")
        and bool(r7) and rec_healthy(r7) and rec_count(r7) == rec_count(r6b)
        and not section_errors(r7)
        and fav(r7) == pre_fav and search_keywords(r7) == pre_search
        and legacy(r7) == pre_legacy and audio_clean(r7),
        "r7_resumed": res_ok("r7", "r7-tab-favorites-2")
        and res_ok("r7", "r7-mini-again")
        and bool(resume_diff) and resume_diff.get("ok") is True
        and resume_diff.get("changed") is True,
        # ── r8：深色可读 / 五 Tab / 收藏·播放页·设置冒烟 / 四模式 / 无旧占位 ─────────
        "r8_regression": all(res_ok("r8", rid) for rid in (
            "r8-tab-discover", "r8-tab-favorites", "r8-favorites", "r8-favorites-playall",
            "r8-tab-downloads", "r8-downloads-tab", "r8-tab-recognize",
            "r8-recognize-idle", "r8-history-section", "r8-history-empty",
            "r8-no-m0", "r8-no-placeholder", "r8-dark-select",
            "r8-tab-recognize-2", "r8-dark-idle", "r8-dark-history",
            "r8-dark-duration", "r8-dark-empty", "r8-restore-appearance",
            "r8-tab-favorites-2", "r8-remember-song", "r8-mini",
            "r8-player-open", "r8-mode-1", "r8-mode-2", "r8-mode-3",
            "r8-mode-4", "r8-mode-restored", "r8-back-favorites",
            "r8-tab-settings-3", "r8-settings-recognize", "r8-settings-12",
            "r8-settings-data", "r8-settings-zero",
        )),
        "r8_data_unchanged": bool(r8) and not section_errors(r8) and fav(r8) == pre_fav
        and search_keywords(r8) == pre_search and legacy(r8) == pre_legacy
        and rec_count(r8) == 0 and setting(r8, "recognizeSeconds") == 12
        and setting(r8, "appearance") == "system" and audio_clean(r8),
        # ── cleanup / post：清历史·清最近·清搜索·清播放缓存·恢复 12/system → 与 pre 对照 ──
        "cleanup_actions": all(res_ok("cleanup", rid) for rid in (
            "cleanup-appearance-system", "cleanup-tap-clear-cache",
            "cleanup-confirm-cache", "cleanup-tap-12", "cleanup-expect-12",
            "cleanup-tap-clear-recognize", "cleanup-confirm-recognize",
            "cleanup-tap-clear-recent", "cleanup-confirm-recent",
            "cleanup-tap-clear-search", "cleanup-confirm-search",
            "cleanup-zero-search", "cleanup-zero-tracks",
            "cleanup-recognize-idle", "cleanup-history-empty",
        )),
        "cleanup_post_equal_pre": bool(post) and bool(pre)
        and not section_errors(post) and not section_errors(pre)
        and rec_count(post) == 0 and pre_count == 0
        and setting(post, "recognizeSeconds") == pre_seconds == 12
        and setting(post, "appearance") == pre_appearance == "system"
        and fav(post) == pre_fav and legacy(post) == pre_legacy
        and search_count(post) == pre_search_count == 0
        and search_keywords(post) == pre_search
        and recent_count(post) == pre_recent == 0
        and audio_clean(post) and not (audio_paths(post) - pre_paths)
        and clean_cache.get("ok") is True
        and not (post.get("caches") or {}).get("discover", {}).get("present")
        and not (post.get("caches") or {}).get("images", {}).get("present")
        and not (post.get("caches") or {}).get("url_cache", {}).get("present"),
    }

    # 可选轮 checks：只有该轮 ran（目录/manifest 存在）才纳入；未做写入 optional_rounds.skipped。
    if probe_manifest:
        checks["probe_no_audio_files"] = audio_clean(probe_snap)
    if dark_manifest:
        checks["dark_readable"] = all(res_ok("dark", rid) for rid in (
            "dark-select", "dark-tab-recognize", "dark-idle", "dark-listening",
            "dark-result-evidence", "dark-result-title", "dark-result-versions",
            "dark-no-nomatch", "dark-no-channelfail", "dark-restore-appearance",
        )) and bool(dark_snap) and setting(dark_snap, "appearance") == "system" \
            and audio_clean(dark_snap) and fav(dark_snap) == pre_fav \
            and search_keywords(dark_snap) == pre_search and legacy(dark_snap) == pre_legacy
    if d16_manifest:
        checks["d16_single_channel_degraded"] = all(res_ok("d16", rid) for rid in (
            "d16-tab", "d16-listening", "d16-result-title", "d16-result-evidence",
            "d16-play-visible", "d16-no-channelfail", "d16-no-nomatch",
            "d16-diag-kugou", "d16-diag-netease", "d16-diag-fingerprint",
        )) and bool(d16_snap) and audio_clean(d16_snap) \
            and fav(d16_snap) == pre_fav and search_keywords(d16_snap) == pre_search \
            and legacy(d16_snap) == pre_legacy and rec_count(d16_snap) is not None \
            and rec_count(d16_snap) >= 1

    # 截图：device/recognize 下全部 PNG（含手动轮 frames / probe / 可选轮）。
    shots: list[Path] = []
    if base.is_dir():
        shots = sorted(base.rglob("*.png"))
    checks["recognize_shots_present"] = len(shots) >= RECOGNIZE_MIN_SHOTS

    for name, ok in checks.items():
        if not ok:
            issues.append(f"识曲真机检查未过：{name}")
    if len(shots) < RECOGNIZE_MIN_SHOTS:
        issues.append(f"识曲真机截图少于 {RECOGNIZE_MIN_SHOTS} 张（实际 {len(shots)}）")

    # 时间链：收集所有轮次 manifest / 快照 / 报告 / diff / cache 的 captured_at；最早时间挂 log_mtime
    # （main 的时间顺序铁律要求它 ≥ code commit_time），并输出 first/last_captured_at 供裁判核对。
    captured_all: list[datetime] = []
    for payload in list(manifests.values()) + list(required_snaps.values()):
        stamp = _parse_captured(payload.get("captured_at"))
        if stamp is not None:
            captured_all.append(stamp)
    for payload in list(reports.values()) + list(diffs.values()) + list(other_files.values()) \
            + [probe_snap, dark_snap, d16_snap]:
        stamp = _parse_captured(payload.get("captured_at"))
        if stamp is not None:
            captured_all.append(stamp)
    first_captured = min(captured_all).isoformat(timespec="seconds") if captured_all else None
    last_captured = max(captured_all).isoformat(timespec="seconds") if captured_all else None

    optional_ran = sorted(set(manifests) & set(RECOGNIZE_OPTIONAL_MINIMUMS))
    optional_skipped = sorted(set(RECOGNIZE_OPTIONAL_MINIMUMS) - set(manifests))

    def snapshot_brief(snapshot: dict) -> dict:
        section = audio(snapshot)
        return {
            "captured_at": snapshot.get("captured_at"),
            "recognize_history": {
                "present": rec_present(snapshot),
                "count": rec_count(snapshot),
                "titles": rec_titles(snapshot),
            },
            "settings": {"recognize_seconds": setting(snapshot, "recognizeSeconds"),
                         "appearance": setting(snapshot, "appearance")},
            "favorites": fav(snapshot),
            "search_history": {"count": search_count(snapshot), "keywords": search_keywords(snapshot)},
            "recent_plays": {"count": recent_count(snapshot)},
            "legacy": legacy(snapshot),
            "audio_files": {
                "present": section.get("present"),
                "unexpected_count": section.get("unexpected_count"),
                "unexpected": section.get("unexpected") or [],
                "recording_only_in_known": section.get("recording_only_in_known") or [],
                "scan_errors": section.get("scan_errors") or [],
            },
            "caches": snapshot.get("caches") or {},
        }

    audio_scan = {
        name: {
            "present": audio(snapshot).get("present"),
            "unexpected_count": audio(snapshot).get("unexpected_count"),
            "recording_only_in_known": audio(snapshot).get("recording_only_in_known") or [],
            "scan_errors": audio(snapshot).get("scan_errors") or [],
        }
        for name, snapshot in (("pre", pre), ("r1", r1), ("r2", r2), ("r3a", r3a),
                               ("r3b", r3b), ("r3c", r3c), ("r4", r4), ("r5", r5),
                               ("r6a", r6a), ("r6b", r6b), ("r7", r7), ("r8", r8),
                               ("post", post))
        if snapshot
    }

    return {
        "id": "device/recognize",
        "command": ("tools/dev/mtc_runner.py（M7_REC_PROBE/R1/R2/R3A/R3B/R4/R5/R6A/R6B/R7/R8/CLEANUP"
                    "/[DARK]/[D16]）+ tools/dev/discover_manual_verify.py（R3C 离线 / R4 机主录屏）"
                    " + tools/dev/device_recognize_evidence.py（--snapshot-json / --ui-diff-json）"
                    " + tools/dev/device_discover_evidence.py --clean-cache（cleanup）"),
        "ok": not issues and all(checks.values()),
        "issues": issues,
        "runs": runs,
        "optional_rounds": {"ran": optional_ran, "skipped": optional_skipped},
        "checks": checks,
        "pre": snapshot_brief(pre),
        "post": snapshot_brief(post),
        "audio_scan": audio_scan,
        "r7_diffs": {"pause": pause_diff, "resume": resume_diff},
        "reports": {
            "r3c_offline": {"ok": r3c_report.get("ok"), "expect": sorted((r3c_report.get("expect") or {}).keys()),
                            "forbid": sorted((r3c_report.get("forbid") or {}).keys())},
            "r4_manual": {"ok": r4_report.get("ok"), "expect": sorted((r4_report.get("expect") or {}).keys()),
                          "forbid": sorted((r4_report.get("forbid") or {}).keys())},
        },
        "cleanup": {"clean_cache_ok": clean_cache.get("ok"),
                    "removed": clean_cache.get("removed") or []},
        "screenshots_count": len(shots),
        "shots": [str(path.relative_to(root)) for path in shots],
        "first_captured_at": first_captured,
        "last_captured_at": last_captured,
        # main() 的时间顺序铁律只看 `log_mtime`：这里挂「最早 captured_at」→ 任何一轮早于
        # code commit_time 都会让整条 device/recognize 判红（不需要 main 为识曲写特例）。
        "log_mtime": first_captured,
    }


# ── M7 片 2 心动真机证据（device/heartbeat） ────────────────────────────────────────
# 轮次/目录与清单 `docs/dev/v3-M7-S2-device-checklist.md` §1/§5 一一对应（执行顺序，h7 冷启动在 prep 之前）：
#   pre → h7_cold（h7_cold/prep + before.json + h7_cold + diag）→ prep（p1..p6 + snapshot）
#   → h4/b（0.6）→ h4/a（0）→ h1（+ h1/relaunch）→ h2 → h3（+ restart/restore/restart2）
#   → h5（setup + 机主锁屏录屏 + diag + gap + manual）→ h6（setup + 机主飞行模式录屏 + diag + manual）
#   → h8 → cleanup → post；手动录屏在 `device/heartbeat/manual/{H5,H6}.mov`。
# 必选轮最小结果条数（场景定稿后锁定；只增不减；全部结果必须 ok=True）。
HEARTBEAT_ROUND_MINIMUMS = {
    "h7_cold/prep": 6, "h7_cold": 26,
    "prep/p1": 6, "prep/p2": 10, "prep/p3": 6, "prep/p4": 6, "prep/p5": 10, "prep/p6": 9,
    "h4/b": 36, "h4/a": 34,
    "h1": 30, "h1/relaunch": 5,
    "h2": 26,
    "h3": 24, "h3/restart": 5, "h3/restore": 4, "h3/restart2": 5,
    # h5 不录屏；诊断环在长锁屏后随进程重启丢失（老板 2026-12-18 A：去掉 h5/diag 轮与 h5_diag 检查）。
    "h5/setup": 9,
    "h6/setup": 14, "h6/diag": 3,
    "h8": 28, "cleanup": 30,
}
# 可选轮：probe 默认跳过（本片首跑用 h7a/h7 截图校准坐标，见清单 §4.2/§0.8）。
HEARTBEAT_OPTIONAL_MINIMUMS = {"probe": 4}
# 必选快照（全部含 captured_at；带显式 parse_error / audio_files.present）。
HEARTBEAT_REQUIRED_SNAPSHOTS = (
    "pre/snapshot.json",
    "h7_cold/before.json", "h7_cold/snapshot.json",
    "prep/snapshot.json",
    "h4/b/snapshot.json", "h4/a/snapshot.json",
    "h1/snapshot.json", "h1/relaunch/snapshot.json",
    "h2/snapshot.json",
    "h3/snapshot.json", "h3/restart/snapshot.json", "h3/restore/snapshot.json",
    "h3/restart2/snapshot.json",
    "h5/setup/snapshot.json", "h5/snapshot.json",
    "h6/before.json", "h6/snapshot.json",
    "h8/snapshot.json",
    "post/snapshot.json",
)
# 必选诊断 OCR / 手动报告 / gap / 清理报告。
HEARTBEAT_REQUIRED_DIAGS = (
    "h7_cold/diag-ocr.json", "h4/b/diag-ocr.json", "h4/a/diag-ocr.json",
    "h1/diag-ocr.json", "h6/diag-ocr.json",
)
# h5（锁屏连听）不要求录屏/人工报告/gap：iPhone 锁屏后系统录屏会停止，老板 2026-12-18 拍板 B——
# 只锁屏播 6 首，用 App 状态（心跳事件/最近播放/播放快照 + 诊断精确文本）验证；
# “曲间 gap ≤2s / 锁屏歌名录制”登记为未验缺口（见返回值的 unverified 字段与裁判请求）。
HEARTBEAT_REQUIRED_REPORTS = ("h6/manual-report.json",)
HEARTBEAT_REQUIRED_GAPS = ("h6/gap-report.json",)
HEARTBEAT_REQUIRED_OTHER = ("cleanup/clean-cache.json",)
HEARTBEAT_REQUIRED_VIDEOS = ("manual/H6.mov",)
# 真机截图下限（device/heartbeat 下 PNG；场景计划 ~200 张）。
HEARTBEAT_MIN_SHOTS = 120

# h5 手动录屏：锁屏歌名 OCR（至少 4/6 首命中；≥5 个 expect 键）；h6 手动录屏 expect/forbid（必须全中/0 命中）。
H6_MANUAL_EXPECTS = ("暂时没有新歌了", "已停在最后一首", "心动模式")
H6_MANUAL_FORBIDS = ("暂无新歌", "暂时选不出下一首", "先按列表继续")
H5_MIN_TITLE_EXPECTS = 5
H5_MIN_TITLE_HITS = 4
# 锁屏连听 gap 口径（T2 正常路径）：曲终接续 ≤2s；降级（h6）另由手动提示 + 诊断证据，不按 gap 判。
H5_MAX_GAP_SECONDS = 2.0
H5_MIN_GAPS = 5
H5_MIN_SEGMENTS = 6
H5_MIN_AUDIBLE_SECONDS = 120.0
# h6 飞行模式：预取 2 首；录音应覆盖「当前曲尾段 + 2 首预取」= ≥3 个有声段。
H6_MIN_SEGMENTS = 3
H6_MIN_AUDIBLE_SECONDS = 10.0
H6_MIN_MEDIA_CACHE = 3  # 当前曲 1 + 预取 2（清缓存后）
# 清理后回填到「约 3 首里 1 首旧」的最近可达档（步进 0.05 无法精确回 1/3；0.30/0.35 文案一致）。
HEARTBEAT_RESTORE_SHARE_CHOICES = (0.30, 0.35)
HEARTBEAT_PRE_SHARE = 1.0 / 3.0

_HEARTBEAT_PRIMARY_SEPARATORS = ("/", "&", "、", ",", "，", "；", ";", "·")


def _hb_primary_artist(artists) -> str:
    """主歌手（与旧版/引擎 `primarySinger` 同口径的首个歌手段；仅用于证据比对）。"""
    if isinstance(artists, str):
        artists = [artists]
    for raw in artists or []:
        text = str(raw or "").strip()
        if not text:
            continue
        for sep in _HEARTBEAT_PRIMARY_SEPARATORS:
            text = text.split(sep)[0].strip()
        if text:
            return text
    return ""


def _hb_observed(artists) -> list[str]:
    """歌手字段里所有可见名字（拆分 `/`、`&`、`、` 等）；用于「歌手覆盖」比对。"""
    if isinstance(artists, str):
        artists = [artists]
    out: list[str] = []
    for raw in artists or []:
        for sep in _HEARTBEAT_PRIMARY_SEPARATORS:
            raw = str(raw or "").replace(sep, "\u0000")
        for part in str(raw).split("\u0000"):
            part = part.strip()
            if part:
                out.append(part)
    return out


def _hb_norm(text) -> str:
    return _norm_title(text)


def _hb_track_id_by_title(items: list[dict], title: str) -> str | None:
    for item in items or []:
        if _titles_match(title, item.get("title", "")):
            return str(item.get("id", ""))
    return None


def _hb_diag_unknown_picks(payload: dict) -> int:
    return sum(1 for pick in payload.get("picks") or [] if pick.get("reason") in (None, "", "unknown"))


def _hb_pick_titles(snapshot: dict, limit: int) -> list[dict]:
    """recent_plays 最新在前；取前 limit 条（= 最近 limit 首起播）。"""
    return list((snapshot.get("recent_plays") or {}).get("items") or [])[:limit]


def _hb_consecutive_three_same_artist(chronological: list[dict]) -> list[str]:
    """返回出现「连续 3 首同主歌手」的歌手名（应为空）。"""
    offenders: list[str] = []
    artists = [_hb_primary_artist(item.get("artists")) for item in chronological]
    for index in range(len(artists) - 2):
        window = artists[index:index + 3]
        if all(window) and len(set(window)) == 1:
            offenders.append(window[0])
    return offenders


def _hb_new_events(before: dict, after: dict) -> list[dict]:
    events = list((after.get("heartbeat") or {}).get("events") or [])
    return events[len((before.get("heartbeat") or {}).get("events") or []):]


def _hb_eligible_old_candidates(snapshot: dict) -> list[dict]:
    """旧爱池资格预检（证据侧复算）：收藏 ∪ 下载里、近 48h 未被播放事件播过的曲目。

    正式判定在引擎（`HeartbeatRanker.isEligibleForOldLove`，lastPlayed 为空或 >48h）；
    这里用快照的 events.startedAt（epoch）近似 lastPlayed，仅用于 prep 数据前提校验。
    """
    hb = snapshot.get("heartbeat") or {}
    played: dict[str, float] = {}
    for event in hb.get("events") or []:
        track_id = str(event.get("track_id", ""))
        # 2026-12-18 真机核对：快照里的 `started_at_epoch` 是 Cocoa 参考纪元（2001-01-01）秒数，
        # 不是 Unix epoch（两者差 978307200）；直接拿它和 captured_at 比会让所有曲目都像「没播过」。
        # 这里优先用 ISO `started_at`，缺省时把 Apple 纪元换算成 Unix。
        when = _parse_captured(event.get("started_at"))
        if when is None:
            raw_epoch = event.get("started_at_epoch")
            if isinstance(raw_epoch, (int, float)):
                when = datetime.fromtimestamp(float(raw_epoch) + 978307200.0, tz=timezone.utc)
        if track_id and when is not None:
            played[track_id] = max(played.get(track_id, 0.0), when.timestamp())
    captured = _parse_captured(snapshot.get("captured_at"))
    captured_epoch = captured.timestamp() if captured else 0.0
    seen: set[str] = set()
    out: list[dict] = []
    for section in ("favorites", "downloads"):
        items = (snapshot.get(section) or {}).get("items") or []
        for item in items:
            if section == "downloads" and item.get("status") != "completed":
                continue
            track_id = str(item.get("id", ""))
            if not track_id or track_id in seen:
                continue
            seen.add(track_id)
            last = played.get(track_id)
            if last is not None and captured_epoch and (captured_epoch - last) < 48.0 * 3600.0:
                continue
            out.append(item)
    return out


def device_heartbeat_entry(root: Path, evidence: Path) -> dict:
    """M7 片 2 心动真机走查（FR-HB-001~008 / FR-PLAY-005/007 / FR-SET-008 / D-06 / S2-14）。

    轮次在 `device/heartbeat/`（清单 §1/§5 一一对应）。checks 名与清单 §5 一一对应；
    `first_captured_at`（全部轮次/快照/报告/diag/gap/手动报告的最早 captured_at）挂到 `log_mtime`，
    由 `main()` 时间顺序铁律强制 ≥ code commit_time。
    """
    base = evidence / "device" / "heartbeat"
    issues: list[str] = []
    runs: dict[str, dict] = {}
    manifests: dict[str, dict] = {}

    for name, minimum in list(HEARTBEAT_ROUND_MINIMUMS.items()) + list(HEARTBEAT_OPTIONAL_MINIMUMS.items()):
        optional = name in HEARTBEAT_OPTIONAL_MINIMUMS
        path = base / name / "manifest.json"
        if not path.is_file():
            if optional:
                if (base / name).is_dir():
                    issues.append(f"可选轮 {name} 目录存在但缺 manifest.json")
                continue
            issues.append(f"缺 {name}/manifest.json")
            continue
        try:
            payload = json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001 - 坏文件要报红，不静默
            issues.append(f"{name}/manifest.json 解析失败：{exc}")
            continue
        manifests[name] = payload
        results = payload.get("results", [])
        failed = [row for row in results if not row.get("ok")]
        runs[name] = {"verdict": payload.get("verdict"),
                      "passed": len(results) - len(failed), "total": len(results),
                      "captured_at": payload.get("captured_at"), "optional": optional}
        if payload.get("verdict") != "PASS":
            issues.append(f"{name} 轮 verdict != PASS")
        if len(results) < minimum:
            issues.append(f"{name} 轮判据少于 {minimum} 条（实际 {len(results)}）")
        if failed:
            issues.append(f"{name} 轮有 {len(failed)} 条判据没过：{failed[0].get('id')}")
        if _parse_captured(payload.get("captured_at")) is None:
            issues.append(f"{name}/manifest.json 缺可解析的 captured_at")

    def json_file(relative: str, *, required: bool = True, kind: str = "文件") -> dict:
        path = base / relative
        if not path.is_file():
            if required:
                issues.append(f"缺 device/heartbeat/{relative}（{kind}）")
            return {}
        try:
            payload = json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001
            issues.append(f"device/heartbeat/{relative} 解析失败：{exc}")
            return {}
        if required and _parse_captured(payload.get("captured_at")) is None:
            issues.append(f"device/heartbeat/{relative} 缺可解析的 captured_at")
        return payload

    required_snaps = {relative: json_file(relative, kind="快照")
                      for relative in HEARTBEAT_REQUIRED_SNAPSHOTS}
    diags = {relative: json_file(relative, kind="诊断 OCR") for relative in HEARTBEAT_REQUIRED_DIAGS}
    reports = {relative: json_file(relative, kind="手动报告") for relative in HEARTBEAT_REQUIRED_REPORTS}
    gaps = {relative: json_file(relative, kind="gap 报告") for relative in HEARTBEAT_REQUIRED_GAPS}
    other_files = {relative: json_file(relative, kind="清理报告") for relative in HEARTBEAT_REQUIRED_OTHER}
    probe_manifest = "probe" in manifests
    probe_snap = json_file("probe/snapshot.json", required=False, kind="快照")

    pre = required_snaps["pre/snapshot.json"]
    h7_before = required_snaps["h7_cold/before.json"]
    h7_after = required_snaps["h7_cold/snapshot.json"]
    prep = required_snaps["prep/snapshot.json"]
    h4b = required_snaps["h4/b/snapshot.json"]
    h4a = required_snaps["h4/a/snapshot.json"]
    h1 = required_snaps["h1/snapshot.json"]
    h1r = required_snaps["h1/relaunch/snapshot.json"]
    h2 = required_snaps["h2/snapshot.json"]
    h3 = required_snaps["h3/snapshot.json"]
    h3r = required_snaps["h3/restart/snapshot.json"]
    h3restore = required_snaps["h3/restore/snapshot.json"]
    h3r2 = required_snaps["h3/restart2/snapshot.json"]
    h5_setup = required_snaps["h5/setup/snapshot.json"]
    h5 = required_snaps["h5/snapshot.json"]
    h6_before = required_snaps["h6/before.json"]
    h6 = required_snaps["h6/snapshot.json"]
    h8 = required_snaps["h8/snapshot.json"]
    post = required_snaps["post/snapshot.json"]

    d_h7 = diags["h7_cold/diag-ocr.json"]
    d_h4b = diags["h4/b/diag-ocr.json"]
    d_h4a = diags["h4/a/diag-ocr.json"]
    d_h1 = diags["h1/diag-ocr.json"]
    d_h6 = diags["h6/diag-ocr.json"]
    r_h6 = reports["h6/manual-report.json"]
    g_h6 = gaps["h6/gap-report.json"]
    clean_cache = other_files["cleanup/clean-cache.json"]

    def res_ok(round_name: str, result_id: str) -> bool:
        payload = manifests.get(round_name) or {}
        for row in payload.get("results", []):
            if row.get("id") == result_id:
                return bool(row.get("ok"))
        return False

    def res_detail(round_name: str, result_id: str) -> str:
        payload = manifests.get(round_name) or {}
        for row in payload.get("results", []):
            if row.get("id") == result_id:
                return str(row.get("detail") or "")
        return ""

    def rec_var(round_name: str, result_id: str) -> str:
        """`remember_var` 结果 detail 形如 `var = 文本`；取回 OCR 文本。"""
        detail = res_detail(round_name, result_id)
        return detail.split(" = ", 1)[1].strip() if " = " in detail else ""

    def setting(snapshot: dict, key: str):
        return ((snapshot.get("settings") or {}).get("values") or {}).get(key)

    def section_errors(snapshot: dict) -> list[str]:
        out: list[str] = []
        for key in ("settings", "heartbeat", "favorites", "downloads", "search_history",
                    "recent_plays", "recognize_history", "imports", "playback_snapshot", "legacy"):
            error = (snapshot.get(key) or {}).get("parse_error")
            if error:
                out.append(f"{key}:{error}")
        return out

    def healthy(snapshot: dict) -> bool:
        return bool(snapshot) and not section_errors(snapshot)

    def audio(snapshot: dict) -> dict:
        return snapshot.get("audio_files") or {}

    def audio_paths(snapshot: dict) -> set[str]:
        return {str(item.get("path")) for item in (audio(snapshot).get("unexpected") or [])
                if isinstance(item, dict) and item.get("path")}

    def audio_clean(snapshot: dict) -> bool:
        section = audio(snapshot)
        return (bool(snapshot) and section.get("present") is False
                and not (section.get("unexpected") or [])
                and int(section.get("unexpected_count") or 0) == 0
                and not (section.get("recording_only_in_known") or [])
                and not (section.get("scan_errors") or []))

    def fav_titles(snapshot: dict) -> list[str]:
        return [str(title) for title in ((snapshot.get("favorites") or {}).get("titles") or [])]

    def fav_items(snapshot: dict) -> list[dict]:
        return list((snapshot.get("favorites") or {}).get("items") or [])

    def downloads(snapshot: dict) -> dict:
        return snapshot.get("downloads") or {}

    def search(snapshot: dict) -> dict:
        return snapshot.get("search_history") or {}

    def recent(snapshot: dict) -> dict:
        return snapshot.get("recent_plays") or {}

    def hb(snapshot: dict) -> dict:
        return snapshot.get("heartbeat") or {}

    def playback(snapshot: dict) -> dict:
        return snapshot.get("playback_snapshot") or {}

    def legacy(snapshot: dict) -> dict:
        return snapshot.get("legacy") or {}

    def legacy_key(snapshot: dict) -> tuple:
        # 旧版 688 首自带文件与 v3 下载共用 Download/Music 目录（v3 下载落 JZ 音乐/Download/Music）；
        # 因此 Music 计数随本片增删 v3 下载变化（pre 688 → prep/h8 691、h6 删《演员》后 690、post 688）。
        # 旧版不动的判据 = Downloads DB sha + legacy 记录数 + Cover/Lyrics 计数不变；Music 单独按
        # legacy_music_ok 校验「pre 基数 + 当前 v3 已完成下载数」。
        raw = legacy(snapshot)
        counts = raw.get("file_counts") or {}
        return (raw.get("downloads_sha256"), raw.get("legacy_record_count"),
                tuple(sorted((k, v) for k, v in counts.items() if k != "Download/Music")))

    def legacy_music_ok(snapshot: dict) -> bool:
        raw = legacy(snapshot)
        counts = raw.get("file_counts") or {}
        base_counts = legacy(pre).get("file_counts") or {}
        expected = (int(base_counts.get("Download/Music") or 0)
                    + int(downloads(snapshot).get("completed_count") or 0))
        return int(counts.get("Download/Music") or 0) == expected

    def caches(snapshot: dict) -> dict:
        return snapshot.get("caches") or {}

    def share(snapshot: dict):
        value = setting(snapshot, "heartbeatOldShare")
        return float(value) if isinstance(value, (int, float)) else None

    def near(value, target: float, tol: float = 0.005) -> bool:
        return isinstance(value, (int, float)) and abs(float(value) - target) <= tol

    def titles_of(items: list[dict]) -> list[str]:
        return [str(item.get("title", "")) for item in items or []]

    def title_in(items: list[dict], title: str) -> bool:
        return any(_titles_match(title, item.get("title", "")) for item in items or [])

    def diag_counts(payload: dict) -> dict:
        return payload.get("pick_counts") or {}

    def diag_fallbacks(payload: dict) -> dict:
        return payload.get("fallbacks") or {}

    def diag_coldstart(payload: dict) -> dict:
        return payload.get("coldstart") or {}

    def manual_report_ok(report: dict, expects: tuple[str, ...], forbids: tuple[str, ...]) -> bool:
        if not report or report.get("ok") is not True:
            return False
        exp = report.get("expect") or {}
        forb = report.get("forbid") or {}
        return (all(bool(exp.get(text)) for text in expects)
                and all(text in forb and not forb.get(text) for text in forbids))

    # ── 时间链：所有轮次 manifest / 快照 / 诊断 / 报告 / gap / 清理 + 录屏 mtime ──────────────
    captured_all: list[datetime] = []
    for payload in list(manifests.values()) + list(required_snaps.values()) \
            + list(diags.values()) + list(reports.values()) + list(gaps.values()) \
            + list(other_files.values()) + [probe_snap]:
        stamp = _parse_captured(payload.get("captured_at"))
        if stamp is not None:
            captured_all.append(stamp)
    for video_name in HEARTBEAT_REQUIRED_VIDEOS:
        video_path = base / video_name
        if video_path.is_file():
            captured_all.append(datetime.fromtimestamp(video_path.stat().st_mtime, tz=timezone.utc))
    # 仅当所有必需文件都在时，时间链才完整；缺失时由 issues 报红。
    first_captured = min(captured_all).isoformat(timespec="seconds") if captured_all else None
    last_captured = max(captured_all).isoformat(timespec="seconds") if captured_all else None

    # ── 各轮数据准备 ──────────────────────────────────────────────────────────────
    pre_fav = fav_titles(pre)
    pre_legacy_key = legacy_key(pre)
    pre_audio_paths = audio_paths(pre)
    pre_share = share(pre)
    pre_search_count = search(pre).get("count")
    pre_recent_count = recent(pre).get("count")

    # h7：冷启动
    h7_before_hb = hb(h7_before)
    h7_after_hb = hb(h7_after)
    h7_new_events = _hb_new_events(h7_before, h7_after)
    h7_pick_items = _hb_pick_titles(h7_after, 5)  # 最新在前：p5..p1
    h7_pick_titles = titles_of(h7_pick_items)
    h7_pick_ids = [str(item.get("id", "")) for item in h7_pick_items]
    h7_pick_chrono = list(reversed(h7_pick_items))  # p1..p5（时间顺序）
    h7_cold_on = diag_coldstart(d_h7).get("on", 0)
    h7_cold_off = diag_coldstart(d_h7).get("off", 0)
    h7_hot_picks = diag_counts(d_h7).get("hot", 0)
    h7_reason_1 = rec_var("h7_cold", "h7-reason-1")
    h7_reason_2 = rec_var("h7_cold", "h7-reason-2")
    h7_reason_5 = rec_var("h7_cold", "h7-reason-5")
    h7_upcoming_title = rec_var("h7_cold", "h7-remember-upcoming")
    h7_diag_fallback = int(d_h7.get("fallback_total") or 0)
    h7_seed_title = rec_var("h7_cold/prep", "h7a-tap-row")

    # prep：数据准备
    prep_hb = hb(prep)
    prep_events = list(prep_hb.get("events") or [])
    prep_old = _hb_eligible_old_candidates(prep)
    prep_old_artists = sorted({_hb_primary_artist(item.get("artists")) for item in prep_old} - {""})
    prep_fav_items = fav_items(prep)
    prep_fav_artists = sorted({_hb_primary_artist(item.get("artists")) for item in prep_fav_items} - {""})
    prep_search_items = list(search(prep).get("items") or [])
    prep_search_keywords = list(search(prep).get("keywords") or [])
    prep_search_dated = all(isinstance(item.get("recorded_at"), str) and item.get("recorded_at")
                            for item in prep_search_items)
    prep_dl = downloads(prep)

    # h4b：0.6 → 3 首 oldLove
    h4b_diag = d_h4b
    # 诊断页「新的在上」→ OCR 截图按从上到下顺序拼接；`picks` 为「新→旧」，这里翻成时间顺序。
    # 注意：6 次「下一首」期间 lookahead 还会补 0–2 首未播预取（第 7/8 首），所以 `picks_total` 通常为 6–8；
    # **比例只按前 6 首（已播）判**，之后的为 upcoming 预取，不参与 oldLove 计数（第 7 位本身是 old 位）。
    h4b_picks = list(reversed(d_h4b.get("picks") or []))
    h4b_played = h4b_picks[:6]
    h4b_counts = diag_counts(h4b_diag)
    h4b_pick_items = _hb_pick_titles(h4b, 6)
    h4b_pick_ids = [str(item.get("id", "")) for item in h4b_pick_items]
    h4b_reasons = [rec_var("h4/b", f"h4b-reason-{i}") for i in range(1, 7)]
    h4b_old_reason_prefixes = ("你下载过", "你收藏过", "来自你导入的")
    h4b_old_reason_ok = all(
        any(prefix in (h4b_reasons[i - 1] or "") for prefix in h4b_old_reason_prefixes)
        for i in (2, 4, 5)
    )

    # h4a：0 → 0 首 oldLove
    h4a_diag = d_h4a
    h4a_picks = list(reversed(d_h4a.get("picks") or []))  # 新→旧 翻成时间顺序
    h4a_played = h4a_picks[:6]
    h4a_counts = diag_counts(h4a_diag)
    h4a_pick_items = _hb_pick_titles(h4a, 6)
    h4a_pick_ids = [str(item.get("id", "")) for item in h4a_pick_items]

    # h1：连听 6 首 + 理由 + 模式持久化
    h1_diag = d_h1
    h1_counts = diag_counts(h1_diag)
    h1_picks = list(reversed(h1_diag.get("picks") or []))  # 新→旧 翻成时间顺序
    h1_played = h1_picks[:6]
    h1_pick_items = _hb_pick_titles(h1, 6)
    h1_pick_ids = [str(item.get("id", "")) for item in h1_pick_items]
    h1_pick_titles = titles_of(h1_pick_items)
    h1_pick_chrono = list(reversed(h1_pick_items))
    h1_reasons = [rec_var("h1", f"h1-reason-{i}") for i in range(1, 7)]
    h1_titles_ocr = [rec_var("h1", f"h1-title-{i}") for i in range(1, 7)]
    h1_titles_match = all(
        any(_titles_match(ocr, actual) for actual in h1_pick_titles if actual)
        for ocr in h1_titles_ocr if ocr
    ) and all(bool(ocr) for ocr in h1_titles_ocr)

    # h2：队列（已播 + 即将播放 / 点播 / 上一首 / 只追加）
    h2_fav0 = rec_var("h2", "h2-remember-fav0")
    h2_up1 = rec_var("h2", "h2-remember-upcoming")
    h2_prev_title = rec_var("h2", "h2-prev-title")
    h2_pb = playback(h2)
    h2_fav_titles = fav_titles(h2)
    h2_queue_titles = [str(title) for title in (h2_pb.get("titles") or [])]
    h2_prefix_ok = bool(h2_fav_titles) and h2_queue_titles[:len(h2_fav_titles)] == h2_fav_titles
    h2_prev_matches = any(_titles_match(h2_prev_title, fav) for fav in h2_fav_titles)
    h2_prev_index = h2_pb.get("index")
    h2_prev_expected_index = len(h2_fav_titles) - 1  # 上一首 → 队列中「你比从前快乐」= 收藏第 5 行 index 4

    # h3：不感兴趣三入口 + 计数/恢复/重启保留
    h3_t0 = rec_var("h3", "h3-before-strip")
    h3_t1 = rec_var("h3", "h3-after-strip")
    h3_t2 = rec_var("h3", "h3-after-more")
    h3_u0 = rec_var("h3", "h3-upcoming-first")
    h3_u1 = rec_var("h3", "h3-upcoming-after")
    h3_recent_items = list(recent(h3).get("items") or [])
    h3_disliked = list(hb(h3).get("disliked_songs") or [])
    h3_disliked_artists = list(hb(h3).get("disliked_artists") or [])
    h3_t0_id = _hb_track_id_by_title(h3_recent_items, h3_t0)
    h3_t1_id = _hb_track_id_by_title(h3_recent_items, h3_t1)
    h3_t2_id = _hb_track_id_by_title(h3_recent_items, h3_t2)
    h3_recent_delta = int(recent(h3).get("count") or 0) - int(recent(h2).get("count") or 0)
    h3_events_delta = len(hb(h3).get("events") or []) - len(hb(h2).get("events") or [])
    # 老板 2026-12-18 拍板 A（不改产品）：真机重启续播会给同一首 t0 多记一条事件；
    # RecentPlays 按 TrackID 去重（上限 50），H3 的 t1/t2 可能此前已在最近列表。
    # 因此“播了 t1”与“最近含 t0/t1/t2”的真实可判据改写为：
    #   - 相对 h2 新增的已关闭事件 ≥2，且包含 t1（被点后接续的歌），不包含 u0（被 ✕ 移除的歌）；
    #   - 最近播放列表包含 t0/t1/t2（不要求条数恰好 +2）。
    h3_new_events = list(hb(h3).get("events") or [])[len(hb(h2).get("events") or []):]
    h3_t1_in_new_events = any(_titles_match(h3_t1, str(ev.get("title", ""))) for ev in h3_new_events)
    h3_u0_in_new_events = any(_titles_match(h3_u0, str(ev.get("title", ""))) for ev in h3_new_events)
    h3_recent_has_t0_t1_t2 = all(title_in(h3_recent_items, title) for title in (h3_t0, h3_t1, h3_t2))

    # h5：锁屏连听 6 首（录屏 gap + 事件/队列只追加 + 诊断）
    h5_setup_pb = playback(h5_setup)
    h5_pb = playback(h5)
    h5_new_events = _hb_new_events(h5_setup, h5)
    h5_new_completed = sum(1 for event in h5_new_events if event.get("completed"))
    h5_recent_delta = int(recent(h5).get("count") or 0) - int(recent(h5_setup).get("count") or 0)
    h5_queue_before = [str(title) for title in (h5_setup_pb.get("titles") or [])]
    h5_queue_after = [str(title) for title in (h5_pb.get("titles") or [])]
    h5_append_ok = bool(h5_queue_before) and h5_queue_after[:len(h5_queue_before)] == h5_queue_before
    # h5 状态证据（老板 2026-12-18 B：不录屏）。RecentPlays 按 TrackID 去重（同 H3），
    # 因此不要求 recent 条数 +6，而要求新关闭的 6 首（含 6 个不同 TrackID）都能在 recent 列表中找到。
    h5_new_titles = [str(event.get("title", "")) for event in h5_new_events if event.get("title")]
    h5_new_ids = [str(event.get("track_id", "")) for event in h5_new_events[:6]]
    h5_new_six_distinct = len(h5_new_ids) == 6 and len(set(h5_new_ids)) == 6
    h5_recent_items = list(recent(h5).get("items") or [])
    h5_recent_covers = (len(h5_new_titles) >= 6
                        and all(title_in(h5_recent_items, title) for title in h5_new_titles[:6]))
    # gap ≤2s / 锁屏歌名录制：未验（见 unverified），不再有 checks 项。

    # h6：飞行模式（已预取可接 + 无缓存降级提示不装死 + 末尾不回）
    h6_setup_pb = playback(h6_before)
    h6_pb = playback(h6)
    h6_new_events = _hb_new_events(h6_before, h6)
    h6_new_titles = [str(event.get("title", "")) for event in h6_new_events]
    h6_recent_delta = int(recent(h6).get("count") or 0) - int(recent(h6_before).get("count") or 0)
    h6_up1 = rec_var("h6/setup", "h6-remember-upcoming-1")
    h6_up2 = rec_var("h6/setup", "h6-remember-upcoming-2")
    h6_setup_fav = rec_var("h6/setup", "h6-remember-fav0")
    h6_diag_fb = diag_fallbacks(d_h6)
    h6_diag_picks = int(d_h6.get("picks_total") or 0)
    h6_diag_unknown = _hb_diag_unknown_picks(d_h6)
    h6_media = (caches(h6_before).get("media") or {}).get("file_count")
    h6_queue_before = [str(title) for title in (h6_setup_pb.get("titles") or [])]
    h6_queue_after = [str(title) for title in (h6_pb.get("titles") or [])]
    h6_prefix_ok = bool(h6_queue_before) and h6_queue_after[:len(h6_queue_before)] == h6_queue_before
    h6_index = h6_pb.get("index")
    h6_item_count = h6_pb.get("item_count")
    h6_position = h6_pb.get("position")
    h6_duration = h6_pb.get("duration")
    h6_at_tail = (isinstance(h6_index, int) and isinstance(h6_item_count, int)
                  and h6_index == h6_item_count - 1
                  and isinstance(h6_position, (int, float)) and isinstance(h6_duration, (int, float))
                  and h6_duration > 0 and float(h6_position) >= float(h6_duration) - 0.6)
    h6_last_title = h6_queue_after[-1] if h6_queue_after else ""
    h6_first_title = h6_queue_after[0] if h6_queue_after else ""
    h6_not_wrapped = bool(h6_last_title) and not _titles_match(h6_last_title, h6_first_title) \
        and _hb_ocr_titles_match(h6_up2 or "___", h6_last_title)
    # up1 被 next2 关闭 → 进 events；up2 是当前曲（末尾停住/杀 App 时 open 事件不落盘）→ 进 recent。
    # 2026-12-18 真机 OCR 备注：RapidOCR 偶发 1 字误读（h7 出现《三暝三日》→“三嘎三日”；h6 的 up1/up2=窗外/屋顶 OCR 正常）。
    # 为防同类误读：up1/up2 的“已播”以 setup 队列新增的末两首 + 新事件/recent 派生校验；OCR 标题仅作 1 字容错对齐。
    h6_queue_added = h6_queue_after[len(h6_queue_before):]
    h6_prefetched_up1 = h6_queue_added[0] if len(h6_queue_added) >= 2 else ""
    h6_prefetched_up2 = h6_queue_added[-1] if len(h6_queue_added) >= 2 else ""
    h6_prefetch_events_ok = (bool(h6_up1) and bool(h6_up2) and not _titles_match(h6_up1, h6_up2)
                             and len(h6_queue_added) >= 2
                             and _hb_ocr_titles_match(h6_up1, h6_prefetched_up1)
                             and _hb_ocr_titles_match(h6_up2, h6_prefetched_up2)
                             and title_in(h6_new_events, h6_prefetched_up1)
                             and title_in(list(recent(h6).get("items") or []), h6_prefetched_up1)
                             and title_in(list(recent(h6).get("items") or []), h6_prefetched_up2))
    h6_manual_ok = manual_report_ok(r_h6, H6_MANUAL_EXPECTS, H6_MANUAL_FORBIDS)
    h6_gap_ok = (g_h6.get("ok") is True
                 and int(g_h6.get("audible_segments") or 0) >= H6_MIN_SEGMENTS
                 and float(g_h6.get("audible_total_seconds") or 0) >= H6_MIN_AUDIBLE_SECONDS)

    # h8：回归
    h8_manifest_ok = all(res_ok("h8", rid) for rid in (
        "h8-discover-search-entry", "h8-favorites-title", "h8-favorites-count",
        "h8-player-open", "h8-mode-heartbeat", "h8-strip-visible",
        "h8-mode-single", "h8-mode-list", "h8-mode-shuffle", "h8-mode-heartbeat-2",
        "h8-mode-single-2", "h8-mode-list-2",
        "h8-downloads-completed", "h8-recognize-idle", "h8-recognize-history",
        "h8-search-title", "h8-search-history-chip",
        "h8-settings-group", "h8-settings-dislike-label", "h8-settings-count-zero",
        "h8-settings-restore-visible", "h8-settings-familiarity",
    ))
    h8_pb = playback(h8)

    # cleanup / post
    cleanup_manifest_ok = all(res_ok("cleanup", rid) for rid in (
        "cleanup-tab-favorites", "cleanup-favorites-keep-visible", "cleanup-favorites-one",
        "cleanup-favorites-count", "cleanup-downloads-before",
        "cleanup-tap-delete-1", "cleanup-tap-delete-2", "cleanup-tap-delete-3",
        "cleanup-downloads-empty", "cleanup-appearance-system",
        "cleanup-tap-clear-cache", "cleanup-confirm-cache",
        "cleanup-slider-default-text", "cleanup-heartbeat-zero",
        "cleanup-heartbeat-restore-visible",
        "cleanup-tap-clear-recognize", "cleanup-confirm-recognize",
        "cleanup-tap-clear-recent", "cleanup-confirm-recent",
        "cleanup-tap-clear-search", "cleanup-confirm-search",
        "cleanup-zero-search", "cleanup-zero-tracks",
        "cleanup-recognize-idle", "cleanup-history-empty",
    ))
    post_caches = caches(post)
    post_share = share(post)
    post_fav = fav_titles(post)
    post_hb = hb(post)

    # 截图：device/heartbeat 下全部 PNG（含手动轮 frames）。
    shots: list[Path] = []
    if base.is_dir():
        shots = sorted(base.rglob("*.png"))
    videos_ok = all((base / name).is_file() and (base / name).stat().st_size >= 1_000_000
                    for name in HEARTBEAT_REQUIRED_VIDEOS)
    # 录屏完整性（坏 sha 必红）：gap 报告里的 video_sha256 必须等于 manual/*.mov 的真实 sha256；
    # manual-report 的 video_bytes 若记录则须等于文件大小。
    video_rows: dict[str, dict] = {}
    video_integrity_ok = True
    for video_name, gap_payload, manual_payload in (
            ("manual/H6.mov", g_h6, r_h6),):
        video_path = base / video_name
        if not video_path.is_file():
            video_integrity_ok = False
            continue
        actual_sha = sha256(video_path)
        actual_bytes = video_path.stat().st_size
        report_bytes = manual_payload.get("video_bytes")
        row_ok = (gap_payload.get("video_sha256") == actual_sha
                  and report_bytes in (None, actual_bytes))
        video_rows[video_name] = {"bytes": actual_bytes, "sha256": actual_sha,
                                  "gap_video_sha256": gap_payload.get("video_sha256"),
                                  "manual_video_bytes": report_bytes, "ok": row_ok}
        video_integrity_ok = video_integrity_ok and row_ok

    checks: dict[str, bool] = {
        # ── pre：S1 收尾基线（1 收藏 / 0 下载 / 0 搜索 / 0 最近 / 0 事件 / 列表循环 / 滑杆默认 1/3 / 旧版在） ──
        "pre_baseline": healthy(pre)
        and setting(pre, "playMode") == "listLoop"
        and near(pre_share, HEARTBEAT_PRE_SHARE, 0.002)
        and setting(pre, "recognizeSeconds") == 12
        and setting(pre, "appearance") == "system"
        and (pre.get("settings") or {}).get("present") is True
        and fav_titles(pre) == ["你比从前快乐"]
        and downloads(pre).get("completed_count") == 0
        and search(pre).get("count") == 0
        and recent(pre).get("count") == 0
        and hb(pre).get("events_count") == 0
        and hb(pre).get("disliked_songs_count") == 0
        and (pre.get("imports") or {}).get("count") == 0
        and (pre.get("recognize_history") or {}).get("count") == 0
        and bool(legacy(pre).get("downloads_sha256"))
        and bool(re.fullmatch(r"[0-9a-f]{64}", str(legacy(pre).get("downloads_sha256") or "")))
        and int(legacy(pre).get("legacy_record_count") or 0) > 0
        and int((legacy(pre).get("file_counts") or {}).get("Download/Music") or 0) > 0,
        "pre_no_audio_files": audio_clean(pre),
        # ── h7：冷启动前提（无收藏/下载/导入/搜索，已关闭播放事件 <3） ─────────────────────────
        "h7_cold_precondition": healthy(h7_before) and audio_clean(h7_before)
        and (h7_before.get("favorites") or {}).get("count") == 0
        and downloads(h7_before).get("completed_count") == 0
        and search(h7_before).get("count") == 0
        and (h7_before.get("imports") or {}).get("count") == 0
        and int(h7_before_hb.get("events_count") or 0) <= 2
        and int(h7_before_hb.get("disliked_songs_count") or 0) == 0
        and int(recent(h7_before).get("count") or 0) >= 1
        and fav_titles(h7_after) == []
        and downloads(h7_after).get("completed_count") == 0
        and search(h7_after).get("count") == 0,
        "h7_hot_cache_ready": "section-kuwoHot.json" in list((caches(h7_before).get("discover") or {}).get("files") or [])
        and res_ok("h7_cold/prep", "h7a-tap-row")
        and res_ok("h7_cold/prep", "h7a-mini")
        and res_ok("h7_cold/prep", "h7a-favorites-empty"),
        "h7_hot_first": res_ok("h7_cold", "h7-upcoming-header")
        and res_ok("h7_cold", "h7-upcoming-hot-reason")
        and res_ok("h7_cold", "h7-remember-upcoming")
        and res_ok("h7_cold", "h7-pick1-hot")
        and res_ok("h7_cold", "h7-pick2-hot")
        and "热歌榜第" in h7_reason_1 and "热歌榜第" in h7_reason_2
        and bool(h7_upcoming_title),
        "h7_takeover": res_ok("h7_cold", "h7-pick5-not-hot")
        and res_ok("h7_cold", "h7-strip-after-takeover")
        and bool(h7_reason_5)
        and "热歌榜第" not in h7_reason_5
        and not any(word in h7_reason_5 for word in ("暂无新歌", "暂时没有新歌", "选不出下一首", "正在按你的口味"))
        and h7_cold_on >= 2 and h7_cold_off >= 1 and h7_hot_picks >= 2
        and int(d_h7.get("picks_total") or 0) >= 5,
        "h7_no_fallback": h7_diag_fallback == 0
        and res_ok("h7_cold", "h7-mode-heartbeat")
        and res_ok("h7_cold", "h7-strip-dislike-visible"),
        "h7_tracks_unique_diverse": healthy(h7_after) and len(h7_pick_items) >= 5
        and len(h7_pick_ids) == 5 and len(set(h7_pick_ids)) == 5
        and not _hb_consecutive_three_same_artist(h7_pick_chrono)
        and all(bool(rec_var("h7_cold", f"h7-title-{i}")) for i in range(1, 6))
        and len(h7_new_events) >= 4,
        # ── prep：真实五路数据（收藏 5 / 下载 3 / 搜索 6 带日期 / 播放事件 / 旧爱候选 ≥5 不重复歌手） ──
        "prep_runs": all(
            f"prep/p{i}" in manifests
            and (manifests[f"prep/p{i}"].get("verdict") == "PASS")
            for i in range(1, 7)
        ),
        "prep_data_ready": healthy(prep) and audio_clean(prep)
        and int((prep.get("favorites") or {}).get("count") or 0) >= 5
        and len(prep_fav_artists) >= 4
        and int(prep_dl.get("completed_count") or 0) >= 2
        and int(search(prep).get("count") or 0) >= 6
        and int(recent(prep).get("count") or 0) >= 4
        and len(prep_events) >= 4,
        "prep_search_dated": bool(prep_search_items) and prep_search_dated
        and len(set(prep_search_keywords)) >= 5,
        "prep_old_pool": len(prep_old) >= 5 and len(prep_old_artists) >= 5
        and len(prep_fav_items) >= 5
        and len(prep_events) >= 4,
        # ── h4b：滑杆 0.6（右端）→ 6 首里 3 首 oldLove；第 1 首永远新；6 首不重复/不连 3 同歌手 ──
        "h4b_slider_right": near(share(h4b), 0.6, 0.005)
        and res_ok("h4/b", "h4b-slider-text-right")
        and res_ok("h4/b", "h4b-tab-settings-1"),
        "h4b_old_love_three": len(h4b_picks) >= 6 and len(h4b_played) == 6
        and sum(1 for pick in h4b_played if pick.get("channel") == "oldLove") == 3
        and h4b_played[0].get("channel") != "oldLove"
        and len(h4b_picks) - 6 <= 2
        and _hb_diag_unknown_picks(h4b_diag) == 0
        and h4b_old_reason_ok
        and not any(word in reason for reason in h4b_reasons
                    for word in ("暂无新歌", "暂时没有新歌", "选不出下一首"))
        and all(bool(reason) for reason in h4b_reasons),
        "h4b_six_unique_diverse": healthy(h4b) and len(h4b_pick_items) >= 6
        and len(h4b_pick_ids) == 6 and len(set(h4b_pick_ids)) == 6
        and not _hb_consecutive_three_same_artist(list(reversed(h4b_pick_items))),
        "h4b_no_fallback": int(h4b_diag.get("fallback_total") or 0) == 0
        and res_ok("h4/b", "h4b-mode-heartbeat") and res_ok("h4/b", "h4b-strip-visible")
        and res_ok("h4/b", "h4b-mode-exit-list"),
        # ── h4a：滑杆 0（左端）→ 6 首全来自新通道（oldLove = 0） ─────────────────────────────
        "h4a_slider_left": near(share(h4a), 0.0, 0.005)
        and res_ok("h4/a", "h4a-slider-text-left")
        and res_ok("h4/a", "h4a-tab-settings-1"),
        "h4a_no_old_love": len(h4a_picks) >= 6 and len(h4a_played) == 6
        and sum(1 for pick in h4a_played if pick.get("channel") == "oldLove") == 0
        and len(h4a_picks) - 6 <= 2
        and _hb_diag_unknown_picks(h4a_diag) == 0
        and int(h4a_diag.get("fallback_total") or 0) == 0,
        "h4a_six_unique_diverse": healthy(h4a) and len(h4a_pick_items) >= 6
        and len(h4a_pick_ids) == 6 and len(set(h4a_pick_ids)) == 6
        and not _hb_consecutive_three_same_artist(list(reversed(h4a_pick_items))),
        "h4a_modes": res_ok("h4/a", "h4a-mode-listloop") and res_ok("h4/a", "h4a-mode-shuffle")
        and res_ok("h4/a", "h4a-mode-heartbeat") and res_ok("h4/a", "h4a-mode-exit-list"),
        # ── h1：切模式 + 每首有理由 + 连听 6 首不重复/不连 3 同歌手 + 杀进程重开仍心动模式 ──────
        "h1_mode_and_reason": res_ok("h1", "h1-mode-listloop")
        and res_ok("h1", "h1-mode-shuffle") and res_ok("h1", "h1-mode-heartbeat")
        and res_ok("h1", "h1-strip-visible")
        and len(h1_picks) >= 6 and len(h1_played) == 6
        and _hb_diag_unknown_picks(h1_diag) == 0
        and int(h1_diag.get("fallback_total") or 0) == 0
        and all(bool(reason) for reason in h1_reasons)
        and not any(word in reason for reason in h1_reasons
                    for word in ("暂无新歌", "暂时没有新歌", "选不出下一首", "正在按你的口味")),
        "h1_six_unique_diverse": healthy(h1) and len(h1_pick_items) >= 6
        and len(h1_pick_ids) == 6 and len(set(h1_pick_ids)) == 6
        and not _hb_consecutive_three_same_artist(h1_pick_chrono)
        and h1_titles_match,
        "h1_mode_persisted": healthy(h1) and setting(h1, "playMode") == "heartbeat"
        and playback(h1).get("mode") == "heartbeat"
        and isinstance(playback(h1).get("position"), (int, float))
        and float(playback(h1).get("position")) >= 3.0
        and res_ok("h1/relaunch", "h1r-mode-kept")
        and res_ok("h1/relaunch", "h1r-strip-visible")
        and res_ok("h1/relaunch", "h1r-player-open")
        and set(manifests) >= {"h1/relaunch"}
        and setting(h1r, "playMode") == "listLoop",
        # ── h2：队列弹层（已播+即将播放）/ 点 upcoming 播放 / 上一首 / 只追加前缀不变 ──────────
        "h2_queue_view": res_ok("h2", "h2-favorites-title")
        and res_ok("h2", "h2-mode-heartbeat") and res_ok("h2", "h2-strip-visible")
        and res_ok("h2", "h2-open-queue-1") and res_ok("h2", "h2-upcoming-header")
        and res_ok("h2", "h2-queue-origin") and res_ok("h2", "h2-queue-played")
        and res_ok("h2", "h2-remember-upcoming")
        and res_ok("h2", "h2-upcoming-play-visible") and res_ok("h2", "h2-tap-play-upcoming")
        and res_ok("h2", "h2-current-is-upcoming") and res_ok("h2", "h2-open-queue-2")
        and res_ok("h2", "h2-upcoming-header-2") and res_ok("h2", "h2-queue-played-row")
        and res_ok("h2", "h2-queue-current-row")
        and bool(h2_fav0) and bool(h2_up1) and not _titles_match(h2_fav0, h2_up1),
        "h2_previous": res_ok("h2", "h2-prev-title") and res_ok("h2", "h2-mode-after-prev")
        and bool(h2_prev_title) and h2_prev_matches
        and not _titles_match(h2_prev_title, h2_up1)
        and h2_prev_index == h2_prev_expected_index,
        "h2_append_only": healthy(h2) and h2_prefix_ok
        and len(h2_queue_titles) >= len(h2_fav_titles) + 1
        and h2_pb.get("origin") == "favorites"
        and _titles_match(h2_queue_titles[len(h2_fav_titles)], h2_up1),
        "h2_data_sane": healthy(h2) and audio_clean(h2)
        and fav_titles(h2) == fav_titles(prep)
        and downloads(h2).get("completed_count") == 3
        and legacy_key(h2) == pre_legacy_key and legacy_music_ok(h2)
        and setting(h2, "playMode") == "listLoop",
        # ── h3：不感兴趣三入口（理由条 / 更多菜单 / 即将播放 ✕）+ 计数 3 首 + 重启保留 + 恢复 + 重启 ──
        "h3_strip_dislike": res_ok("h3", "h3-strip-dislike")
        and res_ok("h3", "h3-before-strip") and res_ok("h3", "h3-after-strip")
        and res_ok("h3", "h3-strip-still")
        and bool(h3_t0) and bool(h3_t1) and not _titles_match(h3_t0, h3_t1),
        "h3_more_menu_dislike": res_ok("h3", "h3-more-title")
        and res_ok("h3", "h3-more-dislike-visible") and res_ok("h3", "h3-more-dislike")
        and res_ok("h3", "h3-after-more")
        and bool(h3_t2) and not _titles_match(h3_t1, h3_t2)
        and not _titles_match(h3_t0, h3_t2),
        "h3_upcoming_dislike": res_ok("h3", "h3-open-queue")
        and res_ok("h3", "h3-upcoming-header") and res_ok("h3", "h3-upcoming-first")
        and res_ok("h3", "h3-upcoming-play-visible")
        and res_ok("h3", "h3-upcoming-still") and res_ok("h3", "h3-upcoming-after")
        and res_ok("h3", "h3-current-kept")
        and res_ok("h3", "h3-strip-after-x")
        and bool(h3_u0) and bool(h3_u1) and not _titles_match(h3_u0, h3_u1)
        and int(hb(h3).get("disliked_songs_count") or 0) == 3,
        "h3_disliked_songs_match": len(h3_disliked) == 3
        and bool(h3_t0_id) and bool(h3_t1_id) and bool(h3_t2_id)
        and h3_t0_id in h3_disliked and h3_t1_id in h3_disliked
        and h3_t2_id not in h3_disliked
        and len(set(h3_disliked)) == 3,
        "h3_artists_penalized": len(h3_disliked_artists) >= 2
        and len({_hb_primary_artist(item.get("artists")) for item in h3_recent_items[:3]} - {""}) >= 2,
        "h3_state_deltas": len(h3_new_events) >= 2 and h3_t1_in_new_events
        and not h3_u0_in_new_events and h3_recent_has_t0_t1_t2,
        "h3_settings_count": res_ok("h3", "h3-settings-group")
        and res_ok("h3", "h3-settings-label") and res_ok("h3", "h3-settings-count")
        and res_ok("h3", "h3-settings-restore-visible")
        and int(hb(h3).get("disliked_songs_count") or 0) == 3,
        "h3_restart_keeps": res_ok("h3/restart", "h3restart-settings-group")
        and res_ok("h3/restart", "h3restart-settings-count")
        and res_ok("h3/restart", "h3restart-settings-restore-visible")
        and sorted(hb(h3r).get("disliked_songs") or []) == sorted(h3_disliked)
        and sorted(hb(h3r).get("disliked_artists") or []) == sorted(h3_disliked_artists),
        "h3_restore_clears": res_ok("h3/restore", "h3restore-settings-count-before")
        and res_ok("h3/restore", "h3restore-tap-restore")
        and res_ok("h3/restore", "h3restore-settings-count-after")
        and hb(h3restore).get("disliked_songs_count") == 0
        and hb(h3restore).get("disliked_artists_count") == 0,
        "h3_restart_after_restore": res_ok("h3/restart2", "h3restart2-settings-count")
        and hb(h3r2).get("disliked_songs_count") == 0
        and hb(h3r2).get("disliked_artists_count") == 0,
        # ── h5：锁屏连听 6 首（老板 2026-12-18 B：状态证据；gap/录屏不再作为 check，未验缺口登记） ──
        "h5_events_and_append": healthy(h5) and audio_clean(h5) and audio_clean(h5_setup)
        and len(h5_new_events) >= 6 and h5_new_completed >= 5
        and h5_new_six_distinct and h5_recent_covers
        and h5_append_ok
        and int(h5_pb.get("item_count") or 0) >= len(h5_queue_before) + 6
        and int(h5_pb.get("index") or 0) >= int(h5_setup_pb.get("index") or 0) + 6
        and h5_pb.get("mode") == "heartbeat"
        and h5_pb.get("origin") == h5_setup_pb.get("origin")
        and legacy_key(h5) == pre_legacy_key and legacy_music_ok(h5)
        and fav_titles(h5) == fav_titles(prep),
        "h5_data_sane": healthy(h5) and fav_titles(h5) == fav_titles(prep)
        and downloads(h5).get("completed_count") == 3
        and near(share(h5), 0.0, 0.005)
        and legacy_key(h5) == pre_legacy_key and legacy_music_ok(h5),
        # ── h6：飞行模式（已预取 2 首可接 / 末尾不回 + 提示不装死 / 诊断 fallback:end） ──────────
        "h6_prefetch_ready": healthy(h6_before) and audio_clean(h6_before)
        and res_ok("h6/setup", "h6-mode-heartbeat")
        and res_ok("h6/setup", "h6-upcoming-header")
        and res_ok("h6/setup", "h6-remember-upcoming-1")
        and res_ok("h6/setup", "h6-remember-upcoming-2")
        and res_ok("h6/setup", "h6-upcoming-play-visible")
        and res_ok("h6/setup", "h6-confirm-cache")
        and isinstance(h6_media, int) and h6_media >= H6_MIN_MEDIA_CACHE
        and bool(h6_up1) and bool(h6_up2) and not _titles_match(h6_up1, h6_up2)
        and h6_setup_pb.get("origin") == "favorites"
        and h6_setup_pb.get("mode") == "heartbeat",
        "h6_manual_fallback_notice": h6_manual_ok,
        "h6_offline_prefetch_played": healthy(h6) and audio_clean(h6)
        and h6_prefetch_events_ok
        and len(h6_new_events) >= 2 and h6_recent_delta >= 2
        and title_in(list(recent(h6).get("items") or []), h6_prefetched_up1)
        and title_in(list(recent(h6).get("items") or []), h6_prefetched_up2),
        "h6_tail_no_wrap": h6_at_tail and h6_prefix_ok and h6_not_wrapped
        and int(h6_pb.get("item_count") or 0) >= len(h6_queue_before) + 2
        and h6_pb.get("mode") == "heartbeat"
        and h6_pb.get("origin") == "favorites"
        and _titles_match(h6_first_title, h6_setup_fav or "___"),
        "h6_diag_fallback": h6_diag_picks >= 2
        and int(h6_diag_fb.get("end", 0)) >= 1
        and int(h6_diag_fb.get("list", 0)) == 0
        and int(h6_diag_fb.get("replay", 0)) == 0
        and int(h6_diag_fb.get("none", 0)) == 0
        and h6_diag_unknown == 0,
        "h6_gap_audible": h6_gap_ok,
        "h6_data_sane": healthy(h6) and fav_titles(h6) == fav_titles(prep)
        # 本片 h6 为造“无离线旧爱”状态，老板 2026-12-18 批 A：临时删《演员》下载（3→2）；
        # 要求 h6 前后下载数不变且在 {2,3}（h6 后补回《演员》恢复 3，供 h8/cleanup）。
        and downloads(h6).get("completed_count") == downloads(h6_before).get("completed_count")
        and downloads(h6).get("completed_count") in (2, 3)
        and near(share(h6), 0.0, 0.005)
        and legacy_key(h6) == pre_legacy_key and legacy_music_ok(h6),
        # ── h8：回归（五 Tab / 四模式 / 收藏·下载·搜索·设置·识曲冒烟 / 数据不污染） ─────────────
        "h8_regression": h8_manifest_ok,
        "h8_data_sane": healthy(h8) and audio_clean(h8)
        and setting(h8, "playMode") == "listLoop"
        and near(share(h8), 0.0, 0.005)
        and setting(h8, "appearance") == "system"
        and fav_titles(h8) == fav_titles(prep)
        and downloads(h8).get("completed_count") == 3
        and int((h8.get("recognize_history") or {}).get("count") or 0) == 0
        # 播放快照存 PlaybackMode.rawValue（列表循环=repeatAll）；settings.playMode 才是 listLoop。
        and h8_pb.get("mode") == playback(pre).get("mode")
        and isinstance(h8_pb.get("position"), (int, float))
        and float(h8_pb.get("position")) >= 3.0
        and legacy_key(h8) == pre_legacy_key and legacy_music_ok(h8),
        # ── cleanup / post：复原（收藏回 1 首 / 下载 0 / 搜索·最近·识曲 0 / 外观 system / 滑杆 0.35 / 缓存空） ──
        "cleanup_actions": cleanup_manifest_ok,
        "cleanup_post_restored": healthy(post) and audio_clean(post)
        and post_fav == pre_fav
        and downloads(post).get("completed_count") == 0
        and int(downloads(post).get("count") or 0) == 0
        and search(post).get("count") == 0 == pre_search_count
        and recent(post).get("count") == 0 == pre_recent_count
        and (post.get("recognize_history") or {}).get("count") == 0
        and setting(post, "appearance") == setting(pre, "appearance") == "system"
        and setting(post, "recognizeSeconds") == setting(pre, "recognizeSeconds") == 12
        and setting(post, "playMode") == setting(pre, "playMode") == "listLoop"
        and isinstance(post_share, (int, float))
        and any(abs(float(post_share) - choice) <= 0.006 for choice in HEARTBEAT_RESTORE_SHARE_CHOICES)
        and res_ok("cleanup", "cleanup-slider-default-text")
        and post_hb.get("disliked_songs_count") == 0
        and post_hb.get("disliked_artists_count") == 0
        and post_hb.get("parse_error") is None
        and int(post_hb.get("events_count") or 0) >= int(hb(pre).get("events_count") or 0) + 10
        and legacy_key(post) == pre_legacy_key and legacy_music_ok(post)
        and not (audio_paths(post) - pre_audio_paths)
        and not (post_caches.get("discover") or {}).get("present")
        and not (post_caches.get("images") or {}).get("present")
        and not (post_caches.get("url_cache") or {}).get("present")
        and int((post_caches.get("media") or {}).get("file_count") or 0) == 0
        and clean_cache.get("ok") is True,
        "manual_videos_present": videos_ok,
        "manual_video_integrity": video_integrity_ok,
        "heartbeat_shots_present": len(shots) >= HEARTBEAT_MIN_SHOTS,
    }
    if probe_manifest:
        checks["probe_data_ready"] = healthy(probe_snap)

    for name, ok in checks.items():
        if not ok:
            issues.append(f"心动真机检查未过：{name}")
    if len(shots) < HEARTBEAT_MIN_SHOTS:
        issues.append(f"心动真机截图少于 {HEARTBEAT_MIN_SHOTS} 张（实际 {len(shots)}）")

    optional_ran = sorted(set(manifests) & set(HEARTBEAT_OPTIONAL_MINIMUMS))
    optional_skipped = sorted(set(HEARTBEAT_OPTIONAL_MINIMUMS) - set(manifests))

    def snapshot_brief(snapshot: dict) -> dict:
        hb_section = hb(snapshot)
        return {
            "captured_at": snapshot.get("captured_at"),
            "settings": {"play_mode": setting(snapshot, "playMode"),
                         "heartbeat_old_share": share(snapshot),
                         "recognize_seconds": setting(snapshot, "recognizeSeconds"),
                         "appearance": setting(snapshot, "appearance")},
            "favorites": {"count": (snapshot.get("favorites") or {}).get("count"),
                          "titles": fav_titles(snapshot)},
            "downloads": {"count": downloads(snapshot).get("count"),
                          "completed_count": downloads(snapshot).get("completed_count"),
                          "completed_titles": downloads(snapshot).get("completed_titles") or []},
            "search_history": {"count": search(snapshot).get("count"),
                               "keywords": search(snapshot).get("keywords") or []},
            "recent_plays": {"count": recent(snapshot).get("count"),
                             "titles": recent(snapshot).get("titles") or []},
            "recognize_history": {"count": (snapshot.get("recognize_history") or {}).get("count")},
            "imports": {"present": (snapshot.get("imports") or {}).get("present"),
                        "count": (snapshot.get("imports") or {}).get("count")},
            "heartbeat": {
                "present": hb_section.get("present"),
                "events_count": hb_section.get("events_count"),
                "events_completed_count": hb_section.get("events_completed_count"),
                "disliked_songs": hb_section.get("disliked_songs") or [],
                "disliked_artists": hb_section.get("disliked_artists") or [],
                "recent_event_titles": [str(event.get("title", "")) for event in
                                        (hb_section.get("events") or [])[-12:]],
            },
            "playback_snapshot": {
                "present": (snapshot.get("playback_snapshot") or {}).get("present"),
                "mode": playback(snapshot).get("mode"),
                "origin": playback(snapshot).get("origin"),
                "index": playback(snapshot).get("index"),
                "item_count": playback(snapshot).get("item_count"),
                "position": playback(snapshot).get("position"),
                "duration": playback(snapshot).get("duration"),
            },
            "legacy": legacy(snapshot),
            "caches": {
                name: {"present": (caches(snapshot).get(name) or {}).get("present"),
                       "file_count": (caches(snapshot).get(name) or {}).get("file_count")}
                for name in ("discover", "images", "media", "url_cache")
            },
            "audio_files": {
                "present": audio(snapshot).get("present"),
                "unexpected_count": audio(snapshot).get("unexpected_count"),
            },
        }

    return {
        "id": "device/heartbeat",
        "command": ("tools/dev/mtc_runner.py（M7_HB_H7A/H7/PREP1..6/H4B/H4A/H1/H1_RELAUNCH/H2/H3"
                    "/H3_RESTART/H3_RESTORE/H3_RESTART2/H5_SETUP/H6_SETUP/H6_DIAG/H8/CLEANUP；"
                    "h6 diag=keep_existing（不杀进程）；cleanup 首跑失败→ M7_HB_CLEANUP_CONT 续跑）"
                    " + tools/dev/device_heartbeat_evidence.py（--snapshot-json / --diag-ocr-json / --diag-text-json / --gap-json）"
                    " + tools/dev/discover_manual_verify.py（h6 机主录屏）"
                    " + tools/dev/phone_latest_recording.py（取录屏）"
                    " + tools/dev/device_discover_evidence.py --clean-cache（cleanup）"),
        "ok": not issues and all(checks.values()),
        "issues": issues,
        "runs": runs,
        "optional_rounds": {"ran": optional_ran, "skipped": optional_skipped},
        "checks": checks,
        "pre": snapshot_brief(pre),
        "post": snapshot_brief(post),
        "h7": {"before": snapshot_brief(h7_before), "after": snapshot_brief(h7_after),
               "seed_title": h7_seed_title,
               "picks": [{"title": item.get("title"), "track_id": item.get("id"),
                          "artists": item.get("artists")} for item in h7_pick_chrono],
               "reasons_ocr": {"pick1": h7_reason_1, "pick2": h7_reason_2, "pick5": h7_reason_5},
               "diag": {"picks_total": d_h7.get("picks_total"),
                        "pick_counts": d_h7.get("pick_counts"),
                        "coldstart": d_h7.get("coldstart"),
                        "fallbacks": d_h7.get("fallbacks")}},
        "prep": {"favorites": {"count": (prep.get("favorites") or {}).get("count"),
                               "titles": fav_titles(prep),
                               "artists": prep_fav_artists},
                 "downloads": {"completed_count": prep_dl.get("completed_count"),
                               "completed_titles": prep_dl.get("completed_titles") or []},
                 "search": {"count": search(prep).get("count"),
                            "keywords": prep_search_keywords,
                            "all_dated": prep_search_dated},
                 "recent_count": recent(prep).get("count"),
                 "events_count": len(prep_events),
                 "eligible_old_candidates": [item.get("title") for item in prep_old],
                 "eligible_old_artists": prep_old_artists},
        "h4b": {"share": share(h4b), "picks_total": d_h4b.get("picks_total"),
                "played_count": len(h4b_played),
                "upcoming_planned": max(0, len(h4b_picks) - 6),
                "played_channels": [pick.get("channel") for pick in h4b_played],
                "pick_counts": h4b_counts,
                "picks": [{"channel": pick.get("channel"), "reason": pick.get("reason"),
                           "track": pick.get("track")} for pick in h4b_picks],
                "reasons_ocr": h4b_reasons,
                "tracks": [{"title": item.get("title"), "track_id": item.get("id"),
                            "artists": item.get("artists")} for item in h4b_pick_items]},
        "h4a": {"share": share(h4a), "picks_total": d_h4a.get("picks_total"),
                "played_count": len(h4a_played),
                "upcoming_planned": max(0, len(h4a_picks) - 6),
                "played_channels": [pick.get("channel") for pick in h4a_played],
                "pick_counts": h4a_counts,
                "picks": [{"channel": pick.get("channel"), "reason": pick.get("reason"),
                           "track": pick.get("track")} for pick in h4a_picks],
                "tracks": [{"title": item.get("title"), "track_id": item.get("id"),
                            "artists": item.get("artists")} for item in h4a_pick_items]},
        "h1": {"picks_total": d_h1.get("picks_total"),
               "played_count": len(h1_played),
               "upcoming_planned": max(0, len(h1_picks) - 6),
               "played_channels": [pick.get("channel") for pick in h1_played],
               "pick_counts": h1_counts,
               "reasons": [{"channel": pick.get("channel"), "reason": pick.get("reason"),
                            "track": pick.get("track")} for pick in h1_picks],
               "titles_ocr": h1_titles_ocr, "reasons_ocr": h1_reasons,
               "tracks": [{"title": item.get("title"), "track_id": item.get("id"),
                           "artists": item.get("artists")} for item in h1_pick_chrono]},
        "h2": {"fav0": h2_fav0, "upcoming": h2_up1, "prev_title": h2_prev_title,
               "queue_titles": h2_queue_titles, "index": h2_pb.get("index"),
               "origin": h2_pb.get("origin")},
        "h3": {"t0": h3_t0, "t1": h3_t1, "t2": h3_t2, "upcoming_tap": h3_u0,
               "upcoming_after": h3_u1,
               "disliked_songs": h3_disliked, "disliked_artists": h3_disliked_artists,
               "restart_same": {"songs": hb(h3r).get("disliked_songs"),
                                "artists": hb(h3r).get("disliked_artists")},
               "after_restore": {"songs": hb(h3restore).get("disliked_songs"),
                                 "artists": hb(h3restore).get("disliked_artists")}},
        "h5": {"method": "state-only（老板 2026-12-18 B：iPhone 锁屏后系统录屏停止，不录屏）",
               "gap_unverified": True, "manual_titles_unverified": True,
               "events_delta": len(h5_new_events), "completed_delta": h5_new_completed,
               "recent_delta": h5_recent_delta,
               "new_event_titles": h5_new_titles[:6],
               "new_event_ids_distinct": len(h5_new_ids) == 6 and len(set(h5_new_ids)) == 6,
               "recent_covers_new_events": h5_recent_covers,
               "queue_before": len(h5_queue_before), "queue_after": len(h5_queue_after),
               # 长锁屏后 App 进程重启：内存诊断环 0 条；H5_DIAG 4/5 失败并归档（老板 2026-12-18 A）。
               "diag_available": False,
               "process_restart_observed": True},
        "h6": {"manual": {"ok": r_h6.get("ok"), "duration_sec": r_h6.get("duration_sec"),
                          "frames": r_h6.get("frames"),
                          "expect": r_h6.get("expect"), "forbid": r_h6.get("forbid")},
               "gap": {"ok": g_h6.get("ok"), "audible_segments": g_h6.get("audible_segments"),
                       "audible_total_seconds": g_h6.get("audible_total_seconds"),
                       "gaps": g_h6.get("gaps") or []},
               "upcoming": [h6_up1, h6_up2], "fav0": h6_setup_fav,
               "prefetched_titles_from_queue": [h6_prefetched_up1, h6_prefetched_up2],
               "up1_ocr": h6_up1, "up2_ocr": h6_up2,
               "ocr_note": "RapidOCR 偶发 1 字误读（h7 出现《三暝三日》→“三嘎三日”；h6 的 up1/up2=窗外/屋顶 OCR 正常）；up1/up2 以队列新增末两首+事件/recent 派生校验，OCR 标题仅按 1 字容错对齐",
               "downloads_before": downloads(h6_before).get("completed_count"),
               "media_cache_before": h6_media,
               "events_delta": len(h6_new_events), "recent_delta": h6_recent_delta,
               "queue_before": len(h6_queue_before), "queue_after": len(h6_queue_after),
               "playback": {"index": h6_index, "item_count": h6_item_count,
                            "position": h6_position, "duration": h6_duration},
               "diag": {"picks_total": h6_diag_picks, "pick_counts": d_h6.get("pick_counts"),
                        "fallbacks": d_h6.get("fallbacks")}},
        "h8": {"picks": h8_manifest_ok, "playback": {"mode": h8_pb.get("mode"),
                                                     "position": h8_pb.get("position")}},
        "cleanup": {"clean_cache_ok": clean_cache.get("ok"),
                    "removed": len(clean_cache.get("removed") or []),
                    "post_share": post_share},
        "manual_videos": video_rows,
        # 未验项/真机重置偏差（不是 PASS，也不冒充干净通过）：h5 录屏类缺口（老板 2026-12-18 B/A）
        # + h7/h4b 两次「清 v3 HeartbeatState 后重跑」（老板批准 A，旧 attempt 归档保留）。
        "unverified": [
            {
                "check": "h4b 旧爱池 48h 新鲜度（真机重置偏差，老板批准）",
                "reason": "h4b 首跑（device/h4b-attempt1-diag-miss，14:43:35 +0800，events 26）真机动作 41/41 全过，"
                          "但诊断截图 18 屏漏 2 条 pick（App 已杀，内存诊断环丢失）；重跑需旧爱池可用，"
                          "老板 2026-12-18 14:48:05 选 A：清 v3 Data/HeartbeatState.json 主+.bak 后重跑 h4b（只动 v3 状态，不碰旧版/产品）。"
                          "后果：attempt1 已播的 十年/晴天/演员 在重跑时重新进入 oldLove 池 → h4b 的 oldLove=3/6 是「重置后旧爱池」的结果，"
                          "不等同于完整 48h 新鲜度窗口下首次规划；h4b 诊断/快照本身一致（picks_total=7、第 1 首 recall、pos2/4/5 为下载理由）。"
                          "该偏差登记为未验口径（不作为干净 PASS 背书）；attempt1 已归档保留。"
                          "另：主轮 h4/b/snapshot.json 的 events[0..1]=聊表心意（14:49:37）、events[2..11]=梦中的婚礼（14:50:47–15:00:05）"
                          "来自归档的中间失败中试 device/h4b-attempt2-wrong-start-mode/（首屏 14:49:45、manifest 14:54:55、41 步 20 项 FAIL："
                          "mode 5 项错位、diag 12 屏未找到 heartbeat.pick）与主轮自动续播，仅 events[12..16] 为主轮 picks 写入；"
                          "这些曲目不在收藏∪下载（oldLove 候选池），不影响 oldLove=3/6 的成立。",
            },
            {
                "check": "h7 冷启动窗口（真机重置偏差，老板批准）",
                "reason": "h7 首跑（device/h7_cold-attempt1-chart-seed，13:55，events 6/recent 7/队列 chart 26 首）因 T4 已在队列硬排除"
                          "与整列热榜 seed 冲突判 30/33；老板 2026-12-18 13:59:44 选 A：改单曲收藏 seed（不改产品），"
                          "用 App 界面恢复 1 首收藏、清最近/搜索、模式回列表循环，并授权删一次 v3 HeartbeatState 主+.bak 后重跑 h7（14:09 起）。"
                          "后果：最终 h7_cold/before 是重置后的单窗口（before events=0/recent=1/favorites=0/单曲队列），硬条件成立但依赖该重置；"
                          "旧 attempt 归档保留；h7 冷启动判据不以「不可重跑、事件无法清」背书。",
            },
            {
                "check": "h5 gap ≤2s / 锁屏歌名录制",
                "reason": "iPhone 锁屏后系统屏幕录制停止（平台限制）；老板 2026-12-18 选 B："
                          "只锁屏播 6 首，用 App 状态（心跳事件/最近播放/播放快照）验证，"
                          "gap 与录屏证据登记为未验，不作为 PASS。",
            },
            {
                "check": "h5 诊断环（picks/fallback/coldstart）",
                "reason": "锁屏实际持续约 47 分钟；解锁后诊断页显示“记录条数 0 条 / 上次启动未正常退出（可能闪退）”，"
                          "App 进程已重启，内存诊断环清空；H5_DIAG 4/5 FAIL（缺 heartbeat.pick）已归档到 "
                          "device/h5-diag-attempt1-empty-ring/。老板 2026-12-18 选 A：保留 setup↔解锁快照的 "
                          "11 首 completed 事件/队列 5→16/recent 覆盖证据，去掉 h5_diag 检查与 H5_DIAG 轮，"
                          "h5 诊断未验，不作为 PASS。",
            },
        ],
        "screenshots_count": len(shots),
        "shots": [str(path.relative_to(root)) for path in shots],
        "first_captured_at": first_captured,
        "last_captured_at": last_captured,
        # main() 时间顺序铁律只看 `log_mtime`：挂最早 captured_at → 任一轮早于 code commit_time 整条判红。
        "log_mtime": first_captured,
    }


# ════════════════════════════════════════════════════════════════════════════════════
# M7 片 3 助眠真机（D-S01..D-S11；FR-SLEEP-001~008；S3-13）
# ════════════════════════════════════════════════════════════════════════════════════

SLEEP_ROUND_MINIMUMS = {
    "pre": 1,
    "d_s01": 12,
    "d_s02": 20,
    "d_s03": 13,
    "d_s03_relaunch": 8,
    "d_s04": 38,
    "d_s04_lock/setup": 10,
    "d_s04_lock/diag": 5,
    "d_s05": 15,
    "d_s05_clean": 18,
    "d_s06": 14,
    "d_s06_lock/setup": 8,
    "d_s06_lock/diag": 5,
    "d_s07": 16,
    "d_s07/lock_diag": 12,
    "d_s08/setup": 8,
    "d_s08/diag": 6,
    "d_s10": 10,
    "d_s11": 30,
    "d_s11/lock_diag": 2,
    "cleanup": 26,
}
# 可选轮：D-S09（U13 源可达性/许可探针；默认**不做**——需老板先批预算，不联网/不默认执行）。
SLEEP_OPTIONAL_MINIMUMS = {"d_s09": 1}

# 必选快照（全部含 captured_at；带显式 parse_error / sleep_assets 可读性）。
SLEEP_REQUIRED_SNAPSHOTS = (
    "pre/snapshot.json", "pre/snapshot_after.json",
    "d_s03/snapshot.json", "d_s03_relaunch/snapshot.json",
    "d_s05/snapshot.json", "d_s05_clean/snapshot.json",
    "d_s06/snapshot.json", "d_s06_lock/snapshot.json",
    "d_s08/before.json", "d_s08/snapshot.json",
    "d_s10/snapshot.json", "d_s11/snapshot.json",
    "post/snapshot.json",
)
# 必选诊断（截图 OCR 或诊断页「复制全部」精确文本；`diag-ocr.json` 文件名沿用 S2 口径，
# 内部 `source` 字段区分 `mtc_probe.ocr_items` / `clipboard(复制全部)`）。
SLEEP_REQUIRED_DIAGS = (
    "d_s02/diag-ocr.json",
    "d_s03/diag-ocr.json",
    "d_s03_relaunch/diag-ocr.json",
    "d_s04/diag-ocr.json",
    "d_s04_lock/diag/diag-ocr.json",
    "d_s05/diag-ocr.json",
    "d_s05_clean/diag-ocr.json",
    "d_s06/diag-ocr.json",
    "d_s06_lock/diag/diag-ocr.json",
    "d_s07/lock_diag/diag-ocr.json",
    "d_s08/diag/diag-ocr.json",
    "d_s10/diag-ocr.json",
)
# 机主/操作者手动报告：`{captured_at, case, operator, checks:[{id, ok, detail}]}`。
SLEEP_REPORT_SPECS = {
    "d_s02/manual-report.json": ("three_layers_audible", "per_layer_volume_audible",
                                 "close_one_others_continue", "no_pops"),
    "d_s04/manual-report.json": ("fade_gradual_30s", "stop_then_retained",
                                 "paused_timer_no_fade"),
    "d_s04_lock/manual-report.json": ("lock_fade_gradual_30s", "lock_ended_stopped"),
    "d_s06/manual-report.json": ("no_overlap_music_then_sleep", "no_overlap_sleep_then_music",
                                 "paused_resume_by_new_layer"),
    "d_s06_lock/manual-report.json": ("lock_shows_sleep_owner",
                                      "remote_playpause_controls_sleep",
                                      "remote_next_prev_seek_ignored",
                                      "no_overlap_sleep_owner",
                                      "old_24110_no_music_restart"),
    "d_s07/manual-report.json": ("background_continues", "lock_continues", "pause_retains"),
    "d_s08/manual-report.json": ("downloaded_audible_in_airplane",
                                 "undownloaded_offline_notice"),
    "d_s10/manual-report.json": ("mp3_loop_no_click", "wav_loop_no_click",
                                 "no_dropout_or_stop", "four_min_each"),
    "d_s11/manual-report.json": ("music_owner_lock_shows_song", "remote_playpause_music_ok"),
}
SLEEP_REQUIRED_VIDEOS = ("manual/DS02.mov", "manual/DS04.mov", "manual/DS10.mov")
SLEEP_AUDIO_SCAN_ROUNDS = ("d_s02", "d_s04", "d_s10")
SLEEP_MIN_SHOTS = 60

# 助眠 84 条里的分组（与 `SleepCatalog` 同源；证据侧只读核对）
_SLEEP_RAIN_FILES = ("light-rain.mp3", "heavy-rain.mp3", "thunder.mp3", "rain-on-window.mp3",
                     "rain-on-car-roof.mp3", "rain-on-umbrella.mp3", "rain-on-tent.mp3",
                     "rain-on-leaves.mp3")
_SLEEP_WAV_FILES = ("white-noise.wav", "pink-noise.wav", "brown-noise.wav")
_SLEEP_BAD_KEYS = ("parse_error",)


def _sleep_sha_ok(value) -> bool:
    return isinstance(value, str) and len(value) == 64 and all(c in "0123456789abcdef" for c in value)


def _sleep_share_ok(value) -> bool:
    return isinstance(value, (int, float)) and (
        abs(float(value) - 0.35) <= 0.006 or abs(float(value) - 0.30) <= 0.006)


def _sleep_playback_quiesced(snapshot: dict) -> bool:
    """断言启动不会自动续播：`position < 3s` / 无断点 / 已自然播完。"""
    pb = snapshot.get("playback_snapshot") or {}
    if pb.get("present") is False:
        return True
    position = pb.get("position")
    if position is None:
        return True
    if pb.get("completed_naturally") is True:
        return True
    try:
        return float(position) < 3.0
    except (TypeError, ValueError):
        return False


def _sleep_data_unchanged(before: dict, after: dict) -> dict:
    """对比音乐侧数据（收藏 / 下载记录 / 搜索 / 最近 / 识曲 / 心跳事件 / 旧版 / 播放位置）。

    返回各项布尔；调用方按「睡眠轮次」或「回归轮次」选择要用的项。
    """
    def fav(s):
        return (s.get("favorites") or {}).get("titles") or []

    def music_dl(s):
        section = s.get("downloads") or {}
        return section.get("count"), section.get("completed_count")

    def legacy_key(s):
        section = s.get("legacy") or {}
        return (section.get("downloads_sha256"), section.get("legacy_record_count"),
                tuple(sorted((section.get("file_counts") or {}).items())))

    return {
        "favorites": fav(before) == fav(after),
        "downloads": music_dl(before) == music_dl(after),
        "search": (before.get("search_history") or {}).get("count")
                  == (after.get("search_history") or {}).get("count"),
        "recent": (before.get("recent_plays") or {}).get("count")
                  == (after.get("recent_plays") or {}).get("count"),
        "recognize": (before.get("recognize_history") or {}).get("count")
                     == (after.get("recognize_history") or {}).get("count"),
        "legacy": legacy_key(before) == legacy_key(after),
        "disliked": ((before.get("heartbeat") or {}).get("disliked_songs_count"),
                     (before.get("heartbeat") or {}).get("disliked_artists_count"))
                    == ((after.get("heartbeat") or {}).get("disliked_songs_count"),
                        (after.get("heartbeat") or {}).get("disliked_artists_count")),
    }


def device_sleep_entry(root: Path, evidence: Path) -> dict:
    """M7 片 3 助眠真机走查（FR-SLEEP-001~008 / S3-13；D-S01..D-S11）。

    轮次在 `device/sleep/`（清单 §1/§5 一一对应）。checks 名与清单 §5 一一对应；
    `first_captured_at`（本 manifest entry 引用的轮次/必选快照/诊断/手动报告/audio-scan/录屏 mtime 的 captured_at 最早值；不含 pre/snapshot_before_cleanup.json 等附档与失败 attempt）挂到 `log_mtime`，
    由 `main()` 时间顺序铁律强制 ≥ code commit_time。S3 未跑/缺文件时 `main()` 留红占位（不假绿）。
    """
    base = evidence / "device" / "sleep"
    issues: list[str] = []
    runs: dict[str, dict] = {}
    manifests: dict[str, dict] = {}

    for name, minimum in list(SLEEP_ROUND_MINIMUMS.items()) + list(SLEEP_OPTIONAL_MINIMUMS.items()):
        optional = name in SLEEP_OPTIONAL_MINIMUMS
        path = base / name / "manifest.json"
        if not path.is_file():
            if optional:
                if (base / name).is_dir():
                    issues.append(f"可选轮 {name} 目录存在但缺 manifest.json")
                continue
            issues.append(f"缺 {name}/manifest.json")
            continue
        try:
            payload = json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001 - 坏文件要报红，不静默
            issues.append(f"{name}/manifest.json 解析失败：{exc}")
            continue
        manifests[name] = payload
        results = payload.get("results", [])
        failed = [row for row in results if not row.get("ok")]
        runs[name] = {"verdict": payload.get("verdict"),
                      "passed": len(results) - len(failed), "total": len(results),
                      "captured_at": payload.get("captured_at"), "optional": optional}
        if payload.get("verdict") != "PASS":
            issues.append(f"{name} 轮 verdict != PASS")
        if len(results) < minimum:
            issues.append(f"{name} 轮判据少于 {minimum} 条（实际 {len(results)}）")
        if failed:
            issues.append(f"{name} 轮有 {len(failed)} 条判据没过：{failed[0].get('id')}")
        if _parse_captured(payload.get("captured_at")) is None:
            issues.append(f"{name}/manifest.json 缺可解析的 captured_at")

    def json_file(relative: str, *, required: bool = True, kind: str = "文件") -> dict:
        path = base / relative
        if not path.is_file():
            if required:
                issues.append(f"缺 device/sleep/{relative}（{kind}）")
            return {}
        try:
            payload = json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:  # noqa: BLE001
            issues.append(f"device/sleep/{relative} 解析失败：{exc}")
            return {}
        if required and _parse_captured(payload.get("captured_at")) is None:
            issues.append(f"device/sleep/{relative} 缺可解析的 captured_at")
        return payload

    snaps = {relative: json_file(relative, kind="快照") for relative in SLEEP_REQUIRED_SNAPSHOTS}
    diags = {relative: json_file(relative, kind="诊断") for relative in SLEEP_REQUIRED_DIAGS}
    reports = {relative: json_file(relative, kind="手动报告") for relative in SLEEP_REPORT_SPECS}
    audio_scans = {f"{round_name}/audio-scan.json": json_file(f"{round_name}/audio-scan.json",
                                                              kind="音频能量报告")
                   for round_name in SLEEP_AUDIO_SCAN_ROUNDS}
    clean_cache = json_file("cleanup/clean-cache.json", kind="清理报告")
    optional_ran: list[str] = []
    optional_skipped: list[str] = []
    if "d_s09" in manifests:
        optional_ran.append("d_s09")
    else:
        optional_skipped.append("d_s09")

    def snap(relative: str) -> dict:
        return snaps.get(relative) or {}

    def diag(relative: str) -> dict:
        return diags.get(relative) or {}

    def sdiag(relative: str) -> dict:
        return diag(relative).get("sleep") or {}

    def owner(relative: str) -> dict:
        return diag(relative).get("owner") or {}

    def manifest_rows(name: str) -> dict[str, dict]:
        payload = manifests.get(name) or {}
        return {row.get("id"): row for row in payload.get("results", []) if isinstance(row, dict)}

    def rows_ok(name: str, ids) -> bool:
        rows = manifest_rows(name)
        return bool(ids) and all(rows.get(rid, {}).get("ok") is True for rid in ids)

    def rows_failed(name: str, ids) -> list[str]:
        rows = manifest_rows(name)
        return [rid for rid in ids if rows.get(rid, {}).get("ok") is not True]

    def report(relative: str):
        required = SLEEP_REPORT_SPECS[relative]
        payload = reports.get(relative) or {}
        rows = {}
        for row in payload.get("checks") or []:
            if isinstance(row, dict) and row.get("id"):
                rows[row["id"]] = row
        missing = [rid for rid in required if rid not in rows]
        failed = [rid for rid in required if rid in rows and rows[rid].get("ok") is not True]
        ok = not missing and not failed and payload.get("ok", True) is not False
        return ok, missing, failed, payload

    def report_ok(relative: str) -> bool:
        return report(relative)[0]

    def file_sha(relative: str):
        path = base / relative
        return sha256(path) if path.is_file() else None

    def file_size(relative: str):
        path = base / relative
        return path.stat().st_size if path.is_file() else None

    checks: dict[str, bool] = {}

    def add(name: str, ok: bool) -> None:
        checks[name] = bool(ok)

    # ── 通用摘要 ─────────────────────────────────────────────────────────────────────
    pre = snap("pre/snapshot.json")
    pre_after = snap("pre/snapshot_after.json")
    post = snap("post/snapshot.json")

    def settings(s: dict) -> dict:
        return s.get("settings") or {}

    def values(s: dict) -> dict:
        return settings(s).get("values") or {}

    def sleep_assets(s: dict, area: str) -> dict:
        return ((s.get("sleep_assets") or {}).get(area) or {})

    def sleep_presets(s: dict) -> dict:
        return s.get("sleep_presets") or {}

    def heartbeat(s: dict) -> dict:
        return s.get("heartbeat") or {}

    def legacy(s: dict) -> dict:
        return s.get("legacy") or {}

    def playback(s: dict) -> dict:
        return s.get("playback_snapshot") or {}

    def caches(s: dict) -> dict:
        return s.get("caches") or {}

    # 静默后的参照基线：PRE 轮会把 S2 收尾的暂停断点自动续播（known side effect）→ 可能多 1 条心跳事件 /
    # 1 条最近播放；随后纯助眠轮次以 `pre/snapshot_after.json` 为「音乐侧不变」参照（收藏/下载/旧版/搜索/识曲与 pre 相同）。
    pre_ref = pre_after if pre_after.get("captured_at") else pre
    pre_ref_hb = heartbeat(pre_ref)

    # ── pre：S2 收尾干净基线 / 旧缓存记录 / 静默（不自动续播） ─────────────────────────
    pre_settings = settings(pre)
    pre_values = values(pre)
    pre_favs = pre.get("favorites") or {}
    pre_dl = pre.get("downloads") or {}
    pre_hb = heartbeat(pre)
    pre_legacy = legacy(pre)
    pre_assets_dl = sleep_assets(pre, "downloads")
    pre_assets_cache = sleep_assets(pre, "cache")
    pre_caches = caches(pre)
    pre_share = pre_values.get("heartbeatOldShare")

    pre_baseline_ok = (
        pre_settings.get("parse_error") is None
        and pre_values.get("playMode") == "listLoop"
        and pre_values.get("appearance") == "system"
        and pre_values.get("recognizeSeconds") == 12
        and _sleep_share_ok(pre_share)
        and pre_favs.get("count") == 1 and pre_favs.get("titles") == ["你比从前快乐"]
        and pre_dl.get("completed_count") == 0 and pre_dl.get("parse_error") is None
        and (pre.get("search_history") or {}).get("count") == 0
        and (pre.get("recent_plays") or {}).get("count") == 0
        and (pre.get("recognize_history") or {}).get("count") == 0
        and pre_hb.get("parse_error") is None and pre_hb.get("disliked_songs_count") == 0
        and pre_hb.get("disliked_artists_count") == 0
        and _sleep_sha_ok(pre_legacy.get("downloads_sha256"))
        and (pre_legacy.get("legacy_record_count") or 0) > 0
        and ((pre_legacy.get("file_counts") or {}).get("Download/Music") or 0) > 0
        and pre_legacy.get("parse_error") is None
        and all((pre.get(key) or {}).get("parse_error") is None for key in (
            "settings", "favorites", "downloads", "search_history", "recent_plays",
            "recognize_history", "heartbeat", "playback_snapshot", "sleep_presets",
            "sleep_presets_backup", "legacy"))
    )
    add("pre_baseline", pre_baseline_ok)

    pre_cache_ok = (
        (pre_caches.get("discover") or {}).get("file_count") == 0
        and (pre_caches.get("images") or {}).get("file_count") == 0
        and (pre_caches.get("media") or {}).get("file_count") == 0
        and (pre_caches.get("url_cache") or {}).get("present") is False
    )
    pre_sleep_clean = (
        (sleep_presets(pre).get("count") == 0 and sleep_presets(pre).get("custom_count") == 0
         and sleep_presets(pre).get("parse_error") is None
         and (pre.get("sleep_presets_backup") or {}).get("parse_error") is None)
        and not pre_assets_dl.get("unreadable") and not pre_assets_cache.get("unreadable")
        and pre_assets_dl.get("stat_errors") == [] and pre_assets_cache.get("stat_errors") == []
        and pre_assets_dl.get("audio_count") == 0
        # 旧 `Caches/SleepSounds` 遗留缓存允许文件名不在 84 条目录里（旧版历史缓存；只记录、不据此判红；
        # D-S05「清理播放缓存」会清掉，post 要求 0）；但读失败/stat 错要红。
        and pre_assets_cache.get("stat_errors") == []
        and pre_cache_ok
    )
    add("pre_sleep_clean", pre_sleep_clean)
    pre_quiesced = (
        _sleep_playback_quiesced(pre_after)
        and _parse_captured(pre_after.get("captured_at")) is not None
        and (settings(pre_after).get("values") or {}).get("playMode") == "listLoop"
        and (pre_after.get("favorites") or {}).get("titles") == pre_favs.get("titles")
        and (pre_after.get("sleep_presets") or {}).get("count") == 0
        and (pre_after.get("heartbeat") or {}).get("disliked_songs_count") == 0
        and rows_ok("pre", ("pre-discover",))
    )
    add("pre_quiesced", pre_quiesced)

    # ── D-S01：入口 / 侧栏无占位 / 月亮入口 / 返回 ─────────────────────────────────────
    d_s01_req = ("d_s01-sidebar-brand", "d_s01-sidebar-entry", "d_s01-sidebar-subtitle",
                 "d_s01-tap-sleep-entry", "d_s01-sleep-presets", "d_s01-sleep-title",
                 "d_s01-sleep-category-rain", "d_s01-sleep-card-nature",
                 "d_s01-back-discover", "d_s01-moon-sleep", "d_s01-back2-discover")
    add("d_s01_sidebar_entry", rows_ok("d_s01", d_s01_req))
    add("d_s01_no_placeholder", rows_ok("d_s01", ("d_s01-no-placeholder-1",
                                                   "d_s01-no-placeholder-2",
                                                   "d_s01-no-placeholder-3")))

    # ── D-S02：三层混音 / 单层音量（卡内+弹层）/ 关一层 / 全关 / 诊断 ───────────────────
    d_s02 = sdiag("d_s02/diag-ocr.json")
    d_s02_owner = owner("d_s02/diag-ocr.json")
    d_s02_prepare = d_s02.get("prepare") or {}
    d_s02_playable = d_s02.get("playable") or {}
    d_s02_toggle = d_s02.get("toggle") or {}
    add("d_s02_three_layers",
        rows_ok("d_s02", ("d_s02-rain-category", "d_s02-playing-1", "d_s02-playing-2",
                          "d_s02-playing-3", "d_s02-summary-3")))
    add("d_s02_sheet_volume",
        rows_ok("d_s02", ("d_s02-open-big-rain-sheet", "d_s02-sheet-volume-70",
                          "d_s02-sheet-turnoff-label", "d_s02-sheet-download-button",
                          "d_s02-sheet-done-button", "d_s02-sheet-volume-changed",
                          "d_s02-sheet-done", "d_s02-open-thunder-sheet",
                          "d_s02-thunder-sheet-volume-label",
                          "d_s02-thunder-volume-changed", "d_s02-thunder-sheet-done")))
    add("d_s02_close_one_layer",
        rows_ok("d_s02", ("d_s02-playing-2-after-close", "d_s02-summary-2")))
    add("d_s02_all_off", rows_ok("d_s02", ("d_s02-all-off",)))
    d_s02_ok = (
        set(("heavy-rain", "thunder", "rain-on-window")).issubset(set(d_s02_prepare.get("ok_ids") or []))
        and d_s02_prepare.get("failed") == 0
        and (d_s02_toggle.get("on") or 0) >= 3 and (d_s02_toggle.get("off") or 0) >= 3
        and d_s02_playable.get("failed") == 0 and (d_s02_playable.get("total") or 0) >= 3
        and (d_s02_owner.get("acquire") or {}).get("sleep", 0) >= 1
        and (d_s02_owner.get("release") or {}).get("sleep", 0) >= 1
        and (d_s02.get("mixer") or {}).get("total") == 0
        and (d_s02.get("file") or {}).get("total") == 0
    )
    add("d_s02_diag", d_s02_ok)
    ds02_video = "manual/DS02.mov"
    ds02_audio = audio_scans.get("d_s02/audio-scan.json") or {}
    ds02_env = ds02_audio.get("envelope") or {}
    d_s02_recording = (
        (base / ds02_video).is_file() and (file_size(ds02_video) or 0) >= 500_000
        and ds02_audio.get("video_sha256") == file_sha(ds02_video)
        and ds02_audio.get("video_bytes") == file_size(ds02_video)
        and (ds02_env.get("audible_total_seconds") or 0) >= 12.0
        and (ds02_env.get("audible_segments") or 0) >= 1
    )
    add("d_s02_recording", d_s02_recording)
    add("d_s02_manual_ear", report_ok("d_s02/manual-report.json"))

    # ── D-S03：内置组合 / 保存自定义（落盘）/ 重开应用 / 删除 ──────────────────────────
    d_s03 = sdiag("d_s03/diag-ocr.json")
    d_s03r = sdiag("d_s03_relaunch/diag-ocr.json")
    d_s03_snap = snap("d_s03/snapshot.json")
    d_s03r_snap = snap("d_s03_relaunch/snapshot.json")
    s03_prepare = d_s03.get("prepare") or {}
    s03_presets = sleep_presets(d_s03_snap)
    s03r_presets = sleep_presets(d_s03r_snap)
    s03_rainy_mix = (s03_presets.get("presets") or [{}])[0].get("mix") if s03_presets.get("presets") else []
    s03_mix_expected = {"heavy-rain": 0.70, "thunder": 0.25, "rain-on-window": 0.45}
    s03_mix_ok = (
        isinstance(s03_rainy_mix, list) and len(s03_rainy_mix) == 3
        and all(
            any(abs(float(item.get("volume") or -1) - expected) <= 0.001
                and item.get("sound_id") == sound_id for item in s03_rainy_mix if isinstance(item, dict))
            for sound_id, expected in s03_mix_expected.items())
    )
    add("d_s03_builtin",
        rows_ok("d_s03", ("d_s03-builtin-rainy-night", "d_s03-builtin-seaside",
                          "d_s03-apply-rainy-night", "d_s03-builtin-playing-3",
                          "d_s03-builtin-summary"))
        and set(("heavy-rain", "thunder", "rain-on-window")).issubset(
            set(s03_prepare.get("ok_ids") or []))
        and (d_s03.get("mixer") or {}).get("total") == 0)
    add("d_s03_saved",
        rows_ok("d_s03", ("d_s03-tap-save-card", "d_s03-save-dialog-title",
                          "d_s03-save-dialog-placeholder", "d_s03-tap-save-field",
                          "d_s03-name-typed", "d_s03-save-confirm",
                          "d_s03-custom-visible"))
        and s03_presets.get("count") == 1 and s03_presets.get("custom_count") == 1
        and [str(name).lower() for name in (s03_presets.get("names") or [])] == ["raintest"]
        and s03_presets.get("parse_error") is None and s03_mix_ok
        and (s03_presets.get("presets") or [{}])[0].get("valid") is True
        and s03_presets.get("non_custom_ids") == []
        and (d_s03.get("preset") or {}).get("save", 0) >= 1)
    add("d_s03_persisted_applied",
        rows_ok("d_s03_relaunch", ("d_s03r-custom-persisted", "d_s03r-tap-custom",
                                   "d_s03r-custom-playing-3", "d_s03r-custom-summary")))
    add("d_s03_deleted",
        rows_ok("d_s03_relaunch", ("d_s03r-deleted", "d_s03r-builtin-remains"))
        and s03r_presets.get("custom_count") == 0 and s03r_presets.get("count") == 0
        and s03r_presets.get("parse_error") is None
        and (d_s03r.get("preset") or {}).get("delete", 0) >= 1)

    # ── D-S04：定时 1 分钟 30s 淡出（前台 + 暂停 + 取消）与锁屏版 ───────────────────────
    d_s04 = sdiag("d_s04/diag-ocr.json")
    d_s04_owner = owner("d_s04/diag-ocr.json")
    d_s04_timer = d_s04.get("timer") or {}
    d_s04_fade = d_s04.get("fade") or {}
    d_s04_stop = d_s04.get("stop") or {}
    d_s04_playable = d_s04.get("playable") or {}
    add("d_s04_timer_menu_cancel",
        rows_ok("d_s04", ("ds04a-open-timer-menu", "ds04a-timer-menu-title",
                          "ds04a-timer-choice-15", "ds04a-timer-choice-custom",
                          "ds04a-tap-custom-timer", "ds04a-custom-dialog-title",
                          "ds04a-custom-hint-valid", "ds04a-custom-confirm",
                          "d_s04-timer-close-item", "d_s04-timer-cancelled",
                          "d_s04-timer-label-back"))
        and 1 in (d_s04_timer.get("minutes") or [])
        and (d_s04_timer.get("cancel") or 0) >= 1)
    d_s04_audio = audio_scans.get("d_s04/audio-scan.json") or {}
    d_s04_fade_audio = d_s04_audio.get("fade") or {}
    d_s04_env = d_s04_audio.get("envelope") or {}
    ds04_video = "manual/DS04.mov"
    d_s04_recording = (
        (base / ds04_video).is_file() and (file_size(ds04_video) or 0) >= 500_000
        and d_s04_audio.get("video_sha256") == file_sha(ds04_video)
        and d_s04_audio.get("video_bytes") == file_size(ds04_video)
        and (d_s04_env.get("audible_total_seconds") or 0) >= 55.0
        and (d_s04_env.get("duration_seconds") or 0) >= 80.0
    )
    add("d_s04_recording", d_s04_recording)
    add("d_s04_fade_foreground",
        rows_ok("d_s04", ("d_s04-apply-rainy-night", "d_s04-playing-3",
                          "ds04b-custom-hint-valid", "ds04b-custom-confirm",
                          "d_s04-fading-visible", "d_s04-retained-visible",
                          "d_s04-retained-count", "d_s04-retained-no-playing"))
        and (d_s04_timer.get("set") or 0) >= 2
        and (d_s04_timer.get("fired") or 0) >= 2
        and (d_s04_fade.get("start") or 0) == 1 and (d_s04_fade.get("done") or 0) == 1
        and (d_s04_stop.get("retained") or 0) >= 1
        and d_s04_fade_audio.get("ok") is True
        and (d_s04_fade_audio.get("drop_db") or 0) >= 6.0
        and d_s04_fade_audio.get("monotonic") is True
        and d_s04_fade_audio.get("halves_declining") is True
        and d_s04_fade_audio.get("post_silent") is True
        and (d_s04_fade_audio.get("candidate_count") or 0) >= 1
        and (d_s04_fade_audio.get("pre_audible") is True)
        and (d_s04.get("mixer") or {}).get("total") == 0
        and (d_s04.get("file") or {}).get("total") == 0)
    add("d_s04_retained_recover",
        rows_ok("d_s04", ("d_s04-apply-preset-after-retained",
                          "d_s04-preset-after-retained")))
    add("d_s04_paused_timer",
        rows_ok("d_s04", ("d_s04-paused", "d_s04-paused-still",
                          "d_s04-paused-not-retained", "d_s04-paused-timer-cleared",
                          "ds04c-custom-confirm"))
        and (d_s04_timer.get("fired") or 0) >= 2
        and (d_s04_fade.get("start") or 0) == 1
        and (d_s04_fade.get("done") or 0) == 1
        and (d_s04_stop.get("retained") or 0) >= 1
        and (d_s04_stop.get("idle") or 0) == 0)
    d_s04_manual = report("d_s04/manual-report.json")
    add("d_s04_manual_ear", d_s04_manual[0])

    d_s04l = sdiag("d_s04_lock/diag/diag-ocr.json")
    d_s04l_owner = owner("d_s04_lock/diag/diag-ocr.json")
    d_s04l_timer = d_s04l.get("timer") or {}
    d_s04l_fade = d_s04l.get("fade") or {}
    d_s04l_stop = d_s04l.get("stop") or {}
    d_s04l_reconcile = d_s04l.get("reconcile") or {}
    d_s04l_manual = report("d_s04_lock/manual-report.json")
    d_s04l_timer_fired_or_reconciled = (
        (d_s04l_timer.get("fired") or 0) >= 1 or (d_s04l_reconcile.get("count") or 0) >= 1)
    add("d_s04_lock_setup",
        rows_ok("d_s04_lock/setup", ("d_s04l-apply-rainy-night", "d_s04l-playing-3",
                                     "ds04l-custom-hint-valid", "ds04l-custom-confirm")))
    add("d_s04_lock", (
        rows_ok("d_s04_lock/diag", ("d_s04l-retained", "d_s04l-retained-count",
                                    "d_s04l-timer-cleared"))
        and (d_s04l_stop.get("retained") or 0) >= 1
        and d_s04l_timer_fired_or_reconciled
        and ((d_s04l_fade.get("start") or 0) == 0
             or (d_s04l_fade.get("start") or 0) == (d_s04l_fade.get("done") or 0))
        and (d_s04l.get("mixer") or {}).get("total") == 0
        and d_s04l_manual[0]))
    add("d_s04_lock_manual", d_s04l_manual[0])

    # ── D-S05：整类下载 / 单条 wav / 清缓存 / 删全部 / 落盘核对 / 不污染音乐 ─────────────
    d_s05 = sdiag("d_s05/diag-ocr.json")
    d_s05_clean = sdiag("d_s05_clean/diag-ocr.json")
    d_s05_snap = snap("d_s05/snapshot.json")
    d_s05_clean_snap = snap("d_s05_clean/snapshot.json")
    d_s05_dl = sleep_assets(d_s05_snap, "downloads")
    d_s05_cache = sleep_assets(d_s05_snap, "cache")
    d_s05_dl_names = set(d_s05_dl.get("audio_names") or [])
    d_s05_expected_names = set(_SLEEP_RAIN_FILES) | {"white-noise.wav"}
    d_s05_cat = d_s05.get("category") or {}
    d_s05_download = d_s05.get("download") or {}
    d_s05_playable = d_s05.get("playable") or {}
    add("d_s05_download_category",
        rows_ok("d_s05", ("d_s05-rain-category", "d_s05-menu-visible",
                          "d_s05-tap-download-category", "d_s05-downloaded-8"))
        and d_s05_dl.get("audio_count") == 9
        and d_s05_dl_names == d_s05_expected_names
        and d_s05_dl.get("unknown_audio") == [] and d_s05_dl.get("other_files") == []
        and d_s05_dl.get("stat_errors") == [] and not d_s05_dl.get("unreadable")
        and all((item.get("bytes") or 0) > 500 for item in (d_s05_dl.get("files") or []))
        and any(call.get("ok") == 8 and call.get("failed") == 0
                for call in (d_s05_cat.get("calls") or []))
        and (d_s05_download.get("ok_count") or 0) >= 9
        and d_s05_download.get("failed") == 0
        and d_s05_playable.get("failed") == 0
        and (d_s05.get("mixer") or {}).get("total") == 0
        and (d_s05.get("file") or {}).get("total") == 0)
    add("d_s05_single_wav_playable",
        rows_ok("d_s05", ("d_s05-noise-category", "d_s05-open-white-noise-sheet",
                          "d_s05-wav-not-downloaded", "d_s05-tap-wav-download",
                          "d_s05-wav-downloaded", "d_s05-wav-delete-button",
                          "d_s05-wav-toggle-on", "d_s05-wav-playing",
                          "d_s05-downloaded-9"))
        and "white-noise.wav" in d_s05_dl_names
        and any(item.get("name") == "white-noise.wav" and item.get("ext") == ".wav"
                for item in (d_s05_dl.get("files") or []))
        and (d_s05_playable.get("download") or 0) >= 1
        and ((d_s05.get("toggle") or {}).get("by_sound") or {}).get(
            "white-noise", {}).get("on", 0) >= 1)
    add("d_s05_clean_actions", (
        rows_ok("d_s05_clean", ("d_s05c-footer-9", "d_s05c-footer-8", "d_s05c-footer-0",
                                "d_s05c-cache-zero", "d_s05c-downloads-kept",
                                "d_s05c-remove-all-item", "d_s05c-no-9"))
        and (d_s05_clean.get("cache") or {}).get("cleared", 0) >= 1
        and (d_s05_clean.get("downloads_removed") or 0) >= 2
        and (d_s05_clean.get("mixer") or {}).get("total") == 0
        and (d_s05_clean.get("file") or {}).get("total") == 0
        and d_s05_clean_snap.get("captured_at") is not None
    ))

    def music_side_ok(snapshot: dict, *, reference: dict | None = None,
                      require_recent_unchanged: bool = True) -> bool:
        """音乐侧未被助眠污染。`reference` 为该轮之前的快照（默认 `pre_ref`）：
        D-S06/D-S11 播过音乐后 `recent`/`events` 已增长，故 D-S08/D-S10 以对应轮前快照为参照
        （D-S08 用 `before.json`；D-S10 用 `d_s08/snapshot.json`），收藏/下载/搜索/识曲/旧版仍对 `pre_ref`。"""
        ref = reference or pre_ref
        unchanged = _sleep_data_unchanged(ref, snapshot)
        ref_legacy_ok = _sleep_data_unchanged(pre_ref, snapshot)
        ok = (ref_legacy_ok["favorites"] and ref_legacy_ok["downloads"]
              and ref_legacy_ok["search"] and ref_legacy_ok["recognize"]
              and ref_legacy_ok["legacy"] and ref_legacy_ok["disliked"])
        if require_recent_unchanged:
            ok = ok and unchanged["recent"]
        ok = ok and _sleep_playback_quiesced(snapshot)
        ok = ok and (heartbeat(snapshot).get("events_count") or 0) == (heartbeat(ref).get("events_count") or 0)
        ok = ok and sleep_presets(snapshot).get("custom_count") == 0
        # 助眠下载不写进音乐下载目录/记录：Download/Music 计数 == pre
        ok = ok and ((legacy(snapshot).get("file_counts") or {}).get("Download/Music")
                     == (pre_legacy.get("file_counts") or {}).get("Download/Music"))
        return ok

    add("d_s05_no_music_pollution", music_side_ok(d_s05_snap))
    add("d_s05_clean_no_music_pollution", music_side_ok(d_s05_clean_snap))
    add("d_s05_clean_deleted_files", (
        sleep_assets(d_s05_clean_snap, "downloads").get("audio_count") == 0
        and sleep_assets(d_s05_clean_snap, "downloads").get("audio_bytes") == 0
        and sleep_assets(d_s05_clean_snap, "cache").get("audio_count") == 0
        and sleep_assets(d_s05_clean_snap, "cache").get("audio_bytes") == 0
        and sleep_assets(d_s05_clean_snap, "downloads").get("unknown_audio") == []
        and sleep_assets(d_s05_clean_snap, "cache").get("unknown_audio") == []
    ))

    # ── D-S06：双向互斥 + 迷你条显隐 + 再进助眠点新层恢复 + 锁屏 owner 路由 ──────────────
    d_s06 = sdiag("d_s06/diag-ocr.json")
    d_s06_owner = owner("d_s06/diag-ocr.json")
    d_s06_yields = d_s06_owner.get("yield") or {}
    d_s06_acq = d_s06_owner.get("acquire") or {}
    d_s06_rels = d_s06_owner.get("release") or {}
    d_s06_prepare = d_s06.get("prepare") or {}
    add("d_s06_music_to_sleep",
        rows_ok("d_s06", ("d_s06-tab-favorites", "d_s06-music-title", "d_s06-sleep-page",
                          "d_s06-rain-category", "d_s06-sleep-playing-1"))
        and (d_s06_acq.get("music", 0) or 0) >= 1
        and (d_s06_acq.get("sleep", 0) or 0) >= 1
        and (d_s06_yields.get("music->sleep", 0) or 0) >= 1
        and set(("rain-on-window",)).issubset(set(d_s06_prepare.get("ok_ids") or []))
        and (d_s06.get("mixer") or {}).get("total") == 0
        and (d_s06.get("file") or {}).get("total") == 0)
    add("d_s06_sleep_to_music",
        rows_ok("d_s06", ("d_s06-tab-favorites-2", "d_s06-music-resumed",
                          "d_s06-mini-restored"))
        and (d_s06_yields.get("sleep->music", 0) or 0) >= 1
        and ((d_s06.get("yield") or {}).get("music") or 0) >= 1)
    add("d_s06_reenter_paused_resume",
        rows_ok("d_s06", ("d_s06-tab-discover-2", "d_s06-paused-after-music",
                          "d_s06-rain-category-2", "d_s06-layer-restarts"))
        and (d_s06_yields.get("music->sleep", 0) or 0) >= 2
        and (d_s06_acq.get("sleep", 0) or 0) >= 2)
    add("d_s06_mini_hidden_restored",
        rows_ok("d_s06", ("d_s06-mini-hidden-on-sleep", "d_s06-mini-restored")))
    d_s06_manual = report("d_s06/manual-report.json")
    add("d_s06_manual_no_overlap", d_s06_manual[0])
    d_s06_snap = snap("d_s06/snapshot.json")
    add("d_s06_clean_quiet", (
        (d_s06_owner.get("stale_release") or {}).get("sleep", 0) == 0
        and (d_s06.get("mixer") or {}).get("total") == 0
        and _sleep_playback_quiesced(d_s06_snap)
        and _sleep_data_unchanged(pre, d_s06_snap)["favorites"]
        and _sleep_data_unchanged(pre, d_s06_snap)["downloads"]
        and _sleep_data_unchanged(pre, d_s06_snap)["legacy"]
        and _sleep_data_unchanged(pre, d_s06_snap)["disliked"]
        and sleep_presets(d_s06_snap).get("custom_count") == 0
        and sleep_assets(d_s06_snap, "downloads").get("audio_count") == 0
    ))

    d_s06l = sdiag("d_s06_lock/diag/diag-ocr.json")
    d_s06l_owner = owner("d_s06_lock/diag/diag-ocr.json")
    d_s06l_yields = d_s06l_owner.get("yield") or {}
    d_s06l_acq = d_s06l_owner.get("acquire") or {}
    d_s06l_manual = report("d_s06_lock/manual-report.json")
    d_s06l_snap = snap("d_s06_lock/snapshot.json")
    d_s06l_ok = (
        rows_ok("d_s06_lock/setup", ("d_s06l-tab-favorites", "d_s06l-music-playing",
                                     "d_s06l-rain-category", "d_s06l-playing-1",
                                     "d_s06l-playing-2", "d_s06l-tap-15",
                                     "d_s06l-timer-shown"))
        and rows_ok("d_s06_lock/diag", ("d_s06l-still-playing", "d_s06l-timer-still",
                                        "d_s06l-music-mini-not-started",
                                        "d_s06l-player-page"))
        and (d_s06l_acq.get("sleep", 0) or 0) >= 1
        and (d_s06l_yields.get("music->sleep", 0) or 0) == 1
        and (d_s06l_yields.get("sleep->music", 0) or 0) == 0
        and ((d_s06l.get("yield") or {}).get("music") or 0) == 0
        and (d_s06l.get("mixer") or {}).get("total") == 0
        and (d_s06l.get("file") or {}).get("total") == 0
        and (d_s06l_owner.get("stale_release") or {}).get("sleep", 0) == 0
        and _sleep_playback_quiesced(d_s06l_snap)
        and _sleep_data_unchanged(pre, d_s06l_snap)["favorites"]
        and _sleep_data_unchanged(pre, d_s06l_snap)["downloads"]
        and _sleep_data_unchanged(pre, d_s06l_snap)["legacy"]
        and sleep_assets(d_s06l_snap, "downloads").get("audio_count") == 0
        and d_s06l_manual[0]
    )
    add("d_s06_lock_owner", d_s06l_ok)
    add("d_s06_lock_manual", d_s06l_manual[0])

    # ── D-S07：离页/切 Tab/后台/暂停保留/锁屏/重置保留定时/取消定时 ─────────────────────
    d_s07_owner = owner("d_s07/lock_diag/diag-ocr.json")
    d_s07 = sdiag("d_s07/lock_diag/diag-ocr.json")
    d_s07_timer = d_s07.get("timer") or {}
    d_s07_fade = d_s07.get("fade") or {}
    d_s07_toggle = d_s07.get("toggle") or {}
    d_s07_prepare = d_s07.get("prepare") or {}
    d_s07_playable = d_s07.get("playable") or {}
    d_s07_manual = report("d_s07/manual-report.json")
    add("d_s07_leave_tab",
        rows_ok("d_s07", ("d_s07-playing-2", "d_s07-open-timer-menu", "d_s07-tap-15",
                          "d_s07-tab-settings", "d_s07-settings-visible",
                          "d_s07-tab-discover", "d_s07-return-sleep-tab",
                          "d_s07-tab-playing", "d_s07-tab-timer", "ds07-cancel-tab")))
    add("d_s07_background",
        rows_ok("d_s07", ("d_s07-background-playing", "d_s07-background-timer",
                          "ds07-cancel-background")))
    add("d_s07_pause_retains",
        rows_ok("d_s07", ("d_s07-paused", "d_s07-paused-retained",
                          "d_s07-paused-timer", "d_s07-resumed", "ds07-cancel-paused")))
    add("d_s07_lock", (
        rows_ok("d_s07/lock_diag", ("d_s07l-lock-playing", "d_s07l-lock-timer",
                                    "d_s07l-cancel-lock-timer"))
        and d_s07_manual[0]
        and (d_s07_owner.get("acquire") or {}).get("sleep", 0) >= 1
        and (d_s07_owner.get("stale_release") or {}).get("sleep", 0) == 0
        and (d_s07.get("mixer") or {}).get("total") == 0
        and (d_s07.get("file") or {}).get("total") == 0
    ))
    add("d_s07_reset_keeps_timer", (
        rows_ok("d_s07/lock_diag", ("d_s07l-reset-no-playing", "d_s07l-reset-no-paused",
                                    "d_s07l-reset-timer-kept", "d_s07l-timer-cancel",
                                    "d_s07l-timer-cleared"))
        and (d_s07_timer.get("cancel") or 0) >= 1
        and (d_s07_fade.get("start") or 0) == 0
        and (d_s07_timer.get("fired") or 0) == 0
        and (d_s07_prepare.get("failed") or 0) == 0
        and set(("heavy-rain", "thunder")).issubset(set(d_s07_prepare.get("ok_ids") or []))
        and (d_s07_toggle.get("on") or 0) >= 2
        and (d_s07_playable.get("failed") or 0) == 0
    ))
    add("d_s07_manual", d_s07_manual[0])

    # ── D-S08：飞行模式离线（已下载可播 / 未下载明确提示 / 提示持续不自动消失） ────────────
    d_s08 = sdiag("d_s08/diag/diag-ocr.json")
    d_s08_playable = d_s08.get("playable") or {}
    d_s08_notice = d_s08.get("notice") or {}
    d_s08_before = snap("d_s08/before.json")
    d_s08_snap = snap("d_s08/snapshot.json")
    d_s08_before_dl = sleep_assets(d_s08_before, "downloads")
    d_s08_before_cache = sleep_assets(d_s08_before, "cache")
    d_s08_manual = report("d_s08/manual-report.json")
    add("d_s08_setup",
        rows_ok("d_s08/setup", ("d_s08-rain-category", "d_s08-tap-clear-cache",
                                "d_s08-cache-zero", "d_s08-open-rain-on-window-sheet",
                                "d_s08-wav-not-downloaded", "d_s08-tap-download",
                                "d_s08-downloaded", "d_s08-sheet-done",
                                "d_s08-footer-1", "d_s08-playing-download"))
        and d_s08_before_dl.get("audio_names") == ["rain-on-window.mp3"]
        and d_s08_before_dl.get("audio_count") == 1
        and d_s08_before_cache.get("audio_count") == 0)
    add("d_s08_manual", d_s08_manual[0])
    add("d_s08_diag_offline", (
        rows_ok("d_s08/diag", ("d_s08-notice-persistent", "d_s08-still-playing",
                               "d_s08-dismiss-notice", "d_s08-notice-dismissed"))
        and (d_s08_playable.get("download") or 0) >= 1
        and (d_s08_playable.get("offline") or 0) >= 1
        and (d_s08_playable.get("remote") or 0) == 0
        and (d_s08_playable.get("failed") or 0) == 0
        and ((d_s08_notice.get("counts") or {}).get("offline") or 0) >= 1
        and (d_s08.get("download") or {}).get("failed") == 0
        and (d_s08.get("mixer") or {}).get("total") == 0
        and (d_s08.get("file") or {}).get("total") == 0
    ))
    add("d_s08_notice_persistent_clean", (
        rows_ok("d_s08/diag", ("d_s08-notice-persistent", "d_s08-notice-dismissed"))
        and sleep_assets(d_s08_snap, "downloads").get("audio_names") == ["rain-on-window.mp3"]
        and sleep_assets(d_s08_snap, "downloads").get("audio_count") == 1
        and sleep_assets(d_s08_snap, "cache").get("audio_count") == 0
        and music_side_ok(d_s08_snap, reference=d_s08_before)
    ))

    # ── D-S09（可选；U13 源可达性/许可；默认不做——需老板批预算） ─────────────────────────
    if "d_s09" in manifests:
        probe = json_file("d_s09/source-probe.json", kind="U13 探针结果")
        probe_rows = [row for row in (probe.get("probe") or []) if isinstance(row, dict)]
        add("d_s09_source_probe", (
            probe.get("ok") is True and len(probe_rows) >= 8
            and all(row.get("ok") is True for row in probe_rows)
            and bool(str(probe.get("license", {}).get("conclusion", "")).strip())
            and probe.get("network") is not None
        ))

    # ── D-S10：接缝长播（mp3 4 分钟 + wav 4 分钟；录屏/外录 + 耳听） ─────────────────────
    d_s10 = sdiag("d_s10/diag-ocr.json")
    d_s10_prepare = d_s10.get("prepare") or {}
    d_s10_playable = d_s10.get("playable") or {}
    d_s10_snap = snap("d_s10/snapshot.json")
    d_s10_cache = sleep_assets(d_s10_snap, "cache")
    d_s10_dl = sleep_assets(d_s10_snap, "downloads")
    d_s10_cache_names = set(d_s10_cache.get("audio_names") or [])
    d_s10_audio = audio_scans.get("d_s10/audio-scan.json") or {}
    d_s10_env = d_s10_audio.get("envelope") or {}
    ds10_video = "manual/DS10.mov"
    d_s10_audio_ok = (
        (base / ds10_video).is_file() and (file_size(ds10_video) or 0) >= 1_000_000
        and d_s10_audio.get("video_sha256") == file_sha(ds10_video)
        and d_s10_audio.get("video_bytes") == file_size(ds10_video)
        and (d_s10_env.get("audible_total_seconds") or 0) >= 430.0
        and (d_s10_env.get("duration_seconds") or 0) >= 470.0
        and (d_s10_env.get("audible_segments") or 0) >= 2
    )
    add("d_s10_long_play", (
        rows_ok("d_s10", ("d_s10-rain-category", "d_s10-playing-mp3",
                          "d_s10-mp3-still-playing", "d_s10-mp3-stopped",
                          "d_s10-noise-category", "d_s10-playing-wav",
                          "d_s10-wav-still-playing", "d_s10-all-off"))
        and {"heavy-rain.mp3", "brown-noise.wav"}.issubset(d_s10_cache_names)
        and d_s10_cache.get("audio_count", 0) >= 2
        and set(("heavy-rain", "brown-noise")).issubset(set(d_s10_prepare.get("ok_ids") or []))
        and (d_s10_playable.get("failed") or 0) == 0
        and (d_s10.get("mixer") or {}).get("total") == 0
        and (d_s10.get("file") or {}).get("total") == 0
        and d_s10_dl.get("audio_names") == ["rain-on-window.mp3"]
        and d_s10_audio_ok
    ))
    add("d_s10_seam_ear", report_ok("d_s10/manual-report.json"))
    # D-S10 在 D-S06/D-S08 音乐播放之后 → 以「D-S08 后快照」为轮前参照（收藏/下载/搜索/识曲/旧版仍对 pre_ref）。
    add("d_s10_data_sane", music_side_ok(d_s10_snap, reference=d_s08_snap))

    # ── D-S11：相邻回归（音乐/队列/播放页/发现/设置/识曲/心动入口）+ 音乐 owner 锁屏 ───────
    d_s11_snap = snap("d_s11/snapshot.json")
    d_s11_manual = report("d_s11/manual-report.json")
    d_s11_req = ("d_s11-tab-favorites", "d_s11-fav-title", "d_s11-fav-count",
                 "d_s11-remember-song", "d_s11-playing", "d_s11-player",
                 "d_s11-mode-list", "d_s11-open-queue", "d_s11-queue-origin",
                 "d_s11-queue-row", "d_s11-queue-close", "d_s11-mode-single",
                 "d_s11-mode-list2", "d_s11-mode-shuffle", "d_s11-mode-heartbeat",
                 "d_s11-mode-single2", "d_s11-mode-list3", "d_s11-tab-downloads",
                 "d_s11-downloads-empty", "d_s11-tab-recognize", "d_s11-recognize-idle",
                 "d_s11-recognize-history", "d_s11-tab-settings",
                 "d_s11-scroll-heartbeat", "d_s11-settings-heartbeat",
                 "d_s11-settings-dislike", "d_s11-settings-zero",
                 "d_s11-settings-restore", "d_s11-settings-no-sleep",
                 "d_s11-tab-discover", "d_s11-discover-search",
                 "d_s11-tab-favorites-2", "d_s11-player-again")
    add("d_s11_regression", rows_ok("d_s11", d_s11_req))
    add("d_s11_data_sane", (
        _sleep_data_unchanged(pre, d_s11_snap)["favorites"]
        and _sleep_data_unchanged(pre, d_s11_snap)["downloads"]
        and _sleep_data_unchanged(pre, d_s11_snap)["search"]
        and _sleep_data_unchanged(pre, d_s11_snap)["recognize"]
        and _sleep_data_unchanged(pre, d_s11_snap)["legacy"]
        and _sleep_data_unchanged(pre, d_s11_snap)["disliked"]
        and _sleep_playback_quiesced(d_s11_snap)
        and settings(d_s11_snap).get("values", {}).get("playMode") == "listLoop"
        and _sleep_share_ok(values(d_s11_snap).get("heartbeatOldShare"))
        and (heartbeat(d_s11_snap).get("events_count") or 0) >= (pre_ref_hb.get("events_count") or 0)
        and sleep_presets(d_s11_snap).get("custom_count") == 0
        and sleep_assets(d_s11_snap, "downloads").get("audio_count") == 1
    ))
    add("d_s11_lock_diag", rows_ok("d_s11/lock_diag", ("d_s11l-player-page",
                                                       "d_s11l-mode-listloop")))
    add("d_s11_manual", d_s11_manual[0])

    # ── cleanup + post：复原（post==pre，除预期差异：旧缓存放行、事件增长、播放断点静默） ───
    cleanup_required = ("cleanup-rain-category", "cleanup-footer-1", "cleanup-tap-remove-all",
                        "cleanup-downloads-zero", "cleanup-tap-clear-cache",
                        "cleanup-cache-zero", "cleanup-no-custom", "cleanup-builtin-visible",
                        "cleanup-tab-settings", "cleanup-scroll-playback-cache",
                        "cleanup-tap-playback-cache", "cleanup-confirm-playback-cache-visible",
                        "cleanup-confirm-playback-cache", "cleanup-scroll-data",
                        "cleanup-settings-data", "cleanup-tap-clear-recognize",
                        "cleanup-confirm-recognize-visible", "cleanup-confirm-recognize",
                        "cleanup-tap-clear-recent", "cleanup-confirm-recent-visible",
                        "cleanup-confirm-recent", "cleanup-tap-clear-search",
                        "cleanup-confirm-search-visible", "cleanup-confirm-search",
                        "cleanup-zero-search", "cleanup-zero-tracks",
                        "cleanup-tab-recognize", "cleanup-recognize-idle",
                        "cleanup-history-empty")
    add("cleanup_actions", rows_ok("cleanup", cleanup_required))
    post_settings = settings(post)
    post_values = values(post)
    post_hb = heartbeat(post)
    post_legacy = legacy(post)
    post_assets_dl = sleep_assets(post, "downloads")
    post_assets_cache = sleep_assets(post, "cache")
    post_caches = caches(post)
    post_restored = (
        post_settings.get("parse_error") is None
        and post_values.get("playMode") == "listLoop"
        and post_values.get("appearance") == "system"
        and post_values.get("recognizeSeconds") == 12
        and _sleep_share_ok(post_values.get("heartbeatOldShare"))
        and (post.get("favorites") or {}).get("count") == 1
        and (post.get("favorites") or {}).get("titles") == ["你比从前快乐"]
        and (post.get("downloads") or {}).get("completed_count") == 0
        and (post.get("search_history") or {}).get("count") == 0
        and (post.get("recent_plays") or {}).get("count") == 0
        and (post.get("recognize_history") or {}).get("count") == 0
        and post_hb.get("parse_error") is None
        and post_hb.get("disliked_songs_count") == 0 and post_hb.get("disliked_artists_count") == 0
        and (post_hb.get("events_count") or 0) >= (pre_hb.get("events_count") or 0)
        and post_legacy.get("downloads_sha256") == pre_legacy.get("downloads_sha256")
        and post_legacy.get("legacy_record_count") == pre_legacy.get("legacy_record_count")
        and (post_legacy.get("file_counts") or {}).get("Download/Music")
            == (pre_legacy.get("file_counts") or {}).get("Download/Music")
        and (post_legacy.get("file_counts") or {}).get("Download/Cover")
            == (pre_legacy.get("file_counts") or {}).get("Download/Cover")
        and (post_legacy.get("file_counts") or {}).get("Download/Lyrics")
            == (pre_legacy.get("file_counts") or {}).get("Download/Lyrics")
        and sleep_presets(post).get("count") == 0
        and sleep_presets(post).get("custom_count") == 0
        and post_assets_dl.get("audio_count") == 0 and post_assets_dl.get("audio_bytes") == 0
        and post_assets_cache.get("audio_count") == 0 and post_assets_cache.get("audio_bytes") == 0
        and post_assets_dl.get("unknown_audio") == [] and post_assets_cache.get("unknown_audio") == []
        and (post_caches.get("discover") or {}).get("file_count") == 0
        and (post_caches.get("images") or {}).get("file_count") == 0
        and (post_caches.get("media") or {}).get("file_count") == 0
        and (post_caches.get("url_cache") or {}).get("present") is False
        and clean_cache.get("ok") is True
        and _sleep_playback_quiesced(post)
        and all((post.get(key) or {}).get("parse_error") is None for key in (
            "settings", "favorites", "downloads", "search_history", "recent_plays",
            "recognize_history", "heartbeat", "playback_snapshot", "sleep_presets",
            "sleep_presets_backup", "legacy"))
    )
    add("cleanup_post_restored", post_restored)

    # ── 录屏完整性 / 截图下限 ───────────────────────────────────────────────────────────
    video_rows: dict[str, dict] = {}
    for video in SLEEP_REQUIRED_VIDEOS:
        path = base / video
        size = file_size(video)
        min_bytes = 1_000_000 if video == "manual/DS10.mov" else 500_000
        scan_for_video = next((audio_scans.get(f"{round_name}/audio-scan.json") or {}
                               for round_name in SLEEP_AUDIO_SCAN_ROUNDS
                               if (audio_scans.get(f"{round_name}/audio-scan.json") or {}).get("video_sha256")
                               == file_sha(video)), None)
        video_rows[video] = {
            "path": video,
            "present": path.is_file(), "bytes": size,
            "sha256": file_sha(video),
            "min_bytes": min_bytes,
            "matches_audio_scan": bool(scan_for_video) and scan_for_video.get("video_bytes") == size,
            "ok": bool(path.is_file() and size is not None and size >= min_bytes
                       and bool(scan_for_video) and scan_for_video.get("video_bytes") == size),
        }
    shots = sorted((base).rglob("*.png")) if base.is_dir() else []
    add("sleep_videos_present", all(row["present"] for row in video_rows.values()))
    add("sleep_video_integrity", all(row["ok"] for row in video_rows.values()))
    add("sleep_shots_present", len(shots) >= SLEEP_MIN_SHOTS)

    # ── 时间链 / 未验项 / 返回 ─────────────────────────────────────────────────────────
    stamps: list[str] = []
    for name, payload in manifests.items():
        parsed = _parse_captured(payload.get("captured_at"))
        if parsed:
            stamps.append(parsed.isoformat())
    for collection in (snaps, diags, reports, audio_scans):
        for payload in collection.values():
            if not isinstance(payload, dict):
                continue
            parsed = _parse_captured(payload.get("captured_at"))
            if parsed:
                stamps.append(parsed.isoformat())
    if isinstance(clean_cache, dict):
        parsed = _parse_captured(clean_cache.get("captured_at"))
        if parsed:
            stamps.append(parsed.isoformat())
    for row in video_rows.values():
        if row.get("sha256") is None:
            continue
        path = base / row["path"]
        if path.is_file():
            stamps.append(datetime.fromtimestamp(path.stat().st_mtime, tz=timezone.utc)
                          .isoformat(timespec="seconds"))
    stamps = sorted(stamps)
    first_captured = stamps[0] if stamps else None
    last_captured = stamps[-1] if stamps else None

    # ── 未验项 / 诚实缺口（不是 PASS，也不冒充通过） ─────────────────────────────────────
    unverified: list[dict] = []
    if "d_s09" not in manifests:
        unverified.append({
            "check": "U13 源可达性 / 许可（D-S09 skipped）",
            "reason": "按计划 D1/D8 本轮不联网、不真机探针；84 条 moodist 源的可达性/Content-Type/大小/许可"
                      "全部未验。D-S09 单列，需老板先批请求预算后才执行；未执行时不作为 PASS。",
        })
    unverified.append({
        "check": "源不可达（HTTP 4xx/5xx/非音频）真机取证（D-S08 后半）",
        "reason": "按 D8：不碰真实源；源失效由 L/U 假件覆盖（SleepAssetStore fake transport 4xx/5xx/超时/HTML/空/非音频）；"
                  "真机只验离线（已下载可播 / 未下载明确提示）。真机源失效不构造、不冒充。",
    })
    unverified.append({
        "check": "真机「整夜」长播 / 后台数小时 / 耗电内存（D-S10 只覆盖 4 分钟 × 2 层）",
        "reason": "D-S10 只验证单层 mp3/wav 各连续 4 分钟跨循环接缝（耳听 + 录屏能量）；不验证整夜循环、"
                  "低电量/来电/多任务极端路径、耗电与内存曲线；整夜行为留 M9/长测。",
    })
    unverified.append({
        "check": "D-S06 锁屏远程 next/prev/seek 的「不误触音乐」为机主观察/耳听 + 诊断 owner 互证",
        "reason": "锁屏/控制中心/耳机键无法由 MTC 自动注入（iPhone 解锁需机主）；由机主按 §3 手动执行并填 "
                  "manual-report；机器侧以 owner 诊断（acquire/yield 次数）+ 音乐快照未启动 + 录屏/耳听互证。",
    })
    unverified.append({
        "check": "D-S04 锁屏版淡出为机主耳听 + 诊断（锁屏后系统录屏停止，无音频包络）",
        "reason": "iPhone 锁屏后系统屏幕录制停止（S2 真机已证）；锁屏 1 分钟定时的 30s 淡出由机主耳听 + "
                  "诊断（timer:fired / reconcile / fade / stop:retained）+ 解锁后「已停止 · 3 层保留」截图互证；"
                  "前台版另有录屏音频包络做机器趋势判据。",
    })
    unverified.append({
        "check": "录屏音频来源 / 外录：D-S02/D-S04/D-S10 来自 IPA 发布群，无外录/第二机位",
        "reason": "D-S02/D-S04/D-S10 的系统屏幕录制均由机主发到 IPA 发布群（12:40:47 / 13:09:14 / 14:41:09）；"
                  "手机 DCIM 最新仍为 12-17，录屏取自群文件并归档 manual/DS0x.mov（未转码，sha/bytes 与 audio-scan 互证）；"
                  "全片无第二机位外录；D-S08 的核对录屏同为群文件。",
    })
    unverified.append({
        "check": "旧自定义组合迁移 / 旧助眠下载 84 个（2026-11-25，108,129,987 B）经老板批准删除",
        "reason": "D11 旧 UserDefaults 自定义组合不迁移；D2 下载目录沿用旧 SleepSounds。本次 pre 实际有 84 个 "
                  "2026-11-25 旧助眠下载（108,129,987 B，81 mp3+3 wav）；老板 12-19 会话内选 A 批准删除（只有会话"
                  "文字记录，无独立签名凭据），经 App 内「删除全部已下载」清除，pre/snapshot_before_cleanup.json 与 "
                  "pre/pre-legacy-*.png 留档；旧 688 首未动；旧 SleepSounds 缓存 3 个由 D-S05 清掉（pre 3→post 0，预期）。",
    })
    unverified.append({
        "check": "机主手动项（耳听 / 锁屏 / 远程键 / 飞行 / 录屏）为证词 + 机器侧互证",
        "reason": "D-S02/D-S04/D-S10 的耳听、D-S04 锁屏淡出、D-S06 锁屏远程键与旧 2.4.110、D-S07 锁屏、"
                  "D-S08 飞行、D-S11 锁屏音乐由机主操作并填 manual-report；D-S08 的听感来自机主录屏"
                  "（operator=机主录屏（Agent 核对），非口述）；机器侧以诊断/快照/截图/录屏能量互证，"
                  "裁判可对证词打折；任一 manual 项 false → 对应 check 红。",
    })
    unverified.append({
        "check": "D-S06 锁屏媒体卡未显示 album「定时中」（平台显示限制；裁判第 1 轮裁定不阻断）",
        "reason": "真机锁屏截图显示 title=助眠模式、artist=雨打窗 + 雷声，不是音乐；NowPlayingSystem 写入 "
                  "MPMediaItemPropertyAlbumTitle=定时中，但 iOS 26/27 锁屏媒体卡不显示 album 行；setup 与 diag 证 "
                  "15 分钟定时当时激活；owner、远程播放/暂停、忽略 next/prev/seek、互斥均通过。裁判第 1 轮裁定："
                  "不构成 S3 阻断，接受为平台显示限制（无需产品改动/重出包）；本片口径改为「写入 album，是否显示由系统"
                  "决定」并保留本条未验。若老板坚持必须可见「定时中」，另立产品变更并重出包重跑，不在本证据包 PASS 范围。",
    })
    unverified.append({
        "check": "首跑坐标/OCR 校准（失败 attempt 归档；实测值回填 checklist §8.3）",
        "reason": "21 个场景中的点击/滑杆/横滑坐标按 SleepMetrics/Spacing 与 D-S01/D-S02 截图校准（雨分类 "
                  "(0.314,0.310)；自定义定时输入框点 (0.5,0.229)；倒计时按钮 (0.79,0.095)；音量弹层滑杆 y=0.766；"
                  "进度条从拇指起拖 22 起点扫描；D-S03 占位 needle「起个名」等）；D-S02 attempt1、D-S03 attempt1 "
                  "已归档；只改坐标/区域/OCR needle，不改判据/阈值/期望；D-S07/D-S11 首轮失败见 #16/#17。",
    })
    unverified.append({
        "check": "系统中断恢复可能抢 sleep owner（FR-TRACE 片 3 已知缺口；D-S06 未遇）",
        "reason": "已知行为（非 S3-7 承诺，本轮不改 reducer）：音乐播放中来电（暂停、owner 仍 music）→ 中断期间开助眠"
                  "（owner sleep）→ 通话结束 interruption(false) → PlaybackEngine 走 .play → activateForPlayback "
                  "acquire(.music) → 音乐自动恢复并让助眠让位（不叠声，但音乐会盖过刚开的助眠）。D-S06 未遇中断；"
                  "若产品要求「中断恢复不抢 sleep」另开小改。",
    })
    unverified.append({
        "check": "源 Content-Type 为 application/octet-stream 时的嗅探判定（D-S09 顺带核实；未做）",
        "reason": "离线/源失效的 84 条源若返回不可嗅探的 application/octet-stream 音频体，SleepAssetRules.validate "
                  "可能误杀；D8 真机不构造源失效，D-S09 探针会记录 content_type（若老板批预算）；未做则登记未验。",
    })
    unverified.append({
        "check": "杀进程不保留混音/定时（引擎内存态）；D-S03 只验自定义组合持久化",
        "reason": "SleepEngine 的层/音量/定时/淡出为内存状态（Data/SleepPresets.json 是唯一落盘）；杀死进程后不保留"
                  "混音与定时，不要求跨进程恢复；D-S03 只验证自定义组合杀进程后仍在、可应用、可删除。",
    })
    unverified.append({
        "check": "D-S06 锁屏版 manual-report/截图来自第一次会话、激活态 setup/diag 来自第二次会话（第一次定时到点已归档 attempt）",
        "reason": "第一次锁屏会话 setup 13:26:25、约 13:27 锁屏、约 13:48 解锁；因 15 分钟定时已到点，diag 抓状态为"
                  "「已停止」（已归档 d_s06_lock-attempt1）。第二次会话 setup 13:52:11、diag 13:55:51；注入的 "
                  "manual-report 证词/截图来自第一次，激活态诊断来自第二次；第二次未重复按远程键。",
    })
    unverified.append({
        "check": "D-S04 自定义定时输入框真机不自动聚焦（脚本改点输入框后正常；观察项）",
        "reason": "真机自定义定时输入框不自动聚焦；D-S04/D-S04_LOCK_SETUP 在 type 前 tap(0.5,0.229) 后正常；"
                  "清单原假设「自动聚焦」与实现不符，记录为观察项，不构成 FR 缺失。",
    })
    unverified.append({
        "check": "D-S07 首轮空跑失败（场景先后退清空路径又期望切 Tab 回助眠页）未归档 attempt",
        "reason": "首轮空跑：脚本先点返回清空发现栈路径，又期望切设置 Tab 回来仍停助眠页，自相矛盾；现象非产品丢状态"
                  "（最小探针 2s 内恢复）。已删冲突步骤并重跑 22/22；首轮失败仅在 checklist §8.3 #7 叙述，无独立 "
                  "attempt 目录（未归档，过程缺口）。",
    })
    unverified.append({
        "check": "D-S11 首轮官方失败 27/33（场景起始模式断言错）未归档 attempt；最终轮 33/33",
        "reason": "首轮官方运行 27/33：模式顺序断言按「单曲→列表→随机→心动」起始，但起始状态是列表循环；产品固定顺序 "
                  "FR-PLAY-002 为 repeatOne→repeatAll→shuffle→heartbeat。补 2 次不带判据点击后重跑 33/33、"
                  "lock_diag 2/2；首轮 manifest 被重跑覆盖，未单独归档 attempt（过程缺口）。",
    })
    unverified.append({
        "check": "CI 模拟器 sleep 截图未导出（workflow 精确匹配未命中；UI 107/0/0；非判据）",
        "reason": "CI simulator sleep 截图未导出（workflow 精确匹配 name == want 未命中带后缀附件，exported=41）；"
                  "UI 107/0/0 与 SleepUITests 12/12 已过；非设备判据，真机以 device/sleep 截图为主；登记下轮修 workflow 一行。",
    })
    unverified.append({
        "check": "外部请求轮次预算：未逐请求埋点，约 35–40 轮为估算（上限 60）",
        "reason": "外部请求轮次未逐请求埋点；按发现页 1 次加载、D-S05 下载 9、失败/空跑取流、D-S08 下载 1、D-S10 取流 2、"
                  "D-S06/S11 音乐与心动规划等估算约 35–40 轮（含失败尝试/空跑，上限 60）；全片未遇 429/403/验证码；"
                  "D-S09 的 84 条探针不在预算内且未执行。",
    })

    return {
        "id": "device/sleep",
        "command": ("tools/dev/mtc_runner.py（M7_SLEEP_PRE/DS01/DS02/DS03/DS03_RELAUNCH/DS04/DS04_LOCK_SETUP/"
                    "DS04_LOCK_DIAG/DS05/DS05_CLEAN/DS06/DS06_LOCK_SETUP/DS06_LOCK_DIAG/DS07/DS07_LOCK_DIAG/"
                    "DS08_SETUP/DS08_DIAG/DS10/DS11/DS11_LOCK_DIAG/CLEANUP；锁屏/飞行/耳听由机主按 checklist §3）"
                    " + tools/dev/device_sleep_evidence.py（--snapshot-json / --diag-ocr-json / --diag-text-json / "
                    "--audio-scan-json / --cleanup）"
                    " + tools/dev/device_discover_evidence.py --clean-cache（cleanup）"),
        "ok": not issues and all(checks.values()),
        "issues": issues,
        "runs": runs,
        "optional_rounds": {"ran": optional_ran, "skipped": optional_skipped},
        "checks": checks,
        "pre": {
            "captured_at": pre.get("captured_at"),
            "settings": {"play_mode": values(pre).get("playMode"),
                         "appearance": values(pre).get("appearance"),
                         "recognize_seconds": values(pre).get("recognizeSeconds"),
                         "heartbeat_old_share": pre_share},
            "favorites": {"count": pre_favs.get("count"), "titles": pre_favs.get("titles")},
            "downloads": {"count": (pre.get("downloads") or {}).get("count"),
                          "completed_count": pre_dl.get("completed_count")},
            "search_count": (pre.get("search_history") or {}).get("count"),
            "recent_count": (pre.get("recent_plays") or {}).get("count"),
            "recognize_count": (pre.get("recognize_history") or {}).get("count"),
            "heartbeat": {"events_count": pre_hb.get("events_count"),
                          "disliked_songs_count": pre_hb.get("disliked_songs_count"),
                          "disliked_artists_count": pre_hb.get("disliked_artists_count")},
            "legacy": {"downloads_sha256": pre_legacy.get("downloads_sha256"),
                       "legacy_record_count": pre_legacy.get("legacy_record_count"),
                       "file_counts": pre_legacy.get("file_counts")},
            "sleep_presets": {"count": sleep_presets(pre).get("count"),
                              "names": sleep_presets(pre).get("names")},
            "sleep_assets": {"downloads_count": pre_assets_dl.get("audio_count"),
                             "downloads_names": pre_assets_dl.get("audio_names"),
                             "cache_count": pre_assets_cache.get("audio_count"),
                             "cache_names": pre_assets_cache.get("audio_names"),
                             "cache_extensions": pre_assets_cache.get("extensions")},
            "playback": {"present": playback(pre).get("present"),
                         "position": playback(pre).get("position"),
                         "mode": playback(pre).get("mode")},
            "caches": {"discover": (pre_caches.get("discover") or {}).get("file_count"),
                       "images": (pre_caches.get("images") or {}).get("file_count"),
                       "media": (pre_caches.get("media") or {}).get("file_count"),
                       "url_cache": (pre_caches.get("url_cache") or {}).get("present")},
            "quiesced_position": playback(pre_after).get("position"),
            "quiesced_mode": playback(pre_after).get("mode"),
        },
        "post": {
            "captured_at": post.get("captured_at"),
            "settings": {"play_mode": post_values.get("playMode"),
                         "appearance": post_values.get("appearance"),
                         "recognize_seconds": post_values.get("recognizeSeconds"),
                         "heartbeat_old_share": post_values.get("heartbeatOldShare")},
            "favorites": {"count": (post.get("favorites") or {}).get("count"),
                          "titles": (post.get("favorites") or {}).get("titles")},
            "downloads": {"count": (post.get("downloads") or {}).get("count"),
                          "completed_count": (post.get("downloads") or {}).get("completed_count")},
            "search_count": (post.get("search_history") or {}).get("count"),
            "recent_count": (post.get("recent_plays") or {}).get("count"),
            "recognize_count": (post.get("recognize_history") or {}).get("count"),
            "heartbeat": {"events_count": post_hb.get("events_count"),
                          "disliked_songs_count": post_hb.get("disliked_songs_count")},
            "legacy": {"downloads_sha256": post_legacy.get("downloads_sha256"),
                       "legacy_record_count": post_legacy.get("legacy_record_count"),
                       "file_counts": post_legacy.get("file_counts")},
            "sleep_presets": {"count": sleep_presets(post).get("count")},
            "sleep_assets": {"downloads_count": post_assets_dl.get("audio_count"),
                             "cache_count": post_assets_cache.get("audio_count")},
            "playback": {"position": playback(post).get("position"),
                         "mode": playback(post).get("mode")},
            "caches": {"discover": (post_caches.get("discover") or {}).get("file_count"),
                       "images": (post_caches.get("images") or {}).get("file_count"),
                       "media": (post_caches.get("media") or {}).get("file_count"),
                       "url_cache": (post_caches.get("url_cache") or {}).get("present")},
        },
        "d_s02": {"audio": {"envelope": {"audible_total_seconds": ds02_env.get("audible_total_seconds"),
                                         "audible_segments": ds02_env.get("audible_segments"),
                                         "gaps_count": ds02_env.get("gaps_count")}},
                  "manual": {"ok": report("d_s02/manual-report.json")[0],
                             "missing": report("d_s02/manual-report.json")[1],
                             "failed": report("d_s02/manual-report.json")[2]},
                  "diag": {"prepare_ok_ids": d_s02_prepare.get("ok_ids"),
                           "prepare_failed": d_s02_prepare.get("failed"),
                           "toggle": d_s02_toggle, "playable": d_s02_playable,
                           "owner": d_s02_owner}},
        "d_s03": {"saved": {"count": s03_presets.get("count"),
                            "names": s03_presets.get("names"),
                            "mix": s03_rainy_mix,
                            "parse_error": s03_presets.get("parse_error")},
                  "after_delete": {"count": s03r_presets.get("count"),
                                   "custom_count": s03r_presets.get("custom_count"),
                                   "parse_error": s03r_presets.get("parse_error")},
                  "diag": {"save": (d_s03.get("preset") or {}).get("save"),
                           "delete": (d_s03r.get("preset") or {}).get("delete"),
                           "failed": (d_s03.get("preset") or {}).get("failed", 0)
                                     + (d_s03r.get("preset") or {}).get("failed", 0)}},
        "d_s04": {"audio": {"envelope": {"audible_total_seconds": d_s04_env.get("audible_total_seconds"),
                                         "audible_segments": d_s04_env.get("audible_segments"),
                                         "duration_seconds": d_s04_env.get("duration_seconds")},
                            "fade": {"ok": d_s04_fade_audio.get("ok"),
                                     "fade_start": d_s04_fade_audio.get("fade_start"),
                                     "fade_end": d_s04_fade_audio.get("fade_end"),
                                     "buckets_db": d_s04_fade_audio.get("buckets_db"),
                                     "drop_db": d_s04_fade_audio.get("drop_db"),
                                     "early_drop_db": d_s04_fade_audio.get("early_drop_db"),
                                     "late_drop_db": d_s04_fade_audio.get("late_drop_db"),
                                     "monotonic": d_s04_fade_audio.get("monotonic"),
                                     "halves_declining": d_s04_fade_audio.get("halves_declining"),
                                     "pre_db": d_s04_fade_audio.get("pre_db"),
                                     "post_silence_db": d_s04_fade_audio.get("post_silence_db"),
                                     "candidate_count": d_s04_fade_audio.get("candidate_count")}},
                  "diag": {"timer": d_s04_timer, "fade": d_s04_fade, "stop": d_s04_stop,
                           "owner": d_s04_owner},
                  "manual": {"ok": d_s04_manual[0], "missing": d_s04_manual[1],
                             "failed": d_s04_manual[2]},
                  "lock": {"timer": d_s04l_timer, "fade": d_s04l_fade, "stop": d_s04l_stop,
                           "reconcile": d_s04l_reconcile, "owner": d_s04l_owner,
                           "manual_ok": d_s04l_manual[0]}},
        "d_s05": {"downloads": {"count": d_s05_dl.get("audio_count"),
                                "names": d_s05_dl.get("audio_names"),
                                "extensions": d_s05_dl.get("extensions"),
                                "bytes": d_s05_dl.get("audio_bytes"),
                                "unknown_audio": d_s05_dl.get("unknown_audio")},
                  "cache": {"count": d_s05_cache.get("audio_count"),
                            "bytes": d_s05_cache.get("audio_bytes")},
                  "diag": {"category": d_s05_cat, "download": d_s05_download,
                           "playable": d_s05_playable,
                           "refresh": d_s05.get("refresh")},
                  "clean": {"downloads_count": sleep_assets(d_s05_clean_snap, "downloads").get("audio_count"),
                            "cache_count": sleep_assets(d_s05_clean_snap, "cache").get("audio_count"),
                            "diag": {"cache": d_s05_clean.get("cache"),
                                     "downloads_removed": d_s05_clean.get("downloads_removed")}}},
        "d_s06": {"owner": d_s06_owner, "yield": d_s06.get("yield"),
                  "prepare_ok_ids": d_s06_prepare.get("ok_ids"),
                  "manual": {"ok": d_s06_manual[0], "missing": d_s06_manual[1],
                             "failed": d_s06_manual[2]},
                  "lock": {"owner": d_s06l_owner, "yield": d_s06l.get("yield"),
                           "manual_ok": d_s06l_manual[0],
                           "manual_missing": d_s06l_manual[1],
                           "manual_failed": d_s06l_manual[2]}},
        "d_s07": {"diag": {"timer": d_s07_timer, "fade": d_s07_fade,
                           "toggle": d_s07_toggle, "prepare": d_s07_prepare,
                           "playable": d_s07_playable, "reconcile": d_s07.get("reconcile")},
                  "owner": d_s07_owner,
                  "manual": {"ok": d_s07_manual[0], "missing": d_s07_manual[1],
                             "failed": d_s07_manual[2]}},
        "d_s08": {"before": {"downloads": d_s08_before_dl.get("audio_names"),
                             "cache_count": d_s08_before_cache.get("audio_count")},
                  "diag": {"playable": d_s08_playable, "notice": d_s08_notice,
                           "download": d_s08.get("download")},
                  "manual": {"ok": d_s08_manual[0], "missing": d_s08_manual[1],
                             "failed": d_s08_manual[2]}},
        "d_s10": {"audio": {"envelope": {"audible_total_seconds": d_s10_env.get("audible_total_seconds"),
                                         "audible_segments": d_s10_env.get("audible_segments"),
                                         "duration_seconds": d_s10_env.get("duration_seconds")},
                            "video_sha256": d_s10_audio.get("video_sha256")},
                  "cache": {"count": d_s10_cache.get("audio_count"),
                            "names": d_s10_cache.get("audio_names")},
                  "downloads": {"count": d_s10_dl.get("audio_count"),
                                "names": d_s10_dl.get("audio_names")},
                  "manual": {"ok": report("d_s10/manual-report.json")[0],
                             "missing": report("d_s10/manual-report.json")[1],
                             "failed": report("d_s10/manual-report.json")[2]},
                  "diag": {"prepare": d_s10_prepare, "playable": d_s10_playable}},
        "d_s11": {"manual": {"ok": d_s11_manual[0], "missing": d_s11_manual[1],
                             "failed": d_s11_manual[2]},
                  "playback": {"position": playback(d_s11_snap).get("position"),
                               "mode": playback(d_s11_snap).get("mode")},
                  "recent_count": (d_s11_snap.get("recent_plays") or {}).get("count"),
                  "sleep_cache_count": sleep_assets(d_s11_snap, "cache").get("audio_count"),
                  "sleep_downloads_count": sleep_assets(d_s11_snap, "downloads").get("audio_count")},
        "cleanup": {"clean_cache_ok": clean_cache.get("ok"),
                    "removed": len(clean_cache.get("removed") or []),
                    "post_share": post_values.get("heartbeatOldShare"),
                    "post_events": post_hb.get("events_count"),
                    "pre_events": pre_hb.get("events_count")},
        "manual_videos": video_rows,
        "unverified": unverified,
        "screenshots_count": len(shots),
        "shots": [str(path.relative_to(root)) for path in shots],
        "first_captured_at": first_captured,
        "last_captured_at": last_captured,
        # main() 时间顺序铁律只看 `log_mtime`：挂最早 captured_at → 任一轮早于 code commit_time 整条判红。
        "log_mtime": first_captured,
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
                        help="只收这些真机证据子目录（逗号分隔：favorites,downloads,discover,discover-s2,"
                             "settings,recognize,heartbeat,sleep）；空 = 全收。M6-S2 用 discover（S1 的 device/discover 重算 + "
                             "若存在 device/discover/d12 则追加 device/discover-s2；也可只给 discover-s2）。"
                             "M7-S1 用 recognize（只收 device/recognize，不混 heartbeat/sleep）；M7-S2 用 heartbeat"
                             "（只收 device/heartbeat + 本片 g25 演练位，不混 recognize/discover）；M7-S3 用 sleep"
                             "（只收 device/sleep + 本片 g26-g27 演练位；缺日志/缺 device/sleep 时留红占位，不假绿）；"
                             "pre = 真机前预设备（base 5 + 历史 g24/g25，不重跑旧演练/不套当前 commit 时间链）；"
                             "片 1 的收藏/下载/发现真机证据已在 judge*.md 审过，新片证据包只收本片切片，否则时间顺序闸会把"
                             "旧证据判成旧证据")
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
    # M7-S3 真机前预设备：base 5 + 历史 g24/g25（不重跑旧演练，故不套当前 commit 的时间链）；
    # 不声明 sleep 切片 → 不追加 g26-g27 / device/sleep，避免真机前出现红占位。不用于判决。
    pre_mode = slices == {"pre"}

    def want(slice_name: str) -> bool:
        return not slices or slice_name in slices
    # G23 变异演练（本机 WSL 跑；日志若已放进 evidence 则作为 criteria；不接 CI、不需要 swift 在 CI）。
    if (evidence / "g23-identity-drill.log").is_file():
        criteria.append(log_entry(
            root, evidence, "g23-identity-drill.log",
            "python3 tools/dev/g23_identity_drill.py（本机 WSL；变异 M1–M4 预期红）",
            [r"✔ M1", r"✔ M2", r"✔ M3", r"✔ M4", r"G23 变异演练通过"]))
    # G24 变异演练（M7-S1 识曲第二源/隐私；本机 WSL 跑；日志在 evidence 才算 criteria）。
    if (evidence / "g24-recognize-drill.log").is_file():
        entry = log_entry(
            root, evidence, "g24-recognize-drill.log",
            "python3 tools/dev/g24_recognize_drill.py（本机 WSL；变异 M1–M4 预期红）",
            [r"✔ M1", r"✔ M2", r"✔ M3", r"✔ M4", r"G24 变异演练通过"])
        if pre_mode or slices == {"sleep"}:
            entry.pop("log_mtime", None)
            entry["historical_drill"] = ("S1 历史演练，S3 真机前不重跑；当前门禁由 gates.txt 的 G24 复跑覆盖"
                                        if pre_mode else
                                        "S1 历史演练，S3 真机成品不重跑（非本片设备证据）；当前门禁由 gates.txt 的 G24 复跑覆盖")
        criteria.append(entry)
    # G25 变异演练（M7-S2 心动第二源；本机 WSL 跑；日志在 evidence 才算 criteria——同 S1 g24 写法）。
    # S2 收尾（--device-slices heartbeat / 空且存在 device/heartbeat）时若日志尚未生成 → 留一条红占位
    # `g25-heartbeat-drill.log`（待生成），不静默跳过；不污染 S1/M6 切片（want("heartbeat") 为假）。
    heartbeat_dir = evidence / "device" / "heartbeat"
    if (evidence / "g25-heartbeat-drill.log").is_file():
        entry = log_entry(
            root, evidence, "g25-heartbeat-drill.log",
            "python3 tools/dev/g25_heartbeat_drill.py（本机 WSL；变异 M1–M4 预期红）",
            [r"✔ M1", r"✔ M2", r"✔ M3", r"✔ M4", r"G25 变异演练通过"])
        if pre_mode or slices == {"sleep"}:
            entry.pop("log_mtime", None)
            entry["historical_drill"] = ("S2 历史演练，S3 真机前不重跑；当前门禁由 gates.txt 的 G25 复跑覆盖"
                                        if pre_mode else
                                        "S2 历史演练，S3 真机成品不重跑（非本片设备证据）；当前门禁由 gates.txt 的 G25 复跑覆盖")
        criteria.append(entry)
    elif want("heartbeat") and heartbeat_dir.is_dir():
        criteria.append({
            "id": "g25-heartbeat-drill.log",
            "command": "python3 tools/dev/g25_heartbeat_drill.py（本机 WSL；变异 M1–M4 预期红）",
            "ok": False,
            "reason": "缺 evidence/v3-M7/g25-heartbeat-drill.log（G25 变异演练日志待生成）",
            "missing_result_lines": [r"✔ M1", r"✔ M2", r"✔ M3", r"✔ M4", r"G25 变异演练通过"],
        })

    # G26/G27 变异演练（M7-S3 助眠第二源 + 音频 owner/NowPlaying；本机 WSL 跑；单脚本单日志）。
    # S3 切片（--device-slices sleep 或空）：日志缺失 → 红占位（待生成），不静默跳过；不污染 S1/S2 切片。
    sleep_dir = evidence / "device" / "sleep"
    g26_lines = [r"## G26", r"## G27", r"✔ M1", r"✔ M2", r"✔ M3", r"✔ M4",
                 r"真实仓库 G26：exit=0", r"真实仓库 G27：exit=0", r"G26/G27 变异演练通过"]
    # `--device-slices sleep`（或空 = 全收）才收 g26/g27 演练位；S1/S2 切片（recognize/heartbeat）与
    # `none`（真机前预设备）不追加，避免污染 S1/S2（g24/g25 旧日志仍按 S1/S2 既有逻辑存在即追加，不改语义）。
    if want("sleep") and (evidence / "g26-g27-sleep-drill.log").is_file():
        criteria.append(log_entry(
            root, evidence, "g26-g27-sleep-drill.log",
            "python3 tools/dev/g26_g27_sleep_drill.py（本机 WSL；G26 M1–M4 + G27 M1–M4 预期红）",
            g26_lines))
    elif want("sleep"):
        criteria.append({
            "id": "g26-g27-sleep-drill.log",
            "command": "python3 tools/dev/g26_g27_sleep_drill.py（本机 WSL；G26 M1–M4 + G27 M1–M4 预期红）",
            "ok": False,
            "reason": "缺 evidence/v3-M7/g26-g27-sleep-drill.log（G26/G27 变异演练日志待生成）",
            "missing_result_lines": g26_lines,
        })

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
        discover_dir = evidence / "device" / "discover"
        if discover_dir.is_dir() and (want("discover") or want("discover-s2")):
            if want("discover"):
                criteria.append(device_discover_entry(root, evidence))
            # S2 轮次在同一 evidence/v3-M6 下续写：d12 存在才追加 device/discover-s2（S1 重生成不误报）。
            if (discover_dir / "d12").is_dir():
                criteria.append(device_discover_s2_entry(root, evidence))
        # M7-S1 识曲真机切片：`--device-slices recognize`（或空 = 全收）。只 append，不影响
        # 既有 criteria 下标（criteria[2] 被下方回填 executed/failures）。
        if (evidence / "device" / "recognize").is_dir() and want("recognize"):
            criteria.append(device_recognize_entry(root, evidence))
        # M7-S2 心动真机切片：`--device-slices heartbeat`（或空 = 全收）。只 append，不影响既有 criteria 下标。
        if heartbeat_dir.is_dir() and want("heartbeat"):
            criteria.append(device_heartbeat_entry(root, evidence))
    # M7-S3 助眠真机切片：`--device-slices sleep`（或空 = 全收）。只 append，不影响既有 criteria 下标。
    # 未跑/缺 device/sleep → 红占位（S3 未跑不得假绿）；S1/S2 切片（recognize/heartbeat）不追加本片占位。
    if sleep_dir.is_dir() and want("sleep"):
        criteria.append(device_sleep_entry(root, evidence))
    elif want("sleep"):
        criteria.append({
            "id": "device/sleep",
            "command": ("tools/dev/mtc_runner.py（M7_SLEEP_* 场景）+ tools/dev/device_sleep_evidence.py"
                        "（--snapshot-json / --diag-ocr-json / --diag-text-json / --audio-scan-json / --cleanup）"),
            "ok": False,
            "reason": "缺 evidence/v3-M7/device/sleep（S3 助眠真机证据待生成/未跑；不得假绿）",
            "missing_result_lines": ["device/sleep/**"],
        })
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
