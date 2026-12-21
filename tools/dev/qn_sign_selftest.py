"""qn_sign 地址解析自检：显式地址、QN_BASE、同 Wi-Fi 发现、排除热点、缓存与 API 指纹。"""
from __future__ import annotations

import http.server
import ipaddress
import os
import sys
import tempfile
import threading
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import qn_sign as q  # noqa: E402

COUNT = 0


def check(name: str, ok: bool) -> None:
    global COUNT
    COUNT += 1
    if not ok:
        raise AssertionError(name)
    print(f"PASS {name}")


class DefaultsHandler(http.server.BaseHTTPRequestHandler):
    payload = b'{"filenameRuleTagIndexes":[0,1,4],"removeWatchApp":false}'

    def do_GET(self) -> None:  # noqa: N802
        if self.path == "/api/sign/defaults":
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(self.payload)
        else:
            self.send_response(404)
            self.end_headers()

    def log_message(self, *args) -> None:
        pass


def serve(payload: bytes) -> http.server.ThreadingHTTPServer:
    handler = type("Handler", (DefaultsHandler,), {"payload": payload})
    srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    return srv


def main() -> int:
    check("补全 http 与端口", q.normalize_base("192.168.2.50") == "http://192.168.2.50:8080")
    check("去掉尾部斜杠", q.normalize_base("http://192.168.2.50:8080/") == "http://192.168.2.50:8080")
    try:
        q.normalize_base("")
        check("空地址拒绝", False)
    except ValueError:
        check("空地址拒绝", True)
    check("热点网段识别", q.is_hotspot_base("http://172.20.10.1:8080"))
    check("局域网不算热点", not q.is_hotspot_base("http://192.168.2.50:8080"))

    base = q.resolve_base("192.168.2.50:8080", env={}, use_cache=False)
    check("--base 优先", base == "http://192.168.2.50:8080")
    base = q.resolve_base(None, env={"QN_BASE": "192.168.2.51:8080"}, use_cache=False)
    check("QN_BASE 生效", base == "http://192.168.2.51:8080")

    lan = ipaddress.ip_network("192.168.2.0/24")
    hotspot = ipaddress.ip_network("172.20.10.0/24")
    check("只扫描非热点网段", q.usable_networks([hotspot, lan]) == [lan])

    found = q.discover_base(networks=[lan], probe=lambda host: host == "192.168.2.50")
    check("唯一发现", found == "http://192.168.2.50:8080")

    try:
        q.discover_base(networks=[hotspot], probe=lambda host: True)
        check("热点网段不参与发现", False)
    except RuntimeError as exc:
        check("热点网段不参与发现", "没有找到可用的当前局域网" in str(exc))

    try:
        q.discover_base(networks=[lan], probe=lambda host: False)
        check("找不到时报错", False)
    except RuntimeError as exc:
        check("找不到时报错", "没找到全能签服务" in str(exc))

    try:
        q.discover_base(
            networks=[lan],
            probe=lambda host: host in {"192.168.2.50", "192.168.2.51"},
        )
        check("多个候选时报错", False)
    except RuntimeError as exc:
        check("多个候选时报错", "找到多个全能签地址" in str(exc))

    good = serve(DefaultsHandler.payload)
    bad = serve(b'{"ok":true}')
    try:
        good_base = f"http://127.0.0.1:{good.server_address[1]}"
        bad_base = f"http://127.0.0.1:{bad.server_address[1]}"
        check("识别全能签 API", q.probe_base(good_base, timeout=2))
        check("拒绝无关 JSON 服务", not q.probe_base(bad_base, timeout=2))

        old_cache = os.environ.get("QN_CACHE_FILE")
        try:
            with tempfile.TemporaryDirectory() as tmp:
                os.environ["QN_CACHE_FILE"] = str(Path(tmp) / "qn_base.txt")
                q._write_cached_base(good_base)
                check("缓存可读写", q._read_cached_base() == good_base)
                resolved = q.resolve_base(None, env={}, use_cache=True)
                check("缓存命中无需扫描", resolved == good_base)
        finally:
            if old_cache is None:
                os.environ.pop("QN_CACHE_FILE", None)
            else:
                os.environ["QN_CACHE_FILE"] = old_cache
    finally:
        good.shutdown()
        good.server_close()
        bad.shutdown()
        bad.server_close()

    print(f"OK {COUNT} checks")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
