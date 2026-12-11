# -*- coding: utf-8 -*-
"""版本号 +1（gradle 拼文件名 + pbxproj 包内版本，两处都要改）。

2026-12-11 修：以前用文本模式读写，Python 的通用换行会把 CRLF 的 pbxproj 整篇
改成 LF —— diff 变成 1175 行，看起来像改了整个工程（上一轮和这一轮各踩一次）。
现在一律按**字节**替换，行尾原样保留。
"""
import re

g = 'android/app/build.gradle.kts'
raw = open(g, 'rb').read()
gb = raw.decode('utf-8')
code = int(re.search(r'versionCode = (\d+)', gb).group(1))
name = re.search(r'versionName = "([\d.]+)"', gb).group(1)
parts = name.split('.')
parts[-1] = str(int(parts[-1]) + 1)
new = '.'.join(parts)
gb = gb.replace(f'versionCode = {code}', f'versionCode = {code + 1}')
gb = gb.replace(f'versionName = "{name}"', f'versionName = "{new}"')
open(g, 'wb').write(gb.encode('utf-8'))

p = 'ios/JZMusicHelper.xcodeproj/project.pbxproj'
pb = open(p, 'rb').read()
pb = pb.replace(f'CURRENT_PROJECT_VERSION = {code};'.encode(), f'CURRENT_PROJECT_VERSION = {code + 1};'.encode())
pb = pb.replace(f'MARKETING_VERSION = {name};'.encode(), f'MARKETING_VERSION = {new};'.encode())
open(p, 'wb').write(pb)
print(f'{name}/{code} → {new}/{code + 1}')
