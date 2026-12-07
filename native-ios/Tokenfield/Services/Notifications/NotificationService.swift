import Foundation
import Observation
import UserNotifications
import TokenfieldCore
#if os(macOS)
import AppKit
import CoreGraphics
#endif

private final class ForegroundNotifications: NSObject, UNUserNotificationCenterDelegate {
    #if os(macOS)
    var onQuotaResponse: (@MainActor () -> Void)?
    var onRecoveryResponse: (@MainActor () -> Void)?
    #else
    var onMobileQuotaResponse: (@MainActor () -> Void)?
    #endif
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let action = response.actionIdentifier
        let id = response.notification.request.identifier
        let userInfo = response.notification.request.content.userInfo
        // UIKit may restore the scene inside the completion handler.
        DispatchQueue.main.async {
            defer { completionHandler() }
            guard action == UNNotificationDefaultActionIdentifier else { return }
            #if os(macOS)
            if let rawSource = userInfo[NotificationService.targetAgentSourceKey] as? String,
               let source = DevTaskSource(rawValue: rawSource) {
                HostAppActivator.activate(source: source)
                return
            }
            if id.hasPrefix(NotificationService.agentAttentionPrefix) {
                HostAppActivator.activate(source: .codex)
                return
            }
            if id.hasPrefix(CodexApprovalReminderStore.notificationPrefix) {
                if !HostAppActivator.activate(source: .codex),
                   let codex = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex") {
                    NSWorkspace.shared.openApplication(at: codex, configuration: .init(), completionHandler: nil)
                }
                return
            }
            switch CodexQuotaNotificationRequest.route(for: id) {
            case "codex-trends": self.onRecoveryResponse?()
            case "codex-quota": self.onQuotaResponse?()
            default: break
            }
            #else
            if id.hasPrefix("tokenfield-mobile-usage.") { self.onMobileQuotaResponse?() }
            #endif
        }
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        #if os(macOS)
        if notification.request.identifier.hasPrefix(CodexQuotaNotificationRequest.recoveryPrefix) {
            completionHandler([.list])
            return
        }
        #endif
        completionHandler([.banner, .sound, .list])
    }
}

@MainActor @Observable
final class NotificationService {
    private(set) var authorization: UNAuthorizationStatus = .notDetermined
    private(set) var pendingCount = 0
    private(set) var errorMessage: String?
    @ObservationIgnored private let center = UNUserNotificationCenter.current()
    @ObservationIgnored private let delegate = ForegroundNotifications()
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private let historyKey = "native-notification-schedule"
    #if os(macOS)
    static weak var current: NotificationService?
    static let agentAttentionPrefix = "tokenfield-agent-attention."
    static let targetAgentSourceKey = "targetAgentSource"
    let codexNavigation = CodexNotificationNavigation()
    @ObservationIgnored private var attentionDeliveryHistory: [String: Date] = [:]
    #else
    private(set) var mobileUsageNavigation = 0
    private(set) var mobileUsageReminderIssue: String?
    @ObservationIgnored private var mobileUsageTask: Task<Void, Never>?
    @ObservationIgnored private let mobileUsagePrefix = "tokenfield-mobile-usage."
    @ObservationIgnored private let lowMemoryKey = "mobile-usage-low-groups"
    #endif

