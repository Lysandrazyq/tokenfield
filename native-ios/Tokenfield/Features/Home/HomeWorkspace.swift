import SwiftUI
import TokenfieldCore

struct HomeWorkspace: View {
    @Environment(AppStore.self) private var store
    @Environment(FolderSyncService.self) private var sync
    #if os(macOS)
    @Environment(CodexMonitorStore.self) private var monitor
    @Environment(AntigravityMonitorStore.self) private var antigravity
    @Environment(ClaudeCodeMonitorStore.self) private var claudeCode
    @Environment(GeminiCLIMonitorStore.self) private var geminiCLI
    @Environment(CursorMonitorStore.self) private var cursorMonitor
    @Environment(AgentVisibilityPreferences.self) private var agentVisibility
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
        let cards = buildEnabledAgentCards(summary: summary)

        MacWorkspaceOverview(
            width: width,
            agentCards: cards,
            heatmapObservations: history.observations,
            heatmapUsages: store.usage,
            now: now,
            liveActiveCount: telemetryHub.progress.totalActiveCount,
            liveStatus: tasks.status,
            liveDetail: tasks.detail,
            liveActive: tasks.active,
            liveNeedsAttention: tasks.attention,
            primaryActiveSource: telemetryHub.progress.activeSources.first,
            onOpenQuota: onOpenQuota,
            onOpenTrends: onOpenTrends
        )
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
        let local = SharedUsageSummary(
            codex: reading(for: 300, from: windows, reportedAt: quota?.reportedAt),
            codexWeekly: reading(for: 10_080, from: windows, reportedAt: quota?.reportedAt)
        )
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

    private func buildEnabledAgentCards(summary: SharedUsageSummary) -> [OverviewAgentCardModel] {
        let enabled = agentVisibility.enabledSources
        let sources = enabled.isEmpty ? [.codex, .antigravity] : enabled
        return sources.map { source in
            switch source {
            case .codex: return makeCodexCard(summary: summary)
            case .antigravity: return makeAntigravityCard()
            case .claudeCode: return makeClaudeCodeCard()
            case .geminiCLI: return makeGeminiCLICard()
            case .cursor: return makeCursorCard()
            }
        }
    }

    private func makeCodexCard(summary: SharedUsageSummary) -> OverviewAgentCardModel {
        let activeSessions = (monitor.snapshot?.sessions ?? []).filter {
            [.running, .waitingForApproval, .waitingForInput].contains($0.phase(at: now))
        }
        let needsAttention = activeSessions.contains { $0.phase(at: now) == .waitingForApproval || $0.phase(at: now) == .waitingForInput }
        let latestActive = activeSessions.first
        let isActive = !activeSessions.isEmpty

        let weeklyExhausted = isWeeklyExhausted(summary.codexWeekly)
        let fiveHourSlot = quotaSlot(label: "5 小时剩余", quota: summary.codex)
        let weeklySlot = quotaSlot(label: weeklyExhausted ? "7 天剩余（已用尽）" : "7 天剩余", quota: summary.codexWeekly)

        let topProg = quotaProgress(summary.codex)
        let bottomProg = quotaProgress(summary.codexWeekly)
        let stamp = summary.codex.map { WorkspaceUsageLabel.observation($0.observedAt, now: now) }
            ?? summary.codexWeekly.map { WorkspaceUsageLabel.observation($0.observedAt, now: now) }

        let badge: String
        if needsAttention {
            badge = "等待审批处理"
        } else if isActive {
            badge = activeSessions.count > 1 ? "\(activeSessions.count) 项任务运行中" : "任务运行中"
        } else if monitor.hasHealthyLog {
            badge = "已连接 · 待命中"
        } else {
            badge = "未连接"
        }

        let detail = latestActive?.activities.last?.detail
            ?? latestActive?.title
            ?? (weeklyExhausted ? "7 天额度用尽，等待重置后恢复" : nil)

        return OverviewAgentCardModel(
            source: .codex,
            displayName: "Codex",
            symbol: DevTaskSource.codex.symbolName,
            isConnected: monitor.hasHealthyLog || summary.codex != nil || summary.codexWeekly != nil,
            isActive: isActive,
            needsAttention: needsAttention,
            statusBadge: badge,
            statusDetail: detail,
            ringTopProgress: weeklyExhausted ? 0 : topProg,
            ringBottomProgress: bottomProg,
            ringTopWarning: weeklyExhausted || fiveHourSlot.warning,
            ringBottomWarning: weeklyExhausted || weeklySlot.warning,
            primarySlot: fiveHourSlot,
            secondarySlot: weeklySlot,
            stamp: stamp
        )
    }

