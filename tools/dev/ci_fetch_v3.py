"""抓一次 GitHub Actions（iOS v3）的结果与产物，落进 evidence/<round>/ci/。

为什么要脚本：本机没有 gh CLI；PAT 在 Windows 凭据管理器里（`git credential fill`），
不能用环境变量瞎传。脚本只读 API + 下载 artifact，不改远端任何东西。

产物：
  evidence/<round>/ci/run.json        这个 run 的元数据（conclusion / head_sha / url）
  evidence/<round>/ci/jobs.json       四个 job 的结论（证据包与裁判都看这个）
  evidence/<round>/simulator/*.png    simulator artifact 里的截图/日志
  evidence/<round>/ipa/*.ipa          ipa artifact（空壳包）

用法：
  python tools/dev/ci_fetch_v3.py --sha <commit> --round v3-M0
  python tools/dev/ci_fetch_v3.py --sha <commit> --round v3-M0 --require-success
退出码：0 = 抓到且（带 --require-success 时）四 job 全 success；1 = 不满足。
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
import time
import urllib.error
import http.client
import urllib.request
import zipfile
from pathlib import Path

API = "https://api.github.com"
REPO = "thewonderfulkey/JZ-private-music-"
WORKFLOW_NAME = "iOS v3"


def token() -> str:
    payload = "protocol=https\nhost=github.com\n\n"
    try:
        proc = subprocess.run(["git", "credential", "fill"], input=payload,
                              capture_output=True, text=True, timeout=30)
    except (OSError, subprocess.TimeoutExpired):
        return ""
    for line in proc.stdout.splitlines():
        if line.startswith("password="):
            return line.split("=", 1)[1].strip()
    return ""


def request(url: str, auth: str, accept: str = "application/vnd.github+json",
            raw: bool = False) -> bytes:
    """分块读 + 重试：弱网下一次 read() 400KB 会 IncompleteRead（2026-12-14 实测）。"""
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {auth}",
                                               "Accept": accept,
                                               "User-Agent": "jz-v3-evidence"})
    last_error: Exception | None = None
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=120) as response:
                chunks = []
                while True:
                    chunk = response.read(65536)
                    if not chunk:
                        break
                    chunks.append(chunk)
                return b"".join(chunks)
        except (urllib.error.URLError, http.client.IncompleteRead, TimeoutError, OSError) as error:
            last_error = error
            time.sleep(2 * (attempt + 1))
    assert last_error is not None
    raise last_error


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):  # noqa: ANN001
        return None


def _read_chunked(response) -> bytes:
    """分块读完响应体：弱网下一次 read() 5MB 会 IncompleteRead（2026-12-19 M8 实测）。"""
    chunks = []
    while True:
        chunk = response.read(65536)
        if not chunk:
            break
        chunks.append(chunk)
    return b"".join(chunks)


def download_artifact_signed(url: str, auth: str) -> bytes:
    """artifact 下载会 302 到 Azure 签名 URL；签名 URL 不接受 Authorization 头（会 401）。

    所以先拿 302 的 Location，再**不带认证头**去下签名 URL。
    分块读 + 整包重试（与 `request()` 同一套弱网口径；2026-12-19 实测 5MB 包单次 read 会断）。
    """
    opener = urllib.request.build_opener(_NoRedirect)
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {auth}",
                                               "Accept": "application/vnd.github+json",
                                               "User-Agent": "jz-v3-evidence"})
    last_error: Exception | None = None
    for attempt in range(5):
        try:
            try:
                with opener.open(req, timeout=120) as response:
                    return _read_chunked(response)
            except urllib.error.HTTPError as error:
                if error.code not in (301, 302, 303, 307, 308):
                    raise
                location = error.headers.get("Location")
                if not location:
                    raise
            with urllib.request.urlopen(location, timeout=120) as response:
                return _read_chunked(response)
        except (urllib.error.URLError, http.client.IncompleteRead, TimeoutError, OSError) as error:
            last_error = error
            time.sleep(2 * (attempt + 1))
    assert last_error is not None
    raise last_error


def get_json(path: str, auth: str) -> dict:
    return json.loads(request(f"{API}{path}", auth).decode("utf-8"))


def find_run(auth: str, sha: str) -> dict | None:
    for _ in range(30):
        data = get_json(f"/repos/{REPO}/actions/runs?per_page=5", auth)
        for run in data.get("workflow_runs", []):
            if run.get("head_sha", "").startswith(sha) and run.get("name") == WORKFLOW_NAME:
                return run
        time.sleep(10)
    return None


def safe_extract(archive: Path, target: Path) -> int:
    target.mkdir(parents=True, exist_ok=True)
    count = 0
    with zipfile.ZipFile(archive) as bundle:
        for name in bundle.namelist():
            parts = Path(name).parts
            if name.endswith("/") or ".." in parts:
                continue
            destination = target / Path(*parts)
            try:
                destination.parent.mkdir(parents=True, exist_ok=True)
                with bundle.open(name) as source:
                    destination.write_bytes(source.read())
                count += 1
            except OSError as exc:
                # Windows 长路径（xcresult 里 Test Scheme Action 深目录）无法落盘：跳过该文件继续解压。
                # 判据需要的文件（build/*.log、evidence-v3-shots/*.png）在 zip 里排在前面，已先落盘。
                print(f"  skip {name[-70:]}（{type(exc).__name__}）")
    return count


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--sha", required=True)
    parser.add_argument("--round", required=True)
    parser.add_argument("--root", default=str(Path(__file__).resolve().parents[2]))
    parser.add_argument("--require-success", action="store_true")
    args = parser.parse_args()

    auth = token()
    if not auth:
        print("✘ 拿不到 GitHub PAT（git credential fill 没返回 password）")
        return 1

    root = Path(args.root).resolve()
    evidence = root / "evidence" / args.round
    ci_dir = evidence / "ci"
    ci_dir.mkdir(parents=True, exist_ok=True)

    run = find_run(auth, args.sha)
    if not run:
        print(f"✘ 没找到 sha={args.sha[:7]} 的 {WORKFLOW_NAME} run")
        return 1
    run_id = run["id"]
    (ci_dir / "run.json").write_text(json.dumps(run, ensure_ascii=False, indent=2), encoding="utf-8")

    jobs = get_json(f"/repos/{REPO}/actions/runs/{run_id}/jobs", auth)
    (ci_dir / "jobs.json").write_text(json.dumps(jobs, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"run #{run['run_number']}  {run['html_url']}")
    print(f"  conclusion={run['conclusion']} head_sha={run['head_sha'][:7]}")
    for job in jobs.get("jobs", []):
        print(f"  · {job['name']}: {job['status']}/{job['conclusion']}")

    artifacts = get_json(f"/repos/{REPO}/actions/runs/{run_id}/artifacts", auth)
    for artifact in artifacts.get("artifacts", []):
        name = artifact["name"]
        if name.startswith("v3-simulator-evidence"):
            target = evidence / "simulator"
        elif "ios-ipa" in name:
            target = evidence / "ipa"
        elif name in ("v3-ipa-build-log", "v3-logic-log"):
            target = evidence / "logs" / name
        else:
            continue
        archive = ci_dir / f"{name}.zip"
        archive.write_bytes(download_artifact_signed(artifact["archive_download_url"], auth))
        written = safe_extract(archive, target)
        print(f"  artifact {name} → {target.relative_to(root)}（{written} 个文件）")

    ok = run.get("conclusion") == "success" and all(
        job.get("conclusion") == "success" for job in jobs.get("jobs", []))
    if args.require_success and not ok:
        print("✘ 四 job 未全绿")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
