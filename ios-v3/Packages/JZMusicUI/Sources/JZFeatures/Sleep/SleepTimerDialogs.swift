import Foundation
import SwiftUI
import JZCore
import JZUI

/// 定时工具按钮：`sleep.timer.button`，label 随快照变化（无定时→「定时」；定时中→`m:ss`；淡出中→「淡出中」）。
///
/// 剩余秒数每秒由 `TimelineView` 触发重算，规则只来自 `SleepTimerRules.remainingSeconds(endsAt:now:)`；
/// 视图里不写计时器、不存第二份剩余秒数（G02/G26）。
@MainActor
struct SleepTimerButton: View {
    let model: SleepModel
    let onTap: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: SleepMetrics.timerRefresh)) { context in
            let label = model.timerButtonLabel(at: context.date)
            Button(action: onTap) {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "moon.zzz")
                        .font(Typography.subtitle)
                        .accessibilityHidden(true)
                    Text(label)
                        .font(Typography.subtitle)
                        .monospacedDigit()
                        .lineLimit(1)
                }
                .foregroundStyle(model.timerIsActive ? Palette.accent : Palette.primaryText)
                .frame(minHeight: SleepMetrics.hitSide)
                .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityLabel(Text(label))
            .accessibilityIdentifier("sleep.timer.button")
        }
    }
}

/// 自定义定时弹窗（`sleep.timer.custom.*`）：输入分钟数；非法（空/0/721/非数字）时「开始」置灰 + 明确提示，不静默。
@MainActor
struct SleepCustomTimerDialog: View {
    let model: SleepModel
    let onDismiss: () -> Void

    @State private var input = ""

    private var minutes: Int? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return Int(trimmed)
    }

    private var isValid: Bool {
        guard let minutes else { return false }
        return SleepPolicies.customTimerRange.contains(minutes)
    }

    var body: some View {
        // 顶部对齐：键盘弹出时输入框与「开始/取消」始终在键盘之上，不被遮挡（各机型高度不同）。
        ZStack(alignment: .top) {
            Color.black.opacity(SleepMetrics.scrimOpacity)
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)
                .accessibilityHidden(true)
            card
                .padding(.top, Spacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text(SleepCopy.timerCustomTitle)
                .font(Typography.sectionTitle)
                .foregroundStyle(Palette.primaryText)
                .accessibilityAddTraits(.isHeader)
            TextField(SleepCopy.timerCustomPlaceholder, text: $input)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .keyboardType(.numberPad)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(Spacing.m)
                .background(Palette.background)
                .clipShape(RoundedRectangle(cornerRadius: Radius.row))
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.row)
                        .stroke(Palette.secondaryText.opacity(SleepMetrics.selectedStrokeOpacity),
                                lineWidth: 1)
                )
                .accessibilityIdentifier("sleep.timer.custom.field")
            Text(isValid ? SleepCopy.timerCustomMessage : SleepCopy.timerCustomInvalid)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("sleep.timer.custom.hint")
            HStack(spacing: Spacing.m) {
                Spacer(minLength: 0)
                Button(action: onDismiss) {
                    Text(SleepCopy.cancel)
                        .font(Typography.body)
                        .foregroundStyle(Palette.primaryText)
                        .padding(.horizontal, Spacing.l)
                        .frame(minHeight: SleepMetrics.hitSide)
                        .background(Palette.background)
                        .clipShape(Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.jzPress)
                .accessibilityIdentifier("sleep.timer.custom.cancel")
                Button(action: confirm) {
                    Text(SleepCopy.timerCustomConfirm)
                        .font(Typography.body.weight(.semibold))
                        .foregroundStyle(Palette.onAccent)
                        .padding(.horizontal, Spacing.l)
                        .frame(minHeight: SleepMetrics.hitSide)
                        .background(Palette.accentFill)
                        .clipShape(Capsule())
                        .contentShape(Capsule())
                        .opacity(isValid ? 1 : SleepMetrics.disabledOpacity)
                }
                .buttonStyle(.jzPress)
                .disabled(!isValid)
                .accessibilityIdentifier("sleep.timer.custom.confirm")
            }
        }
        .padding(Spacing.l)
        .frame(maxWidth: SleepMetrics.dialogWidth)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card))
        .padding(.horizontal, Spacing.l)
    }

    private func confirm() {
        guard let minutes, isValid else { return }
        onDismiss()
        Haptics.success()
        Task { await model.setTimer(minutes: minutes) }
    }
}
