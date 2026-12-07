#if os(macOS)
import Foundation
import Observation
import TokenfieldCore

@MainActor @Observable
final class CodexQuotaResetReminderStore {
    private struct Preferences: Codable {
        var enabled = false
        var sourceID: String?
        var reportAfter: Date?
        var newestReport: Date?
        var confirmedSchedule: [CodexQuotaNotificationRequest]?
    }

    private struct Context: Equatable {
        var sourceID: String?
        var quota: CodexQuotaSnapshot?
        var healthy = false
        var disconnected = false
    }

    private static let preferenceKey = "codex.quota-reset-reminders.v1"
    private static let prefix = CodexQuotaNotificationRequest.resetPrefix

    private(set) var permission = CodexQuotaNotificationPermission.notDetermined
    private(set) var isRequestingPermission = false
    private(set) var scheduledDates: [Date] = []
    private(set) var lastIssue: String?
    private var preferences: Preferences
    private var context = Context()
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let transport: any CodexQuotaResetNotificationTransport
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var workFinished = true
    @ObservationIgnored private var permissionRequest: UUID?

    var isEnabled: Bool { preferences.enabled }
    var isConnected: Bool { context.healthy && context.sourceID != nil && !context.disconnected }
    var needsSourceConfirmation: Bool {
        isEnabled && context.sourceID.map { $0 != preferences.sourceID } == true
    }

