# -*- coding: utf-8 -*-
"""v2.4.166 / 344：两处版本号一起改。"""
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
    (b"versionCode = 343", b"versionCode = 344"),
    (b'versionName = "2.4.165"', b'versionName = "2.4.166"'),
])
patch("ios/JZMusicHelper.xcodeproj/project.pbxproj", [
    (b"MARKETING_VERSION = 2.4.165;", b"MARKETING_VERSION = 2.4.166;"),
    (b"CURRENT_PROJECT_VERSION = 343;", b"CURRENT_PROJECT_VERSION = 344;"),
])
print("ok")
