import Foundation
import Observation

public struct GitHubRelease: Codable, Sendable {
    public let tagName: String
    public let name: String?
    public let htmlUrl: String
    public let publishedAt: String?

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case htmlUrl = "html_url"
        case publishedAt = "published_at"
    }

    public init(tagName: String, name: String? = nil, htmlUrl: String, publishedAt: String? = nil) {
        self.tagName = tagName
        self.name = name
        self.htmlUrl = htmlUrl
        self.publishedAt = publishedAt
    }
}

public enum UpdateStatus: Sendable, Equatable {
    case idle
    case checking
    case upToDate(currentVersion: String)
    case updateAvailable(currentVersion: String, latestVersion: String, releaseUrl: URL)
    case error(message: String)
}

@Observable
@MainActor
public final class UpdateChecker {
    public var status: UpdateStatus = .idle
    public let currentVersion: String

    public init(currentVersion: String? = nil, bundle: Bundle = .main) {
        if let current = currentVersion {
            self.currentVersion = current
        } else {
            let bundleVersion = bundle.infoDictionary?["CFBundleShortVersionString"] as? String
            self.currentVersion = bundleVersion ?? "0.1.5"
        }
    }

    public func checkForUpdates() async {
        status = .checking
        guard let url = URL(string: "https://api.github.com/repos/landxcape/synkrophase-gui/releases/latest") else {
            status = .error(message: "Invalid update URL")
            return
        }

        var request = URLRequest(url: url)
        request.setValue("application/vnd.github.v3+json", forHTTPHeaderField: "Accept")
        request.setValue("Synkrophase-GUI/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 10

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                status = .error(message: "Network response error")
                return
            }

            if httpResponse.statusCode == 200 {
                let release = try JSONDecoder().decode(GitHubRelease.self, from: data)
                let latestTag = release.tagName.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
                let currentClean = currentVersion.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))

                if Self.isVersion(latestTag, newerThan: currentClean) {
                    let releaseUrl = URL(string: release.htmlUrl) ?? url
                    status = .updateAvailable(
                        currentVersion: currentVersion,
                        latestVersion: latestTag,
                        releaseUrl: releaseUrl
                    )
                } else {
                    status = .upToDate(currentVersion: currentVersion)
                }
            } else if httpResponse.statusCode == 404 {
                status = .error(message: "No published releases found (HTTP 404).")
            } else if httpResponse.statusCode == 403 {
                status = .error(message: "GitHub API rate limit exceeded. Try again later.")
            } else {
                status = .error(message: "HTTP Error \(httpResponse.statusCode)")
            }
        } catch {
            status = .error(message: error.localizedDescription)
        }
    }

    nonisolated public static func isVersion(_ v1: String, newerThan v2: String) -> Bool {
        let (v1Nums, v1Pre) = parseSemverParts(v1)
        let (v2Nums, v2Pre) = parseSemverParts(v2)

        let count = max(v1Nums.count, v2Nums.count)
        for i in 0..<count {
            let num1 = i < v1Nums.count ? v1Nums[i] : 0
            let num2 = i < v2Nums.count ? v2Nums[i] : 0
            if num1 > num2 { return true }
            if num1 < num2 { return false }
        }

        switch (v1Pre, v2Pre) {
        case (nil, nil):
            return false
        case (nil, .some):
            return true
        case (.some, nil):
            return false
        case (.some(let p1), .some(let p2)):
            return p1 > p2
        }
    }

    nonisolated private static func parseSemverParts(_ raw: String) -> ([Int], String?) {
        var clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.hasPrefix("v") || clean.hasPrefix("V") {
            clean.removeFirst()
        }
        if let plusIdx = clean.firstIndex(of: "+") {
            clean = String(clean[..<plusIdx])
        }
        let pre: String?
        let core: String
        if let dashIdx = clean.firstIndex(of: "-") {
            core = String(clean[..<dashIdx])
            let suffix = String(clean[clean.index(after: dashIdx)...])
            pre = suffix.isEmpty ? nil : suffix
        } else {
            core = clean
            pre = nil
        }
        let nums = core.split(separator: ".").compactMap { Int($0) }
        return (nums, pre)
    }
}
