"""Inspect how the CLI obtains a RemoteServiceDiscovery connection.

Read-only: prints the dependency implementation so a long-lived phone-control
script can reuse it instead of spawning one CLI process per tap.
"""
import inspect

from pymobiledevice3 import cli
from pymobiledevice3.cli import common


def main() -> None:
    for name in dir(common):
        if "rsd" in name.lower() or "service_provider" in name.lower():
            obj = getattr(common, name)
            print("==", name, type(obj))
            try:
                print(inspect.getsource(obj)[:2000])
            except Exception as exc:  # noqa: BLE001
                print("no source:", exc)


if __name__ == "__main__":
    main()
