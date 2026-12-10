import SwiftUI

struct MainTabView: View {
    enum Tab: Hashable, CaseIterable {
        case calendar, training, templates, analytics, settings
    }

    let session: AuthSession
    @State private var selection: Tab = .calendar

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { CalendarView() }
                .tabItem { Label("Календарь", systemImage: "calendar") }
                .tag(Tab.calendar)

            NavigationStack { TrainingHomeView() }
                .tabItem { Label("Тренировка", systemImage: "figure.strengthtraining.traditional") }
                .tag(Tab.training)

            NavigationStack { TemplatesView() }
                .tabItem { Label("Шаблоны", systemImage: "list.bullet.rectangle") }
                .tag(Tab.templates)

            NavigationStack { AnalyticsHomeView() }
                .tabItem { Label("Аналитика", systemImage: "chart.xyaxis.line") }
                .tag(Tab.analytics)

            NavigationStack { SettingsView(session: session) }
                .tabItem { Label("Настройки", systemImage: "gearshape") }
                .tag(Tab.settings)
        }
        .onChange(of: selection) { oldTab, _ in
            if oldTab == .training {
                TrainingHomeVM.trainingTabDidResign()
            }
        }
    }
}
