import SwiftUI

/// Строка подхода: вес, повторения и отдых — «галочка → таймер → поле ММ:СС», без таймера сразу поле.
struct SetRowView: View {
    let vm: ActiveTrainingVM
    let exerciseId: Int
    let set: SessionSet
    let number: Int
    var focus: FocusState<SetFieldID?>.Binding

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            Text("\(number)")
                .font(Theme.Font.headline.monospacedDigit())
                .foregroundStyle(Theme.Palette.secondary)
                .frame(minWidth: 20)
                .accessibilityLabel(String(localized: "training.set.number", defaultValue: "\(number)"))

            VStack(spacing: Theme.Spacing.xs) {
                NumericStepperField(
                    value: set.weight,
                    unit: String(localized: "training.set.unit_kg"),
                    keyboard: .decimalPad,
                    accessibilityName: String(localized: "training.set.weight_accessibility", defaultValue: "\(number)"),
                    format: { TrainingSessionFormat.weightText($0) },
                    parse: { TrainingSessionFormat.parseWeight($0) },
                    onChange: { vm.updateSet(exerciseId: exerciseId, setId: set.id, weight: $0) },
                    onDecrement: { vm.stepWeight(exerciseId: exerciseId, setId: set.id, by: -ActiveTrainingVM.weightStep) },
                    onIncrement: { vm.stepWeight(exerciseId: exerciseId, setId: set.id, by: ActiveTrainingVM.weightStep) },
                    canDecrement: set.weight > 0,
                    fieldID: SetFieldID(setId: set.id, kind: .weight),
                    focus: focus
                )
                NumericStepperField(
                    value: set.reps,
                    unit: String(localized: "training.set.unit_reps"),
                    keyboard: .numberPad,
                    accessibilityName: String(localized: "training.set.reps_accessibility", defaultValue: "\(number)"),
                    format: { "\($0)" },
                    parse: { TrainingSessionFormat.parseReps($0) },
                    onChange: { vm.updateSet(exerciseId: exerciseId, setId: set.id, reps: $0) },
                    onDecrement: { vm.stepReps(exerciseId: exerciseId, setId: set.id, by: -ActiveTrainingVM.repsStep) },
                    onIncrement: { vm.stepReps(exerciseId: exerciseId, setId: set.id, by: ActiveTrainingVM.repsStep) },
                    canDecrement: set.reps > 0,
                    fieldID: SetFieldID(setId: set.id, kind: .reps),
                    focus: focus
                )
            }

            completionControl
                .frame(width: 72)
        }
        .padding(.vertical, Theme.Spacing.xxs)
    }

    @ViewBuilder
    private var completionControl: some View {
        switch vm.restControl(for: set) {
        case .start:
            Button {
                vm.startRestTimer(exerciseId: exerciseId, setId: set.id)
            } label: {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 32))
                    .foregroundStyle(set.isCounted ? Theme.Palette.primary : Theme.Palette.secondary)
                    .frame(width: Theme.Size.stepperTapTarget, height: Theme.Size.stepperTapTarget)
            }
            .buttonStyle(.plain)
            .disabled(!set.isCounted)
            .accessibilityLabel("training.set.done_label")
            .accessibilityHint(set.isCounted
                ? LocalizedStringKey("training.set.done_hint")
                : LocalizedStringKey("training.set.reps_required_hint"))
        case .running:
            Button {
                vm.stopRestTimer(exerciseId: exerciseId, setId: set.id)
            } label: {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    restLabel(seconds: vm.restElapsedSeconds(set, at: context.date))
                }
                .modifier(RestPulse())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("training.rest.running_label")
            .accessibilityHint("training.rest.running_hint")
        case .field:
            RestField(seconds: set.rest, number: number) {
                vm.updateRest(exerciseId: exerciseId, setId: set.id, seconds: $0)
            }
        }
    }

    private func restLabel(seconds: Int) -> some View {
        VStack(spacing: Theme.Spacing.xxs) {
            Text(TrainingSessionFormat.clock(seconds: seconds))
                .font(.system(.headline, design: .monospaced))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text("training.rest.label")
                .font(.caption2)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
        .foregroundStyle(Theme.Palette.accent)
        .frame(minWidth: Theme.Size.stepperTapTarget, minHeight: Theme.Size.stepperTapTarget)
        .contentShape(Rectangle())
    }
}

/// Мягкая пульсация бегущего таймера: заметна боковым зрением, но не тревожит, как мигание.
private struct RestPulse: ViewModifier {
    @State private var isDimmed = false

    func body(content: Content) -> some View {
        content
            .opacity(isDimmed ? 0.6 : 1.0)
            .onAppear {
                withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                    isDimmed = true
                }
            }
    }
}
