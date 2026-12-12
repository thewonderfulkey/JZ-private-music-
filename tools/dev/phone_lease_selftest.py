"""并发自检：三个"进程"同时抢锁，任何时刻只能有一个持有者。"""
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path("tools/dev").resolve()))
from phone_lease import PhoneLease  # noqa: E402

lock = Path(".tmp_lease_test.json")
lock.unlink(missing_ok=True)

events = []


def worker(name: str) -> None:
    lease = PhoneLease(name, lock, ttl=5)
    lease.acquire(timeout=10)
    start = time.time()
    events.append((start, "acquire", name))
    time.sleep(1.2)
    events.append((time.time(), "release", name))
    lease.release()


import threading  # noqa: E402

threads = [threading.Thread(target=worker, args=(f"w{i}",)) for i in range(3)]
start = time.time()
for t in threads:
    t.start()
for t in threads:
    t.join()

events.sort()
for ts, kind, name in events:
    print(f"{ts - start:5.2f}s {kind:8s} {name}")

# 校验：任一时刻最多一个持有
intervals = []
held = {}
for ts, kind, name in events:
    if kind == "acquire":
        held[name] = ts
    else:
        intervals.append((held.pop(name), ts))
overlap = False
for i in range(len(intervals)):
    for j in range(i + 1, len(intervals)):
        a0, a1 = intervals[i]
        b0, b1 = intervals[j]
        if a0 < b1 and b0 < a1:
            overlap = True
print("重叠:", overlap)
lock.unlink(missing_ok=True)
sys.exit(1 if overlap else 0)
