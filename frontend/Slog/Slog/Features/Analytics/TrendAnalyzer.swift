import Foundation

/// Линейный тренд ряда методом наименьших квадратов. Ряды e1RM и session_load считаются
/// независимо — по своим фактическим точкам, без выравнивания по датам и без нулей в пропусках.
nonisolated enum TrendAnalyzer {
    struct Regression: Sendable, Equatable {
        let slope: Double
        let intercept: Double
        let rSquared: Double
    }

    struct Trend: Sendable, Equatable {
        let regression: Regression
        let slopePctPerWeek: Double
        let pointCount: Int
    }

    /// nil, если точек меньше двух или все x совпадают — наклон не определён.
    static func regression(x: [Double], y: [Double]) -> Regression? {
        guard x.count == y.count, x.count >= 2 else { return nil }
        let n = Double(x.count)
        let meanX = x.reduce(0, +) / n
        let meanY = y.reduce(0, +) / n

        var sxy = 0.0
        var sxx = 0.0
        for (xi, yi) in zip(x, y) {
            sxy += (xi - meanX) * (yi - meanY)
            sxx += (xi - meanX) * (xi - meanX)
        }
        guard sxx > 0 else { return nil }

        let slope = sxy / sxx
        let intercept = meanY - slope * meanX
        var ssRes = 0.0
        var ssTot = 0.0
        for (xi, yi) in zip(x, y) {
            let residual = yi - (slope * xi + intercept)
            ssRes += residual * residual
            ssTot += (yi - meanY) * (yi - meanY)
        }
        // Все y равны: горизонтальная линия проходит через каждую точку — это идеальное
        // совпадение, а не «нет данных», иначе ровное плато уходило бы в insufficientData.
        let rSquared = ssTot > 0 ? 1 - ssRes / ssTot : 1
        return Regression(slope: slope, intercept: intercept, rSquared: rSquared)
    }

    /// Наклон в % от среднего за неделю: `(slope / mean) × 7 × 100`; mean == 0 → 0.
    static func slopePctPerWeek(slope: Double, mean: Double) -> Double {
        guard mean != 0 else { return 0 }
        return slope / mean * 7 * 100
    }

    /// x — число календарных дней от `periodStart`, y — значение точки.
    static func trend(of points: [AnalyticsPoint], periodStart: Date, calendar: Calendar = AppCalendar.current) -> Trend? {
        let start = calendar.startOfDay(for: periodStart)
        let x = points.map { point in
            Double(calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: point.date)).day ?? 0)
        }
        let y = points.map(\.value)
        guard let regression = regression(x: x, y: y) else { return nil }
        let mean = y.reduce(0, +) / Double(y.count)
        return Trend(
            regression: regression,
            slopePctPerWeek: slopePctPerWeek(slope: regression.slope, mean: mean),
            pointCount: points.count
        )
    }
}
