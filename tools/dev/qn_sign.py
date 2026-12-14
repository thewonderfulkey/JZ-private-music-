"""通过「全能签」的无线传输 HTTP API 上传 / 签名 / 下载 IPA。

用法：
    python tools/dev/qn_sign.py upload <ipa>
    python tools/dev/qn_sign.py preflight <remote-path>
    python tools/dev/qn_sign.py sign <remote-path> [--out <local-dir>]
    python tools/dev/qn_sign.py list [remote-path]

默认服务地址 http://172.20.10.1:8080（全能签无线传输页显示的地址）。
"""
from __future__ import annotations

import argparse
import json
import mimetypes
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from pathlib import Path

BASE = "http://172.20.10.1:8080"


def request(path: str, method: str = "GET", payload=None, raw: bytes | None = None,
            content_type: str | None = None, timeout: float = 60.0) -> dict:
    url = BASE + path
    data = raw
    headers = {}
    if payload is not None:
        data = json.dumps(payload).encode()
        headers["Content-Type"] = "application/json"
    if content_type:
        headers["Content-Type"] = content_type
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            body = resp.read()
    except urllib.error.HTTPError as exc:
        body = exc.read()
        try:
            return json.loads(body.decode())
        except Exception:  # noqa: BLE001
            return {"ok": False, "http": exc.code, "raw": body[:400].decode(errors="replace")}
    try:
        return json.loads(body.decode())
    except Exception:  # noqa: BLE001
        return {"ok": False, "raw": body[:400].decode(errors="replace")}


def upload(ipa: Path, target_dir: str | None = None) -> str:
    size = ipa.stat().st_size
    init_payload = {"fileName": ipa.name, "totalSize": size, "fresh": True}
    if target_dir:
        init_payload["dir"] = target_dir
    init = request("/api/upload/init", "POST", init_payload)
    if not init.get("ok"):
        raise SystemExit(f"upload/init failed: {init}")
    upload_id = init.get("uploadId")
    chunk_size = int(init.get("chunkSize") or 4 * 1024 * 1024)
    print(f"uploadId={upload_id} chunkSize={chunk_size} total={size}")
    data = ipa.read_bytes()
    offset = 0
    while offset < size:
        end = min(offset + chunk_size, size)
        boundary = "----qn" + uuid.uuid4().hex
        fields = {
            "uploadId": upload_id,
            "start": str(offset),
            "end": str(end - 1),
            "total": str(size),
        }
        parts = []
        for key, value in fields.items():
            parts.append(
                f"--{boundary}\r\nContent-Disposition: form-data; name=\"{key}\"\r\n\r\n{value}\r\n".encode()
            )
        parts.append(
            f"--{boundary}\r\nContent-Disposition: form-data; name=\"chunk\"; filename=\"chunk.part\"\r\n"
            f"Content-Type: application/octet-stream\r\n\r\n".encode()
        )
        parts.append(data[offset:end])
        parts.append(f"\r\n--{boundary}--\r\n".encode())
        body = b"".join(parts)
        query = urllib.parse.urlencode(fields)
        res = request(f"/api/upload/chunk?{query}", "POST", raw=body,
                      content_type=f"multipart/form-data; boundary={boundary}", timeout=120)
        if not res.get("ok"):
            raise SystemExit(f"chunk {offset}-{end} failed: {res}")
        offset = end
        print(f"  {offset}/{size}")
    done = request("/api/upload/complete", "POST", {"uploadId": upload_id})
    if not done.get("ok"):
        raise SystemExit(f"upload/complete failed: {done}")
    print(json.dumps(done, ensure_ascii=False))
    return done.get("path") or ""


def preflight(path: str) -> dict:
    res = request("/api/sign/preflight?path=" + urllib.parse.quote(path))
    print(json.dumps(res, ensure_ascii=False, indent=2)[:4000])
    return res


