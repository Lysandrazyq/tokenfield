import SwiftUI
import TokenfieldCore
#if os(macOS)
import AppKit
#endif

struct RootView: View {
    @Environment(AppStore.self) private var store
    @Environment(NotificationService.self) private var notifications
    @Environment(CloudSyncService.self) private var cloud
    @Environment(FolderSyncService.self) private var folderSync
    @Environment(ExchangeRateStore.self) private var exchangeRates
    @Environment(BackupCenterStore.self) private var backupCenter
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(macOS)
    @Environment(CodexMonitorStore.self) private var codexMonitor
    @Environment(AntigravityMonitorStore.self) private var antigravityMonitor
    @Environment(ClaudeCodeMonitorStore.self) private var claudeCodeMonitor
    @Environment(GeminiCLIMonitorStore.self) private var geminiCLIMonitor
    @Environment(CursorMonitorStore.self) private var cursorMonitor
    @Environment(TelemetryHub.self) private var telemetryHub
    @Environment(CodexQuotaAlertStore.self) private var quotaAlerts
    @Environment(CodexQuotaResetReminderStore.self) private var quotaResetReminders
    @Environment(CodexQuotaHistoryStore.self) private var quotaHistory
    @State private var codexFocusRequest = 0
    @State private var codexAlertsRequest = 0
    @State private var codexTrendsRequest = 0
    @State private var navigationForward = true
    @State private var detailPath: [MacDetailRoute] = []
    @State private var walkthroughStep: Int? = nil
    @Namespace private var sidebarRail
    #endif
    @State private var tab = 0
    @State private var settingsEditing = SettingsEditSession()
    @State private var newAccount: Account?
    @AppStorage("experience.welcome.completed.v1") private var welcomeCompleted = false
    @AppStorage("experience.onboarding.mac.v1.completed") private var macOnboardingCompleted = false
    @AppStorage("experience.welcome.test.completed.v1") private var testWelcomeCompleted = false
    @AppStorage("features.billing-planning.enabled.v1") private var billingPlanningEnabled = true
    @State private var checkedWelcome = false
    @State private var showingWelcome = false
    @State private var addAfterWelcome = false
    #if os(iOS)
    @AppStorage("mobile-usage-reminders") private var mobileUsageReminders = false
    #endif

