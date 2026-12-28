import SwiftUI

/// Точка входа таба: достаёт общий `APIClient` из окружения и создаёт VM.
struct CalendarView: View {
    @Environment(\.apiClient) private var apiClient
    @State private var vm: CalendarVM?

    var body: some View {
        Group {
            if let vm {
                CalendarContentView(vm: vm)
            } else if apiClient == nil {
                EmptyStateView(
                    systemImage: "exclamationmark.triangle",
                    title: String(localized: "calendar.load_failed.title"),
                    subtitle: String(localized: "calendar.load_failed.subtitle")
                )
            } else {
                LoadingView()
            }
        }
        .navigationTitle("calendar.title")
        .navigationBarTitleDisplayMode(.inline)
        // .task срабатывает при каждом появлении экрана, в т.ч. при возврате из DayDetail по Back.
        .task {
            if let vm {
                await vm.refreshCurrentMonth()
                return
            }
            guard let apiClient else { return }
            let model = CalendarVM(service: LiveCalendarService(client: apiClient))
            vm = model
            await model.load()
        }
    }
}

/// Без сетевого слоя создавать тренировку нечем — «+» в этом случае заблокирован.
private struct CreateChoiceIfAvailable: ViewModifier {
    let flow: TrainingCreateFlow
    let apiClient: APIClient?
    let onSaved: () -> Void

    func body(content: Content) -> some View {
        if let apiClient {
            content.trainingCreateChoice(flow, apiClient: apiClient) { _ in onSaved() }
        } else {
            content
        }
    }
}

private struct CalendarContentView: View {
    @Bindable var vm: CalendarVM
    @Environment(\.apiClient) private var apiClient
    @State private var createFlow = TrainingCreateFlow()

    private static let swipeThreshold: CGFloat = 50

    var body: some View {
        VStack(spacing: 0) {
            monthHeader
            weekdayRow
            Divider()
            content
        }
        .refreshable { await vm.refresh() }
        .navigationDestination(item: $vm.selectedDate) { date in
            DayDetailView(date: date)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: createTraining) {
                    Image(systemName: "plus")
                        .frame(minWidth: Theme.Size.minTapTarget, minHeight: Theme.Size.minTapTarget)
                }
                .accessibilityLabel("calendar.new_training.accessibility")
                .disabled(apiClient == nil)
            }
        }
        .modifier(CreateChoiceIfAvailable(flow: createFlow, apiClient: apiClient) {
            Task { await vm.refreshCurrentMonth() }
        })
        .errorAlert($vm.refreshError, onRetry: { Task { await vm.refresh() } })
    }

    private func createTraining() {
        // На экране календаря выбранной даты обычно нет: selectedDate сразу открывает DayDetail.
        createFlow.begin(date: vm.selectedDate ?? Date())
    }

    @ViewBuilder
    private var content: some View {
        switch vm.state {
        case .error(let error):
            ErrorView(error: error) { Task { await vm.retry() } }
        case .idle, .loading, .loaded, .empty:
            ScrollView {
                VStack(spacing: Theme.Spacing.l) {
                    monthGrid
                    footer
                }
                .padding(.vertical, Theme.Spacing.s)
            }
        }
    }

    @ViewBuilder
    private var footer: some View {
        switch vm.state {
        case .idle, .loading:
            ProgressView()
                .controlSize(.large)
                .accessibilityLabel("calendar.loading.accessibility")
        case .empty:
            VStack(spacing: Theme.Spacing.s) {
                Text("calendar.empty.title")
                    .font(Theme.Font.headline)
                    .foregroundStyle(Theme.Palette.primary)
                Text("calendar.empty.subtitle")
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Palette.secondary)
                Button(action: createTraining) {
                    Text("calendar.empty.create_button")
                        .font(Theme.Font.headline)
                        .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
                }
                .buttonStyle(.borderedProminent)
                .disabled(apiClient == nil)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, Theme.Spacing.l)
        case .loaded, .error:
            EmptyView()
        }
    }

    private var monthHeader: some View {
        HStack {
            Button {
                Task { await vm.loadPreviousMonth() }
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: Theme.Size.minTapTarget, height: Theme.Size.minTapTarget)
            }
            .accessibilityLabel("calendar.month.previous.accessibility")

            Spacer()
            Text(vm.monthTitle)
                .font(Theme.Font.headline)
                .accessibilityAddTraits(.isHeader)
            Spacer()

            Button {
                Task { await vm.loadNextMonth() }
            } label: {
                Image(systemName: "chevron.right")
                    .frame(width: Theme.Size.minTapTarget, height: Theme.Size.minTapTarget)
            }
            .accessibilityLabel("calendar.month.next.accessibility")
        }
        .font(Theme.Font.headline)
        .padding(.horizontal, Theme.Spacing.xs)
    }

    private var weekdayRow: some View {
        HStack(spacing: 0) {
            ForEach(Array(vm.grid.weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol.uppercased(with: vm.calendar.locale))
                    .font(.caption2)
                    .foregroundStyle(Theme.Palette.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, Theme.Spacing.xs)
        .padding(.bottom, Theme.Spacing.xs)
        .accessibilityHidden(true)
    }

    private var monthGrid: some View {
        let grid = vm.grid
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: MonthGrid.columnCount)
        return LazyVGrid(columns: columns, spacing: Theme.Spacing.xxs) {
            ForEach(grid.days) { day in
                CalendarDayCell(
                    day: day,
                    isToday: vm.isToday(day.date),
                    trainingCount: vm.trainingCount(for: day.date),
                    calendar: vm.calendar
                ) {
                    vm.select(day.date)
                }
            }
        }
        .padding(.horizontal, Theme.Spacing.xs)
        .simultaneousGesture(
            DragGesture(minimumDistance: 20).onEnded { value in
                let dx = value.translation.width
                // Только явно горизонтальный жест, чтобы не конфликтовать с pull-to-refresh.
                guard abs(dx) > Self.swipeThreshold, abs(dx) > abs(value.translation.height) else { return }
                Task { dx < 0 ? await vm.loadNextMonth() : await vm.loadPreviousMonth() }
            }
        )
    }
}

#Preview {
    NavigationStack { CalendarView() }
}