    init(defaults: UserDefaults = .standard, transport: any CodexQuotaResetNotificationTransport,
         now: @escaping () -> Date = { Date() }) {
        self.defaults = defaults
        self.transport = transport
        self.now = now
        preferences = defaults.data(forKey: Self.preferenceKey)
            .flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) } ?? Preferences()
    }

    func updateContext(quota: CodexQuotaSnapshot?, directory: URL?, healthy: Bool, disconnected: Bool) {
        let source = directory.flatMap { $0.isFileURL ? CodexQuotaAlertStore.sourceID(for: $0) : nil }
        let next = Context(sourceID: source, quota: healthy ? quota : nil, healthy: healthy, disconnected: disconnected)
        guard context != next else { return }
        if disconnected && !context.disconnected && preferences.sourceID != nil {
            preferences.reportAfter = now()
            preferences.newestReport = nil
            preferences.confirmedSchedule = nil
            savePreferences()
        }
        context = next
        if isEnabled && (requiresCleanup || isConnected) { schedule() }
    }

    func setEnabled(_ enabled: Bool) async {
        guard enabled != isEnabled else { return }
        if enabled {
            guard isConnected, let source = context.sourceID else { return }
            if preferences.sourceID != source {
                preferences.reportAfter = preferences.sourceID == nil ? nil : now()
                preferences.newestReport = nil
                preferences.confirmedSchedule = nil
                preferences.sourceID = source
            }
        } else {
            permissionRequest = nil
            isRequestingPermission = false
            preferences.confirmedSchedule = nil
        }
        preferences.enabled = enabled
        lastIssue = nil
        savePreferences()
        if enabled { await requestPermission() }
        else { await schedule().value }
    }

    func reconfirmSource() async {
        guard isConnected, let source = context.sourceID else { return }
        preferences.sourceID = source
        preferences.reportAfter = now()
        preferences.newestReport = nil
        preferences.confirmedSchedule = nil
        lastIssue = nil
        savePreferences()
        await schedule(clear: true).value
    }

    func requestPermission() async {
        guard isEnabled, isConnected, !needsSourceConfirmation, !isRequestingPermission else { return }
        let request = UUID()
        let source = context.sourceID
        permissionRequest = request
        isRequestingPermission = true
        defer {
            if permissionRequest == request {
                permissionRequest = nil
                isRequestingPermission = false
            }
        }
        do {
            let current = await transport.authorization()
            guard permissionRequest == request, isConnected, context.sourceID == source else { return }
            let result = current == .notDetermined ? try await transport.requestAuthorization() : current
            guard permissionRequest == request, context.sourceID == source else { return }
            permission = result
            isRequestingPermission = false
            await schedule().value
        } catch {
            guard permissionRequest == request, context.sourceID == source else { return }
            lastIssue = "请求通知权限失败。请重试。"
        }
    }

    func refresh() async {
        if !workFinished, let work { await work.value }
        else { await schedule().value }
    }

    private var requiresCleanup: Bool { !isEnabled || context.disconnected || needsSourceConfirmation }

    @discardableResult private func schedule(clear: Bool = false) -> Task<Void, Never> {
        let previous = work
        previous?.cancel()
        generation &+= 1
        let ticket = generation
        workFinished = false
        let clearPending = clear || requiresCleanup
        if clearPending { scheduledDates = [] }
        let cleanup: Task<Void, Never>? = clearPending ? Task { @MainActor [transport] in
            await transport.cancelPending(prefix: Self.prefix)
        } : nil
        let next = Task { @MainActor [weak self] in
            defer { if self?.generation == ticket { self?.workFinished = true } }
            await cleanup?.value
            await previous?.value
            guard let self, !Task.isCancelled, !self.requiresCleanup else { return }
            await self.reconcile()
        }
        work = next
        return next
    }

    private func reconcile() async {
        guard !isRequestingPermission else { return }
        let result = await transport.authorization()
        guard !Task.isCancelled, !isRequestingPermission else { return }
        permission = result
        guard result == .allowed else {
            await transport.cancelPending(prefix: Self.prefix)
            if !Task.isCancelled { scheduledDates = [] }
            return
        }

        var pending = await transport.pendingResetReminders()
        guard !Task.isCancelled else { return }
        let current = now()
        scheduledDates = pending.values.filter { $0 > current }.sorted()
        guard isConnected, context.sourceID == preferences.sourceID else { return }
        if let quota = context.quota, quota.reportedAt <= current, !quota.isStale(at: current),
           preferences.reportAfter.map({ quota.reportedAt > $0 }) ?? true,
           preferences.newestReport.map({ quota.reportedAt >= $0 }) ?? true {
            let fresh = Self.requests(for: quota, now: current)
            if preferences.newestReport != quota.reportedAt || preferences.confirmedSchedule != fresh {
                preferences.newestReport = quota.reportedAt
                preferences.confirmedSchedule = fresh
                savePreferences()
            }
        }
        // macOS can drop pending requests during replacement. Replay a confirmed future date
        // for the same source while waiting for the next fresh quota report.
        guard let confirmed = preferences.confirmedSchedule else { return }
        let requests = confirmed.filter { request in
            request.identifier.hasPrefix(Self.prefix) &&
                request.deliveryDate.map { $0 > current } == true
        }
        let wanted = Set(requests.map(\.identifier))
        for id in pending.keys.sorted() where !wanted.contains(id) {
            await transport.cancelPending(identifier: id)
            guard !Task.isCancelled else { return }
            pending.removeValue(forKey: id)
        }
        lastIssue = nil
        for request in requests {
            guard let date = request.deliveryDate, date > now(), pending[request.identifier] != date else { continue }
            do {
                try await transport.enqueue(request)
                if Task.isCancelled {
                    await transport.cancelPending(identifier: request.identifier)
                    return
                }
                pending[request.identifier] = date
            } catch {
                guard !Task.isCancelled else { return }
                lastIssue = "部分重置提醒未能安排，请重试。"
            }
        }
        scheduledDates = pending.values.filter { $0 > now() }.sorted()
    }

    private static func requests(for quota: CodexQuotaSnapshot, now: Date) -> [CodexQuotaNotificationRequest] {
        struct Candidate {
            let label: String
            let date: Date
            let exhausted: Bool
        }
        let rawWindows: [(String, CodexQuotaWindow?)] = [("主要", quota.primary), ("第二", quota.secondary)]
        let valid: [Candidate] = rawWindows.compactMap { label, window in
            guard let window, window.resetsAt > now,
                  window.resetsAt.timeIntervalSince(now) <= 366 * 86_400 else { return nil }
            let date = Date(timeIntervalSince1970: window.resetsAt.timeIntervalSince1970.rounded(.up))
            let exhausted = window.usedPercent >= 100 || (window.remainingPercent(at: now) ?? 100) <= 0
            return Candidate(label: label, date: date, exhausted: exhausted)
        }

        // Only notify when the agent actually becomes usable again:
        // If one or more windows are exhausted (0% remaining), suppress earlier resets
        // of other windows and schedule ONLY the latest reset date among exhausted windows.
        let blocking = valid.filter(\.exhausted)
        if !blocking.isEmpty {
            guard let usableDate = blocking.map(\.date).max() else { return [] }
            let labels = blocking.filter { $0.date == usableDate }.map(\.label)
            let suffix = labels.joined(separator: "-")
            let id = "\(prefix)\(Int64(usableDate.timeIntervalSince1970)).usable.\(suffix)"
            let body: String
            if blocking.count >= 2 {
                body = "受限额度窗口的预计重置时间均已到达，现可继续使用。实际可用额度以 Codex 的新上报为准。"
            } else {
                let windowText = labels.first == "第二" ? "周限额" : "5 小时额度"
                body = "\(windowText)预计重置时间已到，现可继续使用。实际可用额度以 Codex 的新上报为准。"
            }
            return [.init(identifier: id, title: "Codex 额度预计恢复可用", body: body, deliveryDate: usableDate)]
        }

        var grouped: [Date: [String]] = [:]
        for item in valid {
            grouped[item.date, default: []].append(item.label)
        }
        return grouped.keys.sorted().compactMap { date in
            guard let labels = grouped[date] else { return nil }
            let windows = labels.count == 2 ? "两个额度窗口" : "\(labels[0])额度窗口"
            let id = "\(prefix)\(Int64(date.timeIntervalSince1970)).\(labels.joined(separator: "-"))"
            return .init(identifier: id, title: "Codex \(windows)预计重置",
                         body: "最近上报的预计重置时间已到。实际可用额度以 Codex 的新上报为准。",
                         deliveryDate: date)
        }
    }

    private func savePreferences() {
        if let data = try? JSONEncoder().encode(preferences) { defaults.set(data, forKey: Self.preferenceKey) }
    }
}
#endif
