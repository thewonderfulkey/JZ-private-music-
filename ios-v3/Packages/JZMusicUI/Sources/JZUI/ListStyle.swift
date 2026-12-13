import SwiftUI

public extension View {
    /// 列表统一底色（M5 真机走查发现：系统深色模式下 `List` 自带黑底，
    /// 会把浅色主题的 `Palette.primaryText` 吞掉；列表底色只在这里定义一次）。
    func jzListBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Palette.background)
    }
}
