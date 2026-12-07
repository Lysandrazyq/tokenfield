import SwiftUI
import TokenfieldCore

struct HomeWorkspace: View {
    @Environment(AppStore.self) private var store
    @Environment(FolderSyncService.self) private var sync
    #if os(macOS)
    @Environment(CodexMonitorStore.self) private var monitor
    @Environment(AntigravityMonitorStore.self) private var antigravity
    @Environment(ClaudeCodeMonitorStore.self) private var claudeCode
    @Environment(TelemetryHub.self) private var telemetryHub
    @Environment(CodexQuotaHistoryStore.self) private var history
    #endif

    let now: Date
    let width: CGFloat
    let onOpenQuota: () -> Void
    var onOpenTrends: (() -> Void)? = nil
    var onOpenDispatch: (() -> Void)? = nil

    var body: some View {
        let summary = usage
        #if os(macOS)
        let tasks = liveProgressStatus
        let weeklyExhausted = isWeeklyExhausted(summary.codexWeekly)
        let fiveHour = displayReading(title: "5 小时剩余", quota: summary.codex)
        let weekly = displayReading(title: "7 天剩余", quota: summary.codexWeekly, exhaustedBadge: weeklyExhausted ? "已用尽" : nil)

        // When 7-day quota is exhausted (0%), elevate the 7-day reset readout to hero
        // and collapse the 5-hour window into a single footnote instead of boasting 100%.
        let heroTag = weeklyExhausted ? "CODEX · 7D" : "CODEX · 5H"
        let heroReading = weeklyExhausted ? weekly : fiveHour
        let heroFootnote: String? = weeklyExhausted
            ? "7 天额度耗尽期间，5 小时窗口将在 7 天重置后恢复可用"
            : nil
        let secondaryTop: MacOverviewReading? = weeklyExhausted ? nil : weekly

        MacWorkspaceOverview(
            width: width,
            heroTag: heroTag,
            heroReading: heroReading,
            heroFootnote: heroFootnote,
            secondaryTop: secondaryTop,
            antigravityReading: antigravityResetReading,
            liveStatus: tasks.status,
            liveDetail: tasks.detail,
            liveActive: tasks.active,
            liveNeedsAttention: tasks.attention,
            onOpenQuota: onOpenQuota,
            onOpenTrends: onOpenTrends
        ) {
            latestCycle
        }
        #else
        let syncLabel = sync.lastSynced.map { "手机同步 \(WorkspaceUsageLabel.time($0, now: now))" }
        let weeklyExhausted = isWeeklyExhausted(summary.codexWeekly)
        WorkspaceOverviewLayout(width: width, ready: sync.folderName != nil, syncLabel: syncLabel, open: onOpenQuota) {
            if weeklyExhausted {
                WorkspaceQuotaReadout(title: "Codex 7 天剩余（已用尽）", reading: summary.codexWeekly, now: now, prominent: true)
                    .accessibilityIdentifier("home.quota.five-hour")
            } else {
                WorkspaceQuotaReadout(title: "Codex 5 小时剩余", reading: summary.codex, now: now, prominent: true)
                    .accessibilityIdentifier("home.quota.five-hour")
            }
        } weekly: {
            if !weeklyExhausted {
                WorkspaceQuotaReadout(title: "Codex 7 天剩余", reading: summary.codexWeekly, now: now)
            }
        } budget: {
            EmptyView()
        } followUp: {}
        #endif
    }

    private func isWeeklyExhausted(_ quota: SharedUsageSummary.Codex?) -> Bool {
        guard let quota else { return false }
        let pastReset = quota.resetsAt.map { $0 <= now } ?? false
        return !pastReset && quota.remaining <= 0
    }

    private var usage: SharedUsageSummary {
        #if os(macOS)
        let quota = monitor.snapshot?.quota
        let windows = [quota?.primary, quota?.secondary].compactMap { $0 }
        let local = SharedUsageSummary(codex: reading(for: 300, from: windows, reportedAt: quota?.reportedAt),
                                       codexWeekly: reading(for: 10_080, from: windows, reportedAt: quota?.reportedAt))
        return sync.sharedUsage.merging(monitor.accountUsage, now: now).merging(local, now: now)
        #else
        return sync.sharedUsage
        #endif
    }

    #if os(macOS)
    private func reading(for minutes: Int, from windows: [CodexQuotaWindow], reportedAt: Date?) -> SharedUsageSummary.Codex? {
        guard let reportedAt, let window = windows.first(where: { $0.durationMinutes == minutes }) else { return nil }
        return .init(remaining: 100 - window.usedPercent, resetsAt: window.resetsAt, observedAt: reportedAt)
    }

