import Foundation

/// Static release manifest hosted at `https://lysandrazyq.github.io/tokenfield/version.json`.
public struct RemoteReleaseManifest: Codable, Equatable, Sendable {
    public var version: String
    public var build: Int
    public var releasedAt: String
    public var downloadURL: String
    public var sha256: String
    public var notes: [String]

    public init(
        version: String,
        build: Int,
        releasedAt: String,
        downloadURL: String,
        sha256: String,
        notes: [String]
    ) {
        self.version = version
        self.build = build
        self.releasedAt = releasedAt
        self.downloadURL = downloadURL
        self.sha256 = sha256
        self.notes = notes
    }
}

public enum AppUpdateComparison: Equatable, Sendable {
    case upToDate
    case updateAvailable(RemoteReleaseManifest)
}

public enum AppUpdateEvaluator {
    public static func evaluate(
        currentVersion: String,
        currentBuild: Int,
        manifest: RemoteReleaseManifest
    ) -> AppUpdateComparison {
        let cmp = compareSemver(manifest.version, currentVersion)
        if cmp > 0 {
            return .updateAvailable(manifest)
        }
        if cmp == 0 && manifest.build > currentBuild {
            return .updateAvailable(manifest)
        }
        return .upToDate
    }

    public static func compareSemver(_ lhs: String, _ rhs: String) -> Int {
        let a = lhs.split(separator: ".").map { Int($0.filter(\.isNumber)) ?? 0 }
        let b = rhs.split(separator: ".").map { Int($0.filter(\.isNumber)) ?? 0 }
        let count = max(a.count, b.count)
        for i in 0..<count {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv { return av > bv ? 1 : -1 }
        }
        return 0
    }
}
