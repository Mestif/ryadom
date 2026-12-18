import ActivityKit
import Foundation

struct ShoppingActivityAttributes: ActivityAttributes {
    private static let scheme = "ryadom"
    private static let host = "shopping"

    struct ContentState: Codable, Hashable {
        let name: String
        let remaining: Int
        var symbol: String?
    }

    let listID: String

    var openURL: URL? { URL(string: "\(Self.scheme)://\(Self.host)/\(listID)") }

    static func shoppingListID(for url: URL) -> UUID? {
        guard url.scheme == scheme, url.host == host, url.pathComponents.count == 2,
              let id = url.pathComponents.last else { return nil }
        return UUID(uuidString: id)
    }
}
