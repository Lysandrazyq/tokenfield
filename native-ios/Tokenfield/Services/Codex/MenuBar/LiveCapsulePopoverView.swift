#if os(macOS)
import SwiftUI
import TokenfieldCore

/// Redesigned macOS 26/27 Menu Bar Popover:
/// - Control-Center / Widget scale typography (large, immediately readable, zero cramped 10pt text)
/// - Zero verbose step-by-step history logs
/// - Shows every concurrent active task clearly (Agent · Task · Current Progress · Elapsed · Jump to Window)
/// - Highlights pending approvals / admin privilege elevations at the top with one-click jump to the host app
struct LiveCapsulePopoverView: View {
    let model: LiveIslandStatusItemController.PopoverModel
    let onFocusHost: (DevTaskSource) -> Void
    let onSendPrompt: (DevTaskSource, String) -> AgentQuickDispatch.Outcome?
    let onOpenDashboard: () -> Void
    let onRefresh: () -> Void
    let onOpenSettings: () -> Void
    var onQuitApp: () -> Void = {}

    @AppStorage(AppLocalization.storageKey) private var appLanguage = "system"
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var activeSessions: [LiveIslandStatusItemController.SessionItem] {
        model.sessions.filter {
            [.running, .waitingForApproval, .waitingForInput].contains($0.phase) || $0.needsApprovalOrElevation
        }
    }

    private var attentionSessions: [LiveIslandStatusItemController.SessionItem] {
        activeSessions.filter { $0.needsApprovalOrElevation }
    }

