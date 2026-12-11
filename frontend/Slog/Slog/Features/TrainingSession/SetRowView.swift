import SwiftUI

/// Строка подхода: вес, повторения и отдых — «галочка → таймер» или поле ММ:СС без таймера.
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
                .accessibilityLabel("Подход \(number)")

            VStack(spacing: Theme.Spacing.xs) {
                NumericStepperField(
                    value: set.weight,
                    unit: "кг",
                    keyboard: .decimalPad,
                    accessibilityName: "Вес, подход \(number)",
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
                    unit: "повт.",
                    keyboard: .numberPad,
                    accessibilityName: "Повторения, подход \(number)",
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
        if vm.usesRestTimer {
            restTimerControl
        } else {
            RestField(seconds: set.rest, number: number) {
                vm.updateRest(exerciseId: exerciseId, setId: set.id, seconds: $0)
            }
        }
    }

    @ViewBuilder
    private var restTimerControl: some View {
        switch set.restTimerState {
        case .idle:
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
            .accessibilityLabel("Подход выполнен")
            .accessibilityHint(set.isCounted ? "Запустит таймер отдыха" : "Укажите повторения")
        case .running:
            Button {
                vm.stopRestTimer(exerciseId: exerciseId, setId: set.id)
            } label: {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    restLabel(seconds: vm.restElapsedSeconds(set, at: context.date), color: Theme.Palette.accent)
                }
                .modifier(RestPulse())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Отдых идёт")
            .accessibilityHint("Нажмите, чтобы остановить таймер")
        case .stopped(let seconds):
            restLabel(seconds: seconds, color: Theme.Palette.secondary)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Отдых \(TrainingSessionFormat.clock(seconds: seconds))")
        }
    }

    private func restLabel(seconds: Int, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(TrainingSessionFormat.clock(seconds: seconds))
                .font(.system(.headline, design: .monospaced))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text("Отдых")
                .font(.caption2)
        }
        .foregroundStyle(color)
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