    @ViewBuilder private var latestCycle: some View {
        if let scope = history.currentScope, !history.needsSourceConfirmation {
            CodexQuotaTrendChart(observations: history.observations, revision: history.historyRevision,
                                 scopeID: scope.id, kind: .primary, range: .today, now: now, singleCycle: true)
        } else {
            Text("等待 Codex 趋势记录").font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private func displayReading(title: String, quota: SharedUsageSummary.Codex?, exhaustedBadge: String? = nil) -> MacOverviewReading {
        guard let quota else {
            return .init(title: title, value: nil, detail: nil, stamp: nil, progress: nil, warning: false, badge: exhaustedBadge)
        }
        let pastReset = quota.resetsAt.map { $0 <= now } ?? false
        let detail: String
        if pastReset { detail = "等待重置后的新上报" }
        else if let reset = quota.resetsAt { detail = "预计 \(WorkspaceUsageLabel.time(reset, now: now)) 重置" }
        else { detail = "预计重置时间待上报" }
        let value = WorkspaceUsageLabel.percent(quota.remaining)
        return .init(title: title, value: pastReset ? "上次 " + value : value, detail: detail,
                     stamp: WorkspaceUsageLabel.observation(quota.observedAt, now: now),
                     progress: pastReset ? nil : quota.remaining / 100,
                     warning: !pastReset && quota.remaining <= 20,
                     badge: exhaustedBadge)
    }

    private var antigravityResetReading: MacOverviewReading {
        let nativeToday = antigravity.snapshot?.dailyTokenUsage.first(where: { $0.date == DateCodec.day(now) })
        if let bridge = antigravity.snapshot?.quotaBridge, bridge.hasAnyUsage {
            if let five = bridge.fiveHour, five.isCurrent(at: now) {
                let usedText = "已耗 \(Int(five.usedPercent.rounded()))%"
                let remText = WorkspaceUsageLabel.percent(five.remainingPercent)
                var details = [usedText]
                if let reset = five.resetsAt {
                    details.append("预计 \(WorkspaceUsageLabel.time(reset, now: now)) 重置")
                }
                let todayTotal = max(bridge.todayUsage?.effectiveTotalTokens ?? 0, nativeToday?.effectiveTotalTokens ?? 0)
                if todayTotal > 0 {
                    details.append("今日 \(AntigravityQuotaBridgeSnapshot.formatTokens(todayTotal)) tok")
                }
                return MacOverviewReading(
                    title: "Antigravity 5h 剩余",
                    value: remText,
                    detail: details.joined(separator: " · "),
                    stamp: "插件直连",
                    progress: five.remainingPercent / 100,
                    warning: five.remainingPercent <= 20
                )
            }
            let todayTotal = max(bridge.todayUsage?.effectiveTotalTokens ?? 0, nativeToday?.effectiveTotalTokens ?? 0)
            let todayReqs = max(bridge.todayUsage?.requests ?? 0, nativeToday?.requests ?? 0)
            if todayTotal > 0 {
                return MacOverviewReading(
                    title: "Antigravity 今日消耗",
                    value: "\(AntigravityQuotaBridgeSnapshot.formatTokens(todayTotal)) tok",
                    detail: "共 \(todayReqs) 次模型调用 · 已通过插件实时同步",
                    stamp: "插件直连",
                    progress: nil,
                    warning: false
                )
            }
        } else if let nativeToday, nativeToday.effectiveTotalTokens > 0 {
            return MacOverviewReading(
                title: "Antigravity 今日消耗",
                value: "\(AntigravityQuotaBridgeSnapshot.formatTokens(nativeToday.effectiveTotalTokens)) tok",
                detail: "共 \(nativeToday.requests) 次模型调用 · 本地只读统计",
                stamp: "本地只读",
                progress: nil,
                warning: false
            )
        }
        let agyAccount = store.accounts.first {
            $0.provider == "gemini"
                || $0.name.localizedCaseInsensitiveContains("antigravity")
                || $0.name.localizedCaseInsensitiveContains("gemini")
        }
        if let agyAccount, let nextReset = Schedule.nextReset(agyAccount, now: now) {
            return MacOverviewReading(
                title: "Antigravity 重置",
                value: Schedule.countdown(nextReset, now: now),
                detail: "按账本周期 · \(WorkspaceUsageLabel.time(nextReset, now: now)) 重置",
                stamp: antigravity.hasHealthyLog ? "已连接" : nil,
                progress: nil,
                warning: false
            )
        }
        if antigravity.hasHealthyLog {
            let count = antigravity.snapshot?.sessions.count ?? 0
            return MacOverviewReading(
                title: "Antigravity",
                value: "实时接入中",
                detail: count > 0 ? "官方未开放本地额度重置接口 · 已监测 \(count) 个会话" : "已连接本机会话目录",
                stamp: "本地只读",
                progress: nil,
                warning: false
            )
        }
        return MacOverviewReading(
            title: "Antigravity",
            value: "未连接",
            detail: "前往「实时进度」自动连接本机 Antigravity",
            stamp: nil,
            progress: nil,
            warning: false
        )
    }

    private var liveProgressStatus: (status: String, detail: String?, active: Bool, attention: Bool) {
        let progress = telemetryHub.progress
        if let state = progress.activeTaskState {
            let needsAttention = state.phase == .waitingForApproval || state.phase == .waitingForInput
            return (progress.sourceHeadline, progress.latestActivityDetail ?? progress.activityStepLabel, true, needsAttention)
        }
        let label = telemetryHub.connectedSourcesLabel
        let detail = label.isEmpty
            ? "未连接本机开发软件"
            : "已接入 \(label)，事件驱动低耗同步"
        return (progress.statusSummary.taskDescription, detail, false, false)
    }
    #endif
}