    private var runningOnlySessions: [LiveIslandStatusItemController.SessionItem] {
        activeSessions.filter { !$0.needsApprovalOrElevation }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Top Summary Header
            headerBar

            // 1. Approval / Permission Elevation Spotlight (Highest Priority)
            if !attentionSessions.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(attentionSessions) { item in
                        attentionCard(item)
                    }
                }
            }

            // 2. All Concurrent Active Tasks (each task shown clearly, zero collapsed duplicates)
            if !runningOnlySessions.isEmpty {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(runningOnlySessions) { item in
                        activeTaskCard(item)
                    }
                }
            } else if attentionSessions.isEmpty {
                standbyCard
            }

            // 3. Compact High-Legibility Quota Strip
            if hasQuotaSection {
                Divider()
                quotaStrip
            }

            Divider()

            // 4. Footer Controls
            footerBar
        }
        .padding(18)
        .frame(width: 420)
        .environment(\.locale, AppLocalization.locale(for: appLanguage))
    }

    // MARK: - Header

    private var headerBar: some View {
        let count = activeSessions.count
        let hasAlert = !attentionSessions.isEmpty
        let tone: Color = hasAlert ? BrandPalette.warning : (count > 0 ? BrandPalette.accent : Color.secondary)

        return HStack(alignment: .center, spacing: 10) {
            ContinuumPulseDot(color: tone, active: count > 0, dotSize: 8)

            VStack(alignment: .leading, spacing: 2) {
                Text(headerTitle(count: count, hasAlert: hasAlert))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.primary)
                Text(AppLocalization.localize(count > 0 ? "点击任意任务可直接切到对应应用窗口" : "已连接 \(model.connectedSources)"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if count > 0 {
                Text("\(count) 项")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(tone)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(tone.opacity(0.14), in: Capsule())
            }
        }
    }

    private func headerTitle(count: Int, hasAlert: Bool) -> LocalizedStringKey {
        if hasAlert {
            return "有待审批或权限请求"
        }
        if count > 0 {
            return "正在并行处理任务"
        }
        return "所有智能体待命中"
    }

    // MARK: - Approval & Elevation Alert Card

    private func attentionCard(_ item: LiveIslandStatusItemController.SessionItem) -> some View {
        Button {
            onFocusHost(item.source)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 8) {
                    Image(systemName: item.isPrivilegeElevation ? "lock.shield.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(BrandPalette.warning)

                    Text(agentName(item.source))
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(BrandPalette.warning)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(BrandPalette.warning.opacity(0.15), in: Capsule())

                    Text(item.isPrivilegeElevation ? "请求管理员权限" : (item.phase == .waitingForApproval ? "等待审批" : "等待回复"))
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(BrandPalette.warning)

                    Spacer(minLength: 6)

                    HStack(spacing: 4) {
                        Text("去处理")
                        Image(systemName: "arrow.up.forward")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(BrandPalette.warning, in: Capsule())
                }

                Text(item.title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(AppLocalization.localize(item.permissionSummary ?? item.detail))
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(3)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                BrandPalette.warning.opacity(scheme == .dark ? 0.16 : 0.11),
                in: RoundedRectangle(cornerRadius: 15, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(BrandPalette.warning.opacity(0.45), lineWidth: 1.2)
            )
            .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(.plain)
        .help("点击直接切回 \(HostAppActivator.displayTargetName(for: item.source)) 审批或授权")
    }

    // MARK: - Running Task Card (Concise: Who · Task · Current Stage · Elapsed · Jump)

    private func activeTaskCard(_ item: LiveIslandStatusItemController.SessionItem) -> some View {
        Button {
            onFocusHost(item.source)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 8) {
                    Image(systemName: item.source.symbolName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(BrandPalette.accent)

                    Text(agentName(item.source))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(BrandPalette.accent)

                    Text("·")
                        .foregroundStyle(.tertiary)

                    Text(item.title)
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        if let elapsed = elapsedText(for: item, now: context.date) {
                            Text(elapsed)
                                .font(.system(size: 12.5, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                HStack(alignment: .center, spacing: 10) {
                    ContinuumWaveBars(color: BrandPalette.accent, active: true, barHeight: 12)

                    Text(AppLocalization.localize(item.detail))
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.86))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 6)

                    Image(systemName: "arrow.up.forward.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(BrandPalette.accent.opacity(0.85))
                }
            }
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color.primary.opacity(scheme == .dark ? 0.08 : 0.048),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(scheme == .dark ? 0.14 : 0.08), lineWidth: 0.8)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .help("点击切回 \(HostAppActivator.displayTargetName(for: item.source)) 窗口")
    }

    private var standbyCard: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(BrandPalette.accent.opacity(0.12))
                    .frame(width: 38, height: 38)
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(BrandPalette.accent)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("当前没有运行中的任务")
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(.primary)
                Text("有新任务或审批请求时，菜单栏会自动实时亮起提醒。")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.primary.opacity(scheme == .dark ? 0.07 : 0.04),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
    }

    // MARK: - Quota Strip

    private var hasQuotaSection: Bool {
        model.fiveHourRemaining != nil
            || model.weeklyRemaining != nil
            || (model.antigravityQuota?.hasAnyUsage == true)
    }

    private var quotaStrip: some View {
        let agyFive = model.antigravityQuota?.fiveHour?.isCurrent(at: Date()) == true ? model.antigravityQuota?.fiveHour : nil
        return HStack(spacing: 10) {
            if let five = model.fiveHourRemaining {
                quotaChip(
                    title: "Codex 5h",
                    value: "\(Int(five.rounded()))%",
                    warning: five <= 20
                )
            }
            if let weekly = model.weeklyRemaining {
                quotaChip(
                    title: "Codex 7d",
                    value: "\(Int(weekly.rounded()))%",
                    warning: weekly <= 20
                )
            }
            if let agyFive {
                quotaChip(
                    title: "AGY 5h",
                    value: "\(Int(agyFive.remainingPercent.rounded()))%",
                    warning: agyFive.remainingPercent <= 20
                )
            } else if let today = model.antigravityQuota?.todayUsage, today.effectiveTotalTokens > 0 {
                quotaChip(
                    title: "AGY 今日",
                    value: AntigravityQuotaBridgeSnapshot.formatTokens(today.effectiveTotalTokens),
                    warning: false
                )
            }
        }
    }

    private func quotaChip(title: String, value: String, warning: Bool) -> some View {
        let tone = warning ? BrandPalette.warning : BrandPalette.accent
        return VStack(alignment: .leading, spacing: 4) {
            Text(LocalizedStringKey(title))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 16, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(warning ? tone : .primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.primary.opacity(scheme == .dark ? 0.08 : 0.045),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: 8) {
            Button(action: onOpenDashboard) {
                Label("打开主界面", systemImage: "square.grid.2x2")
                    .font(.system(size: 13, weight: .semibold))
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)

            Spacer()

            Button(action: onRefresh) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .help("刷新状态与额度")

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .help("设置")

            Button(action: onQuitApp) {
                Image(systemName: "power")
                    .font(.system(size: 13, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .help("退出额度终端")
        }
    }

    // MARK: - Helpers

    private func agentName(_ source: DevTaskSource) -> String {
        switch source {
        case .antigravity: return "Antigravity"
        case .codex: return "Codex"
        case .claudeCode: return "Claude Code"
        case .geminiCLI: return "Gemini CLI"
        case .cursor: return "Cursor"
        }
    }

    private func elapsedText(for item: LiveIslandStatusItemController.SessionItem, now: Date) -> String? {
        guard let start = item.startedAt else { return nil }
        let sec = max(0, Int(now.timeIntervalSince(start)))
        if sec < 60 { return "\(sec)s" }
        let mins = sec / 60
        let rem = sec % 60
        if mins < 60 { return "\(mins)m \(rem)s" }
        return "\(mins / 60)h \(mins % 60)m"
    }
}
#endif
