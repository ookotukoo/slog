import SwiftUI
import os

struct MainTabView: View {
    enum Tab: Hashable, CaseIterable {
        case calendar, training, templates, analytics, settings
    }

    let session: AuthSession
    var draftStorage: any DraftStoring = DraftStorage.shared
    @State private var selection: Tab = .calendar
    /// Черновик, найденный при запуске; пока не `nil` — показан алерт.
    @State private var foundDraft: TrainingDraft?
    /// Черновик, который пользователь решил продолжить; забирает таб «Тренировка».
    @State private var draftToRestore: TrainingDraft?
    @State private var didCheckDraft = false

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { CalendarView() }
                .tabItem { Label("shell.tab.calendar", systemImage: "calendar") }
                .tag(Tab.calendar)

            NavigationStack { TrainingHomeView(userId: session.currentUser?.id, restoreRequest: $draftToRestore) }
                .tabItem { Label("shell.tab.training", systemImage: "figure.strengthtraining.traditional") }
                .tag(Tab.training)

            NavigationStack { TemplatesView() }
                .tabItem { Label("shell.tab.templates", systemImage: "list.bullet.rectangle") }
                .tag(Tab.templates)

            NavigationStack { AnalyticsHomeView() }
                .tabItem { Label("shell.tab.analytics", systemImage: "chart.xyaxis.line") }
                .tag(Tab.analytics)

            NavigationStack { SettingsView(session: session) }
                .tabItem { Label("shell.tab.settings", systemImage: "gearshape") }
                .tag(Tab.settings)
        }
        .environment(\.draftOwnerId, session.currentUser?.id)
        .onChange(of: selection) { oldTab, _ in
            if oldTab == .training {
                TrainingHomeVM.trainingTabDidResign()
            }
        }
        .task { await checkDraft() }
        .alert("shell.draft.alert.title", isPresented: isDraftAlertPresented, presenting: foundDraft) { draft in
            // Роль .cancel — чтобы iOS не добавила третью кнопку «Отмена»: она появляется сама,
            // если есть destructive-действие и нет cancel.
            Button("shell.draft.alert.resume", role: .cancel) {
                draftToRestore = draft
                selection = .training
            }
            Button("shell.draft.alert.delete", role: .destructive) {
                HapticEngine.warning()
                Task { await deleteDraft() }
            }
        } message: { draft in
            Text(draftMessage(draft))
        }
    }

    private var isDraftAlertPresented: Binding<Bool> {
        Binding(
            get: { foundDraft != nil },
            set: { if !$0 { foundDraft = nil } }
        )
    }

    /// Один раз за вход: MainTabView живёт, пока пользователь авторизован.
    private func checkDraft() async {
        guard !didCheckDraft, let userId = session.currentUser?.id else { return }
        didCheckDraft = true
        foundDraft = await draftStorage.takeRestorableDraft(userId: userId)
    }

    private func deleteDraft() async {
        do {
            try await draftStorage.delete()
        } catch {
            Logger.storage.error("Draft delete failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func draftMessage(_ draft: TrainingDraft) -> String {
        let sets = draft.exercises.reduce(0) { $0 + $1.sets.count }
        let start = draft.startTime.formatted(
            .dateTime.day().month(.wide).hour().minute().locale(AppLocale.current)
        )
        return String(
            localized: "shell.draft.alert.message",
            defaultValue: "\(start) \(draft.exercises.count) \(sets)"
        )
    }
}
