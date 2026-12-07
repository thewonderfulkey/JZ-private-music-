import io

p = 'ios/JZMusicHelper/Views/Components.swift'
raw = io.open(p, 'rb').read()
crlf = b'\r\n' in raw
s = raw.decode('utf-8').replace('\r\n', '\n')

assert s.rstrip().endswith('}')

block = '''

// MARK: - 滑动分段开关（2026-12-07 第六十六轮）

/// 两个（或几个）互斥的**视图模式**之间切换。
///
/// 为什么不用一排胶囊按钮：HIG 里"模式切换"是 segmented control —— 它是**一个控件**，
/// 有轨道、有一块跟着手指走的滑块；而「热门 / 最新」那种胶囊是"筛选"。
/// 两类控件长得一模一样地并排，会被读成同一类东西（老板："网易 酷我 这按钮太丑了，
/// 可以做成 酷我 | 网易 这样滑动的 UI 切换模式吗，羽化一下边缘，柔化一下切换动画"）。
///
/// 视觉：胶囊轨道 + **两端羽化**的描边（描边渐变到透明，不画满一圈硬线）；
/// 滑块是浅色胶囊，带一点同色柔光；切换用一条软弹簧（`spring(response: 0.36, dampingFraction: 0.87)`），
/// 减弱动效时退化成纯淡入。选中态换色同时带动画，文字不会"啪"地跳。
struct SlidingSegmentedControl<Option: Hashable>: View {

    let options: [Option]
    let title: (Option) -> String
    @Binding var selection: Option
    /// 每个分段的宽度（pt）
    var segmentWidth: CGFloat = 58

    @Environment(\\.accessibilityReduceMotion) private var reduceMotion

    /// 轨道高度（与 `FilterPill` 的 32pt 对齐，视觉上同一档）
    private let height: CGFloat = 32
    /// 滑块四周留 2pt，避免和轨道边线贴死
    private let inset: CGFloat = 2

    private var totalWidth: CGFloat { CGFloat(options.count) * segmentWidth }

    private var switchAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.15)
                     : .spring(response: 0.36, dampingFraction: 0.87)
    }

    var body: some View {
        ZStack(alignment: .leading) {
            // 轨道
            Capsule(style: .continuous)
                .fill(Tokens.Palette.paperElevated)

            // 描边：中间一段淡白，两头渐变到透明 —— 边缘是"羽化"的，不是一圈硬线
            Capsule(style: .continuous)
                .strokeBorder(
                    LinearGradient(stops: [
                        .init(color: Color.primary.opacity(0), location: 0),
                        .init(color: Color.primary.opacity(0.10), location: 0.22),
                        .init(color: Color.primary.opacity(0.10), location: 0.78),
                        .init(color: Color.primary.opacity(0), location: 1)
                    ], startPoint: .leading, endPoint: .trailing),
                    lineWidth: 0.5
                )

            // 滑块
            if let index = options.firstIndex(of: selection) {
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(colors: [Color.primary.opacity(0.94),
                                                Color.primary.opacity(0.86)],
                                       startPoint: .top, endPoint: .bottom)
                    )
                    .frame(width: segmentWidth - inset * 2, height: height - inset * 2)
                    .shadow(color: Color.primary.opacity(reduceMotion ? 0 : 0.16),
                            radius: 7, y: 1)
                    .offset(x: inset + CGFloat(index) * segmentWidth)
                    .animation(switchAnimation, value: selection)
            }

            // 文字
            HStack(spacing: 0) {
                ForEach(Array(options.enumerated()), id: \\.offset) { _, option in
                    let selected = option == selection
                    Button {
                        guard !selected else { return }
                        Haptics.tabChanged()
                        withAnimation(switchAnimation) { selection = option }
                    } label: {
                        Text(title(option))
                            .font(.footnote.weight(selected ? .semibold : .regular))
                            .foregroundStyle(selected ? Tokens.Palette.paper : Color.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(width: segmentWidth, height: height)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : [])
                }
            }
        }
        .frame(width: totalWidth, height: height)
        .accessibilityElement(children: .contain)
    }
}
'''

s = s + block
if crlf:
    s = s.replace('\n', '\r\n')
io.open(p, 'wb').write(s.encode('utf-8'))
print('SlidingSegmentedControl appended')
