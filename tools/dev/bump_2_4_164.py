# -*- coding: utf-8 -*-
"""v2.4.164 / 342：两处版本号一起改（文件名字段 + 包内字段）。"""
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
    (b"versionCode = 341", b"versionCode = 342"),
    (b'versionName = "2.4.163"', b'versionName = "2.4.164"'),
])
patch("ios/JZMusicHelper.xcodeproj/project.pbxproj", [
    (b"MARKETING_VERSION = 2.4.163;", b"MARKETING_VERSION = 2.4.164;"),
    (b"CURRENT_PROJECT_VERSION = 341;", b"CURRENT_PROJECT_VERSION = 342;"),
])
print("ok")
