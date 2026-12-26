#!/usr/bin/env python3
"""抓 M8-12 三个 CI run（verify-fast / ui-targeted / ipa）的元数据、job 日志与 artifact 到 evidence/v3-M8-12/。"""
from __future__ import annotations

import json
import re
import subprocess
import sys
import urllib.error
import urllib.request
import zipfile
from pathlib import Path

REPO = "thewonderfulkey/JZ-private-music-"
ROOT = Path(__file__).resolve().parents[3]
EVIDENCE = ROOT / "evidence" / "v3-M8-12"
CI = EVIDENCE / "ci"


def token() -> str:
    out = subprocess.run(["git", "credential", "fill"], input="protocol=https\nhost=github.com\n\n",
                         capture_output=True, text=True, timeout=30, cwd=ROOT).stdout
    for line in out.splitlines():
        if line.startswith("password="):
            return line[len("password="):].strip()
    raise SystemExit("no token")


def get(url: str, auth: str, raw: bool = False):
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {auth}",
                                               "Accept": "application/vnd.github+json",
                                               "User-Agent": "jz-m812-evidence"})
    with urllib.request.urlopen(req, timeout=120) as resp:
        data = resp.read()
        return data if raw else json.loads(data.decode("utf-8"))


def download_redirect(url: str, auth: str) -> bytes:
    """job logs / artifact 会 302 到签名地址：先拿 Location，再不带认证头下载。"""
    class NoRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, req, fp, code, msg, headers, newurl):
            return None
    opener = urllib.request.build_opener(NoRedirect)
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {auth}",
                                               "Accept": "application/vnd.github+json",
                                               "User-Agent": "jz-m812-evidence"})
    try:
        with opener.open(req, timeout=120) as resp:
            return resp.read()
    except urllib.error.HTTPError as exc:
        if exc.code not in (301, 302, 303, 307, 308):
            raise
        location = exc.headers.get("Location")
        if not location:
            raise
    with urllib.request.urlopen(location, timeout=180) as resp:
        return resp.read()


def safe_name(text: str) -> str:
    text = re.sub(r"[\\/:*?\"<>|\s]+", "_", text)
    return text[:120]


def fetch(run_id: int, tag: str, auth: str, want_artifact: re.Pattern[str] | None) -> None:
    CI.mkdir(parents=True, exist_ok=True)
    run = get(f"https://api.github.com/repos/{REPO}/actions/runs/{run_id}", auth)
    jobs = get(f"https://api.github.com/repos/{REPO}/actions/runs/{run_id}/jobs", auth)
    (CI / f"{tag}-run.json").write_text(json.dumps(run, ensure_ascii=False, indent=2), encoding="utf-8")
    (CI / f"{tag}-jobs.json").write_text(json.dumps(jobs, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"{tag}: run #{run.get('run_number')} {run.get('status')}/{run.get('conclusion')} head={run.get('head_sha','')[:8]}")
    for job in jobs.get("jobs", []):
        print(f"  job {job['name']}: {job.get('conclusion')} (id={job['id']})")
        try:
            log_bytes = download_redirect(
                f"https://api.github.com/repos/{REPO}/actions/jobs/{job['id']}/logs", auth)
            (CI / f"{tag}--{safe_name(job['name'])}.txt").write_bytes(log_bytes)
        except Exception as exc:  # noqa: BLE001
            print(f"    log fetch failed: {type(exc).__name__}: {exc}")
    artifacts = get(f"https://api.github.com/repos/{REPO}/actions/runs/{run_id}/artifacts", auth)
    (CI / f"{tag}-artifacts.json").write_text(json.dumps(artifacts, ensure_ascii=False, indent=2), encoding="utf-8")
    for art in artifacts.get("artifacts", []):
        name = art["name"]
        print(f"  artifact {name} {art['size_in_bytes']} B")
        if want_artifact and not want_artifact.search(name):
            continue
        blob = download_redirect(art["archive_download_url"], auth)
        target_dir = EVIDENCE / "ipa"
        target_dir.mkdir(parents=True, exist_ok=True)
        zip_path = target_dir / f"{tag}-{safe_name(name)}.zip"
        zip_path.write_bytes(blob)
        with zipfile.ZipFile(zip_path) as bundle:
            for member in bundle.namelist():
                if member.endswith("/") or ".." in Path(member).parts:
                    continue
                out = target_dir / Path(member).name
                out.write_bytes(bundle.read(member))
                print(f"    extracted {out.relative_to(ROOT)} ({out.stat().st_size} B)")


def main() -> int:
    auth = token()
    mapping = {
        "verify-fast-r14": (51910058539, None),
        "ipa-r14": (51910068015, re.compile(r"ipa")),
        "ui-targeted-r14-cancelled": (51910063375, None),
        "verify-fast-product-r15-failed": (51912953769, None),
        "verify-fast-r15": (51913512349, None),
        "verify-fast-final": (51930477016, None),
        "ui-targeted-r15": (51912959324, None),
        "ui-targeted-r15-rerun": (51921501732, None),
        "ipa-r15": (51912965485, re.compile(r"ipa")),
    }
    for tag in (sys.argv[1:] or list(mapping)):
        run_id, pattern = mapping[tag]
        fetch(run_id, tag, auth, pattern)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
