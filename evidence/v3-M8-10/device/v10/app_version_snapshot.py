#!/usr/bin/env python3
"""Read-only installed app version/signature metadata for final M8-10 verification."""
from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

FIELDS = [
    "CFBundleIdentifier",
    "CFBundleDisplayName",
    "CFBundleShortVersionString",
    "CFBundleVersion",
    "CFBundleExecutable",
    "ApplicationType",
    "Path",
    "SignerIdentity",
]


def main() -> int:
    out = Path(sys.argv[1])
    raw = subprocess.check_output(
        [sys.executable, "-m", "pymobiledevice3", "apps", "query", "com.jz.musichelper"],
        text=True,
    )
    data = json.loads(raw)["com.jz.musichelper"]
    payload = {key: data.get(key) for key in FIELDS}
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(payload, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
