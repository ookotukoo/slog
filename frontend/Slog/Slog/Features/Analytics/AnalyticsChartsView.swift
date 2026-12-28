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
                    title: String(localized: "analytics.charts.no_client.title"),
                    subtitle: String(localized: "analytics.charts.no_client.subtitle")
                )
            } else {
                LoadingView()
            }
        }
        .navigationTitle("analytics.charts.title")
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
                    .accessibilityLabel("analytics.charts.pick_exercise")
                }
            }
            .sheet(isPresented: $isPickerPresented) {
                ExercisePickerView(title: String(localized: "analytics.charts.pick_exercise"), excludedExerciseIds: []) { exercise in
                    Task { await vm.selectExercise(id: exercise.id, name: exercise.name) }
                }
            }
            .alert(
                "analytics.charts.banner.title",
                isPresented: Binding(
                    get: { vm.shouldShowBanner },
                    set: { if !$0 { vm.acknowledgeBanner() } }
                )
            ) {
                Button("analytics.charts.banner.ok") { vm.acknowledgeBanner() }
            } message: {
                Text(vm.bannerMessage ?? "")
            }
    }

    @ViewBuilder
    private var content: some View {
        if vm.selectedExerciseId == nil {
            EmptyStateView(
                systemImage: "chart.xyaxis.line",
                title: String(localized: "analytics.charts.no_exercise.title"),
                action: .init(title: String(localized: "analytics.charts.pick_exercise")) { isPickerPresented = true }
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
                    title: String(localized: "analytics.charts.empty.title"),
                    subtitle: String(localized: "analytics.charts.empty.subtitle", defaultValue: "\(AppConfig.analyticsPeriodDays)"),
                    action: .init(title: String(localized: "analytics.charts.empty.pick_other")) { isPickerPresented = true }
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

    // Имена рядов — данные для foregroundStyle(by:) и шкалы цветов: локализуем один раз, чтобы ключи совпадали.
    private static let e1rmSeries = String(localized: "analytics.chart.series.e1rm")
    private static let loadSeries = String(localized: "analytics.chart.series.load")

    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 280

    private var scale: DualAxisScale {
        DualAxisScale(e1rmValues: data.e1rmPoints.map(\.value), loadValues: data.loadPoints.map(\.value))
    }

    var body: some View {
        VStack(spacing: Theme.Spacing.xxs) {
            // Две подписи единиц через chartYAxisLabel не задать — вторая заменяет первую.
            HStack {
                Text("analytics.chart.unit.kg").foregroundStyle(Color.blue)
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
                    x: .value("analytics.chart.axis.date", point.date, unit: .day),
                    y: .value("analytics.chart.axis.value", scale.plotE1RM(point.value)),
                    series: .value("analytics.chart.axis.series", Self.e1rmSeries)
                )
                .foregroundStyle(by: .value("analytics.chart.axis.series", Self.e1rmSeries))
                PointMark(
                    x: .value("analytics.chart.axis.date", point.date, unit: .day),
                    y: .value("analytics.chart.axis.value", scale.plotE1RM(point.value))
                )
                .foregroundStyle(by: .value("analytics.chart.axis.series", Self.e1rmSeries))
                .accessibilityLabel("e1RM, \(AnalyticsFormat.axisDay(point.date))")
                .accessibilityValue(String(localized: "analytics.chart.a11y.e1rm_value", defaultValue: "\(AnalyticsFormat.e1rm(point.value))"))
            }
            ForEach(data.loadPoints) { point in
                LineMark(
                    x: .value("analytics.chart.axis.date", point.date, unit: .day),
                    y: .value("analytics.chart.axis.value", scale.plotLoad(point.value)),
                    series: .value("analytics.chart.axis.series", Self.loadSeries)
                )
                .foregroundStyle(by: .value("analytics.chart.axis.series", Self.loadSeries))
                .lineStyle(StrokeStyle(lineWidth: 2, dash: [6, 4]))
                PointMark(
                    x: .value("analytics.chart.axis.date", point.date, unit: .day),
                    y: .value("analytics.chart.axis.value", scale.plotLoad(point.value))
                )
                .foregroundStyle(by: .value("analytics.chart.axis.series", Self.loadSeries))
                .symbol(.square)
                .accessibilityLabel(String(localized: "analytics.chart.a11y.load_label", defaultValue: "\(AnalyticsFormat.axisDay(point.date))"))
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
        .chartXAxisLabel("analytics.chart.axis.date", alignment: .center)
        .frame(height: min(chartHeight, 420))
    }
}

#Preview {
    NavigationStack { AnalyticsChartsView() }
}