def sign(path: str, out_dir: Path) -> str:
    defaults = request("/api/sign/defaults")
    pre = request("/api/sign/preflight?path=" + urllib.parse.quote(path))
    certs = request("/api/sign/certificates")
    if not pre.get("ok"):
        raise SystemExit(f"preflight failed: {pre}")
    if not certs.get("items"):
        raise SystemExit("no certificate available")
    cert = certs["items"][0]
    prep = request("/api/sign/prepare-session", "POST", {"path": path})
    if not prep.get("ok"):
        print("prepare-session:", json.dumps(prep, ensure_ascii=False)[:500])
    ts = time.strftime("%Y%m%d%H%M%S")
    config = {
        "appName": pre.get("displayName") or "",
        "bundleId": pre.get("bundleId") or "",
        "version": pre.get("version") or "",
        "outputFilename": "",
        "outputNameCustomized": False,
        "outputFilenameRuleTagIndexes": defaults.get("filenameRuleTagIndexes") or [0, 1, 4],
        "outputFilenameCapturedTimestamp": ts,
        "certificate": cert,
        "removeAllPlugIns": False,
        "removeWatchApp": bool(defaults.get("removeWatchApp")),
        "stripEntitlementKeys": [],
        "forceMinVersion10": bool(defaults.get("forceMinVersion10")),
        "removeJump": bool(defaults.get("removeJump")),
        "forceProMotion": bool(defaults.get("forceProMotion")),
        "gameModeEnhancement": bool(defaults.get("gameModeEnhancement")),
        "forceLiquidGlass": bool(defaults.get("forceLiquidGlass")),
        "enableFileSharing": bool(defaults.get("enableFileSharing")),
        "removeEmbeddedProvision": bool(defaults.get("removeEmbeddedProvision")),
        "removeDeviceRestrictions": bool(defaults.get("removeDeviceRestrictions")),
        "configOnlyNoSign": False,
        "removeAllExtensions": False,
        "injectPaths": [],
        "plistKeyValues": [],
        "writeDeviceUDIDToInfoPlist": bool(defaults.get("writeDeviceUDIDToInfoPlist")),
    }
    started = request("/api/sign/start", "POST", {"path": path, "config": config})
    if not started.get("ok"):
        raise SystemExit(f"sign/start failed: {started}")
    task_id = started["taskId"]
    print("taskId=", task_id)
    cursor = 0
    while True:
        st = request(f"/api/sign/status?taskId={urllib.parse.quote(task_id)}&logSince={cursor}")
        if not st.get("ok"):
            raise SystemExit(f"status failed: {st}")
        cursor = st.get("logCursor", cursor)
        state = st.get("state")
        print(f"  {state} {st.get('progressText') or ''}")
        for line in st.get("logs") or []:
            print("    " + str(line))
        if state in ("done", "failed", "cancelled"):
            if state != "done":
                raise SystemExit(f"sign failed: {json.dumps(st, ensure_ascii=False)[:800]}")
            output = st.get("outputPath") or ""
            print("outputPath=", output)
            out_dir.mkdir(parents=True, exist_ok=True)
            name = urllib.parse.quote(Path(output).name)
            url = BASE + "/api/download?path=" + urllib.parse.quote(output) + "&name=" + name
            dst = out_dir / Path(output).name
            with urllib.request.urlopen(url, timeout=120) as resp, open(dst, "wb") as fp:
                fp.write(resp.read())
            print("downloaded", dst, dst.stat().st_size)
            return str(dst)
        time.sleep(1.0)


def import_download(path: str) -> str:
    """把「下载」里的 IPA 导入「资源 App」（等同页面上点一次「导入」），返回 Resources/IPA 里的路径。"""
    res = request("/api/import-from-download", "POST", {"path": path})
    if not res.get("ok") or not res.get("taskId"):
        raise SystemExit(f"import-from-download failed: {res}")
    task_id = res["taskId"]
    cursor = 0
    while True:
        st = request(f"/api/import/status?taskId={urllib.parse.quote(task_id)}&logSince={cursor}")
        cursor = st.get("logCursor", cursor)
        for line in st.get("logs") or []:
            text = str(line.get("text", ""))
            if text:
                print("    " + text)
        state = st.get("state")
        if state in ("done", "failed", "cancelled"):
            if state != "done":
                raise SystemExit(f"import failed: {json.dumps(st, ensure_ascii=False)[:500]}")
            out = st.get("outputPath") or st.get("path") or ""
            print("imported ->", out)
            return out
        time.sleep(0.8)


