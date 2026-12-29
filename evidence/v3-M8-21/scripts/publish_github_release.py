#!/usr/bin/env python3
"""创建 GitHub Release（仅上传 iOS IPA 资产）并更新仓库 About。

用法：
  python evidence/v3-M8-19/scripts/publish_github_release.py \
    --tag v2.5.20 --target <commit> \
    --ipa evidence/v3-M8-20/ipa/JZ-Music-v2.5.20-<sha>-r36-ios-unsigned.ipa \
    --notes evidence/v3-M8-20/delivery/release-notes.md

版本号与 SHA-256 一律从 `Version.xcconfig` / 实际上传的 IPA 字节读取，不再手写
（曾出现 r32 脚本硬编码 sha256 的缺陷，T60 交付前修正）。
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
REPO = "thewonderfulkey/JZ-private-music-"
API = "https://api.github.com"
UPLOAD = "https://uploads.github.com"


def app_version() -> tuple[str, str]:
    text = (ROOT / "ios-v3/App/Version.xcconfig").read_text(encoding="utf-8")
    marketing = re.search(r"^MARKETING_VERSION\s*=\s*(\S+)", text, re.M)
    build = re.search(r"^CURRENT_PROJECT_VERSION\s*=\s*(\S+)", text, re.M)
    assert marketing and build, "Version.xcconfig 缺 MARKETING_VERSION / CURRENT_PROJECT_VERSION"
    return marketing.group(1), build.group(1)

DESCRIPTION = (
    "JZ 音乐助手 · iOS 重构版（v3）：QQ / 网易云 / 酷我 / 酷狗 四家曲库的搜索、身份闸、"
    "取流验真、播放、歌词、下载与本地库；Swift 6 + SwiftUI + SwiftPM 分层架构。"
)
TOPICS = ["ios", "swift", "swiftui", "swift6", "swiftpm", "music-player", "ios-app", "architecture"]


def token() -> str:
    out = subprocess.run(["git", "credential", "fill"], input="protocol=https\nhost=github.com\n\n",
                         capture_output=True, text=True, cwd=ROOT).stdout
    for line in out.splitlines():
        if line.startswith("password="):
            return line[len("password="):].strip()
    raise SystemExit("no GitHub token from git credential fill")


class StripAuthOnCrossHostRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        new = super().redirect_request(req, fp, code, msg, headers, newurl)
        if new is not None and urllib.parse.urlparse(req.full_url).netloc != urllib.parse.urlparse(newurl).netloc:
            new.remove_header("Authorization")
        return new


def request(method: str, url: str, tok: str, payload=None, data: bytes | None = None,
            content_type: str = "application/json", timeout: int = 300):
    """用 curl.exe 发请求（Python 3.14 本机 urllib 对 api.github.com 偶发 SSL EOF）。"""
    headers = {
        "Authorization": f"Bearer {tok}",
        "Accept": "application/vnd.github+json",
        "User-Agent": "jz-m820-publish",
        "Content-Type": content_type,
    }
    if payload is not None:
        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    else:
        body = data
    cmd = ["curl.exe", "-sS", "-X", method]
    for k, v in headers.items():
        cmd += ["-H", f"{k}: {v}"]
    if body is not None:
        cmd += ["--data-binary", "@-"]
    cmd += ["-w", "\n%{http_code}", url]
    proc = subprocess.run(cmd, input=body, capture_output=True, timeout=timeout)
    if proc.returncode != 0:
        raise RuntimeError(f"curl failed: {proc.stderr.decode('utf-8','replace')[:400]}")
    out = proc.stdout
    idx = out.rfind(b"\n")
    status = int(out[idx+1:].decode().strip())
    raw = out[:idx]
    if status >= 400:
        raise RuntimeError(f"{method} {url} -> HTTP {status}: {raw.decode('utf-8','replace')[:600]}")
    return status, json.loads(raw.decode("utf-8")) if raw.strip() else {}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--tag", required=True)
    ap.add_argument("--target", required=True)
    ap.add_argument("--ipa", required=True)
    ap.add_argument("--notes", required=True)
    ap.add_argument("--out", default="evidence/v3-M8-20/delivery/github-release.json")
    args = ap.parse_args()

    ipa = (ROOT / args.ipa).resolve()
    notes = (ROOT / args.notes).read_text(encoding="utf-8")
    assert ipa.is_file(), f"missing IPA {ipa}"
    version, build = app_version()
    assert args.tag == f"v{version}", f"tag {args.tag} 与 Version.xcconfig v{version} 不一致"
    ipa_sha = hashlib.sha256(ipa.read_bytes()).hexdigest()
    ipa_bytes = ipa.stat().st_size
    tok = token()

    # 1) ensure tag/release does not already exist
    try:
        status, existing = request("GET", f"{API}/repos/{REPO}/releases/tags/{args.tag}", tok)
        raise SystemExit(f"release {args.tag} already exists: {existing.get('html_url')}")
    except RuntimeError as exc:
        if "HTTP 404" not in str(exc):
            raise

    payload = {
        "tag_name": args.tag,
        "target_commitish": args.target,
        "name": f"JZ 音乐助手 v{version}（build {build}）· iOS v3 重构版",
        "body": notes,
        "draft": False,
        "prerelease": False,
    }
    status, release = request("POST", f"{API}/repos/{REPO}/releases", tok, payload=payload)
    release_id = release["id"]
    print("release created:", release_id, release["html_url"], "tag", release["tag_name"])

    # 2) upload only the IPA asset
    data = ipa.read_bytes()
    name_q = urllib.parse.quote(ipa.name, safe="")
    url = f"{UPLOAD}/repos/{REPO}/releases/{release_id}/assets?name={name_q}"
    status, asset = request("POST", url, tok, data=data, content_type="application/octet-stream")
    print("asset uploaded:", asset["id"], asset["name"], asset["size"], asset["browser_download_url"])

    # 3) verify asset list contains exactly one asset
    _, release_after = request("GET", f"{API}/repos/{REPO}/releases/{release_id}", tok)
    names = [a["name"] for a in release_after.get("assets", [])]
    assert names == [ipa.name], f"release assets not exactly the IPA: {names}"

    # 4) update repository about (tolerate failure: release is already published)
    repo_error = None
    repo = {}
    try:
        _, repo = request("PATCH", f"{API}/repos/{REPO}", tok, payload={
            "description": DESCRIPTION,
            "topics": TOPICS,
        })
        print("repo updated:", repo.get("full_name"), "|", repo.get("description"))
        print("topics:", ", ".join(repo.get("topics", [])))
    except RuntimeError as exc:
        repo_error = str(exc)
        print("repo about update failed:", repo_error[:300])


    out = ROOT / args.out
    out.parent.mkdir(parents=True, exist_ok=True)
    record = {
        "created_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "repo": REPO,
        "tag": args.tag,
        "target_commitish": args.target,
        "release_id": release_id,
        "html_url": release["html_url"],
        "upload_url": release.get("upload_url"),
        "name": release["name"],
        "assets": [{
            "id": asset["id"],
            "name": asset["name"],
            "size": asset["size"],
            "browser_download_url": asset["browser_download_url"],
            "sha256": ipa_sha,
            "bytes": ipa_bytes,
        }],
        "assets_after": names,
        "repo_about": {"description": repo.get("description"), "topics": repo.get("topics", [])},
        "repo_about_error": repo_error,
    }
    out.write_text(json.dumps(record, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("wrote", out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