    init() {
        #if os(macOS)
        let navigation = codexNavigation
        delegate.onQuotaResponse = { [weak navigation] in
            navigation?.openQuota()
        }
        delegate.onRecoveryResponse = { [weak navigation] in navigation?.openTrends() }
        navigation.openMainWindow = {
            if let window = NSApp.windows.first(where: { $0.canBecomeMain && !$0.isSheet && !($0 is NSPanel) }) {
                window.makeKeyAndOrderFront(nil)
                NSApp.activate()
            } else {
                let configuration = NSWorkspace.OpenConfiguration()
                configuration.activates = true
                configuration.createsNewApplicationInstance = false
                NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration, completionHandler: nil)
            }
        }
        #else
        delegate.onMobileQuotaResponse = { [weak self] in self?.openMobileUsage() }
        #endif
        center.delegate = delegate
        #if os(macOS)
        Self.current = self
        #endif
    }

    #if os(macOS)
    func quotaTransport() -> UNCodexQuotaAlertTransport {
        UNCodexQuotaAlertTransport(center: center, updateAuthorization: { [weak self] status in self?.authorization = status })
    }

    func sendMacQuotaResetTest() async throws {
        let transport = quotaTransport()
        let id = CodexQuotaNotificationRequest.resetTestID
        await transport.cancelPending(identifier: id)
        try await transport.enqueue(.init(identifier: id, title: "额度终端 · 重置提醒测试",
                                          body: "点按可打开 Codex 实时。",
                                          deliveryDate: Date().addingTimeInterval(5)))
    }

    func latestMacQuotaResetDelivery() async -> Date? {
        await center.deliveredNotifications()
            .filter { $0.request.identifier.hasPrefix(CodexQuotaNotificationRequest.resetPrefix) }
            .map(\.date).max()
    }

    /// Sends an immediate macOS notification when any monitored agent requests approval,
    /// administrator elevation (sudo / password / Touch ID / Apple Watch), or user confirmation.
    /// Strictly respects display sleep (never wakes asleep displays) and skips if host app is frontmost.
    /// Clicking the notification activates the corresponding host agent app directly.
    func notifyAgentAttentionIfNeeded(
        source: DevTaskSource,
        sessionID: String,
        taskTitle: String,
        permissionDetail: String,
        isElevationOrApproval: Bool
    ) {
        guard Self.isAnyDisplayAwake() else { return }
        guard !HostAppActivator.isHostFrontmost(for: source) else { return }

        let now = Date()
        let dedupKey = "\(source.rawValue)|\(sessionID)|\(permissionDetail)"
        if let last = attentionDeliveryHistory[dedupKey], now.timeIntervalSince(last) < 180 {
            return
        }
        attentionDeliveryHistory[dedupKey] = now
        // Keep history bounded
        if attentionDeliveryHistory.count > 48 {
            attentionDeliveryHistory = attentionDeliveryHistory.filter { now.timeIntervalSince($0.value) < 900 }
        }

        let agentName = HostAppActivator.displayTargetName(for: source)
        let title = isElevationOrApproval
            ? "\(agentName) 需要审批或权限授权"
            : "\(agentName) 等待你确认"
        let cleanTitle = taskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDetail = permissionDetail.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = cleanDetail.isEmpty
            ? "点按直接切回 \(agentName) 处理当前请求。"
            : "\(cleanDetail) · 点按直接切回 \(agentName)"

        Task { [weak self] in
            guard let self else { return }
            let settings = await self.center.notificationSettings()
            let status = settings.authorizationStatus
            self.authorization = status
            if status == .notDetermined {
                _ = try? await self.center.requestAuthorization(options: [.alert, .sound])
            }
            let refreshed = await self.center.notificationSettings().authorizationStatus
            self.authorization = refreshed
            guard refreshed == .authorized || refreshed == .provisional else { return }

            let content = UNMutableNotificationContent()
            content.title = AppLocalization.localize(title)
            if !cleanTitle.isEmpty {
                content.subtitle = cleanTitle
            }
            content.body = AppLocalization.localize(body)
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            content.userInfo = [Self.targetAgentSourceKey: source.rawValue]

            let safeSession = sessionID.replacingOccurrences(of: "/", with: "-")
            let id = Self.agentAttentionPrefix + "\(source.rawValue).\(safeSession)"
            let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
            try? await self.center.add(request)
        }
    }

    private static func isAnyDisplayAwake() -> Bool {
        var displayCount: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &displayCount) == .success, displayCount > 0 else {
            return false
        }
        var displays = Array(repeating: CGDirectDisplayID(0), count: Int(displayCount))
        guard CGGetActiveDisplayList(displayCount, &displays, &displayCount) == .success else {
            return false
        }
        return displays.contains { CGDisplayIsAsleep($0) == 0 }
    }
    #endif

    var isEnabled: Bool {
        #if os(iOS)
        authorization == .authorized || authorization == .provisional || authorization == .ephemeral
        #else
        authorization == .authorized || authorization == .provisional
        #endif
    }

    func request(backup: Backup) async {
        do {
            _ = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            await refresh(backup: backup)
        } catch {
            let failure = error as NSError
            errorMessage = failure.domain == UNErrorDomain && failure.code == UNError.Code.notificationsNotAllowed.rawValue
                ? "系统暂未允许此应用安排通知，请检查系统通知设置。"
                : error.localizedDescription
        }
    }

    func refresh(backup: Backup) async {
        guard !Task.isCancelled else { return }
        let previous = refreshTask
        previous?.cancel()
        let work = Task { @MainActor [weak self] in
            await previous?.value
            guard let self, !Task.isCancelled else { return }
            await self.performRefresh(backup: backup)
        }
        refreshTask = work
        await work.value
    }

    #if os(iOS)
    private func openMobileUsage() { mobileUsageNavigation += 1 }

    func refreshMobileUsage(_ summary: SharedUsageSummary, enabled: Bool, requestPermission: Bool = false) async {
        let previous = mobileUsageTask
        previous?.cancel()
        let task = Task { @MainActor [weak self] in
            await previous?.value
            guard let self, !Task.isCancelled else { return }
            await self.scheduleMobileUsage(summary, enabled: enabled, requestPermission: requestPermission)
        }
        mobileUsageTask = task
        await task.value
    }

    private func scheduleMobileUsage(_ summary: SharedUsageSummary, enabled: Bool, requestPermission: Bool) async {
        mobileUsageReminderIssue = nil
        do {
            authorization = await center.notificationSettings().authorizationStatus
            if enabled, requestPermission, authorization == .notDetermined {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
                authorization = await center.notificationSettings().authorizationStatus
            }
            let pending = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(mobileUsagePrefix) }
            guard !Task.isCancelled else { return }
            guard enabled, isEnabled else {
                center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier))
                if !enabled { UserDefaults.standard.removeObject(forKey: lowMemoryKey) }
                return
            }
            let now = Date()
            let resets = summary.reportedResets(at: now)
            var obsolete = Set(pending.map(\.identifier).filter { $0 != mobileUsagePrefix + "low" })
            // Keep an earlier schedule while waiting for another fresh report from the Mac.
            if let last = summary.codex, now.timeIntervalSince(last.observedAt) > 900 { obsolete.remove(mobileUsagePrefix + "codex-five-hour") }
            if let last = summary.codexWeekly, now.timeIntervalSince(last.observedAt) > 900 { obsolete.remove(mobileUsagePrefix + "codex-weekly") }
            if let gateway = summary.gateway, now.timeIntervalSince(gateway.observedAt) > 900 {
                obsolete = obsolete.filter { !$0.hasPrefix(mobileUsagePrefix + "fan-") }
            }
            for reset in resets where !reset.id.hasPrefix("fan-") {
                guard !Task.isCancelled else { return }
                let identifier = mobileUsagePrefix + reset.id
                obsolete.remove(identifier)
                let existing = pending.first { $0.identifier == identifier }
                if let date = (existing?.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate(),
                   abs(date.timeIntervalSince(reset.at)) < 30 { continue }
                var utc = Calendar(identifier: .gregorian)
                utc.timeZone = .gmt
                let parts = utc.dateComponents([.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second], from: reset.at)
                let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
                guard trigger.nextTriggerDate().map({ $0 > Date() }) == true else { continue }
                try await enqueueMobileUsage(identifier, title: reset.title + "预计恢复可用",
                                             body: "受限额度预计已重置，可继续使用。打开额度终端查看新上报。", trigger: trigger)
            }
            guard !Task.isCancelled else { return }
            center.removePendingNotificationRequests(withIdentifiers: Array(obsolete))
        } catch {
            mobileUsageReminderIssue = "额度提醒暂未安排完成，下次同步会重试。"
        }
    }

    private func scheduleMobileLowBalance(_ gateway: SharedUsageSummary.Gateway) async throws {
        let defaults = UserDefaults.standard
        let previous = Set(defaults.stringArray(forKey: lowMemoryKey) ?? [])
        var low = previous
        for (group, reading) in gateway.accounts ?? [:] {
            guard reading.wallet, let balance = reading.balance else { low.remove(group); continue }
            if balance <= 5 { low.insert(group) }
            else { low.remove(group) }
        }
        if !low.subtracting(previous).isEmpty {
            try await enqueueMobileUsage(mobileUsagePrefix + "low", title: "APIKEY.FAN 钱包余额偏低",
                                         body: "有一把 Tokenfield 密钥查到的可用余额已到 5 USD 网关额度或以下。",
                                         trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false))
        }
        defaults.set(Array(low).sorted(), forKey: lowMemoryKey)
    }

    private func enqueueMobileUsage(_ id: String, title: String, body: String, trigger: UNNotificationTrigger) async throws {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    #if DEBUG && targetEnvironment(simulator)
    func scheduleMobileQuotaTestNotification() async {
        do {
            _ = try await center.requestAuthorization(options: [.alert, .sound])
            // Some simulator versions finish the authorization callback before Settings is updated.
            for _ in 0..<20 {
                authorization = await center.notificationSettings().authorizationStatus
                if isEnabled { break }
                try await Task.sleep(for: .milliseconds(100))
            }
            guard isEnabled else { return }
            let identifier = mobileUsagePrefix + "ui-test"
            center.removeDeliveredNotifications(withIdentifiers: [identifier])
            try await enqueueMobileUsage(identifier, title: "额度通知验收",
                                         body: "点按打开额度页。",
                                         trigger: UNTimeIntervalNotificationTrigger(timeInterval: 18, repeats: false))
        } catch {
            mobileUsageReminderIssue = error.localizedDescription
        }
    }
    #endif
    #endif

    private func performRefresh(backup: Backup) async {
        let settings = await center.notificationSettings()
        guard !Task.isCancelled else { return }
        authorization = settings.authorizationStatus
        guard isEnabled else { pendingCount = 0; return }

        let pending = await center.pendingNotificationRequests()
        guard !Task.isCancelled else { return }
        let delivered = await center.deliveredNotifications()
        guard !Task.isCancelled else { return }
        let now = Date()
        let prefix = ReminderReconciliation.prefix
        let previous = UserDefaults.standard.dictionary(forKey: historyKey) as? [String: Double] ?? [:]
        let reconciliation = ReminderReconciliation(backup: backup, now: now, history: previous,
            pendingIDs: Set(pending.map(\.identifier)), deliveredIDs: Set(delivered.map { $0.request.identifier }))
        var history = reconciliation.history
        let reminders = reconciliation.reminders
        let obsolete = reconciliation.obsolete
        if !obsolete.isEmpty { center.removePendingNotificationRequests(withIdentifiers: obsolete) }
        // Save cancellation history before the scheduling loop can be superseded.
        UserDefaults.standard.set(history, forKey: historyKey)
        let pendingByID = Dictionary(uniqueKeysWithValues: pending.map { ($0.identifier, $0) })

        do {
            for reminder in reminders {
                guard !Task.isCancelled else { return }
                let id = prefix + reminder.id
                // Preserve an imminent pending reminder instead of postponing it on every refresh.
                if reminder.at.timeIntervalSince(now) <= 11,
                   let existing = (pendingByID[id]?.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate(), existing > now {
                    history[id] = existing.timeIntervalSince1970
                    UserDefaults.standard.set(history, forKey: historyKey)
                    continue
                }
                let content = UNMutableNotificationContent()
                content.title = reminder.title
                content.body = reminder.body
                content.sound = .default
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, reminder.at.timeIntervalSinceNow), repeats: false)
                try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
                history[id] = reminder.at.timeIntervalSince1970
                UserDefaults.standard.set(history, forKey: historyKey)
            }
            UserDefaults.standard.set(history, forKey: historyKey)
            pendingCount = reminders.count
            errorMessage = nil
        } catch { errorMessage = "提醒安排失败：\(error.localizedDescription)" }
    }
}
