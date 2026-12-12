"""从 GitHub Actions 取最近一次成功 run 的 IPA artifact 并解包。

用法（仓库根目录）：
    python tools/dev/fetch_ci_ipa.py            # 最近一次成功的 run
    python tools/dev/fetch_ci_ipa.py --run 480  # 指定 run 号

令牌从 `git credential fill` 拿（不打印、不落盘），只在内存里用于请求。
落点：.tmp_art/<run>/<artifact>.zip 与解包后的 .ipa。
"""
from __future__ import annotations

import argparse
import io
import json
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path

REPO = "thewonderfulkey/JZ-private-music-"
ROOT = Path(__file__).resolve().parents[2]


def token() -> str:
    out = subprocess.run(
        ["git", "credential", "fill"],
        input="protocol=https\nhost=github.com\n\n",
        capture_output=True,
        text=True,
        cwd=ROOT,
    ).stdout
    for line in out.splitlines():
        if line.startswith("password="):
            return line[len("password="):]
    raise SystemExit("拿不到 GitHub 令牌（git credential fill 没有 password）")


def api(path: str, tok: str) -> dict:
    req = urllib.request.Request(
        f"https://api.github.com{path}",
        headers={
            "Authorization": f"token {tok}",
            "Accept": "application/vnd.github+json",
            "User-Agent": "dsh-agent",
        },
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read())


def _opener() -> urllib.request.OpenerDirector:
    """下载 artifact 会 302 到对象存储：Authorization 不能带过去，否则 403。"""

    class StripAuthOnRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, req, fp, code, msg, headers, newurl):
            new = super().redirect_request(req, fp, code, msg, headers, newurl)
            if new is not None and "api.github.com" not in urllib.parse.urlparse(newurl).netloc:
                new.remove_header("Authorization")
                new.unredirected_hdrs.pop("Authorization", None)
            return new

    return urllib.request.build_opener(StripAuthOnRedirect)


def download(url: str, tok: str, dest: Path) -> None:
    req = urllib.request.Request(
        url, headers={"Authorization": f"token {tok}", "User-Agent": "dsh-agent"}
    )
    with _opener().open(req, timeout=120) as resp, dest.open("wb") as fp:
        while True:
            chunk = resp.read(1 << 20)
            if not chunk:
                break
            fp.write(chunk)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--run", type=int, help="run 号；省略则取最近一次 success")
    args = parser.parse_args()
    tok = token()

    if args.run:
        runs = api(f"/repos/{REPO}/actions/runs?per_page=30", tok)["workflow_runs"]
        run = next((r for r in runs if r["run_number"] == args.run), None)
        if run is None:
            raise SystemExit(f"找不到 run {args.run}")
    else:
        runs = api(f"/repos/{REPO}/actions/runs?per_page=20", tok)["workflow_runs"]
        run = next((r for r in runs if r["conclusion"] == "success"), None)
        if run is None:
            raise SystemExit("最近 20 个 run 里没有 success")

    if run.get("conclusion") not in (None, "success"):
        print(f"⚠ run {run['run_number']} 结论是 {run['conclusion']}", file=sys.stderr)

    arts = api(f"/repos/{REPO}/actions/runs/{run['id']}/artifacts", tok)["artifacts"]
    arts = [a for a in arts if "ipa" in a["name"].lower()]
    if not arts:
        raise SystemExit(f"run {run['run_number']} 没有 IPA artifact")
    art = arts[0]

    outdir = ROOT / ".tmp_art" / str(run["run_number"])
    outdir.mkdir(parents=True, exist_ok=True)
    zip_path = outdir / f"{art['name']}.zip"
    download(art["archive_download_url"], tok, zip_path)
    print(f"artifact -> {zip_path} ({zip_path.stat().st_size} bytes)")

    with zipfile.ZipFile(zip_path) as zf:
        names = [n for n in zf.namelist() if n.lower().endswith(".ipa")]
        if not names:
            raise SystemExit("zip 里没有 .ipa")
        for name in names:
            target = outdir / Path(name).name
            with zf.open(name) as src, target.open("wb") as dst:
                dst.write(src.read())
            print(f"ipa -> {target} ({target.stat().st_size} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
