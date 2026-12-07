#if os(macOS)
import SwiftUI
import TokenfieldCore

/// Standalone expanded popover view for the Menu Bar capsule (decoupled from controller in 2.0 Alpha).
struct LiveCapsulePopoverView: View {
    let model: LiveIslandStatusItemController.PopoverModel
    let onFocusHost: (DevTaskSource) -> Void
    let onSendPrompt: (DevTaskSource, String) -> AgentQuickDispatch.Outcome?
    let onOpenDashboard: () -> Void
    let onRefresh: () -> Void
    let onOpenSettings: () -> Void
    var onQuitApp: () -> Void = {}

    @AppStorage(AppLocalization.storageKey) private var appLanguage = "system"
    @State private var selectedTarget: DevTaskSource = .antigravity
    @State private var promptDraft = ""
    @State private var dispatchFeedback: String?

    private var focusedSession: LiveIslandStatusItemController.SessionItem? {
        model.displayedSession
    }

    private var effectiveTitle: String {
        focusedSession?.title ?? model.activeSessionTitle ?? model.sourceLabel
    }

    private var effectiveMeta: String {
        focusedSession?.meta ?? model.activeSessionMeta ?? model.subtitle
    }

    private var effectiveModule: String? {
        focusedSession?.module ?? model.activeModule
    }

    private var effectiveDetail: String? {
        focusedSession?.detail ?? model.activeDetail
    }

    private var effectiveSource: DevTaskSource? {
        focusedSession?.source ?? model.activeSource
    }

    private var effectiveSteps: [LiveIslandStatusItemController.StepItem] {
        if let focusedSession, !focusedSession.recentSteps.isEmpty {
            return focusedSession.recentSteps
        }
        return model.recentSteps
    }

    private var effectiveStepLabel: String {
        if let focusedSession {
            return AppLocalization.tr(DashboardTaskLabels.phase(focusedSession.phase))
        }
        return model.stepLabel
    }

    private var accent: Color {
        if let focusedSession {
            switch focusedSession.phase {
            case .waitingForApproval, .waitingForInput: return .orange
            default: return BrandPalette.accent
            }
        }
        switch model.phase {
        case .standby, .running, .completed: return BrandPalette.accent
        case .waitingForApproval, .waitingForInput: return .orange
        }
    }

