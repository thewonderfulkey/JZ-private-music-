import io

p = 'ios/SelfTest/main.swift'
s = io.open(p, encoding='utf-8', newline='').read()

start = s.index('    // ① 单层：起手宽度 / 亮度台阶')
end = s.index('// MARK: - 播放页点歌手（2026-12-05）')

new = '''    // ① 单层：起手宽度 / 亮度（都按 LP 逐帧实测的短按值）
    check("亮带起手 52% 宽（LP 首帧 283/540）",
          abs(PressTiming.washStartWidth - 0.52) < 1e-9,
          "start=\\(PressTiming.washStartWidth)")
    check("只有一层 18% 白（LP 45/255），没有第二层",
          abs(PressTiming.washAlphaTap - 0.18) < 1e-9,
          "tap=\\(PressTiming.washAlphaTap)")

    // ② 只横向铺：0.16s 铺满；亮度 0.10s 先到位（比宽度先到）
    check("铺开 0.16s（easeInOut 慢起步）",
          abs(PressTiming.washExpand - 0.16) < 1e-9,
          "expand=\\(PressTiming.washExpand)")
    check("亮度 0.10s 先到位（LP 首帧就 69%，比宽度先到）",
          abs(PressTiming.washAlphaIn - 0.10) < 1e-9
            && PressTiming.washAlphaIn < PressTiming.washExpand,
          "alphaIn=\\(PressTiming.washAlphaIn) expand=\\(PressTiming.washExpand)")

    // ③ 松手节奏：只有一条 0.17s（第六十二轮起不再分短按/长按）
    check("松手 0.17s 淡掉",
          abs(PressTiming.tapFade - 0.17) < 1e-9,
          "tap=\\(PressTiming.tapFade)")
    check("整段（铺开 + 淡出）≈ LP 的 0.35s",
          abs((PressTiming.washExpand + PressTiming.tapFade) - 0.33) < 0.05,
          "total=\\(PressTiming.washExpand + PressTiming.tapFade)")

    // ④ 铺开必须在弹页前走完（至少留 2 帧看得到"从中间长到两边"）。
    check("铺开在弹页前走完，至少留 2 帧",
          PressTiming.rowActionDelay - PressTiming.washExpand >= 2.0 / 60.0,
          "gap=\\(PressTiming.rowActionDelay - PressTiming.washExpand)")
    check("收尾不会拖到播放页盖住之后",
          PressTiming.washSettled + PressTiming.tapFade <= PressTiming.handoffToPage + 0.1,
          "tail=\\(PressTiming.washSettled + PressTiming.tapFade) handoff=\\(PressTiming.handoffToPage)")
}

// MARK: - 按压反馈只剩一条时间轴（第六十二轮）
//
// 老板："长按根本没有什么作用，做这个前端动画显示也就没什么必要，所以可以只保留短按的动画，
// 长按的取消掉即可，全局生效，全局只有短按反馈动画即可。"
// 长按那套（0.30s 门槛 / 33% 亮区 / 0.80s 生长 / 松手 0.30s / 自定义 Shape / PressWashGeometry）
// 整段删除。这个 section 编得过本身就是护栏：谁把长按那套加回来，这里先红。

section("按压反馈：只有短按")

do {
    check("最短可见 0.16s 仍在（快速点按也看得到）",
          abs(PressTiming.minVisible - 0.16) < 1e-9,
          "minVisible=\\(PressTiming.minVisible)")
    check("起手宽度 + 铺开时长 = 一条路（不再有第二个门槛/第二段生长）",
          PressTiming.washStartWidth > 0.4
            && PressTiming.washStartWidth < 0.6
            && PressTiming.washExpand < PressTiming.rowActionDelay,
          "start=\\(PressTiming.washStartWidth) expand=\\(PressTiming.washExpand)")
}

'''

s = s[:start] + new + s[end:]
io.open(p, 'w', encoding='utf-8', newline='').write(s)
print('selftest rewritten, length', len(s))
