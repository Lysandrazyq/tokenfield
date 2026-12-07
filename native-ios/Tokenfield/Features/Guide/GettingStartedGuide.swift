import SwiftUI
import TokenfieldCore

struct WelcomeView: View {
    let onAddAccount: () -> Void
    let onDismiss: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.tokenfieldStartWalkthrough) private var startWalkthrough
    @AppStorage("features.billing-planning.enabled.v1") private var billingPlanningEnabled = true
    @State private var page = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack {
                        HStack(spacing: 8) {
                            Image(systemName: "circle.dotted.and.circle")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(BrandPalette.accent)
                            Text("Tokenfield 额度终端")
                                .font(.subheadline.weight(.semibold))
                        }
                        Spacer()
                        Text("\(page + 1) / 2")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }

                    if page == 0 {
                        modeSelectionStep
                            .transition(TokenfieldMotion.paneTransition(forward: true, reduceMotion: reduceMotion))
                    } else {
                        quickStartStep
                            .transition(TokenfieldMotion.paneTransition(forward: true, reduceMotion: reduceMotion))
                    }

                    HStack(spacing: 6) {
                        ForEach(0..<2, id: \.self) { index in
                            Capsule()
                                .fill(index == page ? BrandPalette.accent : Color.primary.opacity(0.14))
                                .frame(width: index == page ? 26 : 7, height: 5)
                        }
                    }
                    .animation(TokenfieldMotion.selection(reduceMotion: reduceMotion), value: page)
                    .accessibilityLabel("第 \(page + 1) 步，共 2 步")

                    Text("全部数据与配置均保存在本机，只读监测不读取聊天正文与命令输出，以上模式随时可在「设置 → 工作空间模式」中重新调整。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    NativeControlGroup {
                        VStack(spacing: 10) {
                            if page == 0 {
                                Button {
                                    withAnimation(TokenfieldMotion.page(reduceMotion: reduceMotion)) {
                                        page = 1
                                    }
                                } label: {
                                    HStack {
                                        Text("下一步")
                                        Spacer()
                                        Image(systemName: "arrow.right")
                                    }
                                }
                                .modifier(PrimaryActionStyle())
                                .accessibilityIdentifier("welcome.next")
                            } else {
                                Button {
                                    onDismiss()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                                        startWalkthrough?(0)
                                    }
                                } label: {
                                    HStack {
                                        Text("开启一步步交互引导")
                                        Spacer()
                                        Image(systemName: "safari")
                                    }
                                }
                                .modifier(PrimaryActionStyle())
                                .accessibilityIdentifier("welcome.start-walkthrough")

                                HStack(spacing: 10) {
                                    Button {
                                        withAnimation(TokenfieldMotion.page(reduceMotion: reduceMotion)) {
                                            page = 0
                                        }
                                    } label: {
                                        Text("上一步").nativeExpandedActionLabel()
                                    }
                                    .modifier(SecondaryActionStyle())
                                    .accessibilityIdentifier("welcome.back")

                                    Button {
                                        if billingPlanningEnabled {
                                            onAddAccount()
                                        } else {
                                            onDismiss()
                                        }
                                    } label: {
                                        Text(billingPlanningEnabled ? "直接添加服务" : "直接进入工作台").nativeExpandedActionLabel()
                                    }
                                    .modifier(SecondaryActionStyle())
                                    .accessibilityIdentifier("welcome.add-account")
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: 500, alignment: .leading)
                .padding(NativeLayoutMetrics.pageInset)
                .frame(maxWidth: .infinity)
            }
            .background { AppBackdrop() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("稍后再说", action: onDismiss)
                        .accessibilityIdentifier("welcome.skip")
                }
            }
        }
        .nativeEditorSize(height: 680)
    }

    private func applyPreset(_ preset: WorkspaceModePreset) {
        let modes = preset.enabledModes
        withAnimation(TokenfieldMotion.selection(reduceMotion: reduceMotion)) {
            billingPlanningEnabled = modes.contains(.billingPlanning)
        }
    }

    private func isPresetActive(_ preset: WorkspaceModePreset) -> Bool {
        var current: Set<WorkspaceMode> = [.coreMonitoring]
        if billingPlanningEnabled { current.insert(.billingPlanning) }
        return current == preset.enabledModes
    }

    private var modeSelectionStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("选择你的工作空间模式")
                    .font(.title2.bold())
                Text("先点一键预设或自由多选，不需要的模块会自动隐藏，保持界面清爽。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(WorkspaceModePreset.allCases) { preset in
                    let active = isPresetActive(preset)
                    Button {
                        applyPreset(preset)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(active ? BrandPalette.accent : .primary)
                            Text(preset.caption)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .continuumGlass(in: RoundedRectangle(cornerRadius: 12, style: .continuous), interactive: true)
                        .overlay {
                            if active {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(BrandPalette.accent.opacity(0.45), lineWidth: 1.2)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            modeOptionRow(
                title: WorkspaceMode.coreMonitoring.title,
                subtitle: WorkspaceMode.coreMonitoring.subtitle,
                symbol: WorkspaceMode.coreMonitoring.symbol,
                badge: "默认核心",
                isOn: .constant(true),
                locked: true
            )

            modeOptionRow(
                title: WorkspaceMode.billingPlanning.title,
                subtitle: WorkspaceMode.billingPlanning.subtitle,
                symbol: WorkspaceMode.billingPlanning.symbol,
                badge: "可选",
                isOn: $billingPlanningEnabled,
                locked: false
            )
        }
    }

    private var quickStartStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("一切就绪，马上开始")
                    .font(.title2.bold())
                Text("推荐点击下方「开启一步步交互引导」，跟随界面跳转 1 分钟熟悉各个核心功能。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ContinuumCard(padding: 16, cornerRadius: 16) {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title3)
                        .foregroundStyle(BrandPalette.accent)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("已选工作空间模式")
                            .font(.subheadline.weight(.semibold))
                        Text(selectedModeSummary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            ContinuumCard(padding: 16, cornerRadius: 16) {
                HStack(spacing: 12) {
                    Image(systemName: "hand.raised.fill")
                        .font(.title3)
                        .foregroundStyle(BrandPalette.signal)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("本地只读，零侵入")
                            .font(.subheadline.weight(.semibold))
                        Text("仅读取各 Agent 的公开状态与时间戳，绝不上传聊天正文、源码或命令输出。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var selectedModeSummary: String {
        var parts = ["核心监测"]
        if billingPlanningEnabled { parts.append("订阅账单") }
        return parts.joined(separator: " + ")
    }

    private func modeOptionRow(
        title: String,
        subtitle: String,
        symbol: String,
        badge: String,
        isOn: Binding<Bool>,
        locked: Bool
    ) -> some View {
        Button {
            guard !locked else { return }
            withAnimation(TokenfieldMotion.selection(reduceMotion: reduceMotion)) {
                isOn.wrappedValue.toggle()
            }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isOn.wrappedValue ? BrandPalette.accent : Color.secondary)
                    .frame(width: 34, height: 34)
                    .background(
                        (isOn.wrappedValue ? BrandPalette.accent.opacity(0.14) : Color.primary.opacity(0.06)),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(badge)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(locked ? BrandPalette.accent : .secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                (locked ? BrandPalette.accent.opacity(0.12) : Color.primary.opacity(0.06)),
                                in: Capsule()
                            )
                    }
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Image(systemName: isOn.wrappedValue ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isOn.wrappedValue ? BrandPalette.accent : Color.secondary.opacity(0.45))
                    .padding(.top, 2)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .continuumGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous), interactive: !locked)
            .overlay {
                if isOn.wrappedValue {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(BrandPalette.accent.opacity(0.35), lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

struct GettingStartedGuide: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.tokenfieldJumpToTab) private var jumpToTab
    @Environment(\.tokenfieldStartWalkthrough) private var startWalkthrough
    @AppStorage("features.billing-planning.enabled.v1") private var billingPlanningEnabled = true
    @AppStorage("features.pro-workspace.enabled.v1") private var proWorkspaceEnabled = true
    @AppStorage("features.api-budget.enabled.v1") private var apiBudgetEnabled = true
    @AppStorage("features.focus-companion.enabled.v1") private var focusCompanionEnabled = true
    var onDone: (() -> Void)? = nil

    private struct InteractiveStep: Identifiable {
        let id: Int
        let number: Int
        let title: String
        let detail: String
        let tip: String
        let symbol: String
        let targetTab: Int
        let actionLabel: String
    }

    private var interactiveSteps: [InteractiveStep] {
        var list: [InteractiveStep] = [
            .init(
                id: 0, number: 1,
                title: "连接本机 Agent，查看实时进度与双弧额度",
                detail: "进入「实时进度」后，可一键授权只读监测 Codex、Antigravity、Claude Code、Gemini CLI 与 Cursor；上方短弧显示 5h 窗口，下方长弧显示 7d 周额度。",
                tip: "点击任意卡片可直达对应重置设置或跳回宿主窗口。",
                symbol: "waveform.path.ecg", targetTab: 4, actionLabel: "跳转到「实时进度」"
            )
        ]
        if proWorkspaceEnabled {
            list.append(.init(
                id: 1, number: list.count + 1,
                title: "用算力日历挑当下最充裕的 Agent",
                detail: "「算力日历」会把多个工具的当前剩余比例与下次重置时间排在一起，帮助你优先调度即将重置或额度最满的工具。",
                tip: "点右上角「导入周期」可快速用 AI 提示词同步 Antigravity 5h/7d 相对重置时间。",
                symbol: "calendar.badge.clock", targetTab: 5, actionLabel: "跳转到「算力日历」"
            ))
            list.append(.init(
                id: 2, number: list.count + 1,
                title: "查看 12 周热力图并导出脱敏复盘图片",
                detail: "在「效率与体检」中查看订阅 ROI 省钱建议、近 12 周额度消耗热力图，并一键导出不含聊天正文的 Markdown 或高清 PNG 复盘卡片。",
                tip: "任意界面按 ⌥Space 或 ⌘⇧K 可唤出全局速切面板。",
                symbol: "sparkles.rectangle.stack", targetTab: 6, actionLabel: "跳转到「效率与体检」"
            ))
        }
        if apiBudgetEnabled {
            list.append(.init(
                id: 5, number: list.count + 1,
                title: "用 API 预算中心盯住按量燃尽率",
                detail: "集中统计按量 API 账户、组织账单与快捷记账，实时预测月底花费并在接近月度红线时给出提醒。",
                tip: "点右上角「记一笔 API 花费」可随手登记临时脚本或中转站消耗。",
                symbol: "gauge.with.dots.needle.67percent", targetTab: 7, actionLabel: "跳转到「API 预算」"
            ))
        }
        if focusCompanionEnabled {
            list.append(.init(
                id: 6, number: list.count + 1,
                title: "开启 AI 协同专注模式与并行加速统计",
                detail: "在深度工作番茄钟倒计时期间实时监控多 Agent 并行状态，审批超时轻提醒，并支持一键导出今日效率分享卡。",
                tip: "可自定义审批超时阈值（1–15 分钟）并开关系统提示音。",
                symbol: "timer", targetTab: 8, actionLabel: "跳转到「协同专注」"
            ))
        }
        if billingPlanningEnabled {
            list.append(.init(
                id: 3, number: list.count + 1,
                title: "在概览管理 AI 订阅与多币种月度花费",
                detail: "在「概览」添加常用会员订阅或按量余额，支持 CNY / USD / JPY 自动折算，月底在「月度账单」生成并保存归档。",
                tip: "如果只需要纯额度监测，可在设置里关闭「账单与价格规划」。",
                symbol: "square.grid.2x2", targetTab: 0, actionLabel: "跳转到「概览」"
            ))
        }
        list.append(.init(
            id: 4, number: list.count + 1,
            title: "按习惯定制强调色、显示开关与自动化",
            detail: "在「设置」中可自定义主题强调色（支持跟随系统或任意取色）、单独开关 5 种 Agent 显示、配置菜单栏灵动胶囊、手机推送哨兵与快捷指令钩子。",
            tip: "所有本机备份与设置均支持随时在备份中心导出 JSON 迁移。",
            symbol: "gearshape", targetTab: 3, actionLabel: "跳转到「设置」"
        ))
        return list
    }

    var body: some View {
        ExperiencePage(maximumWidth: 860) { _ in
            VStack(alignment: .leading, spacing: 20) {
                PageIntro(
                    eyebrow: "INTERACTIVE GUIDE",
                    title: "交互式使用指南",
                    detail: "不用死记说明，点击按钮直接一步步跳转到对应界面实地操作。"
                )
                .accessibilityIdentifier("guide.title")

                #if os(macOS)
                ContinuumCard(padding: 18, cornerRadius: 18) {
                    HStack(spacing: 14) {
                        Image(systemName: "safari.fill")
                            .font(.title2)
                            .foregroundStyle(BrandPalette.accent)
                            .frame(width: 42, height: 42)
                            .background(BrandPalette.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("一键开启实时分步引导")
                                .font(.headline)
                            Text("自动按顺序跳转 5 个核心界面，并在窗口底部显示液态玻璃引导条。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 10)
                        Button {
                            onDone?()
                            dismiss()
                            startWalkthrough?(0)
                        } label: {
                            Label("开始分步引导", systemImage: "play.fill")
                        }
                        .buttonStyle(ContinuumGlassButtonStyle(prominent: true))
                        .accessibilityIdentifier("guide.start-walkthrough")
                    }
                }
                #endif

                VStack(spacing: 14) {
                    ForEach(interactiveSteps) { step in
                        ContinuumCard(padding: 18, cornerRadius: 18) {
                            HStack(alignment: .top, spacing: 14) {
                                ZStack {
                                    Circle()
                                        .fill(BrandPalette.accent.opacity(0.14))
                                        .frame(width: 34, height: 34)
                                    Text("\(step.number)")
                                        .font(.subheadline.weight(.bold).monospacedDigit())
                                        .foregroundStyle(BrandPalette.accent)
                                }

                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: 8) {
                                        Image(systemName: step.symbol)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(BrandPalette.accent)
                                        Text(step.title)
                                            .font(.headline)
                                    }
                                    Text(step.detail)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text("小贴士：\(step.tip)")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                        .fixedSize(horizontal: false, vertical: true)

                                    #if os(macOS)
                                    HStack {
                                        Spacer()
                                        Button {
                                            onDone?()
                                            dismiss()
                                            jumpToTab?(step.targetTab)
                                        } label: {
                                            HStack(spacing: 5) {
                                                Text(step.actionLabel)
                                                Image(systemName: "arrow.right")
                                                    .font(.caption.weight(.semibold))
                                            }
                                        }
                                        .buttonStyle(ContinuumGlassButtonStyle())
                                    }
                                    .padding(.top, 4)
                                    #endif
                                }
                            }
                        }
                    }
                }

                if let onDone {
                    Button { onDone() } label: { Text("知道了").nativeExpandedActionLabel() }
                        .modifier(PrimaryActionStyle())
                }
            }
        }
        .localizedNavigationTitle("使用指南").nativeInlineTitle()
    }
}
