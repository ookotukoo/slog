import SwiftUI

/// Дизайн-токены. Цвета — только системные, чтобы dark mode работал без ручной подгонки.
enum Theme {
    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let s: CGFloat = 12
        static let m: CGFloat = 16
        static let l: CGFloat = 24
        static let xl: CGFloat = 32
    }

    enum Radius {
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 20
    }

    enum Font {
        static let largeTitle: SwiftUI.Font = .largeTitle.bold()
        static let title: SwiftUI.Font = .title2.bold()
        static let headline: SwiftUI.Font = .headline
        static let body: SwiftUI.Font = .body
        static let caption: SwiftUI.Font = .footnote
        /// Крупные значения веса/повторений — читаемы в зале с расстояния вытянутой руки.
        static let numericValue: SwiftUI.Font = .system(.largeTitle, design: .rounded).weight(.semibold).monospacedDigit()
    }

    enum Palette {
        static let primary: Color = .primary
        static let secondary: Color = .secondary
        static let accent: Color = .accentColor
        static let destructive: Color = .red
        static let positive: Color = .green
    }

    enum Size {
        static let minTapTarget: CGFloat = 44
        static let stepperTapTarget: CGFloat = 48
        static let emptyStateIcon: CGFloat = 56
    }
}
