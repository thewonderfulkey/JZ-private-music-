# -*- coding: utf-8 -*-
"""Download the IPA artifact of a specific Actions run id into .tmp_art/<run_number>/."""
import io
import json
import re
import subprocess
import sys
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path

REPO = "thewonderfulkey/JZ-private-music-"
ROOT = Path(r"D:\Projects\Private_music")


def token():
    out = subprocess.run(["git", "credential", "fill"], input="protocol=https\nhost=github.com\n\n",
                         capture_output=True, text=True, cwd=ROOT).stdout
    for line in out.splitlines():
        if line.startswith("password="):
            return line.split("=", 1)[1].strip()
    raise SystemExit("no token")


def opener():
    class StripAuthOnRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, req, fp, code, msg, headers, newurl):
            new = super().redirect_request(req, fp, code, msg, headers, newurl)
            if new is not None and "api.github.com" not in urllib.parse.urlparse(newurl).netloc:
                new.remove_header("Authorization")
                new.unredirected_hdrs.pop("Authorization", None)
            return new
    return urllib.request.build_opener(StripAuthOnRedirect)


def get_json(path, auth):
    req = urllib.request.Request(f"https://api.github.com/repos/{REPO}/{path}",
                                 headers={"Authorization": f"Bearer {auth}",
                                          "Accept": "application/vnd.github+json",
                                          "User-Agent": "jz-ci-evidence"})
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.load(resp)


def main():
    run_id = sys.argv[1]
    auth = token()
    run = get_json(f"actions/runs/{run_id}", auth)
    outdir = ROOT / ".tmp_art" / str(run["run_number"])
    outdir.mkdir(parents=True, exist_ok=True)
    arts = get_json(f"actions/runs/{run_id}/artifacts", auth)["artifacts"]
    for art in arts:
        name = art["name"]
        print("artifact", name, art["size_in_bytes"])
        if "ipa" not in name.lower():
            continue
        req = urllib.request.Request(art["archive_download_url"],
                                     headers={"Authorization": f"Bearer {auth}",
                                              "User-Agent": "jz-ci-evidence"})
        with opener().open(req, timeout=120) as resp:
            data = resp.read()
        zip_path = outdir / f"{name}.zip"
        zip_path.write_bytes(data)
        with zipfile.ZipFile(io.BytesIO(data)) as zf:
            for entry in zf.namelist():
                if not entry.lower().endswith(".ipa"):
                    continue
                target = outdir / Path(entry).name
                target.write_bytes(zf.read(entry))
                print("ipa ->", target, target.stat().st_size)
        break


if __name__ == "__main__":
    main()
