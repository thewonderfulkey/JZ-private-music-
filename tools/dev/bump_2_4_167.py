# -*- coding: utf-8 -*-
"""v2.4.167 / 345：两处版本号一起改。"""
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
    (b"versionCode = 344", b"versionCode = 345"),
    (b'versionName = "2.4.166"', b'versionName = "2.4.167"'),
])
patch("ios/JZMusicHelper.xcodeproj/project.pbxproj", [
    (b"MARKETING_VERSION = 2.4.166;", b"MARKETING_VERSION = 2.4.167;"),
    (b"CURRENT_PROJECT_VERSION = 344;", b"CURRENT_PROJECT_VERSION = 345;"),
])
print("ok")
