import Foundation

/// User-facing error surface for the football service. Every failure mode the UI
/// needs to distinguish (missing key, rate limit, auth, decoding) has its own case.
public enum APIError: LocalizedError, Equatable {
    case missingAPIKey
    case unauthorized
    case rateLimited(message: String?)
    case http(status: Int)
    case provider(messages: [String])
    case decoding(String)
    case transport(String)

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "No API key set. Add your API-Football key in Settings."
        case .unauthorized:
            return "The API key was rejected. Double-check it in Settings."
        case .rateLimited(let message):
            return message ?? "Rate limit reached for your plan. Try again later."
        case .http(let status):
            return "The server returned an unexpected status (\(status))."
        case .provider(let messages):
            return messages.isEmpty
                ? "The provider reported an error."
                : messages.joined(separator: "\n")
        case .decoding(let detail):
            return "Couldn't read the server response. \(detail)"
        case .transport(let detail):
            return "Network problem: \(detail)"
        }
    }

    public static func == (lhs: APIError, rhs: APIError) -> Bool {
        lhs.errorDescription == rhs.errorDescription
    }
}
