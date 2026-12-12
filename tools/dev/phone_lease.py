"""真机独占租约：一台手机同时只允许一个驱动者发 HID 事件。

为什么单独一个模块：`phone_tool.py`（单动作）和 `phone_driver.py`（多步脚本）都要用同一把锁，
锁的逻辑只能有一份——否则总有一个入口能插队，页面会在别人点的时候被切走（2026-12-12 多 Agent
分工时真实发生：截图拍到了别人操作的页面，用例作废）。

用法：
    lease = PhoneLease("walker-a", root / ".tmp_phone_lease.json")
    lease.acquire(timeout_seconds)   # 拿不到就等；持有者崩了超过 TTL 会被抢占
    try: ...
    finally: lease.release()          # 只删自己持有的锁
"""
from __future__ import annotations

import json
import os
import sys
import time
from pathlib import Path

DEFAULT_TTL_SECONDS = 600.0


class PhoneLease:
    def __init__(self, owner: str, path: Path, ttl: float = DEFAULT_TTL_SECONDS) -> None:
        self.owner = owner
        self.path = path
        self.ttl = ttl

    def acquire(self, timeout: float) -> None:
        deadline = time.monotonic() + timeout
        while True:
            try:
                fd = os.open(self.path, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
                os.write(
                    fd,
                    json.dumps(
                        {"owner": self.owner, "pid": os.getpid(), "ts": time.time()}
                    ).encode(),
                )
                os.close(fd)
                return
            except FileExistsError:
                holder, age = "?", 0.0
                try:
                    info = json.loads(self.path.read_text(encoding="utf-8"))
                    holder = info.get("owner", "?")
                    age = time.time() - float(info.get("ts", 0))
                except Exception:  # noqa: BLE001
                    age = self.ttl + 1
                if age > self.ttl:
                    print(f"lease 过期 {age:.0f}s（{holder}），抢占", file=sys.stderr)
                    self.path.unlink(missing_ok=True)
                    continue
                if time.monotonic() > deadline:
                    raise TimeoutError(f"手机被 {holder} 占用 {age:.0f}s，等锁超时")
                time.sleep(2)

    def release(self) -> None:
        try:
            info = json.loads(self.path.read_text(encoding="utf-8"))
            if info.get("owner") == self.owner:
                self.path.unlink(missing_ok=True)
        except Exception:  # noqa: BLE001
            pass