def install(ipa: Path, bundle: str) -> None:
    """装包前先杀 App：不杀的话 installation_proxy 会等进程退出，实测多花 5 分半。"""
    try:
        out = subprocess.run(
            [sys.executable, "-m", "pymobiledevice3", "developer", "core-device", "list-processes"],
            capture_output=True, text=True, check=False,
        ).stdout
        for proc in json.loads(out):
            rel = (proc.get("executableURL") or {}).get("relative", "")
            # App 的 bundle id 是 com.jz.musichelper，但可执行文件随 target 命名（JZMusicHelper）；
            # 只按 bundle id 拼路径匹配会永远找不到进程，安装会一直等 App 退出（实测卡 14 分钟）。
            if f"/{bundle}.app/{bundle}" in rel or "/JZMusicHelper.app/" in rel:
                pid = proc.get("processIdentifier")
                print(f"kill app pid={pid}")
                subprocess.run(
                    [sys.executable, "-m", "pymobiledevice3", "developer", "core-device",
                     "send-signal-to-process", str(pid), "9"],
                    capture_output=True, check=False,
                )
    except Exception as exc:  # noqa: BLE001
        print(f"（跳过杀 App：{exc}）", file=sys.stderr)
    res = subprocess.run(
        [sys.executable, "-m", "pymobiledevice3", "apps", "install", str(ipa)],
        capture_output=True, text=True, check=False,
    )
    tail = (res.stdout or "")[-400:] + (res.stderr or "")[-400:]
    print(tail)
    if res.returncode != 0:
        raise SystemExit("install failed")


def pipeline(ipa: Path, out_dir: Path, bundle: str) -> str:
    """最简一键链路：上传 → 导入资源 → 签名 → 杀 App → 装 → 拉起来。"""
    remote = upload(ipa)
    name = Path(remote).name
    target = import_download(f"UserDownloads/{name}")
    signed = sign(target, out_dir)
    install(Path(signed), bundle)
    subprocess.run(
        [sys.executable, "-m", "pymobiledevice3", "developer", "core-device",
         "launch-application", bundle],
        capture_output=True, check=False,
    )
    print("launched", bundle)
    return signed


def main() -> None:
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("upload"); p.add_argument("ipa"); p.add_argument("--dir", default=None)
    p = sub.add_parser("preflight"); p.add_argument("path")
    p = sub.add_parser("sign"); p.add_argument("path"); p.add_argument("--out", default=".tmp_signed")
    p = sub.add_parser("import-download"); p.add_argument("path")
    p = sub.add_parser("install"); p.add_argument("ipa"); p.add_argument("--bundle", default="com.jz.musichelper")
    p = sub.add_parser("pipeline"); p.add_argument("ipa"); p.add_argument("--out", default=".tmp_signed")
    p = sub.add_parser("list"); p.add_argument("path", nargs="?", default="/")
    args = ap.parse_args()
    if args.cmd == "upload":
        upload(Path(args.ipa), args.dir)
    elif args.cmd == "preflight":
        preflight(args.path)
    elif args.cmd == "sign":
        sign(args.path, Path(args.out))
    elif args.cmd == "import-download":
        import_download(args.path)
    elif args.cmd == "install":
        install(Path(args.ipa), args.bundle)
    elif args.cmd == "pipeline":
        pipeline(Path(args.ipa), Path(args.out), "com.jz.musichelper")
    else:
        print(json.dumps(request("/api/list?path=" + urllib.parse.quote(args.path)),
                         ensure_ascii=False, indent=2)[:4000])


if __name__ == "__main__":
    main()
