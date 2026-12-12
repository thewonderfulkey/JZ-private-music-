"""Inspect the installed pymobiledevice3 core-device VNC/HID API.

Read-only: prints command names and the serve-vnc implementation source.
"""
import inspect
import re

from pymobiledevice3.cli.developer import core_device as m


def main() -> None:
    src = inspect.getsource(m)
    for mm in re.finditer(r'@(\w+_cli)\.command\("([^"]+)"\)', src):
        print(mm.group(1), mm.group(2))
    i = src.find("async def core_device_display_serve_vnc")
    print("--- serve vnc ---")
    print(src[i - 200:i + 2200])


if __name__ == "__main__":
    main()
