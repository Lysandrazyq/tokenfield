import SwiftUI
import UniformTypeIdentifiers
import UserNotifications
import TokenfieldCore

struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(CloudSyncService.self) private var cloud
    @Environment(FolderSyncService.self) private var folderSync
    @Environment(NotificationService.self) private var notifications
    @Environment(ExchangeRateStore.self) private var exchangeRates
    @Environment(AppUpdateService.self) private var updateService
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(macOS)
    @Environment(DynamicIslandPreferences.self) private var island
    @Environment(CodexMenuBarPreferences.self) private var menuBarPreferences
    @Environment(AgentVisibilityPreferences.self) private var agentVisibility
    @Environment(GitHubCardPublisherStore.self) private var githubCard
    @State private var selectingSyncFolder = false
    @State private var candidateSyncFolder: URL?
    @State private var confirmingSyncFolder = false
    @State private var syncPickerIssue: String?
    @State private var launchAndDock = MacLaunchAndDockManager.shared
    #endif
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage(AppLocalization.storageKey) private var appLanguage = "system"
    @AppStorage("features.billing-planning.enabled.v1") private var billingPlanningEnabled = true
    @State private var statusText: String?
    @Binding var editing: SettingsEditSession
    var onOpenModeWizard: () -> Void = {}
    private var draft: AppSettings { editing.draft }
    private var settingsChanged: Bool { editing.hasChanges }
    private enum Field: Hashable { case reminder, handle }
    @FocusState private var editingSettings: Field?

    var body: some View {
        Group {
            #if os(macOS)
            macStudioBody
            #else
            iosFormBody
            #endif
        }
        .localizedNavigationTitle("设置")
        #if os(macOS)
        .task {
            launchAndDock.refreshLaunchStatus()
        }
        #endif
        .onAppear { editing.receive(store.settings) }
        .onChange(of: store.settings) { _, value in editing.receive(value) }
        .onChange(of: appLanguage) { _, next in
            let targetCurrency: Currency = AppLocalization.isEnglish(preference: next) ? .usd : .cny
            if store.settings.displayCurrency != targetCurrency {
                _ = store.setDisplayCurrency(targetCurrency)
                editing.receive(store.settings)
            }
        }
    }

    // MARK: - macOS Balanced Two-Column Studio Settings

    #if os(macOS)
    private var macStudioBody: some View {
        ContinuumPageShell(
            eyebrow: "PREFERENCES · SYSTEM",
            title: "设置",
            subtitle: "外观与强调色、工作空间模式、Agent 监测与菜单栏胶囊"
        ) {
            if settingsChanged {
                Button("保存更改") { saveSettings() }
                    .buttonStyle(ContinuumGlassButtonStyle(prominent: true))
                    .accessibilityIdentifier("settings.save")
            }
            Button {
                island.previewIsland()
            } label: {
                Label(island.isNativeActive ? "预览灵动胶囊" : "启用灵动胶囊", systemImage: "sparkles.rectangle.stack")
            }
            .buttonStyle(ContinuumGlassButtonStyle(prominent: !island.isNativeActive))
            .accessibilityIdentifier("settings.dynamic-island.preview")
        } content: { width in
            let wide = width >= 760 && !typeSize.isAccessibilitySize
            VStack(alignment: .leading, spacing: 16) {
                AdaptiveColumns(wide: wide) {
                    VStack(spacing: 16) {
                        macAppearanceAndLaunchCard
                        macIslandAndMenuBarCard
                    }
                } trailing: {
                    VStack(spacing: 16) {
                        macAgentVisibilityCard
                        macUsageAndAlertsCard
                        macSyncAndBackupCard
                        if billingPlanningEnabled {
                            macCatalogAndReportCard
                        }
                    }
                }

                macCompactAboutBar
            }
        }
        .fileImporter(isPresented: $selectingSyncFolder, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
            do {
                syncPickerIssue = nil
                candidateSyncFolder = try result.get().first
                confirmingSyncFolder = candidateSyncFolder != nil
            } catch { syncPickerIssue = "暂时无法选择同步文件夹。" }
        }
        .confirmationDialog("连接账本同步文件夹？", isPresented: $confirmingSyncFolder, titleVisibility: .visible) {
            Button("连接并合并账本") {
                guard let candidateSyncFolder else { return }
                Task { await folderSync.connect(candidateSyncFolder, store: store) }
                self.candidateSyncFolder = nil
            }
            Button("取消", role: .cancel) { candidateSyncFolder = nil }
        } message: {
            Text("Tokenfield 会在「\(candidateSyncFolder?.lastPathComponent ?? "")」中合并账本与 Codex 额度摘要。请确认这是你自己的私有文件夹。")
        }
    }

    private var macAppearanceAndLaunchCard: some View {
        ContinuumCard(padding: 18, cornerRadius: 18) {
            SettingsCardHeader(title: "外观与启动", symbol: "paintbrush")
            CohesiveSegmentedBar(
                items: [
                    .init("system", title: "跟随系统", symbol: "circle.lefthalf.filled"),
                    .init("light", title: "浅色", symbol: "sun.max"),
                    .init("dark", title: "深色", symbol: "moon")
                ],
                selection: $appearance
            )
            .accessibilityIdentifier("settings.appearance")

            VStack(alignment: .leading, spacing: 6) {
                Text("应用语言")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                CohesiveSegmentedBar(
                    items: [
                        .init("system", title: "跟随系统", symbol: "globe"),
                        .init("zh-Hans", title: "简体中文"),
                        .init("en", title: "English")
                    ],
                    selection: $appLanguage
                )
                .accessibilityIdentifier("settings.language")
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("主题强调色")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if BrandThemeStore.shared.tone == .custom {
                        Text(BrandThemeStore.shared.customHex)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
                CohesiveSegmentedBar(
                    items: AppAccentTone.allCases.map { .init($0, title: $0.title, symbol: $0.symbol) },
                    selection: Binding(
                        get: { BrandThemeStore.shared.tone },
                        set: { BrandThemeStore.shared.tone = $0 }
                    )
                )
                .accessibilityIdentifier("settings.accent-tone")

                HStack(spacing: 8) {
                    ForEach(AppAccentSwatch.curated) { swatch in
                        let isPicked = BrandThemeStore.shared.tone == .custom
                            && BrandThemeStore.shared.customHex.caseInsensitiveCompare(swatch.hex) == .orderedSame
                        Button {
                            withAnimation(TokenfieldMotion.selection(reduceMotion: reduceMotion)) {
                                BrandThemeStore.shared.customHex = swatch.hex
                                BrandThemeStore.shared.tone = .custom
                            }
                        } label: {
                            Circle()
                                .fill(AppAccentTone.color(fromHex: swatch.hex))
                                .frame(width: 18, height: 18)
                                .overlay {
                                    Circle()
                                        .strokeBorder(Color.white.opacity(0.65), lineWidth: isPicked ? 2 : 0.6)
                                }
                                .overlay {
                                    if isPicked {
                                        Circle()
                                            .strokeBorder(AppAccentTone.color(fromHex: swatch.hex), lineWidth: 1.5)
                                            .padding(-2.5)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .help("\(swatch.name) (\(swatch.hex))")
                        .accessibilityLabel("自定义颜色：\(swatch.name)")
                    }
                    Spacer(minLength: 4)
                    ColorPicker(
                        "自选颜色",
                        selection: Binding(
                            get: { BrandThemeStore.shared.customColor },
                            set: { BrandThemeStore.shared.customColor = $0 }
                        ),
                        supportsOpacity: false
                    )
                    .labelsHidden()
                    .help("打开系统取色器，自由选择任意强调色")
                    .accessibilityIdentifier("settings.accent-custom-picker")
                    Text("自选")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 2)
                Text("液态玻璃透明度、对比度、动效与默认强调色已接入 macOS 系统「外观 / 辅助功能」实时调节")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("工作空间模式（可多选）")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("重开模式向导") {
                        onOpenModeWizard()
                    }
                    .buttonStyle(.plain)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(BrandPalette.accent)
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("账单与价格规划").font(.subheadline.weight(.medium))
                        Text("开启后展示订阅账本、费用对比、月度账单与多币种汇率统计")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 10)
                    Toggle("", isOn: Binding(
                        get: { billingPlanningEnabled },
                        set: { value in
                            withAnimation(TokenfieldMotion.selection(reduceMotion: reduceMotion)) {
                                billingPlanningEnabled = value
                            }
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .accessibilityIdentifier("settings.billing-planning.enabled")
                }
            }

            if billingPlanningEnabled {
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("统一显示币种").font(.subheadline.weight(.medium))
                        Spacer()
                        Button {
                            Task { await exchangeRates.refreshMultiCurrencyIfNeeded(force: true, apply: store.applyExchangeRates) }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .disabled(exchangeRates.isRefreshing)
                        .help("更新人民币 / 美元 / 日元参考汇率")
                    }
                    CohesiveSegmentedBar(
                        items: Currency.allCases.map { .init($0, title: $0.shortLabel) },
                        selection: Binding(
                            get: { store.settings.displayCurrency },
                            set: { currency in
                                _ = store.setDisplayCurrency(currency)
                                editing.receive(store.settings)
                            }
                        )
                    )
                    .accessibilityIdentifier("settings.display-currency")
                    Text("1 USD ≈ ¥\(store.settings.usdRate.formatted(.number.precision(.fractionLength(2)))) · 100 JPY ≈ ¥\((store.settings.jpyRate * 100).formatted(.number.precision(.fractionLength(2))))")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("不常驻 Dock 栏").font(.subheadline.weight(.medium))
                    Text("隐藏程序坞图标，仅在顶部菜单栏灵动胶囊运行（点击胶囊或应用随时打开主窗口）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 10)
                Toggle("", isOn: Binding(get: {
                    launchAndDock.hideDockIcon
                }, set: { hidden in
                    launchAndDock.hideDockIcon = hidden
                }))
                .labelsHidden()
                .toggleStyle(.switch)
                .accessibilityIdentifier("settings.hide-dock-icon")
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("开机自启（菜单栏胶囊）").font(.subheadline.weight(.medium))
                    Text(AppLocalization.localize(launchAndDock.launchStatusSummary))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 10)
                Toggle("", isOn: Binding(get: {
                    launchAndDock.isLaunchAtLoginEnabled
                }, set: { enabled in
                    Task { await launchAndDock.setLaunchAtLogin(enabled) }
                }))
                .labelsHidden()
                .toggleStyle(.switch)
                .disabled(launchAndDock.isUpdatingLaunch)
                .accessibilityIdentifier("settings.launch-at-login")
            }

            if launchAndDock.requiresSystemApproval {
                HStack {
                    Text("需要在系统登录项中允许开启").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("打开登录项设置") { launchAndDock.openSystemLoginItemsSettings() }
                        .buttonStyle(ContinuumGlassButtonStyle())
                }
            }
            if let launchIssue = launchAndDock.launchIssue {
                Label(launchIssue, systemImage: "exclamationmark.circle").font(.caption).foregroundStyle(.orange)
            }
        }
    }

    private var macAgentVisibilityCard: some View {
        ContinuumCard(padding: 18, cornerRadius: 18) {
            SettingsCardHeader(title: "显示的 Agent", symbol: "slider.horizontal.3")
            Text("单独开关要在实时进度、菜单栏胶囊、算力日历与快捷发送中显示的 AI 工具。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 10) {
                ForEach(DevTaskSource.allCases, id: \.self) { source in
                    HStack(spacing: 10) {
                        Image(systemName: source.symbolName)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(agentVisibility.isEnabled(source) ? BrandPalette.accent : .secondary)
                            .frame(width: 24, height: 24)
                            .background(
                                (agentVisibility.isEnabled(source) ? BrandPalette.accent : Color.secondary).opacity(0.11),
                                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                            )
                        VStack(alignment: .leading, spacing: 1) {
                            Text(source.displayName)
                                .font(.subheadline.weight(.medium))
                                .lineLimit(1)
                            Text(LocalizedStringKey(AgentVisibilityPreferences.subtitle(for: source)))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .layoutPriority(1)
                        Spacer(minLength: 8)
                        Toggle("", isOn: agentVisibility.binding(for: source))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .accessibilityIdentifier("settings.agent-visibility.\(source.rawValue)")
                    }
                }
            }
        }
    }

    private var macIslandAndMenuBarCard: some View {
        @Bindable var islandBind = island
        @Bindable var menuBind = menuBarPreferences
        return ContinuumCard(padding: 18, cornerRadius: 18) {
            SettingsCardHeader(title: "菜单栏灵动胶囊", symbol: "sparkles.rectangle.stack")

            HStack(spacing: 8) {
                ContinuumPulseDot(
                    color: island.isNativeActive ? BrandPalette.accent : Color.secondary.opacity(0.5),
                    active: island.isNativeActive,
                    dotSize: 6
                )
                Text(AppLocalization.localize(island.statusText))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(island.isNativeActive ? .primary : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                if !island.areSystemActivitiesEnabled {
                    Button("系统设置") { PlatformSettings.openNotifications(using: openURL) }
                        .buttonStyle(ContinuumGlassButtonStyle())
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            CohesiveSegmentedBar(
                items: DynamicIslandPreferences.Mode.allCases.map { .init($0, title: $0.shortTitle) },
                selection: $islandBind.mode
            )
            .accessibilityIdentifier("settings.dynamic-island.mode")

            Text(LocalizedStringKey(island.mode.detail))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            if island.mode == .menuBarCapsule || island.mode == .menuBarOnTask {
                HStack {
                    Text("灵动胶囊实时预览").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    Spacer()
                    Button("预览灵动胶囊") {
                        island.previewIsland()
                    }
                    .buttonStyle(ContinuumGlassButtonStyle())
                }
            } else {
                HStack {
                    Text("经典状态栏下拉布局").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    Spacer()
                    CohesiveSegmentedBar(
                        items: CodexMenuBarPreferences.Mode.allCases.map { .init($0, title: $0.title) },
                        selection: $menuBind.mode
                    )
                    .accessibilityIdentifier("settings.menu-bar.mode")
                }

                if menuBarPreferences.mode == .custom {
                    VStack(spacing: 6) {
                        ForEach(CodexMenuBarPreferences.Field.allCases, id: \.self) { field in
                            Toggle(field.title, isOn: Binding(get: {
                                menuBarPreferences.customFields.contains(field)
                            }, set: {
                                menuBarPreferences.set(field, visible: $0)
                            }))
                            .toggleStyle(.switch)
                            .disabled(menuBarPreferences.customFields == [field])
                            .accessibilityIdentifier("settings.menu-bar.\(field.rawValue)")
                        }
                    }
                }
            }
        }
    }

    private var macUsageAndAlertsCard: some View {
        ContinuumCard(padding: 18, cornerRadius: 18) {
            SettingsCardHeader(title: "通知与外部账单", symbol: "bell")
            VStack(spacing: 2) {
                NavigationLink(value: MacDetailRoute.codexApprovalReminders) {
                    SettingsLinkRow(title: "Codex 审批提醒", subtitle: "需要人工批准时发出 Mac 通知", symbol: "hand.raised")
                }.buttonStyle(.plain).accessibilityIdentifier("settings.codex-approval-reminders")

                if billingPlanningEnabled {
                    NavigationLink(value: MacDetailRoute.aiServicesUsage) {
                        SettingsLinkRow(title: "AI 组织账单", subtitle: "官方组织管理密钥与花费", symbol: "chart.bar.xaxis")
                    }.buttonStyle(.plain).accessibilityIdentifier("settings.ai-services-usage")
                }
            }

            Divider()

            HStack {
                Label("系统通知", systemImage: "bell.badge").font(.subheadline.weight(.medium))
                Spacer()
                if notifications.isEnabled {
                    Text("已开启 · \(notifications.pendingCount) 条待发")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(BrandPalette.accent)
                } else if notifications.authorization == .denied {
                    Button("前往系统设置") { PlatformSettings.openNotifications(using: openURL) }
                        .buttonStyle(ContinuumGlassButtonStyle())
                } else {
                    Button("开启通知") { Task { await notifications.request(backup: store.backup) } }
                        .buttonStyle(ContinuumGlassButtonStyle())
                        .accessibilityIdentifier("settings.notifications")
                }
            }

            HStack {
                Text("到期提前提醒（小时）").font(.subheadline)
                Spacer()
                TextField("24", value: $editing.draft.remindHours, format: .number)
                    .focused($editingSettings, equals: .reminder)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 76)
                    .accessibilityLabel("提前提醒小时数")
            }
            if let error = notifications.errorMessage { Text(error).font(.caption).foregroundStyle(.red) }
        }
    }

    private var macSyncAndBackupCard: some View {
        ContinuumCard(padding: 18, cornerRadius: 18) {
            SettingsCardHeader(title: "同步与备份", symbol: "externaldrive")
            if let folder = folderSync.folderName {
                LabeledContent("同步文件夹", value: folder).font(.subheadline)
            }
            Label(AppLocalization.localize(folderSync.detail), systemImage: "folder.badge.gearshape")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("settings.folder-sync.status")
            if let syncPickerIssue { Text(syncPickerIssue).font(.caption).foregroundStyle(.red) }

            HStack(spacing: 8) {
                Button(folderSync.folderName == nil ? "选择同步文件夹…" : "更换文件夹…") { selectingSyncFolder = true }
                    .buttonStyle(ContinuumGlassButtonStyle())
                    .disabled(folderSync.isSyncing)
                    .accessibilityIdentifier("settings.folder-sync.select")
                if folderSync.folderName != nil {
                    Button("立即检查") { Task { await folderSync.sync(store: store) } }
                        .buttonStyle(ContinuumGlassButtonStyle())
                        .disabled(folderSync.isSyncing)
                    Button("断开") { folderSync.disconnect() }
                        .buttonStyle(ContinuumGlassButtonStyle())
                        .disabled(folderSync.isSyncing)
                }
            }

            Divider()

            NavigationLink(value: MacDetailRoute.backupCenter(openImport: false)) {
                SettingsLinkRow(title: "备份与恢复中心", subtitle: "自动快照、恢复预览与 JSON 迁移", symbol: "externaldrive.badge.timemachine")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("settings.backup-center")

            Divider()

            NavigationLink(value: MacDetailRoute.githubCard) {
                SettingsLinkRow(
                    title: "GitHub 主页卡片",
                    subtitle: "5 工具每日 token SVG 卡片与本机 Git 推送（仅公开聚合数字）",
                    symbol: "chart.bar.doc.horizontal",
                    badge: githubCard.config.enabled ? "已开启" : nil
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("settings.github-card")
        }
    }

    private var macCatalogAndReportCard: some View {
        ContinuumCard(padding: 18, cornerRadius: 18) {
            SettingsCardHeader(title: "目录与月报", symbol: "tag")

            NavigationLink(value: MacDetailRoute.pricingCatalog) {
                SettingsLinkRow(title: "价格目录", subtitle: "查看或刷新本机模型与套餐参考价", symbol: "tag")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("settings.pricing")

            Divider()

            HStack {
                Text("月报署名").font(.subheadline)
                Spacer()
                TextField("选填，如 @你的昵称", text: $editing.draft.handle)
                    .focused($editingSettings, equals: .handle)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 200)
            }

            if settingsChanged {
                Button("保存设置") { saveSettings() }
                    .buttonStyle(ContinuumGlassButtonStyle(prominent: true))
                    .accessibilityIdentifier("settings.save")
            }
        }
    }

    /// Ultra-compact single-line footer replacing the verbose 4-row About card.
    private var macCompactAboutBar: some View {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.5.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "45"
        let readiness = AppDistributionReadiness(
            version: version,
            build: build,
            isDeveloperIDSigned: false,
            sparkleFeedConfigured: false
        )
        return HStack(spacing: 12) {
            Text("额度终端 \(version) (\(build))")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .help(readiness.channelSummary)

            Button {
                if let release = updateService.availableRelease, let url = URL(string: release.downloadURL) {
                    openURL(url)
                } else {
                    Task { await updateService.checkNow() }
                }
            } label: {
                switch updateService.state {
                case .checking:
                    HStack(spacing: 4) {
                        ProgressView().controlSize(.mini)
                        Text("检查中…")
                    }
                case .upToDate:
                    Label("已是最新", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(BrandPalette.signal)
                case .updateAvailable(let release):
                    Label("有新版 \(release.version) ↗", systemImage: "arrow.down.circle.fill")
                        .foregroundStyle(BrandPalette.accent)
                case .failed:
                    Label("重试检查", systemImage: "arrow.clockwise")
                        .foregroundStyle(.secondary)
                case .idle:
                    Label("检查更新", systemImage: "arrow.triangle.2.circlepath")
                        .foregroundStyle(BrandPalette.accent)
                }
            }
            .buttonStyle(.plain)
            .font(.caption.weight(.medium))
            .accessibilityIdentifier("settings.check-updates")

            Spacer()
            NavigationLink("使用指南", value: MacDetailRoute.gettingStartedGuide)
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("settings.guide")
            Text("·").font(.caption).foregroundStyle(.tertiary)
            NavigationLink("关于", value: MacDetailRoute.about)
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("settings.about")
            Text("·").font(.caption).foregroundStyle(.tertiary)
            NavigationLink("隐私", value: MacDetailRoute.privacy)
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("settings.privacy")
            Text("·").font(.caption).foregroundStyle(.tertiary)
            NavigationLink("免责声明", value: MacDetailRoute.disclaimer)
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("settings.disclaimer")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    #endif

    // MARK: - iOS Grouped Form Settings

    #if !os(macOS)
    private var iosFormBody: some View {
        Form {
            Section("外观与功能") {
                if typeSize.isAccessibilitySize { appearancePicker.pickerStyle(.menu) }
                else { appearancePicker.pickerStyle(.segmented) }
                Picker("主题强调色", selection: Binding(
                    get: { BrandThemeStore.shared.tone },
                    set: { BrandThemeStore.shared.tone = $0 }
                )) {
                    ForEach(AppAccentTone.allCases) { tone in
                        Text(tone.title).tag(tone)
                    }
                }
                .accessibilityIdentifier("settings.accent-tone")
                HStack(spacing: 10) {
                    ForEach(AppAccentSwatch.curated) { swatch in
                        let isPicked = BrandThemeStore.shared.tone == .custom
                            && BrandThemeStore.shared.customHex.caseInsensitiveCompare(swatch.hex) == .orderedSame
                        Button {
                            BrandThemeStore.shared.customHex = swatch.hex
                            BrandThemeStore.shared.tone = .custom
                        } label: {
                            Circle()
                                .fill(AppAccentTone.color(fromHex: swatch.hex))
                                .frame(width: 22, height: 22)
                                .overlay {
                                    if isPicked {
                                        Circle()
                                            .strokeBorder(Color.primary.opacity(0.65), lineWidth: 2)
                                            .padding(-2)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    ColorPicker(
                        "自选颜色",
                        selection: Binding(
                            get: { BrandThemeStore.shared.customColor },
                            set: { BrandThemeStore.shared.customColor = $0 }
                        ),
                        supportsOpacity: false
                    )
                    .labelsHidden()
                    .accessibilityIdentifier("settings.accent-custom-picker")
                }
                Toggle(isOn: $billingPlanningEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("账单与价格规划")
                        Text("关闭后隐藏账本、比价与月报，仅保留额度与提醒")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("settings.billing-planning.enabled")
                Button {
                    onOpenModeWizard()
                } label: {
                    Label("重开工作空间模式向导", systemImage: "slider.horizontal.3")
                }
                if billingPlanningEnabled {
                    Picker("统一显示币种", selection: Binding(
                        get: { store.settings.displayCurrency },
                        set: { currency in
                            _ = store.setDisplayCurrency(currency)
                            editing.receive(store.settings)
                        }
                    )) {
                        ForEach(Currency.allCases, id: \.self) { currency in
                            Text(currency.shortLabel).tag(currency)
                        }
                    }
                    .accessibilityIdentifier("settings.display-currency")
                }
            }
            Section {
                if billingPlanningEnabled {
                    NavigationLink { AIServicesUsageView() } label: {
                        Label("AI 组织账单", systemImage: "chart.bar.xaxis")
                    }.accessibilityIdentifier("settings.ai-services-usage")
                }
                HStack {
                    Label("通知", systemImage: "bell.badge")
                    Spacer()
                    if notifications.isEnabled {
                        Text("已开启").foregroundStyle(BrandPalette.accent)
                    } else if notifications.authorization == .denied {
                        Button("前往系统设置") { PlatformSettings.openNotifications(using: openURL) }
                            .modifier(SecondaryActionStyle())
                    } else {
                        Button("开启") { Task { await notifications.request(backup: store.backup) } }
                            .modifier(SecondaryActionStyle())
                            .accessibilityIdentifier("settings.notifications")
                    }
                }
                LabeledContent("提前提醒（小时）") {
                    TextField("24", value: $editing.draft.remindHours, format: .number)
                        .focused($editingSettings, equals: .reminder)
                        .nativeDecimalInput().labelsHidden().multilineTextAlignment(.trailing).frame(maxWidth: 100)
                        .accessibilityLabel("提前提醒小时数")
                }
                if let error = notifications.errorMessage { Text(error).font(.caption).foregroundStyle(.red) }
            } header: {
                SettingsSectionHeader(title: "额度与提醒", symbol: "bell")
            }

            if CloudSyncService.signedForCloudKit && folderSync.folderName == nil {
                CloudSyncSettingsSection(service: cloud, store: store)
            } else {
                FolderSyncSettingsSection(service: folderSync, store: store)
            }

            if billingPlanningEnabled {
                Section {
                    NavigationLink { PricingCatalogSettingsView(service: store.pricing) } label: {
                        Label("价格目录", systemImage: "tag")
                    }
                    .accessibilityIdentifier("settings.pricing")
                    TextField("月报署名（选填）", text: $editing.draft.handle).nativeNoCapitalization().focused($editingSettings, equals: .handle)
                    if settingsChanged {
                        Button("保存设置") { saveSettings() }
                            .accessibilityIdentifier("settings.save")
                    }
                } header: {
                    SettingsSectionHeader(title: "目录与月报", symbol: "chart.pie")
                }
            }

            Section {
                NavigationLink { BackupCenterView() } label: {
                    Label("备份与恢复", systemImage: "externaldrive.badge.timemachine")
                }.accessibilityIdentifier("settings.backup-center")
            } header: {
                SettingsSectionHeader(title: "同步与备份", symbol: "externaldrive")
            }

            Section("关于") {
                NavigationLink { GettingStartedGuide() } label: { Label("使用指南", systemImage: "book.closed") }
                    .accessibilityIdentifier("settings.guide")
                NavigationLink { AboutView() } label: { Label("关于应用", systemImage: "info.circle") }
                    .accessibilityIdentifier("settings.about")
                NavigationLink { PrivacyView() } label: { Label("数据隐私", systemImage: "hand.raised") }
                    .accessibilityIdentifier("settings.privacy")
            }
        }
        .nativeGroupedForm()
        .scrollContentBackground(.hidden)
        .background { AppBackdrop() }
        .nativeEditingBar(isEditing: editingSettings != nil) {
            Button { editingSettings = nil } label: { Image(systemName: "keyboard.chevron.compact.down") }
                .modifier(SecondaryActionStyle()).accessibilityLabel("收起键盘")
            Spacer()
            Button("完成") { editingSettings = nil; if settingsChanged { saveSettings() } }
                .modifier(PrimaryActionStyle())
        }
    }

    private var appearancePicker: some View {
        Group {
            Picker("显示模式", selection: $appearance) {
                Text("跟随系统").tag("system")
                Text("浅色").tag("light")
                Text("深色").tag("dark")
            }.accessibilityIdentifier("settings.appearance")
            Picker("应用语言", selection: $appLanguage) {
                Text("跟随系统").tag("system")
                Text("简体中文").tag("zh-Hans")
                Text("English").tag("en")
            }.accessibilityIdentifier("settings.language")
        }
    }
    #endif

    private func saveSettings() {
        var value = draft
        if exchangeRates.isAutomatic {
            value.usdRate = store.settings.usdRate
            value.jpyRate = store.settings.jpyRate
        }
        value.displayCurrency = store.settings.displayCurrency
        guard value.usdRate.isFinite, value.usdRate > 0, value.remindHours.isFinite, value.remindHours >= 0 else {
            store.errorMessage = "提前提醒小时数不能为负数。"; return
        }
        if store.updateSettings(value) { editing.acceptReplacement(store.settings); statusText = "设置已保存" }
    }
}
