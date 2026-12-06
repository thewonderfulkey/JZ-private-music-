import io

pbx = r'ios/JZMusicHelper.xcodeproj/project.pbxproj'
s = io.open(pbx, encoding='utf-8').read()
s = s.replace('CURRENT_PROJECT_VERSION = 362;', 'CURRENT_PROJECT_VERSION = 363;')
s = s.replace('MARKETING_VERSION = 2.4.184;', 'MARKETING_VERSION = 2.4.185;')
io.open(pbx, 'w', encoding='utf-8', newline='').write(s)

gradle = r'android/app/build.gradle.kts'
g = io.open(gradle, encoding='utf-8').read()
g = g.replace('versionCode = 362', 'versionCode = 363')
g = g.replace('versionName = "2.4.184"', 'versionName = "2.4.185"')
io.open(gradle, 'w', encoding='utf-8', newline='').write(g)
print('bumped')
