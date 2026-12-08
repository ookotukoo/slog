import SwiftUI

/// Подробности тренировки. Данные берёт из `DayDetailVM`, чтобы удаление сразу обновило список дня.
struct TrainingDetailView: View {
    @Bindable var vm: DayDetailVM
    let trainingID: Int

    @State private var isDeleteConfirmationPresented = false

    var body: some View {
        Group {
            if let training = vm.training(id: trainingID) {
                content(training)
            } else {
                // Тренировка исчезла после refresh (удалена с другого устройства).
                EmptyStateView(
                    systemImage: "questionmark.circle",
                    title: "Тренировка не найдена"
                )
            }
        }
        .navigationTitle("Тренировка")
        .navigationBarTitleDisplayMode(.inline)
        .errorAlert($vm.deleteError)
    }

    private func content(_ training: Training) -> some View {
        List {
            Section {
                LabeledContent("Длительность", value: TrainingFormat.duration(seconds: training.time))
                TrainingMetricsView(training: training)
                    .padding(.vertical, Theme.Spacing.xxs)
                LabeledContent("Макс. вес", value: TrainingFormat.weight(training.maxWeight))
                LabeledContent("Нагрузка сессии", value: "\(training.sessionLoad)")
            } header: {
                Text(vm.title)
            }

            ForEach(Array(training.trainingDetails.enumerated()), id: \.offset) { _, exercise in
                exerciseSection(exercise)
            }

            if !training.comment.isEmpty {
                Section("Комментарий") {
                    Text(training.comment)
                }
            }

            Section {
                NavigationLink {
                    // Редактирование появится в Task 10.
                    Text("Редактирование в разработке")
                        .font(Theme.Font.body)
                        .foregroundStyle(Theme.Palette.secondary)
                        .navigationTitle("Редактирование")
                        .navigationBarTitleDisplayMode(.inline)
                } label: {
                    Label("Редактировать", systemImage: "pencil")
                        .frame(minHeight: Theme.Size.minTapTarget)
                }

                Button(role: .destructive) {
                    isDeleteConfirmationPresented = true
                } label: {
                    HStack {
                        Label("Удалить", systemImage: "trash")
                        Spacer()
                        if vm.isDeleting {
                            ProgressView()
                        }
                    }
                    .foregroundStyle(Theme.Palette.destructive)
                    .frame(minHeight: Theme.Size.minTapTarget)
                }
                .disabled(vm.isDeleting)
            }
        }
        .listStyle(.insetGrouped)
        .alert("Удалить тренировку?", isPresented: $isDeleteConfirmationPresented) {
            Button("Удалить", role: .destructive) {
                Task {
                    // Успех закрывает экран: VM сбрасывает selectedTrainingID.
                    if await vm.delete(training: training) {
                        HapticEngine.warning()
                    }
                }
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Тренировка будет удалена без возможности восстановления.")
        }
    }

    private func exerciseSection(_ exercise: TrainingExercise) -> some View {
        Section {
            ForEach(Array(exercise.sets.sorted { $0.approachNumber < $1.approachNumber }.enumerated()), id: \.offset) { _, set in
                HStack {
                    Text("Подход \(set.approachNumber)")
                        .foregroundStyle(Theme.Palette.secondary)
                    Spacer()
                    Text("\(TrainingFormat.weight(set.weight)) × \(set.repetitions)")
                        .font(Theme.Font.body.monospacedDigit())
                        .foregroundStyle(Theme.Palette.primary)
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text(vm.exerciseName(for: exercise.exerciseId))
        } footer: {
            if let total = exercise.totalWeightExercise {
                Text("Тоннаж: \(TrainingFormat.weight(total))")
            }
        }
    }
}
