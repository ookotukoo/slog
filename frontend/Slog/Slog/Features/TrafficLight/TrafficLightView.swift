import SwiftUI

/// Точка входа экрана: достаёт общий `APIClient` из окружения и создаёт VM.
struct TrafficLightView: View {
    @Environment(\.apiClient) private var apiClient
    @State private var vm: TrafficLightVM?

    var body: some View {
        Group {
            if let vm {
                TrafficLightContentView(vm: vm)
            } else if apiClient == nil {
                EmptyStateView(
                    systemImage: "exclamationmark.triangle",
                    title: "Не удалось загрузить",
                    subtitle: "Не удалось инициализировать сетевой слой"
                )
            } else {
                SkeletonListView()
            }
        }
        .navigationTitle("Светофор нагрузки")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard vm == nil, let apiClient else { return }
            let newVM = TrafficLightVM(service: LiveTrafficLightService(client: apiClient))
            vm = newVM
            await newVM.load()
        }
    }
}

private struct TrafficLightContentView: View {
    @Bindable var vm: TrafficLightVM

    var body: some View {
        switch vm.state {
        case .idle, .loading:
            SkeletonListView()
        case .error(let error):
            ErrorView(error: error) { Task { await vm.retry() } }
        case .empty:
            EmptyStateView(
                systemImage: TrafficLightLevel.noData.systemImage,
                title: "Недостаточно данных",
                subtitle: "Для расчёта нужны тренировки за последние 4 недели. Сегодняшняя тренировка учитывается со следующего дня."
            )
            .refreshable { await vm.refresh() }
        case .loaded:
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    TrafficLightIndicator(level: vm.level, ratioText: vm.ratioText)
                    TrafficLightInfoBlock(
                        title: "Почему такой уровень",
                        text: reasonText
                    )
                    TrafficLightInfoBlock(
                        title: "Рекомендация",
                        text: vm.level.recommendation
                    )
                    TrafficLightInfoBlock(
                        title: "Что такое ACWR",
                        text: "Отношение острой нагрузки к хронической: сумма нагрузки за последние 7 дней к средней недельной за 4 недели. Сегодняшний день не учитывается. Нагрузка тренировки — sRPE × минуты."
                    )
                }
                .padding(Theme.Spacing.m)
            }
            .refreshable { await vm.refresh() }
        }
    }

    private var reasonText: String {
        guard let range = vm.level.range() else { return vm.level.explanation }
        return "ACWR \(vm.ratioText) — зона «\(vm.level.title.lowercased())» (\(range)). \(vm.level.explanation)"
    }
}

/// Крупная карточка уровня: число и слово, чтобы смысл не держался только на цвете.
private struct TrafficLightIndicator: View {
    let level: TrafficLightLevel
    let ratioText: String

    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .largeTitle) private var ratioFontSize: CGFloat = 64

    // Как в HeatmapCard: полупрозрачная заливка поверх системного фона, текст остаётся .primary
    // и читаем в обеих темах; в тёмной заливка плотнее, иначе цвет на чёрном не различим.
    private var fillOpacity: Double { colorScheme == .dark ? 0.35 : 0.22 }

    var body: some View {
        VStack(spacing: Theme.Spacing.xs) {
            Image(systemName: level.systemImage)
                .font(.system(size: Theme.Size.emptyStateIcon))
                .foregroundStyle(level.color)
                .accessibilityHidden(true)
            Text(ratioText)
                .font(.system(size: ratioFontSize, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.Palette.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(level.title)
                .font(Theme.Font.title)
                .foregroundStyle(Theme.Palette.primary)
                .multilineTextAlignment(.center)
            Text("ACWR")
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.Palette.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(Theme.Spacing.l)
        .background {
            RoundedRectangle(cornerRadius: Theme.Radius.l)
                .fill(Color(.secondarySystemBackground))
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.Radius.l)
                        .fill(level.color.opacity(fillOpacity))
                }
        }
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.l)
                .strokeBorder(level.color.opacity(0.6), lineWidth: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Уровень нагрузки: \(level.title)")
        .accessibilityValue("ACWR \(ratioText)")
    }
}

private struct TrafficLightInfoBlock: View {
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(title)
                .font(Theme.Font.headline)
                .foregroundStyle(Theme.Palette.primary)
            Text(text)
                .font(Theme.Font.body)
                .foregroundStyle(Theme.Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.m)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: Theme.Radius.m))
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack { TrafficLightView() }
}
