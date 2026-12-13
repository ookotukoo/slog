import Foundation

/// Swift Charts не умеет две независимые оси Y, поэтому оба ряда рисуются в общей
/// нормализованной шкале 0…1, а подписи левой (кг) и правой (AU) осей пересчитываются обратно.
nonisolated struct DualAxisScale: Sendable, Equatable {
    static let tickPositions: [Double] = [0, 0.25, 0.5, 0.75, 1]

    let e1rmRange: ClosedRange<Double>
    let loadRange: ClosedRange<Double>

    init(e1rmValues: [Double], loadValues: [Double]) {
        e1rmRange = Self.paddedRange(e1rmValues, fallback: 0...100)
        // Нагрузка от нуля, чтобы небольшие колебания не выглядели как скачки в разы.
        let loadMax = loadValues.max() ?? 0
        loadRange = 0...(loadMax > 0 ? loadMax * 1.1 : 100)
    }

    func plotE1RM(_ value: Double) -> Double { Self.normalize(value, in: e1rmRange) }
    func plotLoad(_ value: Double) -> Double { Self.normalize(value, in: loadRange) }
    func e1rmValue(atPlot position: Double) -> Double { Self.denormalize(position, in: e1rmRange) }
    func loadValue(atPlot position: Double) -> Double { Self.denormalize(position, in: loadRange) }

    private static func normalize(_ value: Double, in range: ClosedRange<Double>) -> Double {
        (value - range.lowerBound) / (range.upperBound - range.lowerBound)
    }

    private static func denormalize(_ position: Double, in range: ClosedRange<Double>) -> Double {
        range.lowerBound + position * (range.upperBound - range.lowerBound)
    }

    /// Отступ 10% сверху и снизу, чтобы точки не липли к краям; один уровень — ±10% от значения.
    private static func paddedRange(_ values: [Double], fallback: ClosedRange<Double>) -> ClosedRange<Double> {
        guard let minValue = values.min(), let maxValue = values.max() else { return fallback }
        let span = maxValue - minValue
        let padding = span > 0 ? span * 0.1 : max(abs(maxValue) * 0.1, 1)
        return max(0, minValue - padding)...(maxValue + padding)
    }
}
