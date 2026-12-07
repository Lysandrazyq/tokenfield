#if os(iOS)
import SwiftUI
import TokenfieldCore
import UIKit

struct MobileQuotaView: View {
    enum SectionMode: String, CaseIterable, Identifiable {
        case quota = "额度速览"
        case heatmap = "热力图"
        var id: String { rawValue }
    }

    @Environment(AppStore.self) private var store
    @Environment(FolderSyncService.self) private var sync
    @Environment(NotificationService.self) private var notifications
    @Environment(\.openURL) private var openURL
    @AppStorage("mobile-usage-reminders") private var remindersEnabled = false

    @State private var selectedSection: SectionMode = .quota
    @State private var showingPromptSheet = false

    let onShowSettings: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Picker("额度模块", selection: $selectedSection) {
                    ForEach(SectionMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("mobile-usage.section-picker")

                TimelineView(.periodic(from: .now, by: 30)) { context in
                    switch selectedSection {
                    case .quota:
                        quotaOverviewSection(now: context.date)
                    case .heatmap:
                        mobileHeatmapSection(now: context.date)
                    }
                }
            }
            .frame(maxWidth: 660)
            .padding(.horizontal, NativeLayoutMetrics.pageInset)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
        }
        .refreshable { await refresh() }
        .background { AppBackdrop() }
        .accessibilityIdentifier("mobile-usage")
        .localizedNavigationTitle("额度")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { Task { await refresh() } } label: {
                    if sync.isSyncing { ProgressView() }
                    else { Label("刷新额度", systemImage: "arrow.clockwise") }
                }
                .disabled(sync.folderName == nil || sync.isSyncing)
                .accessibilityLabel(sync.isSyncing ? "正在刷新额度" : "刷新额度")
                .accessibilityIdentifier("mobile-usage.refresh")
            }
        }
        .task { await refresh() }
        .onChange(of: remindersEnabled) { _, enabled in
            Task { await notifications.refreshMobileUsage(sync.sharedUsage, enabled: enabled, requestPermission: enabled) }
        }
        .sheet(isPresented: $showingPromptSheet) {
            AISubscriptionPromptSheet()
        }
    }

    private func refresh() async { await sync.sync(store: store) }

    // MARK: - Quota Overview

    @ViewBuilder
    private func quotaOverviewSection(now: Date) -> some View {
        if sync.folderName == nil {
            NativeCard {
                VStack(alignment: .leading, spacing: 10) {
                    Label("尚未连接 Mac 同步文件夹", systemImage: "folder")
                        .font(.headline)
                    Text("在设置中选择与 Mac 共用的 iCloud Drive 文件夹，即可查看实时双弧额度与恢复提醒。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Button("前往设置连接", action: onShowSettings)
                        .buttonStyle(.borderedProminent)
                }
            }
            dualArcSummaryCard(usage: sync.sharedUsage, weeklyExhausted: false, now: now)
        } else {
            dashboard(now: now)
        }
    }

    private func dashboard(now: Date) -> some View {
        let usage = sync.sharedUsage
        let syncLabel = sync.lastSynced.map { "手机同步 \(WorkspaceUsageLabel.time($0, now: now))" }
        let weeklyExhausted = usage.codexWeekly.map { ($0.resetsAt.map { $0 > now } ?? true) && $0.remaining <= 0 } ?? false

        return VStack(alignment: .leading, spacing: 14) {
            PhoneQuotaLayout(hasCodex: usage.codex != nil || usage.codexWeekly != nil,
                             hasGateway: false, syncLabel: syncLabel) {
                if weeklyExhausted {
                    WorkspaceQuotaReadout(title: "Codex 7 天剩余（已用尽）", reading: usage.codexWeekly, now: now, prominent: true)
                        .accessibilityIdentifier("mobile-usage.codex.weekly")
                } else {
                    WorkspaceQuotaReadout(title: "5 小时剩余", reading: usage.codex, now: now, prominent: true)
                        .accessibilityIdentifier("mobile-usage.codex.five-hour")
                }
            } weekly: {
                if !weeklyExhausted {
                    WorkspaceQuotaReadout(title: "7 天剩余", reading: usage.codexWeekly, now: now, prominent: true)
                        .accessibilityIdentifier("mobile-usage.codex.weekly")
                }
            } budget: {
                EmptyView()
            } balances: {
                EmptyView()
            } reminders: {
                reminders
            }

            dualArcSummaryCard(usage: usage, weeklyExhausted: weeklyExhausted, now: now)
        }
    }

    // MARK: - 12-Week Heatmap

    private func mobileHeatmapSection(now: Date) -> some View {
        let localHeatmap = QuotaHeatmapEngine.build(observations: [], usages: store.usage, weeks: 12, now: now)
        let syncedHeatmap = sync.sharedUsage.heatmap
        let useSynced = syncedHeatmap != nil && !(syncedHeatmap!.levels.isEmpty)
        let activeDays = useSynced ? syncedHeatmap!.activeDaysCount : localHeatmap.activeDaysCount
        let streakDays = useSynced ? syncedHeatmap!.currentStreakDays : localHeatmap.currentStreakDays
        let peakHour = useSynced ? syncedHeatmap!.peakHourLabel : localHeatmap.peakHourLabel
        let displayLevels = useSynced ? syncedHeatmap!.levels : localHeatmap.cells.map(\.level)

        return VStack(alignment: .leading, spacing: 14) {
            NativeCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        HStack(spacing: 6) {
                            Text("近 12 周用量热力图").font(.subheadline.weight(.bold))
                            if useSynced {
                                Text("Mac 同步")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(BrandPalette.accent)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(BrandPalette.accent.opacity(0.14), in: Capsule())
                            }
                        }
                        Spacer()
                        Text("活跃 \(activeDays) 天 · 连续 \(streakDays) 天")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }

                    let columns = Array(repeating: GridItem(.flexible(minimum: 10), spacing: 3), count: 12)
                    LazyVGrid(columns: columns, spacing: 3) {
                        ForEach(Array(displayLevels.enumerated()), id: \.offset) { _, level in
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(mobileHeatColor(level))
                                .frame(height: 12)
                        }
                    }

                    if let peak = peakHour {
                        Text("高频时段：\(peak)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func mobileHeatColor(_ level: Int) -> Color {
        switch level {
        case 1: return BrandPalette.accent.opacity(0.24)
        case 2: return BrandPalette.accent.opacity(0.46)
        case 3: return BrandPalette.accent.opacity(0.72)
        case 4...: return BrandPalette.accent
        default: return Color.primary.opacity(0.08)
        }
    }

    // MARK: - Dual Arc Summary

    private func dualArcSummaryCard(usage: SharedUsageSummary, weeklyExhausted: Bool, now: Date) -> some View {
        let agyAccounts = store.accounts.filter {
            $0.provider == "gemini"
                || $0.name.localizedCaseInsensitiveContains("antigravity")
                || $0.name.localizedCaseInsensitiveContains("gemini")
        }
        let fiveAcc = agyAccounts.first { $0.resetKind == .hours }
        let weekAcc = agyAccounts.first { $0.weeklyResetAnchor != nil || $0.resetKind == .weekly }
        let agy5 = fiveAcc.flatMap { Schedule.nextReset($0, now: now) }
        let agy7 = weekAcc.flatMap { Schedule.nextWeeklyReset($0, now: now) }

        return NativeCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("双周期 5h / 7d 速览").font(.subheadline.weight(.bold))
                    Spacer()
                    Button("设置 Antigravity") { showingPromptSheet = true }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(BrandPalette.accent)
                }

                HStack(spacing: 12) {
                    SplitQuotaArcRing(
                        topProgress: weeklyExhausted ? nil : usage.codex.map { $0.remaining / 100 },
                        bottomProgress: usage.codexWeekly.map { $0.remaining / 100 },
                        topTint: weeklyExhausted ? Color.secondary.opacity(0.4) : BrandPalette.accent,
                        bottomTint: weeklyExhausted ? .orange : BrandPalette.accent,
                        size: 46,
                        lineWidth: 4.5,
                        centerSymbol: nil,
                        centerTint: Color.primary.opacity(0.22)
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Codex").font(.caption.weight(.bold))
                        Text("5h \(weeklyExhausted ? "待周重置" : (usage.codex.map { WorkspaceUsageLabel.percent($0.remaining) } ?? "--"))")
                            .font(.caption2.monospacedDigit())
                        Text("7d \(usage.codexWeekly.map { WorkspaceUsageLabel.percent($0.remaining) } ?? "--")")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(weeklyExhausted ? .orange : .secondary)
                    }

                    Spacer(minLength: 8)

                    Button {
                        showingPromptSheet = true
                    } label: {
                        HStack(spacing: 10) {
                            SplitQuotaArcRing(
                                topProgress: agy5.map { min(max($0.timeIntervalSince(now) / ((fiveAcc?.resetHours ?? 5) * 3600), 0), 1) },
                                bottomProgress: agy7.map { min(max($0.timeIntervalSince(now) / (7 * 86400), 0), 1) },
                                topTint: BrandPalette.accent,
                                bottomTint: BrandPalette.accent,
                                size: 46,
                                lineWidth: 4.5,
                                centerSymbol: "sparkles",
                                centerTint: BrandPalette.accent.opacity(0.85)
                            )
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Antigravity").font(.caption.weight(.bold)).foregroundStyle(.primary)
                                Text("5h \(agy5.map { Schedule.countdown($0, now: now) } ?? "未设")")
                                    .font(.caption2.monospacedDigit()).foregroundStyle(.primary)
                                Text("7d \(agy7.map { Schedule.countdown($0, now: now) } ?? "未设")")
                                    .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var reminders: some View {
        NativeCard {
            Toggle(isOn: $remindersEnabled) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("额度恢复可用提醒").font(.subheadline.weight(.semibold))
                    Text("仅在受限窗口全部重置、额度真正恢复可用时通知你。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("mobile-usage.reminders")
            if remindersEnabled && notifications.authorization == .denied {
                Button("打开系统通知设置") { PlatformSettings.openNotifications(using: openURL) }
            }
            if let issue = notifications.mobileUsageReminderIssue {
                Label(issue, systemImage: "exclamationmark.circle")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}
#endif