    private func makeAntigravityCard() -> OverviewAgentCardModel {
        let activeSessions = (antigravity.snapshot?.sessions ?? []).filter {
            [.running, .waitingForApproval, .waitingForInput].contains($0.phase(at: now))
        }
        let needsAttention = activeSessions.contains { $0.phase(at: now) == .waitingForApproval || $0.phase(at: now) == .waitingForInput }
        let latestActive = activeSessions.first
        let isActive = !activeSessions.isEmpty

        let bridge = antigravity.snapshot?.quotaBridge
        let five = bridge?.fiveHour?.isCurrent(at: now) == true ? bridge?.fiveHour : nil
        let weekly = bridge?.weekly?.isCurrent(at: now) == true ? bridge?.weekly : nil

        let nativeToday = antigravity.snapshot?.dailyTokenUsage.first(where: { $0.date == DateCodec.day(now) })
        let todayTotal = max(bridge?.todayUsage?.effectiveTotalTokens ?? 0, nativeToday?.effectiveTotalTokens ?? 0)
        let todayReqs = max(bridge?.todayUsage?.requests ?? 0, nativeToday?.requests ?? 0)

        let primarySlot: OverviewMetricSlot
        let secondarySlot: OverviewMetricSlot?
        let topProg: Double?
        let bottomProg: Double?

        if let five {
            let resetDetail = five.resetsAt.map { "预计 \(WorkspaceUsageLabel.time($0, now: now)) 重置" } ?? "已耗 \(Int(five.usedPercent.rounded()))%"
            primarySlot = OverviewMetricSlot(
                label: "5 小时剩余",
                value: WorkspaceUsageLabel.percent(five.remainingPercent),
                detail: resetDetail,
                warning: five.remainingPercent <= 20
            )
            topProg = five.remainingPercent / 100
        } else if todayTotal > 0 {
            primarySlot = OverviewMetricSlot(
                label: "今日 Token",
                value: AntigravityQuotaBridgeSnapshot.formatTokens(todayTotal),
                detail: todayReqs > 0 ? "共 \(todayReqs) 次调用" : "本地只读统计",
                warning: false
            )
            topProg = nil
        } else {
            primarySlot = OverviewMetricSlot(
                label: "本地遥测",
                value: antigravity.hasHealthyLog ? "已就绪" : "未连接",
                detail: antigravity.hasHealthyLog ? "等待今日会话数据" : "在实时进度中连接",
                warning: false
            )
            topProg = nil
        }

        if let weekly {
            let resetDetail = weekly.resetsAt.map { "预计 \(WorkspaceUsageLabel.time($0, now: now)) 重置" } ?? "已耗 \(Int(weekly.usedPercent.rounded()))%"
            secondarySlot = OverviewMetricSlot(
                label: "7 天剩余",
                value: WorkspaceUsageLabel.percent(weekly.remainingPercent),
                detail: resetDetail,
                warning: weekly.remainingPercent <= 20
            )
            bottomProg = weekly.remainingPercent / 100
        } else if five != nil && todayTotal > 0 {
            secondarySlot = OverviewMetricSlot(
                label: "今日消耗",
                value: AntigravityQuotaBridgeSnapshot.formatTokens(todayTotal),
                detail: todayReqs > 0 ? "\(todayReqs) 次调用" : "插件 + 本地汇总",
                warning: false
            )
            bottomProg = nil
        } else if todayTotal > 0 {
            let sessionsCount = antigravity.snapshot?.sessions.count ?? 0
            secondarySlot = OverviewMetricSlot(
                label: "活跃会话",
                value: "\(sessionsCount)",
                detail: "本地实时监测",
                warning: false
            )
            bottomProg = nil
        } else {
            secondarySlot = nil
            bottomProg = nil
        }

        let badge: String
        if needsAttention {
            badge = "等待你确认"
        } else if isActive {
            badge = activeSessions.count > 1 ? "\(activeSessions.count) 项任务运行中" : "任务运行中"
        } else if bridge?.hasAnyUsage == true {
            badge = "插件直连 · 待命中"
        } else if antigravity.hasHealthyLog {
            badge = "本地只读 · 待命中"
        } else {
            badge = "未连接"
        }

        return OverviewAgentCardModel(
            source: .antigravity,
            displayName: "Antigravity",
            symbol: DevTaskSource.antigravity.symbolName,
            isConnected: antigravity.hasHealthyLog || bridge?.hasAnyUsage == true,
            isActive: isActive,
            needsAttention: needsAttention,
            statusBadge: badge,
            statusDetail: latestActive?.activities.last?.detail ?? latestActive?.title,
            ringTopProgress: topProg,
            ringBottomProgress: bottomProg,
            ringTopWarning: primarySlot.warning,
            ringBottomWarning: secondarySlot?.warning ?? false,
            primarySlot: primarySlot,
            secondarySlot: secondarySlot,
            stamp: bridge?.hasAnyUsage == true ? "插件直连" : (antigravity.hasHealthyLog ? "本地只读" : nil)
        )
    }

