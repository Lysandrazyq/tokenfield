#if os(macOS)
import AppKit
import SwiftUI
import TokenfieldCore
import UniformTypeIdentifiers

/// macOS Settings view for "GitHub 主页卡片" — local SVG generation + git push to profile repository.
struct GitHubCardSettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(GitHubCardPublisherStore.self) private var publisher
    @Environment(CodexMonitorStore.self) private var codexMonitor
    @Environment(AntigravityMonitorStore.self) private var antigravityMonitor
    @Environment(ClaudeCodeMonitorStore.self) private var claudeCodeMonitor
    @Environment(GeminiCLIMonitorStore.self) private var geminiCLIMonitor
    @Environment(CursorMonitorStore.self) private var cursorMonitor

    @State private var copiedReadme = false
    @State private var selectingRepoFolder = false
    @State private var previewTheme: GitHubCardTheme = .light

    private var currentInput: GitHubCardAggregationInput {
        GitHubCardAggregationInput(
            codexSnapshot: codexMonitor.snapshot,
            antigravitySnapshot: antigravityMonitor.snapshot,
            claudeCodeSnapshot: claudeCodeMonitor.snapshot,
            geminiCLISnapshot: geminiCLIMonitor.snapshot,
            cursorSnapshot: cursorMonitor.snapshot,
            accounts: store.accounts,
            usages: store.usage,
            catalog: store.catalog,
            settings: store.settings
        )
    }

    var body: some View {
        @Bindable var publisher = publisher
        let summary = publisher.previewSummary(input: currentInput)
        let readmeSnippet = GitHubCardReadmeSnippet.markdown(
            repository: publisher.config.sanitizedRepository ?? publisher.config.repository
        )

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                masterSwitchCard(publisher: $publisher)
                configurationCard(publisher: $publisher)
                customizationCard(publisher: $publisher)
                previewAndPublishCard(summary: summary, options: publisher.config.renderOptions)
                readmeSnippetCard(snippet: readmeSnippet)
            }
            .padding(24)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background { AppBackdrop() }
        .localizedNavigationTitle("GitHub 主页卡片")
        .task {
            await publisher.refreshCachedLedgers()
        }
        .onChange(of: self.publisher.config.sanitizedDeviceFilename) { _, _ in
            Task { await self.publisher.refreshCachedLedgers() }
        }
        .fileImporter(
            isPresented: $selectingRepoFolder,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first {
                    publisher.setRepositoryFolder(url)
                }
            case .failure(let error):
                publisher.reportSelectionError(error.localizedDescription)
            }
        }
    }

    // MARK: - Master Switch & Privacy Notice

    private func masterSwitchCard(publisher: Bindable<GitHubCardPublisherStore>) -> some View {
        ContinuumCard(padding: 18, cornerRadius: 18) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("GitHub 主页卡片")
                        .font(.headline)
                    Text("将 5 个 AI 工具（Claude Code / Codex / Gemini CLI / Cursor / Antigravity）的每日 token 聚合统计在本地渲染为浅色与深色 SVG，通过本机 Git 推送至你的 GitHub 主页仓库。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                Toggle("启用 GitHub 主页卡片", isOn: publisher.config.enabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .accessibilityIdentifier("settings.github-card.enabled")
            }

            Divider()

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "lock.shield")
                    .foregroundStyle(BrandPalette.warning)
                    .font(.subheadline)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text("公开可见与隐私说明：发布后这些数字在 GitHub 上公开可见。")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("仅写入聚合数字（日期、各来源 token 数、等价 API 价值），绝不包含对话正文、文件路径、项目名或提示词。认证完全使用本机已有 Git（SSH Key 或凭据助手），应用不接触任何凭据。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    // MARK: - Repository, Local Path, Device & Schedule

    private func configurationCard(publisher: Bindable<GitHubCardPublisherStore>) -> some View {
        let repoValid = self.publisher.config.sanitizedRepository != nil

        return ContinuumCard(padding: 18, cornerRadius: 18) {
            Text("仓库与设备配置")
                .font(.headline)

            VStack(alignment: .leading, spacing: 6) {
                Text("目标仓库（owner/repo）")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                TextField(GitHubCardConfig.defaultRepository, text: publisher.config.repository)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.subheadline, design: .monospaced))
                    .accessibilityIdentifier("settings.github-card.repository")
                if !repoValid {
                    Text("请输入有效的 owner/repo 格式，例如 Lysandrazyq/Lysandrazyq。")
                        .font(.caption2)
                        .foregroundStyle(BrandPalette.critical)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("本地克隆路径")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Text(self.publisher.localRepoDisplayPath ?? "尚未选择已克隆到本地的目标仓库文件夹")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(self.publisher.localRepoDisplayPath == nil ? .secondary : .primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                    Button("选择文件夹…") {
                        selectingRepoFolder = true
                    }
                    .buttonStyle(ContinuumGlassButtonStyle())
                    .disabled(self.publisher.isPublishing || self.publisher.isTestingConnection)
                    .accessibilityIdentifier("settings.github-card.choose-folder")

                    if self.publisher.hasLocalRepository {
                        Button {
                            Task { await self.publisher.testGitConnection() }
                        } label: {
                            if self.publisher.isTestingConnection {
                                HStack(spacing: 5) {
                                    ProgressView().controlSize(.mini)
                                    Text("检测中…")
                                }
                            } else {
                                Text("测试连接")
                            }
                        }
                        .buttonStyle(ContinuumGlassButtonStyle())
                        .disabled(self.publisher.isPublishing || self.publisher.isTestingConnection)
                        .accessibilityIdentifier("settings.github-card.test-connection")

                        Button("清除") {
                            self.publisher.clearRepositoryFolder()
                        }
                        .buttonStyle(ContinuumGlassButtonStyle())
                        .disabled(self.publisher.isPublishing || self.publisher.isTestingConnection)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("设备名")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                TextField(GitHubCardConfig.defaultDeviceName, text: publisher.config.deviceName)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 260)
                    .accessibilityIdentifier("settings.github-card.device-name")
                Text("账本文件：\(self.publisher.config.ledgerRelativePath)（每行一天，同日期幂等覆盖）")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("定时自动发布至 GitHub")
                            .font(.subheadline.weight(.medium))
                        Text("仅在应用运行时生效，按下方自定义间隔检查更新（数据无变化时不产生空提交），不创建后台守护进程。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 10)
                    Toggle("定时自动发布至 GitHub", isOn: publisher.config.autoPublishDaily)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .disabled(!self.publisher.config.enabled)
                        .accessibilityIdentifier("settings.github-card.auto-daily")
                }

                if self.publisher.config.autoPublishDaily {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("自动更新间隔")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(GitHubCardConfig.formatAutoPublishInterval(self.publisher.config.clampedAutoPublishIntervalMinutes))
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(BrandPalette.accent)
                        }

                        HStack(spacing: 6) {
                            ForEach(GitHubCardConfig.presetAutoPublishIntervals, id: \.self) { mins in
                                let active = self.publisher.config.clampedAutoPublishIntervalMinutes == mins
                                let label: String = mins < 60 ? "\(mins) 分钟" : (mins == 1440 ? "每天" : "\(mins / 60) 小时")
                                Button {
                                    self.publisher.config.autoPublishIntervalMinutes = mins
                                } label: {
                                    Text(LocalizedStringKey(label))
                                        .font(.caption.weight(active ? .semibold : .medium))
                                        .monospacedDigit()
                                        .foregroundStyle(active ? Color.white : Color.primary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(
                                            active ? BrandPalette.accent : Color.primary.opacity(0.06),
                                            in: Capsule()
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer(minLength: 4)
                            Stepper(
                                value: Binding(
                                    get: { self.publisher.config.clampedAutoPublishIntervalMinutes },
                                    set: { self.publisher.config.autoPublishIntervalMinutes = GitHubCardConfig.clampAutoPublishInterval($0) }
                                ),
                                in: GitHubCardConfig.minAutoPublishIntervalMinutes...GitHubCardConfig.maxAutoPublishIntervalMinutes,
                                step: 15
                            ) {
                                Text("微调（15 分钟步进）")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if let lastAt = self.publisher.config.lastPublishedAt {
                            let nextAt = lastAt.addingTimeInterval(self.publisher.config.autoPublishIntervalSeconds)
                            let nextText = nextAt <= Date()
                                ? "即将检查同步"
                                : "下次预计同步：\(nextAt.formatted(date: .omitted, time: .shortened))"
                            Text("上次发布：\(lastAt.formatted(date: .abbreviated, time: .shortened)) · \(nextText)")
                                .font(.caption2)
                                .monospacedDigit()
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(12)
                    .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .animation(TokenfieldMotion.interactive(reduceMotion: false), value: self.publisher.config.autoPublishDaily)
        }
    }

    // MARK: - Customization Options (Agents, Days, Theme, Chart Style, Privacy)

    private func customizationCard(publisher: Bindable<GitHubCardPublisherStore>) -> some View {
        let cfg = self.publisher.config

        return ContinuumCard(padding: 18, cornerRadius: 18) {
            VStack(alignment: .leading, spacing: 2) {
                Text("自定义卡片内容与外观")
                    .font(.headline)
                Text("只影响渲染出的 SVG 卡片样式；本地 JSONL 账本始终保留全部 5 个工具数据，随时切换不丢历史。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // 1. Agent visibility selection
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("展示的 AI 工具")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Toggle("自动隐藏 0 消耗工具", isOn: publisher.config.hideZeroSources)
                        .toggleStyle(.checkbox)
                        .font(.caption)
                }

                HStack(spacing: 8) {
                    ForEach(GitHubCardSource.allCases) { source in
                        let selected = cfg.isSourceVisible(source)
                        Button {
                            self.publisher.config.setSource(source, visible: !selected)
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(Color(hex: source.accentHexLight))
                                    .frame(width: 7, height: 7)
                                Text(source.displayName)
                                    .font(.caption.weight(.medium))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                selected ? BrandPalette.accent.opacity(0.14) : Color.primary.opacity(0.04),
                                in: Capsule()
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    selected ? BrandPalette.accent.opacity(0.65) : Color.primary.opacity(0.08),
                                    lineWidth: 1
                                )
                            )
                            .foregroundStyle(selected ? .primary : .secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider()

            // 2. Day window selection
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("每日消耗统计范围")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("近 \(cfg.windowDays) 天")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(BrandPalette.accent)
                }

                HStack(spacing: 8) {
                    ForEach(GitHubCardRenderOptions.presetWindowDays, id: \.self) { days in
                        let active = cfg.windowDays == days
                        Button("\(days) 天") {
                            self.publisher.config.windowDays = days
                        }
                        .buttonStyle(.plain)
                        .font(.caption.weight(.medium).monospacedDigit())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            active ? BrandPalette.accent : Color.primary.opacity(0.045),
                            in: Capsule()
                        )
                        .foregroundStyle(active ? Color.white : Color.primary)
                    }

                    Spacer()

                    Stepper(
                        value: Binding(
                            get: { self.publisher.config.windowDays },
                            set: { self.publisher.config.windowDays = GitHubCardRenderOptions.clampWindowDays($0) }
                        ),
                        in: GitHubCardRenderOptions.minWindowDays...GitHubCardRenderOptions.maxWindowDays,
                        step: 1
                    ) {
                        Text("自定义天数")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .controlSize(.small)
                }
            }

            Divider()

            // 3. Theme, chart style & API value toggle
            HStack(alignment: .center, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("卡片主题色")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        ForEach(GitHubCardAccentTheme.allCases) { theme in
                            let selected = cfg.accentTheme == theme
                            Button {
                                self.publisher.config.accentTheme = theme
                            } label: {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(Color(hex: theme.accentHexLight))
                                        .frame(width: 9, height: 9)
                                    Text(LocalizedStringKey(theme.displayName))
                                        .font(.caption2.weight(.medium))
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(
                                    selected ? Color(hex: theme.accentHexLight).opacity(0.15) : Color.primary.opacity(0.04),
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule().strokeBorder(
                                        selected ? Color(hex: theme.accentHexLight) : Color.clear,
                                        lineWidth: 1
                                    )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Spacer(minLength: 10)

                VStack(alignment: .leading, spacing: 6) {
                    Text("每日图样式")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Picker("每日图样式", selection: publisher.config.dailyChartStyle) {
                        ForEach(GitHubCardDailyChartStyle.allCases) { style in
                            Text(LocalizedStringKey(style.displayName)).tag(style)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("卡片语言")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Picker("卡片语言", selection: publisher.config.cardLanguage) {
                        ForEach(GitHubCardLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                }
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("展示等价 API 价值")
                        .font(.subheadline.weight(.medium))
                    Text("关闭后不对外展示折算金额，卡片第 3 栏将自动切换为「连续活跃天数（Streak）」。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 10)
                Toggle("展示等价 API 价值", isOn: publisher.config.showAPIValue)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
        }
    }

    // MARK: - Live Visual Preview & Publish Now

    private func previewAndPublishCard(
        summary: GitHubCardSummary,
        options: GitHubCardRenderOptions
    ) -> some View {
        let canPublish = publisher.config.enabled
            && publisher.hasLocalRepository
            && publisher.config.sanitizedRepository != nil
            && !publisher.isPublishing

        return ContinuumCard(padding: 18, cornerRadius: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("实时卡片预览与发布")
                        .font(.headline)
                    Text("口径与应用内一致 · 本地时区截至 \(summary.referenceDate) · 连续活跃 \(summary.currentStreakDays) 天")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Picker("预览外观", selection: $previewTheme) {
                    Text("浅色").tag(GitHubCardTheme.light)
                    Text("深色").tag(GitHubCardTheme.dark)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 112)

                Button {
                    let input = currentInput
                    Task {
                        _ = await publisher.publishNow(input: input)
                    }
                } label: {
                    if publisher.isPublishing {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("发布中…")
                        }
                    } else {
                        Label("立即发布", systemImage: "arrow.up.circle.fill")
                    }
                }
                .buttonStyle(ContinuumGlassButtonStyle(prominent: true))
                .disabled(!canPublish)
                .accessibilityIdentifier("settings.github-card.publish-now")
            }

            // Live side-by-side equal-height dual card preview
            HStack(spacing: 12) {
                GitHubCardStatsPreviewTile(summary: summary, theme: previewTheme, options: options)
                GitHubCardDailyPreviewTile(summary: summary, theme: previewTheme, options: options)
            }

            HStack(spacing: 10) {
                Button {
                    copySharePNG(summary: summary, options: options)
                } label: {
                    Label("复制高清分享图", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(ContinuumGlassButtonStyle())
                .accessibilityIdentifier("settings.github-card.copy-png")

                Button {
                    saveSharePNG(summary: summary, options: options)
                } label: {
                    Label("保存 PNG…", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(ContinuumGlassButtonStyle())
                .accessibilityIdentifier("settings.github-card.save-png")

                Spacer()
                Text("免配置 Git 也能一键导出 @2x 高清分享图")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if let message = publisher.lastStatusMessage {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: publisher.lastStatusIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(publisher.lastStatusIsError ? BrandPalette.critical : BrandPalette.signal)
                        .padding(.top, 1)
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(publisher.lastStatusIsError ? BrandPalette.critical : .primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    (publisher.lastStatusIsError ? BrandPalette.critical : BrandPalette.signal).opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .accessibilityIdentifier("settings.github-card.status")
            } else if let lastAt = publisher.config.lastPublishedAt {
                Text("上次发布：\(lastAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Copyable README Markdown Snippet

    private func readmeSnippetCard(snippet: String) -> some View {
        ContinuumCard(padding: 18, cornerRadius: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("GitHub 主页 README 引用代码")
                        .font(.headline)
                    Text("等高两列并排并自动适配 GitHub 浅色 / 深色模式（含 <picture> 写法），直接粘贴到 README.md 即可。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(snippet, forType: .string)
                    copiedReadme = true
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        copiedReadme = false
                    }
                } label: {
                    Label(copiedReadme ? "已复制" : "复制代码", systemImage: copiedReadme ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(ContinuumGlassButtonStyle())
                .accessibilityIdentifier("settings.github-card.copy-readme")
            }

            ScrollView(.horizontal, showsIndicators: false) {
                Text(snippet)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    // MARK: - High-DPI @2x PNG Share Export (Zero Git Setup Required)

    @MainActor
    private func renderSharePNGData(summary: GitHubCardSummary, options: GitHubCardRenderOptions) -> Data? {
        let exportView = GitHubCardShareExportView(
            summary: summary,
            theme: previewTheme,
            options: options
        )
        let renderer = ImageRenderer(content: exportView)
        renderer.scale = 2.0
        guard let cgImage = renderer.cgImage else { return nil }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        return rep.representation(using: .png, properties: [:])
    }

    @MainActor
    private func copySharePNG(summary: GitHubCardSummary, options: GitHubCardRenderOptions) {
        let isEN = AppLocalization.isEnglish()
        guard let data = renderSharePNGData(summary: summary, options: options),
              let image = NSImage(data: data) else {
            publisher.reportShareStatus(isEN ? "Failed to render share image." : "生成分享图失败，请重试。", isError: true)
            return
        }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setData(data, forType: .png)
        pb.writeObjects([image])
        publisher.reportShareStatus(
            isEN ? "Copied @2x PNG share card to clipboard." : "已复制 @2x 高清分享图到剪贴板，可直接粘贴发帖。"
        )
    }

    @MainActor
    private func saveSharePNG(summary: GitHubCardSummary, options: GitHubCardRenderOptions) {
        let isEN = AppLocalization.isEnglish()
        guard let data = renderSharePNGData(summary: summary, options: options) else {
            publisher.reportShareStatus(isEN ? "Failed to render share image." : "生成分享图失败，请重试。", isError: true)
            return
        }
        let panel = NSSavePanel()
        panel.title = isEN ? "Save Tokenfield Share Card" : "保存 Tokenfield 高清分享图"
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "tokenfield-card-\(summary.referenceDate).png"
        panel.canCreateDirectories = true
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try data.write(to: url, options: .atomic)
                Task { @MainActor in
                    publisher.reportShareStatus(
                        isEN ? "Saved PNG card to \(url.lastPathComponent)." : "已保存高清 PNG 分享图：\(url.lastPathComponent)"
                    )
                }
            } catch {
                Task { @MainActor in
                    publisher.reportShareStatus(
                        isEN ? "Failed to save PNG: \(error.localizedDescription)" : "保存 PNG 失败：\(error.localizedDescription)",
                        isError: true
                    )
                }
            }
        }
    }
}

private struct GitHubCardShareExportView: View {
    let summary: GitHubCardSummary
    let theme: GitHubCardTheme
    let options: GitHubCardRenderOptions

    var body: some View {
        let isLight = theme == .light
        let canvasBG = Color(hex: isLight ? "#F3F6FA" : "#090B10")
        HStack(spacing: 16) {
            GitHubCardStatsPreviewTile(summary: summary, theme: theme, options: options)
                .frame(width: 460)
            GitHubCardDailyPreviewTile(summary: summary, theme: theme, options: options)
                .frame(width: 460)
        }
        .padding(20)
        .background(canvasBG)
    }
}

// MARK: - Lightweight Native Live Preview Tiles (Matching 500x312 SVG Output)

private struct GitHubCardStatsPreviewTile: View {
    let summary: GitHubCardSummary
    let theme: GitHubCardTheme
    let options: GitHubCardRenderOptions

    var body: some View {
        let isLight = theme == .light
        let isEN = options.language == .en
        let bg = Color(hex: isLight ? "#FFFFFF" : "#0E1015")
        let surface = Color(hex: isLight ? "#F6F8FA" : "#161A22")
        let border = Color(hex: isLight ? "#E5E7EB" : "#262B36")
        let primary = Color(hex: isLight ? "#111827" : "#F3F4F6")
        let muted = Color(hex: isLight ? "#6B7280" : "#94A3B8")
        let track = Color(hex: isLight ? "#EBEDF0" : "#1E2430")
        let accent = Color(hex: isLight ? options.accentTheme.accentHexLight : options.accentTheme.accentHexDark)
        let maxSrc = max(summary.perSourceTotals.map(\.tokens).max() ?? 0, 1)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(accent).frame(width: 7, height: 7)
                Text(isEN ? "Tokenfield · AI Token Usage" : "Tokenfield · AI Token 总量")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(primary)
                Spacer()
                Text(isEN ? "As of \(summary.referenceDate)" : "截至 \(summary.referenceDate)")
                    .font(.system(size: 9))
                    .foregroundStyle(muted)
            }

            Divider().overlay(border)

            HStack(spacing: 8) {
                miniKPI(isEN ? "Total Tokens" : "累计总 Token", GitHubCardSVGRenderer.formatInteger(summary.cumulativeTokens), primary, muted)
                miniKPI(isEN ? "Today" : "今日 Token", GitHubCardSVGRenderer.formatInteger(summary.todayTokens), accent, muted)
                if options.showAPIValue {
                    miniKPI(isEN ? "Est. API Value" : "等价 API 价值", GitHubCardSVGRenderer.formatMoney(summary.equivalentAPIValue, currency: summary.displayCurrency), primary, muted)
                } else {
                    miniKPI(isEN ? "Active Streak" : "连续活跃", isEN ? "\(summary.currentStreakDays)d" : "\(summary.currentStreakDays) 天", primary, muted)
                }
            }
            .padding(8)
            .background(surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            HStack {
                Text(isEN ? "By Tool (\(summary.perSourceTotals.count))" : "分来源小计（\(summary.perSourceTotals.count) 工具）")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(muted)
                Spacer()
                if summary.currentStreakDays > 0 {
                    Text(
                        options.showAPIValue
                            ? (isEN ? "\(summary.currentStreakDays)-day streak" : "连续活跃 \(summary.currentStreakDays) 天")
                            : (isEN ? "Best \(summary.longestStreakDays)d" : "最长连续 \(summary.longestStreakDays) 天")
                    )
                    .font(.system(size: 9))
                    .foregroundStyle(muted)
                }
            }

            VStack(spacing: summary.perSourceTotals.count <= 3 ? 7 : 4) {
                ForEach(summary.perSourceTotals) { item in
                    let dot = Color(hex: isLight ? item.source.accentHexLight : item.source.accentHexDark)
                    let ratio = item.tokens > 0 ? max(0.03, Double(item.tokens) / Double(maxSrc)) : 0
                    HStack(spacing: 6) {
                        Circle().fill(dot).frame(width: 5, height: 5)
                        Text(item.source.displayName)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(primary)
                            .frame(width: 68, alignment: .leading)
                            .lineLimit(1)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(track)
                                if ratio > 0 {
                                    Capsule().fill(dot).frame(width: geo.size.width * ratio)
                                }
                            }
                        }
                        .frame(height: 5)
                        Text(GitHubCardSVGRenderer.formatInteger(item.tokens))
                            .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(primary)
                            .frame(minWidth: 56, alignment: .trailing)
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .center)

            Text(isEN ? "Local aggregates · Local timezone · Zero prompts uploaded" : "本地聚合统计 · 按本地时区划分日界 · 不含对话内容")
                .font(.system(size: 8.5))
                .foregroundStyle(muted)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .frame(height: 222)
        .background(bg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(border, lineWidth: 1))
    }

    private func miniKPI(_ title: String, _ value: String, _ valueColor: Color, _ muted: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 8.5)).foregroundStyle(muted)
            Text(value)
                .font(.system(size: 12, weight: .bold).monospacedDigit())
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct GitHubCardDailyPreviewTile: View {
    let summary: GitHubCardSummary
    let theme: GitHubCardTheme
    let options: GitHubCardRenderOptions

    var body: some View {
        let isLight = theme == .light
        let isEN = options.language == .en
        let bg = Color(hex: isLight ? "#FFFFFF" : "#0E1015")
        let surface = Color(hex: isLight ? "#F6F8FA" : "#161A22")
        let border = Color(hex: isLight ? "#E5E7EB" : "#262B36")
        let primary = Color(hex: isLight ? "#111827" : "#F3F4F6")
        let muted = Color(hex: isLight ? "#6B7280" : "#94A3B8")
        let accent = Color(hex: isLight ? options.accentTheme.accentHexLight : options.accentTheme.accentHexDark)
        let palette = options.accentTheme.heatmapPalette(for: theme).map { Color(hex: $0) }
        let totalDays = max(summary.dailySeries.count, summary.windowDays)
        let maxTokens = Double(max(summary.peakDayTokens, 1))

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(accent).frame(width: 7, height: 7)
                Text(isEN ? "Last \(totalDays) Days Token Usage" : "近 \(totalDays) 天每日 Token 消耗")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(primary)
                    .lineLimit(1)
                Spacer()
                HStack(spacing: 2) {
                    ForEach(0..<5, id: \.self) { lv in
                        RoundedRectangle(cornerRadius: 1.5).fill(palette[lv]).frame(width: 6, height: 6)
                    }
                }
            }

            Divider().overlay(border)

            HStack(spacing: 8) {
                miniKPI(isEN ? "Peak Day" : "最高日", summary.peakDayTokens > 0 ? GitHubCardSVGRenderer.formatInteger(summary.peakDayTokens) : "—", primary, muted)
                miniKPI(isEN ? "\(min(7, totalDays))-Day Avg" : "近 \(min(7, totalDays)) 日均值", GitHubCardSVGRenderer.formatInteger(summary.sevenDayAverageTokens), accent, muted)
                miniKPI(isEN ? "Active Days" : "活跃天数", "\(summary.activeDaysInWindow) / \(totalDays)", primary, muted)
            }
            .padding(8)
            .background(surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            Group {
                if options.dailyChartStyle == .bars {
                    HStack(alignment: .bottom, spacing: totalDays > 60 ? 1 : 2) {
                        ForEach(summary.dailySeries) { pt in
                            let frac = pt.totalTokens > 0 ? max(0.08, Double(pt.totalTokens) / maxTokens) : 0.05
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(palette[min(max(pt.level, 0), 4)])
                                .frame(maxWidth: totalDays <= 14 ? 14 : .infinity)
                                .frame(height: max(4, 68 * frac))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                } else {
                    let rowCount = totalDays <= 10 ? 1 : (totalDays <= 21 ? 2 : (totalDays <= 35 ? 3 : (totalDays <= 70 ? 5 : 7)))
                    let colCount = max(1, Int(ceil(Double(totalDays) / Double(rowCount))))
                    HStack(spacing: colCount > 20 ? 2 : 3) {
                        ForEach(0..<colCount, id: \.self) { col in
                            VStack(spacing: colCount > 20 ? 2 : 3) {
                                ForEach(0..<rowCount, id: \.self) { row in
                                    let idx = col * rowCount + row
                                    if idx < summary.dailySeries.count {
                                        let lv = min(max(summary.dailySeries[idx].level, 0), 4)
                                        RoundedRectangle(cornerRadius: 2)
                                            .fill(palette[lv])
                                            .aspectRatio(1, contentMode: .fit)
                                    } else {
                                        Color.clear.aspectRatio(1, contentMode: .fit)
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
            }
            .frame(height: 74)

            HStack {
                Text(summary.dailySeries.first?.date ?? "")
                Spacer()
                Text(summary.dailySeries.last?.date ?? summary.referenceDate)
            }
            .font(.system(size: 8.5).monospacedDigit())
            .foregroundStyle(muted)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .frame(height: 222)
        .background(bg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(border, lineWidth: 1))
    }

    private func miniKPI(_ title: String, _ value: String, _ valueColor: Color, _ muted: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 8.5)).foregroundStyle(muted)
            Text(value)
                .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
#endif
