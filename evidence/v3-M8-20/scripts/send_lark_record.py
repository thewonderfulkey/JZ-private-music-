#!/usr/bin/env python3
"""发送最终 IPA 到飞书群（tools/notify/lark.py）并留档消息 ID / 复核结果。"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
import sys
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]


def run(cmd: list[str]) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True,
                          encoding="utf-8", errors="replace")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--title", required=True)
    ap.add_argument("--body-file", required=True)
    ap.add_argument("--file", required=True)
    ap.add_argument("--out", default="evidence/v3-M8-20/delivery")
    args = ap.parse_args()

    outdir = ROOT / args.out
    outdir.mkdir(parents=True, exist_ok=True)
    if (outdir / "lark-send.json").exists():
        raise SystemExit("lark-send.json already exists; refusing duplicate send")

    body = (ROOT / args.body_file).read_text(encoding="utf-8").strip()
    ipa = (ROOT / args.file).resolve()
    assert ipa.is_file(), f"missing IPA: {ipa}"
    sha = hashlib.sha256(ipa.read_bytes()).hexdigest()
    size = ipa.stat().st_size

    sent = run([sys.executable, "tools/notify/lark.py", "--title", args.title,
                "--body", body, "--file", str(ipa), "--note"])
    (outdir / "lark-send.txt").write_text(sent.stdout + "\n--- stderr ---\n" + sent.stderr,
                                          encoding="utf-8")
    print(sent.stdout)
    if sent.stderr.strip():
        print(sent.stderr, file=sys.stderr)
    if sent.returncode != 0:
        raise SystemExit(f"lark.py failed exit={sent.returncode}")

    m = re.search(r"file message:\s*(\S+)\s+name=(\S+)", sent.stdout)
    message_id = m.group(1) if m else None
    if not message_id:
        raise SystemExit("could not parse file message id from lark.py output")

    fetched = run([sys.executable, "tools/notify/lark_fetch.py", "--limit", "6"])
    (outdir / "lark-fetch-after-send.txt").write_text(fetched.stdout + "\n--- stderr ---\n" + fetched.stderr,
                                                       encoding="utf-8")
    verified_file = ipa.name in fetched.stdout and message_id in fetched.stdout

    record = {
        "sent_at": datetime.now().astimezone().isoformat(timespec="seconds"),
        "title": args.title,
        "file": str(ipa.relative_to(ROOT)).replace("\\", "/"),
        "name": ipa.name,
        "bytes": size,
        "sha256": sha,
        "message_id": message_id,
        "card_sent": "card message sent" in sent.stdout,
        "lark_exit": sent.returncode,
        "lark_fetch_verified": verified_file,
        "out_files": ["lark-send.txt", "lark-fetch-after-send.txt"],
    }
    (outdir / "lark-send.json").write_text(json.dumps(record, ensure_ascii=False, indent=2) + "\n",
                                           encoding="utf-8")
    print("message_id:", message_id, "verified:", verified_file)
    if not verified_file:
        print("!! lark_fetch did not confirm the file message; inspect lark-fetch-after-send.txt",
              file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
