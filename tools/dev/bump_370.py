import io

pbx = r'ios/JZMusicHelper.xcodeproj/project.pbxproj'
s = io.open(pbx, encoding='utf-8', newline='').read()
s = s.replace('CURRENT_PROJECT_VERSION = 369;', 'CURRENT_PROJECT_VERSION = 370;')
s = s.replace('MARKETING_VERSION = 2.4.191;', 'MARKETING_VERSION = 2.4.192;')
io.open(pbx, 'w', encoding='utf-8', newline='').write(s)

g = r'android/app/build.gradle.kts'
t = io.open(g, encoding='utf-8', newline='').read()
t = t.replace('versionCode = 369', 'versionCode = 370')
t = t.replace('versionName = "2.4.191"', 'versionName = "2.4.192"')
io.open(g, 'w', encoding='utf-8', newline='').write(t)
print('bumped to 2.4.192 / 370')
