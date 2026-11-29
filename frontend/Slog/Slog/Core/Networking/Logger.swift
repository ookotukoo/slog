import Foundation
import os

nonisolated enum LogCategory: String, Sendable {
    case network
    case auth
    case storage
    case config
}

nonisolated extension Logger {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "Slog"

    init(category: LogCategory) {
        self.init(subsystem: Self.subsystem, category: category.rawValue)
    }

    static let network = Logger(category: .network)
    static let auth = Logger(category: .auth)
    static let storage = Logger(category: .storage)
    static let config = Logger(category: .config)
}
