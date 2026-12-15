import SwiftUI

/// Компактный баннер уровня в начале тренировки. Тап — экран светофора с рекомендацией.
struct TrafficLightBanner: View {
    let level: TrafficLightLevel
    let ratioText: String
    let onTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var fillOpacity: Double { colorScheme == .dark ? 0.35 : 0.22 }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: level.systemImage)
                    .font(.title2)
                    .foregroundStyle(level.color)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(level.title)
                        .font(Theme.Font.headline)
                        .foregroundStyle(Theme.Palette.primary)
                    Text("ACWR \(ratioText)")
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.Palette.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(Theme.Font.caption.weight(.semibold))
                    .foregroundStyle(Theme.Palette.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Theme.Spacing.s)
            .padding(.vertical, Theme.Spacing.xs)
            .frame(minHeight: Theme.Size.minTapTarget)
            .background {
                RoundedRectangle(cornerRadius: Theme.Radius.m)
                    .fill(Color(.secondarySystemBackground))
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.Radius.m)
                            .fill(level.color.opacity(fillOpacity))
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.m)
                    .strokeBorder(level.color.opacity(0.6), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.m))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Светофор нагрузки: \(level.title)")
        .accessibilityValue("ACWR \(ratioText)")
        .accessibilityHint("Открыть подробности и рекомендацию")
        .accessibilityAddTraits(.isButton)
    }
}

/// Владеет `TrafficLightVM` для баннера: экран тренировки не знает про сеть светофора,
/// а только решает, куда поставить баннер. `nil` — баннер не показывать.
struct TrafficLightBannerHost<Content: View>: View {
    /// Тренировка идёт сейчас (создание на сегодня). Для прошлой даты и редактирования
    /// ACWR не про то состояние — не грузим и не показываем.
    let isLiveTraining: Bool
    @ViewBuilder let content: (TrafficLightBanner?) -> Content

    @Environment(\.apiClient) private var apiClient
    @State private var vm: TrafficLightVM?
    @State private var isDetailPresented = false

    var body: some View {
        content(banner)
            .task {
                guard isLiveTraining, vm == nil, let apiClient else { return }
                let newVM = TrafficLightVM(service: LiveTrafficLightService(client: apiClient))
                vm = newVM
                await newVM.load()
            }
            // navigationDestination внутри List (ленивый контейнер) игнорируется — вешаем снаружи.
            .navigationDestination(isPresented: $isDetailPresented) {
                TrafficLightView()
            }
    }

    private var banner: TrafficLightBanner? {
        guard let vm, vm.showsBanner(isLiveTraining: isLiveTraining) else { return nil }
        return TrafficLightBanner(level: vm.level, ratioText: vm.ratioText) {
            isDetailPresented = true
        }
    }
}

#Preview {
    VStack(spacing: Theme.Spacing.s) {
        TrafficLightBanner(level: .optimal, ratioText: "1,1") {}
        TrafficLightBanner(level: .caution, ratioText: "1,4") {}
        TrafficLightBanner(level: .highRisk, ratioText: "1,8") {}
        TrafficLightBanner(level: .undertrained, ratioText: "0,6") {}
    }
    .padding()
}
