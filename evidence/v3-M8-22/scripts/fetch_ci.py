#!/usr/bin/env python3
"""归档某个 CI run 的元数据与日志（M8-18 证据用，只读）。

用法：python evidence/v3-M8-18/scripts/fetch_ci.py --run <run_id> --tag verify-fast-61 --ci evidence/v3-M8-18/ci
"""
from __future__ import annotations

import argparse
import io
import json
import subprocess
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path

REPO = "thewonderfulkey/JZ-private-music-"


def token() -> str:
    out = subprocess.run(["git", "credential", "fill"], input="protocol=https\nhost=github.com\n\n",
                         capture_output=True, text=True).stdout
    for line in out.splitlines():
        if line.startswith("password="):
            return line[len("password="):].strip()
    raise SystemExit("no PAT")


class _StripAuthOnCrossHostRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        new = super().redirect_request(req, fp, code, msg, headers, newurl)
        if new is not None:
            if urllib.parse.urlparse(req.full_url).netloc != urllib.parse.urlparse(newurl).netloc:
                new.remove_header("Authorization")
        return new


def get(url: str, tok: str):
    """用 curl 取字节（Python 3.14 本机 urllib 对 api.github.com 偶发 SSL EOF；curl 稳定）。"""
    r = subprocess.run(["curl.exe", "-sS", "-L", "-H", f"Authorization: Bearer {tok}",
                        "-H", "Accept: application/vnd.github+json",
                        "-H", "User-Agent: jz-m820-evidence", url],
                       capture_output=True)
    if r.returncode != 0:
        raise RuntimeError(r.stderr.decode("utf-8", "replace")[:400])
    return io.BytesIO(r.stdout)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--run", required=True)
    ap.add_argument("--tag", required=True)
    ap.add_argument("--ci", required=True)
    args = ap.parse_args()
    tok = token()
    ci = Path(args.ci)
    ci.mkdir(parents=True, exist_ok=True)
    run = json.loads(get(f"https://api.github.com/repos/{REPO}/actions/runs/{args.run}", tok).read())
    jobs = json.loads(get(f"https://api.github.com/repos/{REPO}/actions/runs/{args.run}/jobs", tok).read())
    for name, obj in (("run", run), ("jobs", jobs)):
        (ci / f"{args.tag}-{name}.json").write_text(json.dumps(obj, ensure_ascii=False, indent=1),
                                                    encoding="utf-8")
    print("run", run.get("run_number"), run.get("name"), run.get("status"), run.get("conclusion"),
          run.get("head_sha", "")[:7])
    for j in jobs.get("jobs", []):
        print("  job", j.get("name"), j.get("status"), j.get("conclusion"))
    try:
        data = get(f"https://api.github.com/repos/{REPO}/actions/runs/{args.run}/logs", tok).read()
        z = zipfile.ZipFile(io.BytesIO(data))
        outdir = ci / f"logs-{args.run}"
        outdir.mkdir(exist_ok=True)
        for name in z.namelist():
            target = outdir / Path(name).name
            if name.endswith("/"):
                continue
            target.write_bytes(z.read(name))
        print("logs saved", outdir, len(list(outdir.iterdir())), "files")
    except Exception as exc:  # noqa: BLE001
        print("logs fetch failed:", type(exc).__name__, str(exc)[:200])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
