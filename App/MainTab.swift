import SwiftUI

enum MainTab: String, CaseIterable, Identifiable {
    case home
    case stats
    case assistant
    case profile
    case add

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home:
            return "Home"
        case .stats:
            return "Stats"
        case .assistant:
            return "Assistant"
        case .profile:
            return "Profile"
        case .add:
            return "Add"
        }
    }

    var systemImage: String {
        switch self {
        case .home:
            return "house.fill"
        case .stats:
            return "chart.line.uptrend.xyaxis"
        case .assistant:
            return "sparkles"
        case .profile:
            return "person.crop.circle"
        case .add:
            return "bolt.fill"
        }
    }
}
