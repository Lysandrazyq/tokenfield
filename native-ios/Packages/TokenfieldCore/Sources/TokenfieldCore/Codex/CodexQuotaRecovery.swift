import Foundation

public struct CodexQuotaRecoveryWatch: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let scopeID: String
    public let kind: CodexQuotaWindowKind
    public let durationMinutes: Int
    public let armedAt: Date
    public init(id: String, scopeID: String, kind: CodexQuotaWindowKind, durationMinutes: Int, armedAt: Date) {
        self.id = id; self.scopeID = scopeID; self.kind = kind; self.durationMinutes = durationMinutes; self.armedAt = armedAt
    }
}

public enum CodexQuotaRecoveryPolicy {
    public static func canArm(quota: CodexQuotaSnapshot?, kind: CodexQuotaWindowKind, now: Date) -> Bool {
        CodexQuotaHistoryPolicy.observations(quota: quota, scopeID: "eligibility", reportAfter: nil, now: now)
            .contains { $0.kind == kind && $0.remainingPercent <= 20 }
    }
    public static func recovered(quota: CodexQuotaSnapshot?, watch: CodexQuotaRecoveryWatch, scopeID: String,
                                 reportAfter: Date?, now: Date) -> CodexQuotaObservation? {
        guard scopeID == watch.scopeID, watch.armedAt <= now else { return nil }
        // Never notify recovery if another active quota window is currently exhausted (0%),
        // because the agent is still blocked and unusable until the exhausted window also resets.
        if let quota, !quota.isStale(at: now), quota.reportedAt <= now {
            let otherWindowBlocked = [quota.primary, quota.secondary].compactMap { $0 }.contains { window in
                window.resetsAt > now && (window.remainingPercent(at: now) ?? 100) <= 0
            }
            if otherWindowBlocked { return nil }
        }
        let cutoff = max(watch.armedAt, reportAfter ?? .distantPast)
        return CodexQuotaHistoryPolicy.observations(quota: quota, scopeID: scopeID, reportAfter: cutoff, now: now)
            .first { $0.kind == watch.kind && $0.durationMinutes == watch.durationMinutes && $0.remainingPercent >= 30 }
    }
}
