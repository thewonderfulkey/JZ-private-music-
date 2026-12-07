import io

p = 'ios/JZMusicHelper/Views/Components.swift'
raw = io.open(p, 'rb').read()
crlf = b'\r\n' in raw
s = raw.decode('utf-8').replace('\r\n', '\n')

marker = '// MARK: - 滑动分段开关（2026-12-07 第六十六轮）'
i = s.index(marker)

block = '''// MARK: - 文字标签切换（2026-12-07 第六十七轮）

/// 两个（或几个）互斥的**视图模式**之间的文字标签切换：`酷我 │ 网易`。
///
/// 参考老板给的小红书顶部「关注 / 推荐」：只有文字，没有胶囊底；选中 = 提亮 + 加粗 + 一截短下划线，
/// 中间用一根细竖线分隔（老板："需要在中间加个 | ，UI 样式美化一下，切换动画不变"）。
/// 和下面的「热门 / 最新」筛选胶囊形成两种不同的形状：这是"换一家内容"，那是"排序"。
///
/// 动效沿用第六十六轮那条软弹簧（`spring(response: 0.36, dampingFraction: 0.87)`）：
/// 文字明暗、下划线、竖直分隔线都跟着它走；减弱动效时退化成 `easeOut(0.15)`。
struct TextSegmentedTabs<Option: Hashable>: View {

    let options: [Option]
    let title: (Option) -> String
    @Binding var selection: Option

    @Environment(\\.accessibilityReduceMotion) private var reduceMotion

    private var switchAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.15)
                     : .spring(response: 0.36, dampingFraction: 0.87)
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \\.offset) { index, option in
                if index > 0 {
                    // 中间的细竖线：只占 13pt 高，16% 白，两边各留 14pt
                    Rectangle()
                        .fill(Color.primary.opacity(0.16))
                        .frame(width: 0.5, height: 13)
                        .padding(.horizontal, 14)
                        .accessibilityHidden(true)
                }
                tab(option)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityElement(children: .contain)
    }

    private func tab(_ option: Option) -> some View {
        let selected = option == selection
        return Button {
            guard !selected else { return }
            Haptics.tabChanged()
            withAnimation(switchAnimation) { selection = option }
        } label: {
            VStack(spacing: 5) {
                Text(title(option))
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.primary : Color.secondary.opacity(0.72))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                // 选中那截短下划线：出现/消失都走同一条弹簧，不做位移动画（两个标签本来就分居左右）
                Capsule(style: .continuous)
                    .fill(selected ? Tokens.Palette.vermilion : Color.clear)
                    .frame(width: 18, height: 2)
            }
            .padding(.vertical, 3)
            // 触控区仍要够 44pt 高（HIG），视觉高度不受影响
            .frame(minHeight: Tokens.Spacing.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : [])
    }
}
'''

s = s[:i] + block
if crlf:
    s = s.replace('\n', '\r\n')
io.open(p, 'wb').write(s.encode('utf-8'))
print('TextSegmentedTabs in place of SlidingSegmentedControl')