    private func makeClaudeCodeCard() -> OverviewAgentCardModel {
        let sessions = claudeCode.snapshot?.sessions ?? []
        let activeSessions = sessions.filter { [.running, .waitingForApproval, .waitingForInput].contains($0.phase(at: now)) }
        let needsAttention = activeSessions.contains { $0.phase(at: now) == .waitingForApproval || $0.phase(at: now) == .waitingForInput }
        let todayKey = DateCodec.day(now)
        let todayUsage = claudeCode.snapshot?.dailyTokenUsage.first(where: { $0.date == todayKey })
        let totalAll = (claudeCode.snapshot?.dailyTokenUsage ?? []).reduce(Int64(0)) { $0 + $1.effectiveTotalTokens }

        let primarySlot = OverviewMetricSlot(
            label: "今日 Token",
            value: todayUsage.map { AntigravityQuotaBridgeSnapshot.formatTokens($0.effectiveTotalTokens) } ?? "0",
            detail: todayUsage.map { "\($0.requests) 次请求 · 自动去重" } ?? (claudeCode.hasHealthyLog ? "今日暂无消耗" : "未检测到日志"),
            warning: false
        )
        let secondarySlot = OverviewMetricSlot(
            label: "累计日志",
            value: totalAll > 0 ? AntigravityQuotaBridgeSnapshot.formatTokens(totalAll) : "\(sessions.count) 会话",
            detail: sessions.first?.model ?? "本地只读统计",
            warning: false
        )

        let badge = needsAttention
            ? "等待交互确认"
            : (activeSessions.isEmpty ? (claudeCode.hasHealthyLog ? "已连接 · 待命中" : "未连接") : "\(activeSessions.count) 项任务运行中")

        return OverviewAgentCardModel(
            source: .claudeCode,
            displayName: "Claude Code",
            symbol: DevTaskSource.claudeCode.symbolName,
            isConnected: claudeCode.hasHealthyLog,
            isActive: !activeSessions.isEmpty,
            needsAttention: needsAttention,
            statusBadge: badge,
            statusDetail: activeSessions.first?.activities.last?.detail ?? activeSessions.first?.title,
            ringTopProgress: nil,
            ringBottomProgress: nil,
            ringTopWarning: false,
            ringBottomWarning: false,
            primarySlot: primarySlot,
            secondarySlot: secondarySlot,
            stamp: claudeCode.hasHealthyLog ? "~/.claude/projects" : nil
        )
    }

