#!/usr/bin/env python3
"""拉 fast-ipa 的 artifact（IPA + ipa-audit.json）并归档 run/jobs/artifacts 元数据。

用法：python evidence/v3-M8-18/scripts/fetch_fast_ipa.py --run <run_id> --tag fast-ipa-30 \
          --out evidence/v3-M8-18/ipa --ci evidence/v3-M8-18/ci
令牌来自 `git credential fill`（内存使用，不打印/不落盘）。
"""
from __future__ import annotations

import argparse
import hashlib
import json
import subprocess
import sys
import tempfile
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path

REPO = "thewonderfulkey/JZ-private-music-"


def token() -> str:
    out = subprocess.run(["git", "credential", "fill"], input="protocol=https\nhost=github.com\n\n",
                         capture_output=True, text=True, cwd=str(Path(__file__).resolve().parents[3])).stdout
    for line in out.splitlines():
        if line.startswith("password="):
            return line[len("password="):].strip()
    raise SystemExit("no PAT")


class _StripAuthOnCrossHostRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        new = super().redirect_request(req, fp, code, msg, headers, newurl)
        if new is not None:
            host_old = urllib.parse.urlparse(req.full_url).netloc
            host_new = urllib.parse.urlparse(newurl).netloc
            if host_old != host_new:
                new.remove_header("Authorization")
        return new


def get(url: str, tok: str) -> bytes:
    req = urllib.request.Request(url, headers={
        "Authorization": f"Bearer {tok}", "Accept": "application/vnd.github+json",
        "User-Agent": "jz-m818-evidence"})
    opener = urllib.request.build_opener(_StripAuthOnCrossHostRedirect)
    with opener.open(req, timeout=180) as resp:
        return resp.read()


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--run", required=True)
    ap.add_argument("--tag", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--ci", required=True)
    args = ap.parse_args()
    tok = token()
    run = json.loads(get(f"https://api.github.com/repos/{REPO}/actions/runs/{args.run}", tok))
    jobs = json.loads(get(f"https://api.github.com/repos/{REPO}/actions/runs/{args.run}/jobs", tok))
    arts = json.loads(get(f"https://api.github.com/repos/{REPO}/actions/runs/{args.run}/artifacts", tok))
    ci = Path(args.ci)
    ci.mkdir(parents=True, exist_ok=True)
    for name, obj in (("run", run), ("jobs", jobs), ("artifacts", arts)):
        (ci / f"{args.tag}-{name}.json").write_text(json.dumps(obj, ensure_ascii=False, indent=1),
                                                    encoding="utf-8")
    print("run", run.get("run_number"), run.get("status"), run.get("conclusion"), run.get("head_sha", "")[:7])
    for j in jobs.get("jobs", []):
        print("  job", j.get("name"), j.get("status"), j.get("conclusion"))
    target = None
    for a in arts.get("artifacts", []):
        print("  artifact", a.get("name"), a.get("size_in_bytes"), a.get("expired"))
        if a.get("name") == "JZ-Music-v3-fast-ipa":
            target = a
    if not target:
        print("no JZ-Music-v3-fast-ipa artifact")
        return 1
    data = get(target["archive_download_url"], tok)
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as td:
        zpath = Path(td) / "artifact.zip"
        zpath.write_bytes(data)
        with zipfile.ZipFile(zpath) as z:
            z.extractall(td)
        for f in Path(td).rglob("*"):
            if f.suffix in (".ipa", ".json"):
                dst = out / (f.name if f.name.endswith(".ipa") else f"audit-{args.tag}.json")
                dst.write_bytes(f.read_bytes())
                print("saved", dst, dst.stat().st_size)
    for ipa in sorted(out.glob("*.ipa")):
        if args.tag in ipa.name or True:
            h = hashlib.sha256(ipa.read_bytes()).hexdigest()
            with zipfile.ZipFile(ipa) as z:
                names = [n for n in z.namelist() if n.endswith("/JZMusicHelper")]
                main_hash = hashlib.sha256(z.read(names[0])).hexdigest() if names else None
                main_size = z.getinfo(names[0]).file_size if names else None
            print("IPA", ipa.name, ipa.stat().st_size, h)
            print("MAIN", main_size, main_hash)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
