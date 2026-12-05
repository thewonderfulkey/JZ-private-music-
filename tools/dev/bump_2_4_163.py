# -*- coding: utf-8 -*-
"""v2.4.163 / 341：按原字节布局改版本号（两处都要改，只改一个会出"文件名新、包里旧"）。"""
ROOT = r"D:\Projects\Private_music"


def patch(path, pairs):
    with open(ROOT + "\\" + path, "rb") as f:
        data = f.read()
    for old, new in pairs:
        assert data.count(old) >= 1, (path, old)
        data = data.replace(old, new)
    with open(ROOT + "\\" + path, "wb") as f:
        f.write(data)


patch("android/app/build.gradle.kts", [
    (b"versionCode = 340", b"versionCode = 341"),
    (b'versionName = "2.4.162"', b'versionName = "2.4.163"'),
])
patch("ios/JZMusicHelper.xcodeproj/project.pbxproj", [
    (b"MARKETING_VERSION = 2.4.162;", b"MARKETING_VERSION = 2.4.163;"),
    (b"CURRENT_PROJECT_VERSION = 340;", b"CURRENT_PROJECT_VERSION = 341;"),
])
print("ok")
