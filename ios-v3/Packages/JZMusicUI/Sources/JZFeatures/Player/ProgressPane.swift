import Foundation
import SwiftUI
import JZCore
import JZUI

@MainActor
struct ProgressPane: View {
    private let model: PlayerModel
    @State private var dragProgress: Double?

    init(model: PlayerModel) {
        self.model = model
    }

    var body: some View {
        VStack(spacing: Spacing.xs) {
            Slider(value: sliderValue, in: 0...1) { editing in
                if !editing {
                    commit()
                }
            }
            .tint(Palette.accent)
            .accessibilityIdentifier("player.progress")

            HStack(spacing: Spacing.s) {
                Text(positionText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("player.position")
                Spacer(minLength: 0)
                Text(model.durationText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("player.duration")
            }

            if case .failed(let failure) = model.state.phase {
                failedView(failure)
            }
        }
    }

    private func failedView(_ failure: AppFailure) -> some View {
        VStack(spacing: Spacing.s) {
            Text(FailureCopy.message(for: failure))
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("player.failure")
            Button {
                Task { await model.toggle() }
            } label: {
                Text(FailureCopy.retry)
                    .font(Typography.caption)
            }
            .buttonStyle(.bordered)
            .tint(Palette.accent)
            .accessibilityIdentifier("player.retry")
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.xs)
    }

    private var sliderValue: Binding<Double> {
        Binding(get: { dragProgress ?? model.progress },
                set: { dragProgress = $0 })
    }

    private var positionText: String {
        guard let dragProgress else { return model.positionText }
        return timeText(dragProgress * model.state.duration)
    }

    private func timeText(_ value: TimeInterval) -> String {
        guard value.isFinite, value > 0 else { return "00:00" }
        let total = Int(value.rounded())
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    private func commit() {
        guard let value = dragProgress else { return }
        dragProgress = nil
        Task { await model.seek(to: value * model.state.duration) }
    }
}
