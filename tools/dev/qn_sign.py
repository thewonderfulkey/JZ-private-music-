"""通过「全能签」的无线传输 HTTP API 上传 / 签名 / 下载 IPA。

所有子命令都可加 --base URL，也可设置环境变量 QN_BASE；都没给时自动在当前
电脑所连的局域网（手机与电脑同一个 Wi-Fi）里查找全能签，不会自动使用
iPhone 热点网段 172.20.10.0/24。地址缓存到本机，手机 IP 变了会自动重找。

用法：
    python tools/dev/qn_sign.py upload <ipa>
    python tools/dev/qn_sign.py preflight <remote-path>
    python tools/dev/qn_sign.py sign <remote-path> [--out <local-dir>]
    python tools/dev/qn_sign.py list [remote-path]
    python tools/dev/qn_sign.py check
    python tools/dev/qn_sign_selftest.py
"""
from __future__ import annotations

import argparse
import http.client
import ipaddress
import json
import mimetypes
import os
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

QN_PORT = 8080
QN_HOTSPOT_NETS = (ipaddress.ip_network("172.20.10.0/24"),)
QN_DEFAULTS_KEYS = (
    "filenameRuleTagIndexes",
    "removeWatchApp",
    "removeJump",
    "forceProMotion",
    "enableFileSharing",
    "writeDeviceUDIDToInfoPlist",
)
QN_SCAN_TIMEOUT = 0.7
QN_VERIFY_TIMEOUT = 2.0
QN_SCAN_MAX_ADDRESSES = 512
BASE = ""


def normalize_base(value: str) -> str:
    text = (value or "").strip()
    if not text:
        raise ValueError("全能签地址为空")
    if "://" not in text:
        text = "http://" + text
    parts = urllib.parse.urlsplit(text)
    if parts.scheme not in ("http", "https") or not parts.hostname:
        raise ValueError(f"不是合法的全能签地址：{value!r}")
    try:
        port = parts.port or QN_PORT
    except ValueError as exc:
        raise ValueError(f"端口不合法：{value!r}") from exc
    host = parts.hostname
    if ":" in host:
        host = f"[{host}]"
    return f"{parts.scheme}://{host}:{port}"


def is_hotspot_base(base: str) -> bool:
    host = urllib.parse.urlsplit(base).hostname
    try:
        ip = ipaddress.ip_address(host or "")
    except ValueError:
        return False
    return any(ip in network for network in QN_HOTSPOT_NETS)


def looks_like_qn_defaults(value: object) -> bool:
    return isinstance(value, dict) and any(key in value for key in QN_DEFAULTS_KEYS)


def _fetch_defaults(scheme: str, host: str, port: int, timeout: float) -> object:
    hostpart = f"[{host}]" if ":" in host else host
    url = f"{scheme}://{hostpart}:{port}/api/sign/defaults"
    with urllib.request.urlopen(url, timeout=timeout) as resp:
        body = resp.read(65536)
    return json.loads(body.decode("utf-8", errors="replace"))


def probe_base(base: str, timeout: float = QN_VERIFY_TIMEOUT) -> bool:
    try:
        parts = urllib.parse.urlsplit(base)
        if not parts.hostname:
            return False
        port = parts.port or (443 if parts.scheme == "https" else 80)
        return looks_like_qn_defaults(_fetch_defaults(parts.scheme, parts.hostname, port, timeout))
    except (OSError, ValueError, json.JSONDecodeError, http.client.HTTPException):
        return False


def probe_qn(host: str, timeout: float = QN_SCAN_TIMEOUT) -> bool:
    return probe_base(f"http://{host}:{QN_PORT}", timeout)


def _powershell_local_networks() -> list[ipaddress.IPv4Network]:
    if os.name != "nt":
        return []
    script = (
        "Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -ne $null -and $_.IPv4Address } | "
        "ForEach-Object { [pscustomobject]@{ IP=$_.IPv4Address.IPAddress; Prefix=$_.IPv4Address.PrefixLength } } | "
        "ConvertTo-Json -Compress"
    )
    try:
        result = subprocess.run(
            ["powershell", "-NoProfile", "-Command", script],
            capture_output=True, text=True, timeout=8, check=False,
        )
        raw = result.stdout.strip()
        if result.returncode != 0 or not raw:
            return []
        rows = json.loads(raw)
    except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
        return []
    if isinstance(rows, dict):
        rows = [rows]
    networks: list[ipaddress.IPv4Network] = []
    for row in rows:
        try:
            network = ipaddress.ip_network(f"{row['IP']}/{row['Prefix']}", strict=False)
        except (KeyError, TypeError, ValueError):
            continue
        if network.version == 4:
            networks.append(network)
    return networks


def local_networks() -> list[ipaddress.IPv4Network]:
    networks = _powershell_local_networks()
    if networks:
        return networks
    try:
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        try:
            sock.connect(("8.8.8.8", 80))
            address = sock.getsockname()[0]
        finally:
            sock.close()
    except OSError:
        return []
    return [ipaddress.ip_network(f"{address}/24", strict=False)]


def usable_networks(
    networks: list[ipaddress.IPv4Network] | None = None,
) -> list[ipaddress.IPv4Network]:
    chosen: list[ipaddress.IPv4Network] = []
    for network in local_networks() if networks is None else networks:
        if any(network.overlaps(hotspot) for hotspot in QN_HOTSPOT_NETS):
            continue
        if network.num_addresses < 4 or network.num_addresses > QN_SCAN_MAX_ADDRESSES:
            continue
        if network not in chosen:
            chosen.append(network)
    return chosen


