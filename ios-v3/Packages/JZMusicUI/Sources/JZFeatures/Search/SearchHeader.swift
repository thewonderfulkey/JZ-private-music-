import SwiftUI
import JZCore
import JZDomain
import JZUI

public struct SearchHeader: View {
    @Bindable private var model: SearchModel
    private var focused: FocusState<Bool>.Binding

    public init(model: SearchModel, focused: FocusState<Bool>.Binding) {
        self.model = model
        self.focused = focused
    }

    public var body: some View {
        VStack(spacing: Spacing.s) {
            HStack(spacing: Spacing.s) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Palette.secondaryText)
                TextField("搜歌名、歌手、专辑", text: $model.input)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused(focused)
                    .onSubmit { submit() }
                    .accessibilityIdentifier("search.field")
                Button {
                    model.clearInput()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Palette.secondaryText)
                }
                .buttonStyle(.plain)
                .opacity(model.input.isEmpty ? 0 : 1)
                .disabled(model.input.isEmpty)
                .accessibilityIdentifier("search.clear")
                Button {
                    submit()
                } label: {
                    Text("搜索")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.accent)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("search.submit")
            }
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.row))

            Picker("范围", selection: $model.scope) {
                ForEach(SearchScope.allCases, id: \.self) { scope in
                    Text(scope.label).tag(scope)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("search.scope")
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .background(Palette.background)
    }

    private func submit() {
        focused.wrappedValue = true
        Task { await model.submit() }
    }
}
