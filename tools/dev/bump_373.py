# -*- coding: utf-8 -*-
"""v2.4.195 / 373 版本号（两处都必须改：Android 命名 + 包内 Info.plist）。"""
import io

PBX = "ios/JZMusicHelper.xcodeproj/project.pbxproj"
GRADLE = "android/app/build.gradle.kts"
OLD_NAME, NEW_NAME = "2.4.194", "2.4.195"
OLD_CODE, NEW_CODE = "372", "373"

s = io.open(PBX, encoding="utf-8", newline="").read()
s = s.replace("MARKETING_VERSION = %s;" % OLD_NAME, "MARKETING_VERSION = %s;" % NEW_NAME)
s = s.replace("CURRENT_PROJECT_VERSION = %s;" % OLD_CODE, "CURRENT_PROJECT_VERSION = %s;" % NEW_CODE)
io.open(PBX, "w", encoding="utf-8", newline="").write(s)

g = io.open(GRADLE, encoding="utf-8", newline="").read()
g = g.replace("versionCode = %s" % OLD_CODE, "versionCode = %s" % NEW_CODE)
g = g.replace('versionName = "%s"' % OLD_NAME, 'versionName = "%s"' % NEW_NAME)
io.open(GRADLE, "w", encoding="utf-8", newline="").write(g)
print("bumped to", NEW_NAME, NEW_CODE)
