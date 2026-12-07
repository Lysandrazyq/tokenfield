import SwiftUI
import TokenfieldCore

private enum HomeSheet: Identifiable {
    case account(Account)
    case expiry(Expiry)
    case aiPrompt
    case guide
    var id: String {
        switch self {
        case .account(let value): return "account-\(value.id)"
        case .expiry(let value): return "expiry-\(value.id)"
        case .aiPrompt: return "ai-prompt"
        case .guide: return "guide"
        }
    }
}

struct HomeView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sheet: HomeSheet?
    @State private var selectedAccountID: Int?
    @State private var feedback: String?
    @State private var feedbackTask: Task<Void, Never>?
    @AppStorage("features.billing-planning.enabled.v1") private var billingPlanningEnabled = true
    @Namespace private var serviceRail
    #if os(macOS)
    @Environment(AgentVisibilityPreferences.self) private var agentVisibility
    @State private var showingBackupImport = false
    #endif
    var onShowReport: () -> Void = { }
    var onShowCompare: () -> Void = { }
    var onShowSettings: () -> Void = { }
    var onShowCodex: (() -> Void)? = nil
    var onShowTrends: (() -> Void)? = nil
    var onShowDispatch: (() -> Void)? = nil

    private var focus: Account? {
        if let selectedAccountID, let account = store.accounts.first(where: { $0.id == selectedAccountID }) { return account }
        return store.accounts.filter { $0.billing == .subscription }.sorted {
            $0.monthlyCost == $1.monthlyCost ? $0.id < $1.id : $0.monthlyCost > $1.monthlyCost
        }.first ?? store.accounts.first
    }

    var body: some View {
        Group {
            if billingPlanningEnabled {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    overviewStage(now: context.date)
                }
            } else {
                overviewStage(now: Date())
            }
        }
        .localizedNavigationTitle("概览").nativeInlineTitle()
        #if os(macOS)
        .navigationDestination(isPresented: $showingBackupImport) {
            BackupCenterView(openImportOnAppear: true)
        }
        #else
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if billingPlanningEnabled {
                    Button { sheet = .account(.blank(catalog: store.catalog)) } label: {
                        Label("添加服务", systemImage: "plus")
                    }.accessibilityIdentifier("home.add-account")
                }
            }
            ToolbarItem(placement: .secondaryAction) {
                Button { sheet = .guide } label: { Label("使用指南", systemImage: "questionmark.circle") }
                    .accessibilityIdentifier("home.guide")
            }
        }
        #endif
        .safeAreaInset(edge: .bottom) {
            if let feedback {
                UsageFeedback(text: feedback)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                    .transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .bottom)).combined(with: .scale(scale: 0.96)))
            }
        }
        .sheet(item: $sheet) { destination in
            switch destination {
            case .account(let account): AccountEditor(account: account)
            case .expiry(let expiry): ExpiryEditor(expiry: expiry)
            case .aiPrompt: AISubscriptionPromptSheet()
            case .guide:
                NavigationStack {
                    GettingStartedGuide(onDone: { sheet = nil }).toolbar {
                        #if os(macOS)
                        ToolbarItem(placement: .cancellationAction) { Button("完成") { sheet = nil }.accessibilityIdentifier("guide.done") }
                        #endif
                    }
                }.nativeEditorSize(height: 740)
            }
        }
        .onDisappear { feedbackTask?.cancel(); feedback = nil }
    }

    @ViewBuilder
    private func overviewStage(now: Date) -> some View {
        #if os(macOS)
        ContinuumPageShell(
            eyebrow: "WORKSPACE · OVERVIEW",
            title: "概览",
            subtitle: macSubtitle
        ) {
            Button { sheet = .guide } label: {
                Label("指南", systemImage: "book.closed")
            }
            .buttonStyle(ContinuumGlassButtonStyle())
            .accessibilityIdentifier("home.guide")

            if billingPlanningEnabled {
                Button { sheet = .account(.blank(catalog: store.catalog)) } label: {
                    Label("添加服务", systemImage: "plus")
                }
                .buttonStyle(ContinuumGlassButtonStyle(prominent: true))
                .accessibilityIdentifier("home.add-account")
            }
        } content: { width in
            pageContent(now: now, width: width)
        }
        #else
        ExperiencePage { width in
            pageContent(now: now, width: width)
        }
        #endif
    }

    #if os(macOS)
    private var macSubtitle: String {
        let count = max(1, agentVisibility.enabledSources.count)
        guard billingPlanningEnabled else {
            return "实时监测 \(count) 个智能体与近 12 周消耗热力图"
        }
        let spend = SpendPresentation(backup: store.backup, catalog: store.catalog)
        if store.accounts.isEmpty {
            return "实时监测 \(count) 个智能体 · 订阅账本已开启"
        }
        return "实时监测 \(count) 个智能体 · 本月估算支出 \(spend.totalMoney)"
    }
    #endif

    private func pageContent(now: Date, width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            if let onShowCodex {
                HomeWorkspace(now: now, width: width, onOpenQuota: onShowCodex,
                              onOpenTrends: onShowTrends, onOpenDispatch: onShowDispatch)
            }
            if billingPlanningEnabled {
                HStack {
                    Text("订阅账本")
                        .font(.title3.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { sheet = .aiPrompt } label: {
                        Label("AI 提示词导入", systemImage: "sparkles")
                            .font(.subheadline.weight(.medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(BrandPalette.accent)
                    .padding(.trailing, store.accounts.isEmpty ? 0 : 12)
                    if !store.accounts.isEmpty {
                        Button(action: onShowReport) {
                            HStack(spacing: 4) {
                                Text("查看月报")
                                Image(systemName: "arrow.up.right").font(.caption2.weight(.bold))
                            }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(BrandPalette.accent)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("home.report")
                    }
                }
                if let account = focus {
                    overview(compact: width < 720 || typeSize.isAccessibilitySize)
                        .continuumScrollBand()
                    AdaptiveColumns(wide: width >= 720 && !typeSize.isAccessibilitySize) {
                        VStack(spacing: 20) {
                            if store.accounts.count > 1 { serviceSwitcher }
                            FocusAccountCard(account: account, now: now, edit: { sheet = .account(account) }, onFeedback: showFeedback)
                                .id(account.id)
                                .transition(TokenfieldMotion.stageTransition(forward: true, reduceMotion: reduceMotion))
                                .continuumScrollBand()
                            #if os(iOS)
                            recentUsageCard
                            #endif
                            otherAccounts
                                .continuumScrollBand()
                        }
                        .animation(TokenfieldMotion.interactive(reduceMotion: reduceMotion), value: account.id)
                    } trailing: {
                        VStack(spacing: 20) {
                            timeline(now: now)
                                .continuumScrollBand()
                            spendCard
                                .continuumScrollBand()
                            if store.usage.isEmpty { gettingStarted.continuumScrollBand() }
                            completedExpiries
                        }
                    }
                } else {
                    #if os(macOS)
                    MacEmptyLedger(onAdd: { sheet = .account(.blank(catalog: store.catalog)) },
                                   onCompare: onShowCompare, onImport: { showingBackupImport = true })
                        .continuumScrollBand()
                    timeline(now: now)
                        .continuumScrollBand()
                    completedExpiries
                    #else
                    AdaptiveColumns(wide: width >= 720 && !typeSize.isAccessibilitySize) {
                        VStack(spacing: 20) { emptyCard }
                    } trailing: {
                        VStack(spacing: 20) {
                            gettingStarted
                            timeline(now: now)
                            completedExpiries
                        }
                    }
                    #endif
                }
            }
        }
    }

    #if os(iOS)
    @ViewBuilder private var recentUsageCard: some View {
        let rows = store.usage.sorted {
            ($0.day, $0.id) > ($1.day, $1.id)
        }.prefix(3)
        if !rows.isEmpty {
            ContinuumCard {
                SectionHeading(title: "最近用量记录")
                ForEach(rows) { row in
                    let name = store.accounts.first { $0.id == row.accountId }?.name
                    LabeledContent(name ?? "服务用量", value: "\(row.day) · \(row.intensity.usageTitle) \(row.count) 次")
                        .font(.subheadline)
                }
            }
        }
    }
    #endif

    private func overview(compact: Bool) -> some View {
        let spend = SpendPresentation(backup: store.backup, catalog: store.catalog)
        let today = store.usage.filter { $0.day == DateCodec.day(Date()) }.reduce(0) { partial, item in
            let sum = partial.addingReportingOverflow(item.count)
            return sum.overflow ? Int.max : sum.partialValue
        }
        return ContinuumCard(padding: 20, cornerRadius: 20) {
            if compact {
                VStack(alignment: .leading, spacing: 14) {
                    overviewAmount(spend)
                    Divider()
                    HStack {
                        Label("\(store.accounts.count) 个服务", systemImage: "rectangle.stack")
                        Spacer()
                        Text("今天记下 \(today) 次").monospacedDigit().modifier(NativeNumericFeedback())
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            } else {
                HStack(alignment: .center, spacing: 24) {
                    overviewAmount(spend)
                    Spacer(minLength: 16)
                    HStack(spacing: 22) {
                        SummaryMetric(title: "正在管理", value: "\(store.accounts.count) 个服务", symbol: "rectangle.stack")
                            .frame(width: 136)
                        Rectangle()
                            .fill(Color.primary.opacity(0.09))
                            .frame(width: 1, height: 42)
                        SummaryMetric(title: "今天记下", value: "\(today) 次", symbol: "checkmark.circle")
                            .frame(width: 120)
                    }
                }
            }
        }
    }

    private func overviewAmount(_ spend: SpendPresentation) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("本月支出").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            Text(spend.totalMoney)
                .font(.system(size: 36, weight: .bold, design: .default))
                .monospacedDigit()
                .modifier(NativeNumericFeedback())
                .fixedSize(horizontal: false, vertical: true)
            Text("按你填写的订阅与余额费用汇总").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var serviceSwitcher: some View {
        #if os(macOS)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(store.accounts) { account in
                    let isSelected = focus?.id == account.id
                    Button {
                        withAnimation(TokenfieldMotion.interactive(reduceMotion: reduceMotion)) {
                            selectedAccountID = account.id
                        }
                    } label: {
                        HStack(spacing: 7) {
                            ProviderBadge(provider: store.catalog.provider(account.provider), size: 20)
                            Text(account.name)
                                .font(.subheadline.weight(isSelected ? .semibold : .medium))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background {
                            if isSelected {
                                Capsule(style: .continuous)
                                    .fill(BrandPalette.accent.opacity(0.14))
                                    .overlay(Capsule(style: .continuous).strokeBorder(BrandPalette.accent.opacity(0.35), lineWidth: 1))
                                    .matchedGeometryEffect(id: "home-service-pill", in: serviceRail)
                            } else {
                                Capsule(style: .continuous)
                                    .fill(Color.primary.opacity(0.045))
                            }
                        }
                        .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
        .accessibilityIdentifier("home.service-switcher")
        #else
        HStack {
            Text("记录到哪个服务").font(.headline)
            Spacer()
            Picker("切换服务", selection: Binding(get: { focus?.id ?? 0 }, set: { next in
                withAnimation(TokenfieldMotion.interactive(reduceMotion: reduceMotion)) { selectedAccountID = next }
            })) {
                ForEach(store.accounts) { Text($0.name).tag($0.id) }
            }.pickerStyle(.menu).labelsHidden().frame(minHeight: 44).accessibilityIdentifier("home.service-switcher")
        }.padding(.horizontal, 4)
        #endif
    }

    private var gettingStarted: some View {
        ContinuumCard {
            HStack {
                SectionHeading(title: "开始使用", subtitle: "添加、记录，再查看月报")
                Button { sheet = .guide } label: { Image(systemName: "arrow.up.right") }
                    .frame(minWidth: 36, minHeight: 36).accessibilityLabel("查看使用指南")
            }
            NumberedGuideRow(number: 1, title: "添加服务", detail: "选择你在用的 AI，核对实际费用。", complete: !store.accounts.isEmpty)
            NumberedGuideRow(number: 2, title: "记一次用量", detail: "用完点一下用途，记错可以撤销。", complete: !store.usage.isEmpty)
            NumberedGuideRow(number: 3, title: "看看本月花费", detail: "月报会自动汇总，月底可以保存。", complete: !store.statements.isEmpty)
        }
    }

    private func showFeedback(_ text: String) {
        feedbackTask?.cancel()
        withAnimation(TokenfieldMotion.interactive(reduceMotion: reduceMotion)) { feedback = text }
        feedbackTask = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(2.4)) } catch { return }
            guard !Task.isCancelled else { return }
            withAnimation(TokenfieldMotion.interactive(reduceMotion: reduceMotion)) { feedback = nil }
        }
    }

    #if os(iOS)
    private var emptyCard: some View {
        ContinuumCard {
            Image(systemName: "rectangle.stack.badge.plus").font(.largeTitle).foregroundStyle(.secondary).padding(.bottom, 4)
            Text("添加你正在用的 AI").font(.title2.weight(.semibold))
            Text("记下订阅费用或余额。之后可以一键记录用量，查看重置时间与本月花费。")
                .font(.subheadline).foregroundStyle(.secondary)
            NativeControlGroup {
                VStack(spacing: 10) { emptyActions }
            }
        }
    }

    @ViewBuilder private var emptyActions: some View {
        Button { sheet = .account(.blank(catalog: store.catalog)) } label: {
            Label("添加服务", systemImage: "plus").nativeExpandedActionLabel()
        }
            .modifier(PrimaryActionStyle()).fixedSize(horizontal: !NativeLayoutMetrics.expandedActions && !typeSize.isAccessibilitySize, vertical: true)
            .accessibilityIdentifier("home.empty-add-account")
        Button(action: onShowCompare) { Text("费用对比").nativeExpandedActionLabel() }
            .modifier(SecondaryActionStyle())
            .fixedSize(horizontal: !NativeLayoutMetrics.expandedActions && !typeSize.isAccessibilitySize, vertical: true)
        NavigationLink { BackupCenterView(openImportOnAppear: true) } label: { Text("导入已有备份").nativeExpandedActionLabel() }
            .modifier(SecondaryActionStyle())
            .accessibilityIdentifier("home.import-backup")
            .fixedSize(horizontal: !NativeLayoutMetrics.expandedActions && !typeSize.isAccessibilitySize, vertical: true)
    }
    #endif

    @ViewBuilder private var otherAccounts: some View {
        let others = store.accounts.filter { $0.id != focus?.id }
        if !others.isEmpty {
            ContinuumCard {
                NativeSectionTitle(title: "其他 AI")
                ForEach(others) { account in
                    Button { sheet = .account(account) } label: {
                        HStack(spacing: 12) {
                            ProviderBadge(provider: store.catalog.provider(account.provider))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(account.name).font(.headline)
                                Text(LocalizedStringKey(account.billing.label)).font(.caption).foregroundStyle(.secondary)
                                if account.billing == .balance, let balance = account.balance {
                                    Text("余额 \(NativeFormat.money(balance, currency: account.currency))").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 8)
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(NativeFormat.convertedMoney(account.monthlyCost, currency: account.currency, settings: store.settings))
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                                if account.currency != store.settings.displayCurrency {
                                    Text(NativeFormat.money(account.monthlyCost, currency: account.currency))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                            }
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .cohesiveInteractive(cornerRadius: 10)
                    .accessibilityIdentifier("home.account.\(account.id)")
                    if account.id != others.last?.id { Divider() }
                }
            }
        }
    }

    private var spendCard: some View {
        let spend = SpendPresentation(backup: store.backup, catalog: store.catalog)
        let slices = spend.slices
        return Button(action: onShowReport) {
            ContinuumCard(interactive: true) {
                HStack {
                    Text("支出构成").font(.headline)
                    Spacer()
                    Label("月报", systemImage: "chevron.right").font(.subheadline.weight(.medium)).foregroundStyle(BrandPalette.accent)
                }
                Text("每个服务的月度花费占比").font(.caption).foregroundStyle(.secondary)
                if spend.hasSpend {
                    GeometryReader { geometry in
                        HStack(spacing: 2.5) {
                            ForEach(slices) { slice in
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(NativeFormat.color(slice.color))
                                    .frame(width: max(4, (geometry.size.width - CGFloat(max(0, slices.count - 1)) * 2.5) * spend.fraction(for: slice)))
                            }
                        }
                    }.frame(height: 9).accessibilityHidden(true)
                }
                ForEach(slices) { slice in
                    HStack {
                        Circle().fill(NativeFormat.color(slice.color)).frame(width: 8, height: 8)
                        Text(slice.account.name).font(.subheadline)
                        Spacer(minLength: 8)
                        Text("\(spend.percentage(for: slice))% · \(spend.money(for: slice))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.spend-breakdown")
    }

    @ViewBuilder private func timeline(now: Date) -> some View {
        let events = Schedule.timeline(accounts: store.accounts, expiries: store.expiries, now: now)
        let overdue = events.filter { $0.kind == .expiry && $0.date <= now }
        let upcoming = events.filter { $0.date > now }
        if !overdue.isEmpty {
            ContinuumCard {
                NativeSectionTitle(title: "已过期")
                ForEach(overdue) { event in eventRow(event, now: now) }
            }
        }
        ContinuumCard {
            HStack {
                NativeSectionTitle(title: "接下来")
                Button("添加到期项", action: addExpiry)
                    .buttonStyle(ContinuumGlassButtonStyle())
                    .accessibilityIdentifier("home.add-expiry")
            }
            if upcoming.isEmpty {
                Text("暂时没有即将到来的事项。可以添加重置券、免费试用或赠送额度。")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(upcoming.prefix(8)) { event in eventRow(event, now: now) }
            }
        }
    }

    private func eventRow(_ event: TimelineEvent, now: Date) -> some View {
        let urgent = event.kind != .reset && event.date.timeIntervalSince(now) < store.settings.remindHours * 3600
        return Button { open(event) } label: {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill((event.date <= now ? Color.red : BrandPalette.accent).opacity(0.11))
                        .frame(width: 30, height: 30)
                    Image(systemName: event.kind == .renew ? "creditcard" : event.kind == .reset ? "arrow.clockwise" : "clock")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(event.date <= now ? Color.red : BrandPalette.accent)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(event.title).font(.subheadline.weight(.medium))
                    Text("\(event.kind.label) · \(event.date.formatted(.dateTime.month().day().hour().minute()))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Text(AppLocalization.localize(Schedule.countdown(event.date, now: now)))
                    .font(.caption.weight(.medium)).monospacedDigit()
                    .foregroundStyle(urgent ? Color.orange : Color.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background((urgent ? Color.orange.opacity(0.12) : Color.primary.opacity(0.05)), in: Capsule())
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .cohesiveInteractive(cornerRadius: 10)
        .accessibilityIdentifier("home.event.\(event.id)")
    }

    @ViewBuilder private var completedExpiries: some View {
        let completed = store.expiries.filter(\.done)
        if !completed.isEmpty {
            ContinuumCard {
                DisclosureGroup("已完成到期项（\(completed.count)）") {
                    ForEach(completed) { expiry in
                        Button { sheet = .expiry(expiry) } label: {
                            Label(expiry.title, systemImage: "checkmark.circle")
                                .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                                .padding(.vertical, 6)
                        }.buttonStyle(.plain)
                    }
                }.font(.subheadline)
            }
        }
    }

    private func addExpiry() {
        let week = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()
        let date = Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: week) ?? week
        sheet = .expiry(Expiry(title: "完全重置券", expiresAt: DateCodec.iso(date)))
    }

    private func open(_ event: TimelineEvent) {
        if let id = event.expiryID, let expiry = store.expiries.first(where: { $0.id == id }) { sheet = .expiry(expiry) }
        else if let id = event.accountID, let account = store.accounts.first(where: { $0.id == id }) { sheet = .account(account) }
    }
}

private struct FocusAccountCard: View {
    @Environment(AppStore.self) private var store
    let account: Account
    let now: Date
    let edit: () -> Void
    let onFeedback: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var report: ValueReport {
        Finance.valueReport(account: account, usage: store.usage, settings: store.settings,
                            model: store.catalog.models.first { $0.id == account.modelId }, now: now)
    }
    private var todayCount: Int {
        store.usage.filter { $0.accountId == account.id && $0.day == DateCodec.day(now) }.reduce(0) {
            let (sum, overflow) = $0.addingReportingOverflow($1.count)
            return overflow ? Int.max : sum
        }
    }

    var body: some View {
        ContinuumCard {
            Button(action: edit) {
                HStack(spacing: 12) {
                    ProviderBadge(provider: store.catalog.provider(account.provider), size: 46)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(account.name).font(.title3.weight(.bold))
                        Text(store.catalog.plans.first { $0.id == account.planId }?.name ?? account.billing.label)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home.account.\(account.id)")

            if let reset = Schedule.nextReset(account, now: now) {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.clockwise")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(BrandPalette.accent)
                        .frame(width: 34, height: 34)
                        .background(BrandPalette.accent.opacity(0.12), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppLocalization.localize(Schedule.countdown(reset, now: now)))
                            .font(.headline.weight(.semibold)).monospacedDigit()
                        Text("重置于 \(reset.formatted(.dateTime.month().day().hour().minute()))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            SectionHeading(title: "快捷记一次用量", subtitle: "手动记次数，不代表官方剩余额度。")

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(Intensity.allCases, id: \.self) { intensity in
                    Button {
                        withAnimation(TokenfieldMotion.interactive(reduceMotion: reduceMotion)) {
                            if store.logUsage(accountID: account.id, intensity: intensity) {
                                onFeedback("已记录 1 次 · \(intensity.usageTitle)")
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: usageSymbol(intensity.rawValue))
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(BrandPalette.accent)
                            Text(LocalizedStringKey(intensity.usageTitle))
                                .font(.subheadline.weight(.medium))
                            Spacer(minLength: 0)
                            Image(systemName: "plus")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .cohesiveInteractive(cornerRadius: 12)
                    .accessibilityHint("为 \(account.name) 记录一次\(intensity.usageTitle)，可撤销")
                    .accessibilityIdentifier("home.log.\(intensity.rawValue)")
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack { usageCount; Spacer(minLength: 8); undoAction }
                VStack(alignment: .leading, spacing: 4) { usageCount; undoAction }
            }
            Divider()
            DisclosureGroup("看看这个周期用得值不值") { valueSection.padding(.top, 12) }
                .font(.subheadline)
                .accessibilityIdentifier("home.value-details")
        }
        #if os(iOS)
        .sensoryFeedback(.success, trigger: todayCount)
        #endif
    }

    private var usageCount: some View {
        Text("今天 \(todayCount) 次").font(.caption).foregroundStyle(.secondary).monospacedDigit()
            .modifier(NativeNumericFeedback())
    }

    @ViewBuilder private var undoAction: some View {
        if let entry = store.undoableUsage(accountID: account.id) {
            Button("撤销上次\(entry.intensity.usageTitle)") {
                withAnimation(TokenfieldMotion.interactive(reduceMotion: reduceMotion)) {
                    if store.undoLastUsage(accountID: account.id) { onFeedback("已撤销上次记录") }
                }
            }
            .buttonStyle(ContinuumGlassButtonStyle())
            .accessibilityHint("撤销本机在 \(entry.day) 记下的一次用量")
            .accessibilityIdentifier("home.undo-usage")
        }
    }

    @ViewBuilder private var valueSection: some View {
        HStack {
            Text("这个周期用得值不值").font(.subheadline.weight(.medium))
            Spacer(minLength: 8)
            Text("已过 \(Int((report.elapsed * 100).rounded()))%").font(.caption).foregroundStyle(.secondary)
        }
        if report.verdict == .unknown {
            Text(account.modelId == nil ? "编辑账号选择一个对照的 API 模型，就能估算同样用量按量付费要多少钱。" : "每次用完点一下上面的按钮，用几天就能估算会员值不值。")
                .font(.subheadline).foregroundStyle(.secondary)
        } else {
            Text(NativeFormat.displayMoney(cny: report.apiEquivalent, settings: store.settings)).font(.title.bold()).monospacedDigit().modifier(NativeNumericFeedback())
            Text("预计按量付费等价 · 会员 \(NativeFormat.displayMoney(cny: report.fee, settings: store.settings))").font(.caption).foregroundStyle(.secondary)
            if let progress = NativeFormat.progressValue(numerator: report.apiEquivalent, denominator: report.fee) {
                ProgressView(value: progress)
                    .tint(report.verdict == .great ? .green : BrandPalette.accent)
                    .animation(TokenfieldMotion.meter(reduceMotion: reduceMotion), value: progress)
            }
            Text(verdictText).font(.subheadline).foregroundStyle(.secondary)
            if report.limitDays > 0 {
                Text("这周期有 \(report.limitDays) 天碰到了上限。").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var verdictText: String {
        switch report.verdict {
        case .great: return "按目前用量，会员比按量付费划算。"
        case .ok: return "用到月费的一半以上了，再多用点就回本。"
        case .low: return "按目前用量，换成按量付费会更省。"
        case .unknown: return ""
        }
    }
}
