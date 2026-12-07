"""按 message_id + file_key 单独下载一条消息的图片（lark_fetch 同名会互相覆盖）。

用法：python tools/notify/lark_get_one.py <message_id> <file_key> <out_path>
"""
import json
import os
import sys
import urllib.parse
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from lark_fetch import BASE, creds, get_json, post_json  # noqa: E402


def main() -> int:
    if len(sys.argv) < 4:
        print(__doc__)
        return 2
    message_id, file_key, out_path = sys.argv[1], sys.argv[2], sys.argv[3]

    app_id, app_secret, _ = creds()
    tok = post_json(BASE + "/auth/v3/tenant_access_token/internal",
                    {"app_id": app_id, "app_secret": app_secret})
    token = tok.get("tenant_access_token")
    if not token:
        print("取 token 失败", json.dumps(tok, ensure_ascii=False)[:300])
        return 1

    url = (BASE + "/im/v1/messages/" + urllib.parse.quote(message_id)
           + "/resources/" + urllib.parse.quote(file_key) + "?type=image")
    req = urllib.request.Request(url, headers={"Authorization": "Bearer " + token})
    with urllib.request.urlopen(req, timeout=120) as r, open(out_path, "wb") as f:
        f.write(r.read())
    print("saved", out_path, os.path.getsize(out_path), "B")
    return 0


if __name__ == "__main__":
    sys.exit(main())