def discover_base(
    *,
    networks: list[ipaddress.IPv4Network] | None = None,
    probe=probe_qn,
) -> str:
    nets = usable_networks(networks)
    if not nets:
        raise RuntimeError(
            "没有找到可用的当前局域网（iPhone 热点 172.20.10.0/24 不算，也不扫描超过 510 台主机的网段）。"
            "请让电脑和手机连接同一个 Wi-Fi，或显式传 --base / QN_BASE。"
        )
    hosts = list(dict.fromkeys(str(ip) for net in nets for ip in net.hosts()))
    with ThreadPoolExecutor(max_workers=min(64, len(hosts))) as pool:
        found = [host for host, ok in zip(hosts, pool.map(probe, hosts)) if ok]
    if not found:
        joined = ", ".join(str(net) for net in nets)
        raise RuntimeError(
            f"在局域网 {joined} 没找到全能签服务（TCP {QN_PORT}）。"
            "请确认手机与电脑连接同一个 Wi-Fi、手机打开全能签的「无线传输」（刚打开时等几秒）；"
            "也可以显式传 --base http://<手机IP>:8080 或设置 QN_BASE。"
        )
    if len(found) > 1:
        joined = ", ".join(f"http://{host}:{QN_PORT}" for host in found)
        raise RuntimeError(f"局域网里找到多个全能签地址：{joined}；请用 --base 指定一个。")
    return f"http://{found[0]}:{QN_PORT}"


def cache_path() -> Path:
    override = os.environ.get("QN_CACHE_FILE", "").strip()
    if override:
        return Path(override)
    if os.name == "nt" and os.environ.get("LOCALAPPDATA"):
        return Path(os.environ["LOCALAPPDATA"]) / "JZ" / "qn_base.txt"
    root = os.environ.get("XDG_CACHE_HOME") or str(Path.home() / ".cache")
    return Path(root) / "jz" / "qn_base.txt"


def _read_cached_base() -> str | None:
    try:
        text = cache_path().read_text(encoding="utf-8").strip()
        return normalize_base(text) if text else None
    except (OSError, ValueError):
        return None


def _write_cached_base(base: str) -> None:
    try:
        path = cache_path()
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(base + "\n", encoding="utf-8")
    except OSError:
        pass


def resolve_base(
    cli_base: str | None = None,
    *,
    env: dict[str, str] | None = None,
    networks: list[ipaddress.IPv4Network] | None = None,
    probe=probe_qn,
    use_cache: bool = True,
) -> str:
    values = os.environ if env is None else env
    raw = (cli_base or values.get("QN_BASE", "")).strip()
    if raw:
        base = normalize_base(raw)
        if is_hotspot_base(base):
            print("警告：显式指定的地址在 iPhone 热点网段（172.20.10.0/24），会走手机蜂窝流量。", file=sys.stderr)
        return base
    if use_cache:
        cached = _read_cached_base()
        if cached and not is_hotspot_base(cached) and probe_base(cached):
            return cached
    print("正在当前局域网查找全能签（同 Wi-Fi，不用 iPhone 热点）…", file=sys.stderr)
    base = discover_base(networks=networks, probe=probe)
    _write_cached_base(base)
    return base


def request(path: str, method: str = "GET", payload=None, raw: bytes | None = None,
            content_type: str | None = None, timeout: float = 60.0) -> dict:
    if not BASE:
        raise RuntimeError("全能签地址未解析")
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
    global BASE
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument(
        "--base",
        default=None,
        help="全能签地址，如 http://192.168.2.50:8080；默认读 QN_BASE，否则自动发现当前局域网",
    )
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("upload", parents=[common]); p.add_argument("ipa"); p.add_argument("--dir", default=None)
    p = sub.add_parser("preflight", parents=[common]); p.add_argument("path")
    p = sub.add_parser("sign", parents=[common]); p.add_argument("path"); p.add_argument("--out", default=".tmp_signed")
    p = sub.add_parser("import-download", parents=[common]); p.add_argument("path")
    p = sub.add_parser("install", parents=[common]); p.add_argument("ipa"); p.add_argument("--bundle", default="com.jz.musichelper")
    p = sub.add_parser("pipeline", parents=[common]); p.add_argument("ipa"); p.add_argument("--out", default=".tmp_signed")
    p = sub.add_parser("list", parents=[common]); p.add_argument("path", nargs="?", default="/")
    p = sub.add_parser("check", parents=[common]); p.add_argument("--timeout", type=float, default=QN_VERIFY_TIMEOUT)
    args = ap.parse_args()
    if args.cmd != "install":
        try:
            BASE = resolve_base(args.base)
        except (RuntimeError, ValueError) as exc:
            raise SystemExit(f"qn_sign: {exc}") from exc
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
    elif args.cmd == "check":
        if not probe_base(BASE, args.timeout):
            raise SystemExit(f"全能签不可用：{BASE}")
        print(BASE)
    else:
        print(json.dumps(request("/api/list?path=" + urllib.parse.quote(args.path)),
                         ensure_ascii=False, indent=2)[:4000])


if __name__ == "__main__":
    main()