    var body: some View {
        navigation
        .task { prepareWelcome() }
        #if DEBUG && os(macOS)
        .onAppear {
            if Bundle.main.bundleIdentifier == "space.lysandra.quotakeeper.localrun",
               let raw = ProcessInfo.processInfo.environment["TOKENFIELD_PREVIEW_TAB"],
               let initialTab = Int(raw) {
                tab = initialTab
            }
        }
        #endif
        .task { await refreshExchangeRate() }
        #if os(macOS)
        .task {
            if codexMonitor.isExplicitlyDisconnected {
                quotaResetReminders.updateContext(quota: nil, directory: nil, healthy: false, disconnected: true)
            }
            async let codexRestore: Void = codexMonitor.restore()
            async let agyRestore: Void = antigravityMonitor.restore()
            async let claudeRestore: Void = claudeCodeMonitor.restore()
            async let geminiRestore: Void = geminiCLIMonitor.restore()
            async let cursorRestore: Void = cursorMonitor.restore()
            _ = await (codexRestore, agyRestore, claudeRestore, geminiRestore, cursorRestore)
            autoImportLocalAccountsIfDetected()
            await quotaResetReminders.refresh()
        }
        .onChange(of: codexMonitor.hasHealthyLog) { _, _ in autoImportLocalAccountsIfDetected() }
        .onChange(of: antigravityMonitor.hasHealthyLog) { _, _ in autoImportLocalAccountsIfDetected() }
        .onChange(of: claudeCodeMonitor.hasHealthyLog) { _, _ in autoImportLocalAccountsIfDetected() }
        .onChange(of: codexMonitor.accountUsage.codex?.observedAt) { _, _ in autoImportLocalAccountsIfDetected() }
        .task {
            if notifications.codexNavigation.hasPendingRequest { openCodexQuota() }
        }
        .onChange(of: notifications.codexNavigation.revision) { _, _ in openCodexQuota() }
        #endif
        #if os(iOS)
        #if DEBUG && targetEnvironment(simulator)
        .task {
            let arguments = ProcessInfo.processInfo.arguments
            guard arguments.contains("--ui-testing") else { return }
            if arguments.contains("--schedule-quota-test-notification") {
                await notifications.scheduleMobileQuotaTestNotification()
            }
            if arguments.contains("--quota-layout-fixture") { await connectQuotaLayoutFixture() }
        }
        #endif
        .onChange(of: notifications.mobileUsageNavigation, initial: true) { _, request in
            if request > 0 { tab = 4 }
        }
        .onChange(of: folderSync.sharedUsage) { _, usage in
            Task { await notifications.refreshMobileUsage(usage, enabled: mobileUsageReminders) }
        }
        .onChange(of: folderSync.folderName) { old, new in
            if old != new && new == nil {
                Task { await notifications.refreshMobileUsage(.init(), enabled: false) }
            }
        }
        #endif
        .sheet(isPresented: $showingWelcome, onDismiss: {
            rememberWelcomeDismissal()
            if addAfterWelcome {
                addAfterWelcome = false
                newAccount = .blank(catalog: store.catalog)
            }
        }) {
            WelcomeView(onAddAccount: { finishWelcome(addAccount: true) }, onDismiss: { finishWelcome(addAccount: false) })
        }
        .sheet(item: $newAccount) { AccountEditor(account: $0) }
        .task {
            if CloudSyncService.signedForCloudKit && folderSync.folderName == nil { await cloud.start(store: store) }
            else { await folderSync.start(store: store) }
        }
        .task { await backupCenter.start(store: store) }
        .task(id: store.revision) { await notifications.refresh(backup: store.backup) }
        .onChange(of: store.revision) { _, _ in
            Task { await cloud.localDataChanged(store: store) }
            Task { await folderSync.sync(store: store) }
            Task { await backupCenter.observe(store: store) }
        }
        .onChange(of: backupCenter.lastRestoreRevision) { _, revision in
            if revision != nil { settingsEditing.acceptReplacement(store.settings) }
        }
        .onChange(of: scenePhase) { _, phase in
            #if os(macOS)
            codexMonitor.setForeground(phase == .active)
            antigravityMonitor.setForeground(phase == .active)
            claudeCodeMonitor.setForeground(phase == .active)
            geminiCLIMonitor.setForeground(phase == .active)
            cursorMonitor.setForeground(phase == .active)
            #endif
            if phase == .active {
                prepareWelcome()
                Task { await refreshExchangeRate() }
                Task {
                    await notifications.refresh(backup: store.backup)
                    #if os(macOS)
                    await quotaAlerts.refresh()
                    await quotaResetReminders.refresh()
                    await quotaHistory.refresh()
                    #endif
                    await cloud.syncNow(store: store)
                    await folderSync.sync(store: store)
                    #if os(iOS)
                    if folderSync.folderName != nil {
                        await notifications.refreshMobileUsage(folderSync.sharedUsage, enabled: mobileUsageReminders)
                    }
                    #endif
                    await backupCenter.refresh()
                }
            }
        }
        .onChange(of: billingPlanningEnabled) { _, enabled in
            if !enabled && (tab == 1 || tab == 2) {
                tab = 0
            }
        }
        .alert("需要处理", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })) {
            Button("知道了", role: .cancel) { store.errorMessage = nil }
        } message: { Text(store.errorMessage ?? "") }
    }

    @ViewBuilder private var navigation: some View {
        #if os(macOS)
        NavigationSplitView {
            macSidebar
                .navigationSplitViewColumnWidth(min: 204, ideal: 224, max: 272)
        } detail: {
            ZStack {
                ContinuumCanvasBackdrop()
                NavigationStack(path: $detailPath) {
                    ZStack {
                        let pageTransition = TokenfieldMotion.stageTransition(forward: navigationForward, reduceMotion: reduceMotion)
                        switch tab {
                        case 1 where billingPlanningEnabled:
                            CompareView()
                                .transition(pageTransition)
                        case 2 where billingPlanningEnabled:
                            ReportView()
                                .transition(pageTransition)
                        case 3:
                            SettingsView(
                                editing: $settingsEditing,
                                onOpenModeWizard: { showingWelcome = true }
                            )
                            .transition(pageTransition)
                        case 4:
                            CodexDashboard(focusRequest: codexFocusRequest, alertsRequest: codexAlertsRequest, trendsRequest: codexTrendsRequest)
                                .transition(pageTransition)
                        default:
                            HomeView(
                                onShowReport: { navigateTo(2) },
                                onShowCompare: { navigateTo(1) },
                                onShowSettings: { navigateTo(3) },
                                onShowCodex: { navigateTo(4) },
                                onShowTrends: { notifications.codexNavigation.openTrends() }
                            )
                            .transition(pageTransition)
                        }
                    }
                    .animation(TokenfieldMotion.page(reduceMotion: reduceMotion), value: tab)
                    .navigationDestination(for: MacDetailRoute.self) { route in
                        macDetailDestination(route)
                    }
                }
                .modifier(TransparentWindowToolbarModifier())
                .tint(BrandPalette.accent)
                .safeAreaInset(edge: .bottom) {
                    if let stepIndex = walkthroughStep {
                        macWalkthroughBar(stepIndex: stepIndex)
                            .padding(.horizontal, 24)
                            .padding(.bottom, 16)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .animation(TokenfieldMotion.page(reduceMotion: reduceMotion), value: walkthroughStep)
        }
        .navigationSplitViewStyle(.balanced)
        .background { MainWindowConfiguration().frame(width: 0, height: 0).accessibilityHidden(true) }
        .focusedSceneValue(\.navigateDestination, { navigateTo($0) })
        .focusedSceneValue(\.newAccountAction, billingPlanningEnabled ? { newAccount = .blank(catalog: store.catalog) } : nil)
        .environment(\.tokenfieldJumpToTab, { target in
            navigateTo(target)
        })
        .environment(\.tokenfieldStartWalkthrough, { startStep in
            startWalkthrough(at: startStep)
        })
        #else
        TabView(selection: $tab) {
            NavigationStack {
                HomeView(onShowReport: { tab = 2 }, onShowCompare: { tab = 1 }, onShowSettings: { tab = 3 }, onShowCodex: { tab = 4 })
            }
                .tabItem { Label("概览", systemImage: "square.grid.2x2") }.tag(0)
            NavigationStack { MobileQuotaView(onShowSettings: { tab = 3 }) }
                .tabItem { Label("额度", systemImage: "gauge.with.dots.needle.50percent") }.tag(4)
            if billingPlanningEnabled {
                NavigationStack { CompareView() }
                    .tabItem { Label("比价", systemImage: "chart.bar.xaxis") }.tag(1)
                NavigationStack { ReportView() }
                    .tabItem { Label("月报", systemImage: "doc.richtext") }.tag(2)
            }
            NavigationStack { SettingsView(editing: $settingsEditing, onOpenModeWizard: { showingWelcome = true }) }
                .tabItem { Label("设置", systemImage: "gearshape") }.tag(3)
        }
        #endif
    }

    #if os(macOS)
    private static let macTabSpine = [0, 4, 1, 2, 3]

    private var allowedMacTabs: [Int] {
        var allowed = [0, 4]
        if billingPlanningEnabled { allowed.append(contentsOf: [1, 2]) }
        allowed.append(3)
        return allowed
    }

    private func navigateTo(_ target: Int) {
        let allowed = allowedMacTabs
        let normalized = allowed.contains(target) ? target : 0
        if !detailPath.isEmpty {
            withAnimation(TokenfieldMotion.page(reduceMotion: reduceMotion)) {
                detailPath.removeAll()
            }
        }
        guard normalized != tab else { return }
        let currentIndex = Self.macTabSpine.firstIndex(of: tab) ?? 0
        let targetIndex = Self.macTabSpine.firstIndex(of: normalized) ?? 0
        navigationForward = targetIndex >= currentIndex
        withAnimation(TokenfieldMotion.page(reduceMotion: reduceMotion)) {
            tab = normalized
        }
    }

    private struct WalkthroughStepInfo {
        let title: String
        let detail: String
        let targetTab: Int
        let symbol: String
    }

    private var activeWalkthroughSteps: [WalkthroughStepInfo] {
        var steps: [WalkthroughStepInfo] = [
            .init(title: "实时进度与双弧额度", detail: "在此连接本机 Agent，一眼查看 5h / 7d 剩余额度与正在运行的任务。", targetTab: 4, symbol: "waveform.path.ecg")
        ]
        if billingPlanningEnabled {
            steps.append(.init(title: "概览与订阅账本", detail: "添加常用 AI 订阅或按量账户，自动按统一币种汇总月度花费。", targetTab: 0, symbol: "square.grid.2x2"))
        }
        steps.append(.init(title: "个性化外观与 GitHub 卡片", detail: "在这里自定义主题强调色、单独开关 5 种 Agent、配置菜单栏胶囊与 GitHub 主页卡片。", targetTab: 3, symbol: "gearshape"))
        return steps
    }

    private func startWalkthrough(at index: Int) {
        let steps = activeWalkthroughSteps
        guard !steps.isEmpty else { return }
        let clamped = min(max(index, 0), steps.count - 1)
        walkthroughStep = clamped
        navigateTo(steps[clamped].targetTab)
    }

    @ViewBuilder
    private func macWalkthroughBar(stepIndex: Int) -> some View {
        let steps = activeWalkthroughSteps
        if stepIndex < steps.count {
            let step = steps[stepIndex]
            let isLast = stepIndex == steps.count - 1
            HStack(spacing: 14) {
                Image(systemName: step.symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(BrandPalette.accent)
                    .frame(width: 34, height: 34)
                    .background(BrandPalette.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text("分步指南 · 第 \(stepIndex + 1) / \(steps.count) 步")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(BrandPalette.accent)
                        Text(LocalizedStringKey(step.title))
                            .font(.subheadline.weight(.semibold))
                    }
                    Text(LocalizedStringKey(step.detail))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 8)

                if stepIndex > 0 {
                    Button("上一步") {
                        startWalkthrough(at: stepIndex - 1)
                    }
                    .buttonStyle(ContinuumGlassButtonStyle())
                }

                Button(isLast ? "完成引导" : "下一步") {
                    if isLast {
                        walkthroughStep = nil
                    } else {
                        startWalkthrough(at: stepIndex + 1)
                    }
                }
                .buttonStyle(ContinuumGlassButtonStyle(prominent: true))

                Button {
                    walkthroughStep = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .help("关闭引导")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: 780)
            .continuumGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    @ViewBuilder
    private func macDetailDestination(_ route: MacDetailRoute) -> some View {
        switch route {
        case .codexApprovalReminders:
            CodexApprovalReminderSettings()
        case .aiServicesUsage:
            AIServicesUsageView()
        case .backupCenter(let openImport):
            BackupCenterView(openImportOnAppear: openImport)
        case .githubCard:
            GitHubCardSettingsView()
        case .pricingCatalog:
            PricingCatalogSettingsView(service: store.pricing)
        case .pricingSources:
            PricingSourcesView(catalog: store.catalog)
        case .gettingStartedGuide:
            GettingStartedGuide()
        case .about:
            AboutView()
        case .privacy:
            PrivacyView()
        case .disclaimer:
            DisclaimerView(catalog: store.catalog)
        }
    }

    private var macSidebar: some View {
        let progress = telemetryHub.progress
        return VStack(alignment: .leading, spacing: 0) {
            sidebarBrandHeader
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 16)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    sidebarSection("工作台") {
                        ContinuumSidebarItem(
                            title: "概览",
                            symbol: "square.grid.2x2",
                            shortcut: "⌘1",
                            badgeText: (billingPlanningEnabled && !store.accounts.isEmpty) ? "\(store.accounts.count)" : nil,
                            livePulse: false,
                            isSelected: tab == 0,
                            namespace: sidebarRail
                        ) { navigateTo(0) }

                        ContinuumSidebarItem(
                            title: "实时进度",
                            symbol: "waveform.path.ecg",
                            shortcut: "⌘2",
                            badgeText: progress.isActive ? "\(progress.totalActiveCount)" : nil,
                            livePulse: progress.isActive,
                            isSelected: tab == 4,
                            namespace: sidebarRail
                        ) { navigateTo(4) }
                            .accessibilityIdentifier("sidebar.live-progress")
                    }

                    if billingPlanningEnabled {
                        sidebarSection("账本与测算") {
                            ContinuumSidebarItem(
                                title: "费用对比",
                                symbol: "chart.bar.xaxis",
                                shortcut: "⌘3",
                                badgeText: nil,
                                livePulse: false,
                                isSelected: tab == 1,
                                namespace: sidebarRail
                            ) { navigateTo(1) }

                            ContinuumSidebarItem(
                                title: "月度账单",
                                symbol: "doc.richtext",
                                shortcut: "⌘4",
                                badgeText: nil,
                                livePulse: false,
                                isSelected: tab == 2,
                                namespace: sidebarRail
                            ) { navigateTo(2) }
                        }
                    }

                    sidebarSection("偏好") {
                        ContinuumSidebarItem(
                            title: "设置",
                            symbol: "gearshape",
                            shortcut: "⌘,",
                            badgeText: nil,
                            livePulse: false,
                            isSelected: tab == 3,
                            namespace: sidebarRail
                        ) { navigateTo(3) }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            }

            Spacer(minLength: 8)
            sidebarLiveDock(progress: progress)
                .padding(.horizontal, 12)
                .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var sidebarBrandHeader: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(BrandPalette.control.opacity(0.16))
                    .frame(width: 30, height: 30)
                Image(systemName: "square.stack.3d.up.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(BrandPalette.accent)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("额度终端")
                    .font(.system(size: 14, weight: .bold))
                Text("TOKENFIELD")
                    .font(.system(size: 9.5, weight: .semibold, design: .default))
                    .tracking(1.0)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private func sidebarSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(LocalizedStringKey(title))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.bottom, 2)
            content()
        }
    }

    private func sidebarLiveDock(progress: DevLiveProgressSnapshot) -> some View {
        let isActive = progress.isActive
        let accent: Color = {
            switch progress.activeTaskState?.phase {
            case .waitingForApproval, .waitingForInput: return .orange
            case .running, .none: return BrandPalette.accent
            }
        }()
        return Button { navigateTo(4) } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    ContinuumPulseDot(color: isActive ? accent : Color.secondary.opacity(0.5), active: isActive, dotSize: 6.5)
                    Group {
                        if isActive {
                            Text(LocalizedStringKey(progress.sourceHeadline))
                        } else {
                            Text("实时联动就绪")
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    Spacer(minLength: 4)
                    if isActive {
                        ContinuumWaveBars(color: accent, active: progress.activeTaskState?.phase == .running, barHeight: 10)
                    } else {
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                Group {
                    if isActive {
                        Text(LocalizedStringKey(progress.activityStepLabel))
                    } else if telemetryHub.connectedSourcesLabel.isEmpty {
                        Text("等待接入开发软件")
                    } else {
                        Text("已连接 \(telemetryHub.connectedSourcesLabel)")
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .continuumGlass(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .cohesiveInteractive(cornerRadius: 14)
        .animation(TokenfieldMotion.interactive(reduceMotion: reduceMotion), value: isActive)
    }

    private var dockIdleSummary: String {
        let label = telemetryHub.connectedSourcesLabel
        return label.isEmpty ? "等待接入开发软件" : "已连接 \(label)"
    }

    private func autoImportLocalAccountsIfDetected() {
        guard billingPlanningEnabled else { return }
        let codexDetected = codexMonitor.hasHealthyLog
            || (codexMonitor.snapshot?.sessions.isEmpty == false)
            || codexMonitor.accountUsage.codex != nil
            || codexMonitor.accountUsage.codexWeekly != nil
        let agyDetected = antigravityMonitor.hasHealthyLog
            || (antigravityMonitor.snapshot?.sessions.isEmpty == false)
        let claudeDetected = claudeCodeMonitor.hasHealthyLog
            || (claudeCodeMonitor.snapshot?.sessions.isEmpty == false)
        store.autoImportDetectedLocalAccounts(
            codexDetected: codexDetected,
            antigravityDetected: agyDetected,
            claudeCodeDetected: claudeDetected
        )
    }

    private func openCodexQuota() {
        let navigation = notifications.codexNavigation
        guard navigation.hasPendingRequest else { return }
        if navigation.alertsSheetVisible && navigation.destination == .alerts {
            navigation.markHandled()
            return
        }
        // Preserve drafts owned by the current screen. Replay after the user ends the sheet.
        guard navigation.alertsSheetVisible || !NSApp.windows.contains(where: { $0.attachedSheet != nil }) else { return }
        if navigation.destination == .settings || navigation.destination == .dispatch {
            navigateTo(3)
            navigation.markHandled()
            return
        }
        navigateTo(4)
        if navigation.destination == .alerts { codexAlertsRequest &+= 1 }
        else if navigation.destination == .trends { codexTrendsRequest &+= 1 }
        else { codexFocusRequest &+= 1 }
        navigation.markHandled(prepareAlerts: navigation.destination == .alerts, prepareTrends: navigation.destination == .trends,
                               prepareQuota: navigation.destination == .quota)
    }
    #endif

    #if DEBUG && targetEnvironment(simulator)
    private func connectQuotaLayoutFixture() async {
        let folder = URL.temporaryDirectory.appendingPathComponent("TokenfieldQuotaFixture", isDirectory: true)
        let writer = UUID(uuidString: "b6db9df3-6041-4088-917c-97637659e461")!
        let now = Date()
        let month = now.formatted(.iso8601.year().month().dateSeparator(.dash))
        let gateway = SharedUsageSummary.Gateway(month: month, deepSeek: 1.25, claude: 12.75, limit: 100, observedAt: now, accounts: [
            "deepseek": .init(wallet: true, balance: 20.50, remaining: nil, today: 0.35),
            "claude": .init(wallet: false, balance: nil, remaining: 8.75, today: 1.40, resets: [
                "5h": now.addingTimeInterval(7200)
            ])
        ], daily: [
            .init(date: month + "-01", deepSeek: 0.35, claude: 1.40),
            .init(date: month + "-02", deepSeek: 0.90, claude: 11.35),
        ])
        let usage = SharedUsageSummary(gateway: gateway,
            codex: .init(remaining: 1, resetsAt: now.addingTimeInterval(3600), observedAt: now),
            codexWeekly: .init(remaining: 76.5, resetsAt: now.addingTimeInterval(3 * 86_400), observedAt: now))
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FolderSyncExchange(folder: folder, writer: writer).publish([], usage: usage)
            await folderSync.connect(folder, store: store)
        } catch {
            assertionFailure("Quota UI fixture failed: \(error)")
        }
    }
    #endif

    private func prepareWelcome() {
        guard !checkedWelcome else { return }
        let arguments = ProcessInfo.processInfo.arguments
        let testing = arguments.contains("--ui-testing")
        if testing && arguments.contains("--reset-onboarding") { testWelcomeCompleted = false }
        guard !(testing && arguments.contains("--skip-onboarding")) else {
            checkedWelcome = true
            return
        }
        #if os(macOS)
        if MacLaunchAndDockManager.isSilentBackgroundLaunch() && !NSApp.isActive {
            return
        }
        checkedWelcome = true
        if testing {
            showingWelcome = WelcomePolicy.shouldPresent(
                backup: store.backup,
                completed: testWelcomeCompleted,
                hasLoadError: store.errorMessage != nil
            )
            if !showingWelcome && store.errorMessage == nil && !testWelcomeCompleted {
                rememberWelcomeDismissal()
            }
        } else {
            showingWelcome = !macOnboardingCompleted && store.errorMessage == nil
        }
        #else
        checkedWelcome = true
        showingWelcome = WelcomePolicy.shouldPresent(backup: store.backup,
            completed: testing ? testWelcomeCompleted : welcomeCompleted, hasLoadError: store.errorMessage != nil)
        if !showingWelcome && store.errorMessage == nil && !(testing ? testWelcomeCompleted : welcomeCompleted) {
            rememberWelcomeDismissal()
        }
        #endif
    }

    private func refreshExchangeRate() async {
        guard billingPlanningEnabled, !ProcessInfo.processInfo.arguments.contains("--ui-testing") else { return }
        await exchangeRates.refreshMultiCurrencyIfNeeded(apply: store.applyExchangeRates)
    }

    private func finishWelcome(addAccount: Bool) {
        rememberWelcomeDismissal()
        showingWelcome = false
        #if os(macOS)
        if addAccount { newAccount = .blank(catalog: store.catalog) }
        #else
        addAfterWelcome = addAccount
        #endif
    }

    private func rememberWelcomeDismissal() {
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            testWelcomeCompleted = true
        } else {
            welcomeCompleted = true
            #if os(macOS)
            macOnboardingCompleted = true
            #endif
        }
    }
}

#if os(macOS)
private struct ContinuumSidebarItem: View {
    let title: String
    let symbol: String
    let shortcut: String
    let badgeText: String?
    let livePulse: Bool
    let isSelected: Bool
    let namespace: Namespace.ID
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    if isSelected {
                        Capsule(style: .continuous)
                            .fill(BrandPalette.accent)
                            .frame(width: 3, height: 16)
                            .matchedGeometryEffect(id: "sidebar-active-spine", in: namespace)
                    } else {
                        Color.clear.frame(width: 3, height: 16)
                    }
                }

                Image(systemName: symbol)
                    .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? BrandPalette.accent : Color.secondary)
                    .frame(width: 18)

                Text(LocalizedStringKey(title))
                    .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.84))

                Spacer(minLength: 4)

                if livePulse {
                    ContinuumPulseDot(color: BrandPalette.accent, active: true, dotSize: 6)
                }

                if let badgeText {
                    Text(badgeText)
                        .font(.system(size: 10.5, weight: .semibold, design: .default))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? BrandPalette.accent : Color.secondary)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(
                            (isSelected ? BrandPalette.accent.opacity(0.14) : Color.primary.opacity(0.07)),
                            in: Capsule()
                        )
                } else if isHovered {
                    Text(shortcut)
                        .font(.system(size: 10, weight: .medium, design: .default))
                        .foregroundStyle(.tertiary)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if isSelected {
                    if #available(macOS 26.0, *) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(BrandPalette.accent.opacity(scheme == .dark ? 0.16 : 0.10))
                            .glassEffect(.regular.tint(BrandPalette.accent.opacity(0.18)).interactive(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .matchedGeometryEffect(id: "sidebar-active-bg", in: namespace)
                    } else {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(BrandPalette.accent.opacity(scheme == .dark ? 0.20 : 0.12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(BrandPalette.accent.opacity(scheme == .dark ? 0.28 : 0.18), lineWidth: 0.75)
                            )
                            .matchedGeometryEffect(id: "sidebar-active-bg", in: namespace)
                    }
                } else if isHovered {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.primary.opacity(scheme == .dark ? 0.08 : 0.055))
                }
            }
            .offset(x: !isSelected && isHovered && !reduceMotion ? 2 : 0)
            .animation(TokenfieldMotion.selection(reduceMotion: reduceMotion), value: isSelected)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(TokenfieldMotion.interactive(reduceMotion: reduceMotion)) {
                isHovered = hovering
            }
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
#endif

struct AppBackdrop: View {
    var body: some View {
        ContinuumCanvasBackdrop()
    }
}

#if os(macOS)
enum MacDetailRoute: Hashable {
    case codexApprovalReminders
    case aiServicesUsage
    case backupCenter(openImport: Bool = false)
    case githubCard
    case pricingCatalog
    case pricingSources
    case gettingStartedGuide
    case about
    case privacy
    case disclaimer
}

private struct TransparentWindowToolbarModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        } else {
            content
        }
    }
}
#endif

private struct JumpToTabKey: EnvironmentKey {
    static let defaultValue: ((Int) -> Void)? = nil
}

private struct StartWalkthroughKey: EnvironmentKey {
    static let defaultValue: ((Int) -> Void)? = nil
}

extension EnvironmentValues {
    var tokenfieldJumpToTab: ((Int) -> Void)? {
        get { self[JumpToTabKey.self] }
        set { self[JumpToTabKey.self] = newValue }
    }

    var tokenfieldStartWalkthrough: ((Int) -> Void)? {
        get { self[StartWalkthroughKey.self] }
        set { self[StartWalkthroughKey.self] = newValue }
    }
}