    private var headerSymbol: String {
        if let focusedSession {
            switch focusedSession.phase {
            case .waitingForApproval: return "exclamationmark.circle.fill"
            case .waitingForInput: return "bubble.left.fill"
            case .completed: return "checkmark.circle.fill"
            default: return focusedSession.source.symbolName
            }
        }
        switch model.phase {
        case .standby: return "sparkles"
        case .completed: return "checkmark.circle.fill"
        case .waitingForApproval: return "exclamationmark.circle.fill"
        case .waitingForInput: return "bubble.left.fill"
        case .running:
            if model.sourceLabel.contains("Antigravity") { return "sparkles" }
            if model.sourceLabel.contains("Claude") { return "chevron.left.forwardslash.chevron.right" }
            if model.sourceLabel.contains("Gemini") { return "sparkle" }
            if model.sourceLabel.contains("Cursor") { return "cursorarrow.rays" }
            return "terminal"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            // Multi-Session Switcher Bar (Menu Bar 2.0)
            if model.sessions.count >= 2 {
                sessionSwitcherBar
            }

            // Current Session Header
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(accent.opacity(0.14))
                        .frame(width: 34, height: 34)
                    Image(systemName: headerSymbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(accent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(AppLocalization.localize(effectiveTitle))
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(AppLocalization.localize(sessionMetaLine(now: context.date)))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                Text(AppLocalization.localize(effectiveStepLabel))
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(accent.opacity(0.13), in: Capsule())
            }

            // Current Action Spotlight (exact module + what the current session is doing right now)
            if let module = effectiveModule, let detail = effectiveDetail {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        let isStandby = focusedSession.map { ![.running, .waitingForApproval, .waitingForInput].contains($0.phase) } ?? (model.phase == .standby)
                        Text(LocalizedStringKey(isStandby ? "最近执行模块" : "正在调用模块"))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                        Text(AppLocalization.localize(module))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(accent.opacity(0.12), in: Capsule())
                        Spacer(minLength: 4)
                        if let source = effectiveSource {
                            Button {
                                onFocusHost(source)
                            } label: {
                                HStack(spacing: 3) {
                                    Text("切到窗口")
                                    Image(systemName: "arrow.up.forward")
                                        .font(.system(size: 9, weight: .bold))
                                }
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(accent)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(accent.opacity(0.10), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .help("一键切回 \(HostAppActivator.displayTargetName(for: source)) 窗口")
                        }
                    }
                    Text(AppLocalization.localize(detail))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineLimit(3)
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            }

            // Detailed Current Session Step Timeline
            if !effectiveSteps.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    Text("当前会话执行轨迹")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(effectiveSteps.enumerated()), id: \.element.id) { idx, step in
                            HStack(alignment: .top, spacing: 9) {
                                VStack(spacing: 0) {
                                    Circle()
                                        .fill(idx == 0 ? accent : Color.primary.opacity(0.24))
                                        .frame(width: 6.5, height: 6.5)
                                        .padding(.top, 4)
                                    if idx < effectiveSteps.count - 1 {
                                        Rectangle()
                                            .fill(Color.primary.opacity(0.10))
                                            .frame(width: 1.5, height: 22)
                                    }
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(AppLocalization.localize(step.module))
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(idx == 0 ? accent : Color.secondary)
                                            .lineLimit(1)
                                        Spacer(minLength: 4)
                                        Text(step.timestamp.formatted(date: .omitted, time: .standard))
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(.tertiary)
                                    }
                                    Text(AppLocalization.localize(step.detail))
                                        .font(.caption)
                                        .foregroundStyle(idx == 0 ? Color.primary : Color.secondary)
                                        .lineLimit(2)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(.bottom, idx < effectiveSteps.count - 1 ? 7 : 0)
                            }
                        }
                    }
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            }

            // Quick Send Instruction to Selected Agent (2.0 Alpha)
            quickDispatchSection

            if let agyQuota = model.antigravityQuota, agyQuota.hasAnyUsage {
                Divider()
                antigravityQuotaSection(agyQuota, now: Date())
            }

            if model.fiveHourRemaining != nil || model.weeklyRemaining != nil {
                Divider()
                let weeklyExhausted = (model.weeklyRemaining ?? 100) <= 0
                if weeklyExhausted {
                    HStack(spacing: 10) {
                        Image(systemName: "clock.badge.exclamationmark")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Codex 7 天额度已用尽（0%）")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.primary)
                            if let reset = model.weeklyResetsAt {
                                Text("预计 \(WorkspaceUsageLabel.time(reset, now: Date())) 重置后恢复可用")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    HStack(spacing: 10) {
                        if let fiveHour = model.fiveHourRemaining {
                            quotaPill(title: "Codex 5 小时", remaining: fiveHour)
                        }
                        if let weekly = model.weeklyRemaining {
                            quotaPill(title: "Codex 周限额", remaining: weekly)
                        }
                    }
                }
            }

            if let budget = model.apiBudgetSummary,
               (budget.monthSpendCNY > 0 || (budget.directBalanceTotalCNY ?? 0) > 0) {
                apiBudgetMiniBar(budget)
            }

            Divider()

            HStack(spacing: 8) {
                Button(action: onOpenDashboard) {
                    Label("打开实时进度", systemImage: "waveform.path.ecg")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Spacer()

                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("刷新状态与额度")

                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("灵动胶囊与启动设置")

                Button(action: onQuitApp) {
                    Image(systemName: "power")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("退出额度终端")
            }
        }
        .padding(15)
        .frame(width: 388)
        .environment(\.locale, AppLocalization.locale(for: appLanguage))
        .onAppear {
            if let source = effectiveSource {
                selectedTarget = source
            }
        }
    }

    private var sessionSwitcherBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(model.sessions) { item in
                    let isSelected = focusedSession?.id == item.id
                    let isLive = [.running, .waitingForApproval, .waitingForInput].contains(item.phase)
                    let dotColor: Color = (item.phase == .waitingForApproval || item.phase == .waitingForInput)
                        ? .orange
                        : (isLive ? BrandPalette.accent : Color.secondary.opacity(0.45))
                    Button {
                        model.selectedSessionID = item.id
                        selectedTarget = item.source
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(dotColor)
                                .frame(width: 6, height: 6)
                            Text(shortAgentName(item.source))
                                .font(.caption2.weight(isSelected ? .semibold : .medium))
                            Text(item.title)
                                .font(.caption2)
                                .foregroundStyle(isSelected ? .primary : .secondary)
                                .lineLimit(1)
                                .frame(maxWidth: 92, alignment: .leading)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4.5)
                        .background(
                            isSelected ? BrandPalette.accent.opacity(0.14) : Color.primary.opacity(0.045),
                            in: Capsule()
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(isSelected ? BrandPalette.accent.opacity(0.35) : .clear, lineWidth: 0.8)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func apiBudgetMiniBar(_ budget: SharedUsageSummary.BudgetSummary) -> some View {
        let ratio = min(max(budget.monthSpendCNY / max(budget.monthlyLimitCNY, 1), 0), 1)
        let warn = budget.monthSpendCNY >= budget.monthlyLimitCNY || budget.projectedMonthEndCNY > budget.monthlyLimitCNY
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("API 月预算")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text("¥\(String(format: "%.1f", budget.monthSpendCNY)) / ¥\(Int(budget.monthlyLimitCNY.rounded()))")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(warn ? .orange : .primary)
            }
            Spacer(minLength: 6)
            if let balance = budget.directBalanceTotalCNY {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("直连余额")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text("¥\(String(format: "%.1f", balance))")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                }
            } else {
                Text("\(Int((ratio * 100).rounded()))%")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(warn ? .orange : BrandPalette.accent)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder
    private var quickDispatchSection: some View {
        let targets = model.enabledSources
        if !targets.isEmpty {
            let effectiveTarget = targets.contains(selectedTarget) ? selectedTarget : (targets.first ?? .antigravity)
            VStack(alignment: .leading, spacing: 7) {
                Text("快捷发送要求")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(targets, id: \.self) { source in
                            let selected = effectiveTarget == source
                            Button {
                                selectedTarget = source
                                dispatchFeedback = nil
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: source.symbolName)
                                        .font(.system(size: 9.5, weight: .semibold))
                                    Text(shortAgentName(source))
                                        .font(.system(size: 11, weight: selected ? .semibold : .medium))
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                                .foregroundStyle(selected ? BrandPalette.accent : Color.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    selected ? BrandPalette.accent.opacity(0.13) : Color.primary.opacity(0.045),
                                    in: Capsule()
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                HStack(spacing: 6) {
                    TextField(
                        AppLocalization.isEnglish(preference: appLanguage)
                            ? "Send a prompt to \(effectiveTarget.displayName)…"
                            : "给 \(effectiveTarget.displayName) 发送要求…",
                        text: $promptDraft
                    )
                        .textFieldStyle(.plain)
                        .font(.caption)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
                        )
                        .onSubmit {
                            selectedTarget = effectiveTarget
                            submitPrompt()
                        }

                    Button {
                        selectedTarget = effectiveTarget
                        submitPrompt()
                    } label: {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(
                                promptDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    ? Color.secondary.opacity(0.35)
                                    : BrandPalette.accent,
                                in: RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(promptDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .help("复制要求并切回 \(effectiveTarget.displayName) 窗口")
                }

                if let dispatchFeedback {
                    Text(dispatchFeedback)
                        .font(.caption2)
                        .foregroundStyle(BrandPalette.accent)
                        .lineLimit(1)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
    }

    private func submitPrompt() {
        let text = promptDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if let outcome = onSendPrompt(selectedTarget, text) {
            promptDraft = ""
            dispatchFeedback = outcome.message
        }
    }

    private func shortAgentName(_ source: DevTaskSource) -> String {
        switch source {
        case .antigravity: return "Antigravity"
        case .codex: return "Codex"
        case .claudeCode: return "Claude"
        case .geminiCLI: return "Gemini"
        case .cursor: return "Cursor"
        }
    }

    private func sessionMetaLine(now: Date) -> String {
        let base = effectiveMeta
        let isLive: Bool
        let startedAt: Date?
        if let focusedSession {
            isLive = [.running, .waitingForApproval, .waitingForInput].contains(focusedSession.phase)
            startedAt = focusedSession.startedAt
        } else {
            isLive = model.phase == .running || model.phase == .waitingForApproval || model.phase == .waitingForInput
            startedAt = model.activeSessionStartedAt
        }
        guard isLive, let startedAt else { return base }
        let elapsed = AppLocalization.localize(AgentSessionSummary.formatElapsedDuration(from: startedAt, to: now, prefix: "已运行"))
        return "\(base) · \(elapsed)"
    }

    private func antigravityQuotaSection(_ quota: AntigravityQuotaBridgeSnapshot, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(BrandPalette.accent)
                Text("Antigravity 额度消耗")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                if let modelName = quota.activeModel, !modelName.isEmpty {
                    Text(modelName)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Color.primary.opacity(0.055), in: Capsule())
                }
                Spacer(minLength: 4)
                Text("插件直连")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(BrandPalette.signal)
            }

            if quota.fiveHour != nil || quota.weekly != nil {
                HStack(spacing: 10) {
                    if let five = quota.fiveHour {
                        antigravityWindowPill(title: "AGY 5 小时", window: five, now: now)
                    }
                    if let week = quota.weekly {
                        antigravityWindowPill(title: "AGY 周限额", window: week, now: now)
                    }
                }
            }

            let sessionTokens = quota.currentSession?.effectiveTotalTokens ?? 0
            let todayTokens = quota.todayUsage?.effectiveTotalTokens ?? 0
            let todayRequests = quota.todayUsage?.requests ?? 0
            if sessionTokens > 0 || todayTokens > 0 {
                HStack(spacing: 8) {
                    if sessionTokens > 0 {
                        Text(AppLocalization.localize("本轮 \(AntigravityQuotaBridgeSnapshot.formatTokens(sessionTokens)) tok"))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    if todayTokens > 0 {
                        Text(AppLocalization.localize("今日 \(AntigravityQuotaBridgeSnapshot.formatTokens(todayTokens)) tok · \(todayRequests) 次"))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    if let updatedAt = quota.updatedAt {
                        Text(WorkspaceUsageLabel.time(updatedAt, now: now))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }

    private func antigravityWindowPill(title: String, window: AntigravityQuotaWindow, now: Date) -> some View {
        let current = window.isCurrent(at: now)
        let used = min(max(window.usedPercent, 0), 100)
        let remaining = min(max(window.remainingPercent, 0), 100)
        let low = current && remaining <= 20
        let barColor: Color = !current ? Color.secondary.opacity(0.45) : (low ? .orange : accent)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(LocalizedStringKey(title))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 2)
                Text(AppLocalization.localize(current ? "已耗 \(Int(used.rounded()))%" : "上次 \(Int(used.rounded()))%"))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(low ? .orange : (current ? .primary : .secondary))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.10))
                    Capsule().fill(barColor).frame(width: max(4, geo.size.width * used / 100))
                }
            }
            .frame(height: 4)
            HStack(spacing: 4) {
                Text(AppLocalization.localize("剩 \(Int(remaining.rounded()))%"))
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(low ? .orange : .secondary)
                Spacer(minLength: 2)
                if let reset = window.resetsAt {
                    Text(AppLocalization.localize(current ? "\(WorkspaceUsageLabel.time(reset, now: now)) 重置" : "待刷新"))
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func quotaPill(title: String, remaining: Double) -> some View {
        let clamped = min(max(remaining, 0), 100)
        let color: Color = clamped <= 20 ? .orange : accent
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(LocalizedStringKey(title))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(clamped.rounded()))%")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(color)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.10))
                    Capsule().fill(color).frame(width: max(4, geo.size.width * clamped / 100))
                }
            }
            .frame(height: 4)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
#endif
