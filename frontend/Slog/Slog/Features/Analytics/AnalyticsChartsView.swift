import Charts
import SwiftUI

/// Точка входа экрана: достаёт общий `APIClient` из окружения и создаёт VM.
struct AnalyticsChartsView: View {
    @Environment(\.apiClient) private var apiClient
    @State private var vm: AnalyticsVM?

    var body: some View {
        Group {
            if let vm {
                AnalyticsChartsContentView(vm: vm)
            } else if apiClient == nil {
                EmptyStateView(
                    systemImage: "exclamationmark.triangle",
                    title: "Не удалось загрузить",
                    subtitle: "Не удалось инициализировать сетевой слой"
                )
            } else {
                LoadingView()
            }
        }
        .navigationTitle("Графики прогресса")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard vm == nil, let apiClient else { return }
            vm = AnalyticsVM(service: LiveAnalyticsService(client: apiClient))
        }
    }
}

private struct AnalyticsChartsContentView: View {
    @Bindable var vm: AnalyticsVM
    @State private var isPickerPresented = false

    var body: some View {
        content
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        isPickerPresented = true
                    } label: {
                        Image(systemName: "list.bullet")
                    }
                    .accessibilityLabel("Выбрать упражнение")
                }
            }
            .sheet(isPresented: $isPickerPresented) {
                ExercisePickerView(title: "Выбрать упражнение", excludedExerciseIds: []) { exercise in
                    Task { await vm.selectExercise(id: exercise.id, name: exercise.name) }
                }
            }
            .alert(
                "Рекомендация",
                isPresented: Binding(
                    get: { vm.shouldShowBanner },
                    set: { if !$0 { vm.acknowledgeBanner() } }
                )
            ) {
                Button("ОК") { vm.acknowledgeBanner() }
            } message: {
                Text(vm.bannerMessage ?? "")
            }
    }

    @ViewBuilder
    private var content: some View {
        if vm.selectedExerciseId == nil {
            EmptyStateView(
                systemImage: "chart.xyaxis.line",
                title: "Выберите упражнение для графика",
                action: .init(title: "Выбрать упражнение") { isPickerPresented = true }
            )
        } else {
            switch vm.state {
            case .idle, .loading:
                LoadingView()
            case .error(let error):
                ErrorView(error: error) { Task { await vm.retry() } }
            case .empty:
                EmptyStateView(
                    systemImage: "chart.xyaxis.line",
                    title: "Нет данных",
                    subtitle: "За последние \(AppConfig.analyticsPeriodDays) дней нет тренировок",
                    action: .init(title: "Выбрать другое упражнение") { isPickerPresented = true }
                )
                .refreshable { await vm.refresh() }
            case .loaded(let data):
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                        if let name = vm.selectedExerciseName {
                            Text(name)
                                .font(Theme.Font.title)
                                .foregroundStyle(Theme.Palette.primary)
                        }
                        AnalyticsChart(data: data)
                        if let summary = vm.trendSummary {
                            Text(summary)
                                .font(Theme.Font.body)
                                .foregroundStyle(Theme.Palette.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(Theme.Spacing.m)
                }
                .refreshable { await vm.refresh() }
            }
        }
    }
}

/// Две линии в общей нормализованной шкале (см. `DualAxisScale`): слева e1RM, кг; справа session_load, AU.
private struct AnalyticsChart: View {
    let data: AnalyticsData

    private static let e1rmSeries = "e1RM, кг"
    private static let loadSeries = "Нагрузка, AU"

    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 280

    private var scale: DualAxisScale {
        DualAxisScale(e1rmValues: data.e1rmPoints.map(\.value), loadValues: data.loadPoints.map(\.value))
    }

    var body: some View {
        VStack(spacing: Theme.Spacing.xxs) {
            // Две подписи единиц через chartYAxisLabel не задать — вторая заменяет первую.
            HStack {
                Text("кг").foregroundStyle(Color.blue)
                Spacer()
                Text("AU").foregroundStyle(Color.orange)
            }
            .font(Theme.Font.caption)
            .accessibilityHidden(true)
            chart
        }
        // На accessibility-размерах подписи осей налезают друг на друга; текст под графиком масштабируется без ограничений.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var chart: some View {
        let scale = scale
        return Chart {
            ForEach(data.e1rmPoints) { point in
                LineMark(
                    x: .value("Дата", point.date, unit: .day),
                    y: .value("Значение", scale.plotE1RM(point.value)),
                    series: .value("Ряд", Self.e1rmSeries)
                )
                .foregroundStyle(by: .value("Ряд", Self.e1rmSeries))
                PointMark(
                    x: .value("Дата", point.date, unit: .day),
                    y: .value("Значение", scale.plotE1RM(point.value))
                )
                .foregroundStyle(by: .value("Ряд", Self.e1rmSeries))
                .accessibilityLabel("e1RM, \(AnalyticsFormat.axisDay(point.date))")
                .accessibilityValue("\(AnalyticsFormat.e1rm(point.value)) кг")
            }
            ForEach(data.loadPoints) { point in
                LineMark(
                    x: .value("Дата", point.date, unit: .day),
                    y: .value("Значение", scale.plotLoad(point.value)),
                    series: .value("Ряд", Self.loadSeries)
                )
                .foregroundStyle(by: .value("Ряд", Self.loadSeries))
                .lineStyle(StrokeStyle(lineWidth: 2, dash: [6, 4]))
                PointMark(
                    x: .value("Дата", point.date, unit: .day),
                    y: .value("Значение", scale.plotLoad(point.value))
                )
                .foregroundStyle(by: .value("Ряд", Self.loadSeries))
                .symbol(.square)
                .accessibilityLabel("Нагрузка, \(AnalyticsFormat.axisDay(point.date))")
                .accessibilityValue("\(AnalyticsFormat.load(point.value)) AU")
            }
        }
        .chartForegroundStyleScale([Self.e1rmSeries: Color.blue, Self.loadSeries: Color.orange])
        .chartLegend(position: .top, alignment: .leading)
        .chartXScale(domain: data.periodStart...data.periodEnd)
        .chartYScale(domain: 0...1)
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: 7)) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(AnalyticsFormat.axisDay(date))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: DualAxisScale.tickPositions) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let position = value.as(Double.self) {
                        Text(AnalyticsFormat.e1rm(scale.e1rmValue(atPlot: position)))
                            .foregroundStyle(Color.blue)
                    }
                }
            }
            AxisMarks(position: .trailing, values: DualAxisScale.tickPositions) { value in
                AxisValueLabel {
                    if let position = value.as(Double.self) {
                        Text(AnalyticsFormat.load(scale.loadValue(atPlot: position)))
                            .foregroundStyle(Color.orange)
                    }
                }
            }
        }
        .chartXAxisLabel("Дата", alignment: .center)
        .frame(height: min(chartHeight, 420))
    }
}

#Preview {
    NavigationStack { AnalyticsChartsView() }
}
