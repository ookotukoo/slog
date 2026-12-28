import SwiftUI

struct TrainingHomeView: View {
    @Environment(\.apiClient) private var apiClient
    // @State на корне таба: TabView держит вкладку живой, поэтому сессия переживает переключение табов.
    @State private var vm: TrainingHomeVM
    /// Черновик, который пользователь решил продолжить (алерт при запуске — в MainTabView).
    @Binding var restoreRequest: TrainingDraft?

    /// - Parameter userId: владелец черновика; `nil` — черновик не ведётся.
    init(userId: Int? = nil, restoreRequest: Binding<TrainingDraft?> = .constant(nil)) {
        _vm = State(initialValue: TrainingHomeVM(userId: userId))
        _restoreRequest = restoreRequest
    }

    var body: some View {
        TrainingHomeContentView(vm: vm, apiClient: apiClient)
            .onAppear { vm.becomeCurrent() }
            // initial: таб мог ещё ни разу не показываться — тогда запрос уже лежит к появлению.
            .onChange(of: restoreRequest, initial: true) { _, draft in
                guard let draft, let apiClient else { return }
                vm.restore(from: draft, service: LiveTrainingService(client: apiClient))
                restoreRequest = nil
            }
    }
}

private struct TrainingHomeContentView: View {
    @Bindable var vm: TrainingHomeVM
    let apiClient: APIClient?

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Spacing.l) {
                switch vm.screen {
                case .start:
                    header
                    startActions
                case .activeSession:
                    resumeButton
                case .saved(let training):
                    SavedTrainingCard(training: training)
                    startActions
                }
            }
            .padding(Theme.Spacing.m)
        }
        .navigationTitle("training.home.title")
        .sheet(isPresented: $vm.isTemplatePickerPresented, onDismiss: vm.templatePickerDidDismiss) {
            TemplatePickerView(apiClient: apiClient) { template, exerciseName in
                guard let apiClient else { return }
                vm.startTemplateTraining(
                    template,
                    exerciseName: exerciseName,
                    service: LiveTrainingService(client: apiClient)
                )
            }
        }
        .navigationDestination(isPresented: $vm.isSessionPresented) {
            if let session = vm.activeSession {
                ActiveTrainingView(
                    vm: session,
                    onSaved: { vm.finishSession(saved: $0) },
                    onDiscard: { vm.discardSession() }
                )
            }
        }
    }

    private var header: some View {
        VStack(spacing: Theme.Spacing.s) {
            Image(systemName: "figure.strengthtraining.traditional")
                .font(.system(size: Theme.Size.emptyStateIcon))
                .foregroundStyle(Theme.Palette.secondary)
                .accessibilityHidden(true)
            Text("training.home.header")
                .font(Theme.Font.title)
                .multilineTextAlignment(.center)
        }
        .padding(.top, Theme.Spacing.l)
    }

    private var startActions: some View {
        VStack(spacing: Theme.Spacing.s) {
            Button {
                guard let apiClient else { return }
                vm.startFreeTraining(service: LiveTrainingService(client: apiClient))
            } label: {
                Text("training.home.free_button")
                    .font(Theme.Font.headline)
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
            }
            .buttonStyle(.borderedProminent)
            .disabled(apiClient == nil)

            Button {
                vm.showTemplatePicker()
            } label: {
                Text("training.home.template_button")
                    .font(Theme.Font.headline)
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
            }
            .buttonStyle(.bordered)
            .disabled(apiClient == nil)
        }
    }

    @ViewBuilder
    private var resumeButton: some View {
        if let session = vm.activeSession {
            Button {
                vm.resumeSession()
            } label: {
                HStack(spacing: Theme.Spacing.s) {
                    Image(systemName: "play.circle.fill")
                        .font(.title)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                        Text("training.home.resume_button")
                            .font(Theme.Font.headline)
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            Text(resumeSubtitle(session, at: context.date))
                                .font(Theme.Font.caption)
                                .monospacedDigit()
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Color.white)
                .padding(Theme.Spacing.m)
                .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.l).fill(Theme.Palette.accent))
            }
            .buttonStyle(.plain)
            .accessibilityHint("training.home.resume_hint")
        }
    }

    private func resumeSubtitle(_ session: ActiveTrainingVM, at date: Date) -> String {
        var parts = [String(localized: "training.home.sets_count", defaultValue: "\(session.setsCount)")]
        if let elapsed = session.elapsedSeconds(at: date) {
            parts.append(TrainingSessionFormat.clock(seconds: elapsed))
        }
        return parts.joined(separator: " · ")
    }
}

/// Итог последней сохранённой тренировки — значения из ответа сервера, не локальные.
private struct SavedTrainingCard: View {
    let training: Training

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Label("training.home.saved_title", systemImage: "checkmark.seal.fill")
                .font(Theme.Font.headline)
                .foregroundStyle(Theme.Palette.positive)
            Text(summary)
                .font(Theme.Font.body)
                .foregroundStyle(Theme.Palette.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.m)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.l).fill(Color(.secondarySystemBackground)))
        .accessibilityElement(children: .combine)
    }

    private var summary: String {
        [
            String(localized: "training.home.saved_tonnage", defaultValue: "\(TrainingSessionFormat.weight(training.totalWeight))"),
            String(localized: "training.home.sets_count", defaultValue: "\(training.setsCount)"),
            String(localized: "training.home.saved_time", defaultValue: "\(TrainingSessionFormat.clock(seconds: training.time))"),
            String(localized: "training.home.saved_load", defaultValue: "\(training.sessionLoad)")
        ].joined(separator: "\n")
    }
}

#Preview {
    NavigationStack { TrainingHomeView() }
}
