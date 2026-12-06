import io

p = 'ios/JZMusicHelper/Services/LayoutRules.swift'
s = io.open(p, encoding='utf-8', newline='').read()

a = s.index('    /// 长按提亮后整块的目标亮度。')
b = s.index('    /// 短按松手的淡出。LP 实测 45→0 约 0.17s。')
s = s[:a] + s[b:]

c = s.index('    /// 长按松手的淡出。LP 实测 79→0 约 0.30~0.37s。')
d = s.index('    /// 铺开最晚多久收工')
s = s[:c] + s[d:]

e = s.index('// MARK: - 按压亮带的几何（纯函数，SelfTest 直接算）')
f = s.index('// MARK: - 合唱选人小窗（2026-12-05）')
s = s[:e] + s[f:]

io.open(p, 'w', encoding='utf-8', newline='').write(s)
print('trimmed, new length', len(s))
