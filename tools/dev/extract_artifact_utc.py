"""按 UTC 解包 CI artifact，避免 zip DOS 时间被当成本地时间。

为什么要这个脚本：GitHub Actions 的 runner 是 UTC，zip 里的 DOS 时间就是 UTC 墙钟；
而 Windows 的 Expand-Archive 会把它们当本地时间（+08:00）落盘，结果每个文件的 mtime
都比真实产出时间早 8 小时，证据裁判会判「日志早于 commit」。

用法：
  python tools/dev/extract_artifact_utc.py <artifact.zip> <dest-dir>

解包后每个文件的 mtime = zip 里记录的 UTC 时间（naive date_time 按 UTC 解释）。
"""
from __future__ import annotations

import os
import sys
import zipfile
from datetime import datetime, timezone
from pathlib import Path


def safe_target(dest: Path, name: str) -> Path | None:
    parts = Path(name).parts
    if not parts or name.endswith("/") or ".." in parts:
        return None
    return dest.joinpath(*parts)


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__.strip().splitlines()[-3])
        return 2
    archive = Path(sys.argv[1])
    dest = Path(sys.argv[2]).resolve()
    dest.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive) as bundle:
        for info in bundle.infolist():
            target = safe_target(dest, info.filename)
            if target is None:
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(bundle.read(info))
            stamp = datetime(*info.date_time, tzinfo=timezone.utc).timestamp()
            os.utime(target, (stamp, stamp))
    print(f"extracted {archive.name} -> {dest} (mtime=UTC)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
