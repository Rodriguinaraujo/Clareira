import Foundation

@main
struct ReleaseTests {
    static func main() async throws {
        func release(_ tag: String, draft: Bool = false, beta: Bool = false) -> GitHubRelease {
            GitHubRelease(tag_name: tag, draft: draft, prerelease: beta, assets: [])
        }
        let sample = Data(#"{"tag_name":"v0.10.0","draft":false,"prerelease":false,"assets":[{"name":"appcast.xml"}]}"#.utf8)
        let latest = try JSONDecoder().decode(GitHubRelease.self, from: sample)
        precondition(latest.hasFeed && !release("v0.5.2").hasFeed)
        for (version, expected) in [("0.9.9", "0.10.0"), ("0.10.0", nil), ("1.0.0", nil)] {
            let actual = try latest.newerVersion(than: version)
            precondition(actual == expected)
        }
        for invalid in [release("v0.11.0", draft: true), release("v0.11.0", beta: true),
                        release("v1.0.0-beta"), release("v1.2"), release("1.0.0"), release("v1.-2.0")] {
            do {
                _ = try invalid.newerVersion(than: "0.5.3")
                fatalError("Invalid release accepted")
            } catch GitHubRelease.Failure.invalidResponse {}
        }
        print("GitHub • versões, canais e disponibilidade do appcast verificados")
        if CommandLine.arguments.contains("--live") {
            let live = try await GitHubRelease.latest()
            print("GitHub •", live.tag_name, "• appcast:", live.hasFeed)
            _ = try live.newerVersion(than: "0.5.3")
        }
    }
}
