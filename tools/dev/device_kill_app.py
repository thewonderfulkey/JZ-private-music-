#!/usr/bin/env python3
"""强制杀掉 App 进程（SIGKILL），用于「上次启动阶段」的未正常退出取证。

只发信号，不改设备数据。用法：
    py -3.14 tools/dev/device_kill_app.py
"""
from __future__ import annotations

import json
import subprocess
import sys

BUNDLE = "com.jz.musichelper"


def main() -> int:
    out = subprocess.run(
        [sys.executable, "-m", "pymobiledevice3", "developer", "core-device", "list-processes"],
        capture_output=True, text=True, check=False,
    ).stdout
    try:
        processes = json.loads(out or "[]")
    except json.JSONDecodeError:
        print(f"list-processes 输出不可解析: {out[:200]}", file=sys.stderr)
        return 1
    killed: list[int] = []
    for proc in processes:
        rel = (proc.get("executableURL") or {}).get("relative", "")
        if f"/{BUNDLE}.app/{BUNDLE}" in rel or "/JZMusicHelper.app/" in rel:
            pid = proc.get("processIdentifier")
            subprocess.run(
                [sys.executable, "-m", "pymobiledevice3", "developer", "core-device",
                 "send-signal-to-process", str(pid), "9"],
                capture_output=True, check=False,
            )
            killed.append(pid)
    print(f"force-killed pids={killed}")
    return 0 if killed else 1


if __name__ == "__main__":
    raise SystemExit(main())
