import Foundation
import XCTest
@testable import TokenfieldCore

final class DistributionAndUpdateTests: XCTestCase {
    func testUpdateEvaluatorDetectsNewerMinorAndNewerBuild() {
        let remoteHigherVersion = RemoteReleaseManifest(
            version: "2.10.0",
            build: 52,
            releasedAt: "2026-12-01",
            downloadURL: "https://github.com/Lysandrazyq/tokenfield/releases/latest/download/Tokenfield-2.10.0-macOS-arm64.dmg",
            sha256: "abc",
            notes: ["新功能"]
        )
        XCTAssertEqual(
            AppUpdateEvaluator.evaluate(currentVersion: "2.9.1", currentBuild: 51, manifest: remoteHigherVersion),
            .updateAvailable(remoteHigherVersion)
        )

        let remoteHigherBuild = RemoteReleaseManifest(
            version: "2.9.1",
            build: 52,
            releasedAt: "2026-11-28",
            downloadURL: "https://github.com/Lysandrazyq/tokenfield/releases/latest/download/Tokenfield-2.9.1-macOS-arm64.dmg",
            sha256: "def",
            notes: ["热修复"]
        )
        XCTAssertEqual(
            AppUpdateEvaluator.evaluate(currentVersion: "2.9.1", currentBuild: 51, manifest: remoteHigherBuild),
            .updateAvailable(remoteHigherBuild)
        )

        let sameOrOlder = RemoteReleaseManifest(
            version: "2.9.1",
            build: 51,
            releasedAt: "2026-11-27",
            downloadURL: "https://github.com/Lysandrazyq/tokenfield/releases/latest/download/Tokenfield-2.9.1-macOS-arm64.dmg",
            sha256: "same",
            notes: []
        )
        XCTAssertEqual(
            AppUpdateEvaluator.evaluate(currentVersion: "2.9.1", currentBuild: 51, manifest: sameOrOlder),
            .upToDate
        )
    }
}