    private func makeGeminiCLICard() -> OverviewAgentCardModel {
        let sessions = geminiCLI.snapshot?.sessions ?? []
        let activeSessions = sessions.filter { [.running, .waitingForApproval, .waitingForInput].contains($0.phase(at: now)) }
        let needsAttention = activeSessions.contains { $0.phase(at: now) == .waitingForApproval || $0.phase(at: now) == .waitingForInput }
        let todayKey = DateCodec.day(now)
        let todayUsage = geminiCLI.snapshot?.dailyTokenUsage.first(where: { $0.date == todayKey })
        let totalAll = (geminiCLI.snapshot?.dailyTokenUsage ?? []).reduce(Int64(0)) { $0 + $1.effectiveTotalTokens }

        let primarySlot = OverviewMetricSlot(
            label: "今日 Token",
            value: todayUsage.map { AntigravityQuotaBridgeSnapshot.formatTokens($0.effectiveTotalTokens) } ?? "0",
            detail: todayUsage.map { "\($0.requests) 次响应 · 含缓存/思考" } ?? (geminiCLI.hasHealthyLog ? "今日暂无消耗" : "未检测到日志"),
            warning: false
        )
        let secondarySlot = OverviewMetricSlot(
            label: "累计日志",
            value: totalAll > 0 ? AntigravityQuotaBridgeSnapshot.formatTokens(totalAll) : "\(sessions.count) 会话",
            detail: todayUsage?.model ?? "本地只读统计",
            warning: false
        )

        let badge = needsAttention
            ? "等待你确认"
            : (activeSessions.isEmpty ? (geminiCLI.hasHealthyLog ? "已连接 · 待命中" : "未连接") : "\(activeSessions.count) 项任务运行中")

        return OverviewAgentCardModel(
            source: .geminiCLI,
            displayName: "Gemini CLI",
            symbol: DevTaskSource.geminiCLI.symbolName,
            isConnected: geminiCLI.hasHealthyLog,
            isActive: !activeSessions.isEmpty,
            needsAttention: needsAttention,
            statusBadge: badge,
            statusDetail: activeSessions.first?.activities.last?.detail ?? activeSessions.first?.title,
            ringTopProgress: nil,
            ringBottomProgress: nil,
            ringTopWarning: false,
            ringBottomWarning: false,
            primarySlot: primarySlot,
            secondarySlot: secondarySlot,
            stamp: geminiCLI.hasHealthyLog ? "~/.gemini/tmp" : nil
        )
    }

    private func makeCursorCard() -> OverviewAgentCardModel {
        let sessions = cursorMonitor.snapshot?.sessions ?? []
        let activeSessions = sessions.filter { [.running, .waitingForApproval, .waitingForInput].contains($0.phase(at: now)) }
        let primarySlot = OverviewMetricSlot(
            label: "活跃工作区",
            value: "\(activeSessions.count)",
            detail: activeSessions.first?.workspaceName ?? (cursorMonitor.hasHealthyLog ? "暂无活跃编辑" : "未检测到工作区"),
            warning: false
        )
        let secondarySlot = OverviewMetricSlot(
            label: "已发现工作区",
            value: "\(sessions.count)",
            detail: "只读状态元数据",
            warning: false
        )
        let badge = activeSessions.isEmpty
            ? (cursorMonitor.hasHealthyLog ? "已连接 · 静默中" : "未连接")
            : "工作区协作中"

        return OverviewAgentCardModel(
            source: .cursor,
            displayName: "Cursor",
            symbol: DevTaskSource.cursor.symbolName,
            isConnected: cursorMonitor.hasHealthyLog,
            isActive: !activeSessions.isEmpty,
            needsAttention: false,
            statusBadge: badge,
            statusDetail: activeSessions.first?.activities.last?.detail,
            ringTopProgress: nil,
            ringBottomProgress: nil,
            ringTopWarning: false,
            ringBottomWarning: false,
            primarySlot: primarySlot,
            secondarySlot: secondarySlot,
            stamp: cursorMonitor.hasHealthyLog ? "本地工作区" : nil
        )
    }

    private func quotaSlot(label: String, quota: SharedUsageSummary.Codex?) -> OverviewMetricSlot {
        guard let quota else {
            return OverviewMetricSlot(label: label, value: "—", detail: "等待上报", warning: false)
        }
        let pastReset = quota.resetsAt.map { $0 <= now } ?? false
        let detail: String
        if pastReset {
            detail = "等待重置新上报"
        } else if let reset = quota.resetsAt {
            detail = "预计 \(WorkspaceUsageLabel.time(reset, now: now)) 重置"
        } else {
            detail = "重置时间待上报"
        }
        let value = WorkspaceUsageLabel.percent(quota.remaining)
        return OverviewMetricSlot(
            label: label,
            value: pastReset ? "上次 \(value)" : value,
            detail: detail,
            warning: !pastReset && quota.remaining <= 20
        )
    }

    private func quotaProgress(_ quota: SharedUsageSummary.Codex?) -> Double? {
        guard let quota else { return nil }
        let pastReset = quota.resetsAt.map { $0 <= now } ?? false
        return pastReset ? nil : quota.remaining / 100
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
            : "已接入 \(label)"
        return (progress.statusSummary.taskDescription, detail, false, false)
    }
    #endif
}
