import Foundation
import PostHog

/// Centralized analytics helper for error tracking and common events
enum AnalyticsService {

    /// Error categories for app_error tracking
    enum ErrorCategory: String {
        case network
        case aiAnalysis = "ai_analysis"
        case database
        case auth
        case permission
    }

    /// Track an error with category and context
    /// - Parameters:
    ///   - category: The type of error (network, ai_analysis, database, auth, permission)
    ///   - error: The error that occurred
    ///   - context: Additional context about where/how the error occurred
    static func trackError(
        category: ErrorCategory,
        error: Error,
        context: [String: Any] = [:]
    ) {
        var properties: [String: Any] = [
            "error_category": category.rawValue,
            "error_message": error.localizedDescription,
            "error_type": String(describing: type(of: error))
        ]

        // Merge context properties
        for (key, value) in context {
            properties[key] = value
        }

        PostHogSDK.shared.capture("app_error", properties: properties)
    }
}
