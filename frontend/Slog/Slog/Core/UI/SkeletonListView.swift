import SwiftUI

/// Плейсхолдер списка на время первой загрузки.
struct SkeletonListView: View {
    var rowCount: Int = 6

    var body: some View {
        List(0..<rowCount, id: \.self) { _ in
            HStack(spacing: Theme.Spacing.s) {
                RoundedRectangle(cornerRadius: Theme.Radius.s)
                    .fill(Theme.Palette.secondary.opacity(0.3))
                    .frame(width: Theme.Size.minTapTarget, height: Theme.Size.minTapTarget)
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    Text("common.skeleton.title")
                        .font(Theme.Font.headline)
                    Text("common.skeleton.subtitle")
                        .font(Theme.Font.caption)
                }
            }
            .padding(.vertical, Theme.Spacing.xxs)
        }
        .redacted(reason: .placeholder)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("common.loading")
    }
}

#Preview {
    SkeletonListView()
}
