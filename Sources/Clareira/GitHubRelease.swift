import Foundation

struct GitHubRelease: Decodable, Sendable {
    let tag_name: String
    let draft: Bool
    let prerelease: Bool
    let assets: [Asset]
    struct Asset: Decodable, Sendable { let name: String }

    enum Failure: Error { case invalidResponse }

    static func components(_ version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { Int($0) }
        guard numbers.count == 3, numbers.map(String.init).joined(separator: ".") == version,
              numbers.allSatisfy({ $0 >= 0 }) else { return nil }
        return numbers
    }

    func newerVersion(than installed: String) throws -> String? {
        let version = String(tag_name.dropFirst())
        guard !draft, !prerelease, tag_name.hasPrefix("v"),
              let current = Self.components(installed), let latest = Self.components(version)
        else { throw Failure.invalidResponse }
        return current.lexicographicallyPrecedes(latest) ? version : nil
    }

    var hasFeed: Bool { assets.contains { $0.name == "appcast.xml" } }

    static func latest() async throws -> Self {
        let url = URL(string: "https://api.github.com/repos/Rodriguinaraujo/Clareira/releases/latest")!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("Clareira", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.invalidResponse }
        return try JSONDecoder().decode(Self.self, from: data)
    }
}
