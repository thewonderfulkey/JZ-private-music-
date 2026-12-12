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

DEFAULT_TTL_SECONDS = 1200.0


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
                # 回读确认：创建和写入之间别人可能抢走（读到空文件会误判过期）。
                # 只有回读到的 owner 是自己，才算真的拿到了。
                if self._read_owner() == self.owner:
                    return
            except FileExistsError:
                pass
            holder, age = self._holder_and_age()
            if age > self.ttl or not self._holder_alive():
                print(f"lease 过期或持有进程已死（{holder}，{age:.0f}s），抢占", file=sys.stderr)
                self.path.unlink(missing_ok=True)
                continue
            if time.monotonic() > deadline:
                raise TimeoutError(f"手机被 {holder} 占用 {age:.0f}s，等锁超时")
            time.sleep(2)

    def _holder_alive(self) -> bool:
        """持有者进程还在不在。Agent 被 kill 时会留下锁文件，不能让下一个人白等 20 分钟。"""
        try:
            info = json.loads(self.path.read_text(encoding="utf-8"))
            pid = int(info.get("pid", 0))
        except Exception:  # noqa: BLE001
            return True
        if pid <= 0:
            return True
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            return False
        except PermissionError:
            return True
        except OSError:
            return False
        return True

    def _read_owner(self) -> str:
        try:
            return json.loads(self.path.read_text(encoding="utf-8")).get("owner", "?")
        except Exception:  # noqa: BLE001
            return "?"

    def _holder_and_age(self) -> tuple[str, float]:
        """持有者与持有时长。年龄取文件 mtime——创建瞬间就有，读不到内容也不会误判。"""
        try:
            age = time.time() - self.path.stat().st_mtime
        except OSError:
            return "?", 0.0
        return self._read_owner(), age

    def touch(self) -> None:
        """持有期间续期：每一步都刷一次 ts，别人就不会把活着的锁当过期抢走。

        2026-12-12 多 Agent 分工时真实踩过：TTL 600s，但一个 Agent 的一批超过 10 分钟，
        锁被下一个 Agent 抢走，两个进程同时发 HID，截图全被污染。
        """
        try:
            info = json.loads(self.path.read_text(encoding="utf-8"))
            if info.get("owner") != self.owner:
                return
            info["ts"] = time.time()
            self.path.write_text(json.dumps(info), encoding="utf-8")
        except Exception:  # noqa: BLE001
            pass

    def release(self) -> None:
        try:
            info = json.loads(self.path.read_text(encoding="utf-8"))
            if info.get("owner") == self.owner:
                self.path.unlink(missing_ok=True)
        except Exception:  # noqa: BLE001
            pass
