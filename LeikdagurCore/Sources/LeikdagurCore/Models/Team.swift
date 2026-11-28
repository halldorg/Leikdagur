import Foundation

/// One side of a fixture.
public struct Team: Identifiable, Hashable, Sendable, Codable {
    public var id: Int
    public var name: String
    public var logoURL: URL?
}
