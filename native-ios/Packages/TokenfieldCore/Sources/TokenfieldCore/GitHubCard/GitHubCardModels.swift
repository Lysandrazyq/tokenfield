import Foundation

public enum GitHubCardSource: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case claudeCode = "claude_code"
    case codex = "codex"
    case geminiCLI = "gemini_cli"
    case cursor = "cursor"
    case antigravity = "antigravity"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .claudeCode: return "Claude Code"
        case .codex: return "Codex"
        case .geminiCLI: return "Gemini CLI"
        case .cursor: return "Cursor"
        case .antigravity: return "Antigravity"
        }
    }

    public var accentHexLight: String {
        switch self {
        case .claudeCode: return "#D97757"
        case .codex: return "#10A37F"
        case .geminiCLI: return "#2468BA"
        case .cursor: return "#6E56CF"
        case .antigravity: return "#087F6B"
        }
    }

    public var accentHexDark: String {
        switch self {
        case .claudeCode: return "#E89275"
        case .codex: return "#3CD1A9"
        case .geminiCLI: return "#5B9BF0"
        case .cursor: return "#9C87F5"
        case .antigravity: return "#62DFC2"
        }
    }

    public init(devTaskSource: DevTaskSource) {
        switch devTaskSource {
        case .claudeCode: self = .claudeCode
        case .codex: self = .codex
        case .geminiCLI: self = .geminiCLI
        case .cursor: self = .cursor
        case .antigravity: self = .antigravity
        }
    }
}

public enum GitHubCardAccentTheme: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case ocean
    case emerald
    case violet
    case amber

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .ocean: return "静谧蓝"
        case .emerald: return "翡翠绿"
        case .violet: return "极客紫"
        case .amber: return "暖琥珀"
        }
    }

    public var accentHexLight: String {
        switch self {
        case .ocean: return "#2468BA"
        case .emerald: return "#1A7F37"
        case .violet: return "#6E56CF"
        case .amber: return "#C2670A"
        }
    }

    public var accentHexDark: String {
        switch self {
        case .ocean: return "#5B9BF0"
        case .emerald: return "#3FB950"
        case .violet: return "#9C87F5"
        case .amber: return "#F59E0B"
        }
    }

    public func heatmapPalette(for theme: GitHubCardTheme) -> [String] {
        switch (self, theme) {
        case (.ocean, .light):
            return ["#EBEDF0", "#C6DCF7", "#8AB8EE", "#4E8EE0", "#2468BA"]
        case (.ocean, .dark):
            return ["#1E2430", "#1C3659", "#24528A", "#3875C4", "#5B9BF0"]
        case (.emerald, .light):
            return ["#EBEDF0", "#9BE9A8", "#40C463", "#30A14E", "#216E39"]
        case (.emerald, .dark):
            return ["#1E2430", "#0E4429", "#006D32", "#26A641", "#39D353"]
        case (.violet, .light):
            return ["#EBEDF0", "#DDD6FE", "#B7A6FB", "#8B6FF0", "#6E56CF"]
        case (.violet, .dark):
            return ["#1E2430", "#2E235C", "#4A3692", "#7257D4", "#9C87F5"]
        case (.amber, .light):
            return ["#EBEDF0", "#FDE68A", "#FBBF24", "#D97706", "#B45309"]
        case (.amber, .dark):
            return ["#1E2430", "#4A2E0B", "#7C460E", "#B86610", "#F59E0B"]
        }
    }
}

public enum GitHubCardDailyChartStyle: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case bars
    case heatmap

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .bars: return "柱状图"
        case .heatmap: return "热力格子"
        }
    }
}

public enum GitHubCardLanguage: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case zhHans = "zh-Hans"
    case en = "en"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .zhHans: return "简体中文"
        case .en: return "English"
        }
    }
}

/// Customizable presentation options controlling what the rendered SVG cards show.
/// Note: The underlying JSONL device ledger always preserves all 5 sources so nothing is lost when toggling options.
public struct GitHubCardRenderOptions: Codable, Equatable, Sendable {
    public static let minWindowDays = 7
    public static let maxWindowDays = 180
    public static let defaultWindowDays = 60
    public static let presetWindowDays: [Int] = [7, 14, 30, 60, 90]

    public var visibleSources: [GitHubCardSource]
    public var hideZeroSources: Bool
    public var windowDays: Int
    public var showAPIValue: Bool
    public var accentTheme: GitHubCardAccentTheme
    public var dailyChartStyle: GitHubCardDailyChartStyle
    public var language: GitHubCardLanguage

    public init(
        visibleSources: [GitHubCardSource] = GitHubCardSource.allCases,
        hideZeroSources: Bool = false,
        windowDays: Int = GitHubCardRenderOptions.defaultWindowDays,
        showAPIValue: Bool = true,
        accentTheme: GitHubCardAccentTheme = .ocean,
        dailyChartStyle: GitHubCardDailyChartStyle = .bars,
        language: GitHubCardLanguage = .zhHans
    ) {
        self.visibleSources = visibleSources
        self.hideZeroSources = hideZeroSources
        self.windowDays = Self.clampWindowDays(windowDays)
        self.showAPIValue = showAPIValue
        self.accentTheme = accentTheme
        self.dailyChartStyle = dailyChartStyle
        self.language = language
    }

    public static func clampWindowDays(_ days: Int) -> Int {
        min(max(days, minWindowDays), maxWindowDays)
    }

    /// Ordered non-empty list of selected sources (falls back to all 5 if user somehow cleared every source).
    public var effectiveVisibleSources: [GitHubCardSource] {
        let selected = Set(visibleSources)
        let ordered = GitHubCardSource.allCases.filter { selected.contains($0) }
        return ordered.isEmpty ? GitHubCardSource.allCases : ordered
    }

    public var clampedWindowDays: Int {
        Self.clampWindowDays(windowDays)
    }
}

/// One local-timezone calendar day of privacy-safe aggregate token usage.
/// Contains strictly numeric totals — never prompts, file paths, project names, or titles.
public struct GitHubCardDailyRecord: Equatable, Sendable {
    public var date: String
    public var claudeCode: Int64
    public var codex: Int64
    public var geminiCLI: Int64
    public var cursor: Int64
    public var antigravity: Int64
    public var estimatedCostUSD: Double?

    public var total: Int64 {
        let sum = max(0, claudeCode)
            + max(0, codex)
            + max(0, geminiCLI)
            + max(0, cursor)
            + max(0, antigravity)
        return sum
    }

    public init(
        date: String,
        claudeCode: Int64 = 0,
        codex: Int64 = 0,
        geminiCLI: Int64 = 0,
        cursor: Int64 = 0,
        antigravity: Int64 = 0,
        estimatedCostUSD: Double? = nil
    ) {
        self.date = date
        self.claudeCode = max(0, claudeCode)
        self.codex = max(0, codex)
        self.geminiCLI = max(0, geminiCLI)
        self.cursor = max(0, cursor)
        self.antigravity = max(0, antigravity)
        if let cost = estimatedCostUSD, cost.isFinite, cost > 0 {
            self.estimatedCostUSD = (cost * 10_000).rounded() / 10_000
        } else {
            self.estimatedCostUSD = nil
        }
    }

    public func tokens(for source: GitHubCardSource) -> Int64 {
        switch source {
        case .claudeCode: return claudeCode
        case .codex: return codex
        case .geminiCLI: return geminiCLI
        case .cursor: return cursor
        case .antigravity: return antigravity
        }
    }

    public func total(for sources: [GitHubCardSource]) -> Int64 {
        sources.reduce(Int64(0)) { $0 + tokens(for: $1) }
    }

    public mutating func setTokens(_ value: Int64, for source: GitHubCardSource) {
        let clamped = max(0, value)
        switch source {
        case .claudeCode: claudeCode = clamped
        case .codex: codex = clamped
        case .geminiCLI: geminiCLI = clamped
        case .cursor: cursor = clamped
        case .antigravity: antigravity = clamped
        }
    }

    public mutating func addTokens(_ delta: Int64, for source: GitHubCardSource) {
        guard delta > 0 else { return }
        setTokens(tokens(for: source) + delta, for: source)
    }

    public mutating func addEstimatedCostUSD(_ delta: Double) {
        guard delta.isFinite, delta > 0 else { return }
        let next = (estimatedCostUSD ?? 0) + delta
        estimatedCostUSD = (next * 10_000).rounded() / 10_000
    }
}

public struct GitHubCardConfig: Codable, Equatable, Sendable {
    public static let defaultRepository = ""
    public static let defaultDeviceName = "Mac"

    public var enabled: Bool
    public var repository: String
    public var deviceName: String
    public var autoPublishDaily: Bool
    public var autoPublishIntervalMinutes: Int
    public var lastPublishedDay: String?
    public var lastPublishedAt: Date?

    public static let minAutoPublishIntervalMinutes = 15
    public static let maxAutoPublishIntervalMinutes = 7 * 24 * 60
    public static let defaultAutoPublishIntervalMinutes = 24 * 60
    public static let presetAutoPublishIntervals: [Int] = [30, 60, 180, 360, 720, 1440]

    public static func clampAutoPublishInterval(_ minutes: Int) -> Int {
        min(max(minutes, minAutoPublishIntervalMinutes), maxAutoPublishIntervalMinutes)
    }

    public static func formatAutoPublishInterval(_ minutes: Int) -> String {
        let clamped = clampAutoPublishInterval(minutes)
        if clamped < 60 {
            return "每 \(clamped) 分钟"
        }
        if clamped % (24 * 60) == 0 {
            let days = clamped / (24 * 60)
            return days == 1 ? "每天一次（24 小时）" : "每 \(days) 天"
        }
        if clamped % 60 == 0 {
            return "每 \(clamped / 60) 小时"
        }
        return "每 \(clamped / 60) 小时 \(clamped % 60) 分钟"
    }

    public var clampedAutoPublishIntervalMinutes: Int {
        Self.clampAutoPublishInterval(autoPublishIntervalMinutes)
    }

    public var autoPublishIntervalSeconds: TimeInterval {
        TimeInterval(clampedAutoPublishIntervalMinutes * 60)
    }

    // Customization Options (backwards-compatible Codable)
    public var visibleSources: [GitHubCardSource]
    public var hideZeroSources: Bool
    public var windowDays: Int
    public var showAPIValue: Bool
    public var accentTheme: GitHubCardAccentTheme
    public var dailyChartStyle: GitHubCardDailyChartStyle
    public var cardLanguage: GitHubCardLanguage

    public init(
        enabled: Bool = false,
        repository: String = GitHubCardConfig.defaultRepository,
        deviceName: String = GitHubCardConfig.defaultDeviceName,
        autoPublishDaily: Bool = false,
        autoPublishIntervalMinutes: Int = GitHubCardConfig.defaultAutoPublishIntervalMinutes,
        lastPublishedDay: String? = nil,
        lastPublishedAt: Date? = nil,
        visibleSources: [GitHubCardSource] = GitHubCardSource.allCases,
        hideZeroSources: Bool = false,
        windowDays: Int = GitHubCardRenderOptions.defaultWindowDays,
        showAPIValue: Bool = true,
        accentTheme: GitHubCardAccentTheme = .ocean,
        dailyChartStyle: GitHubCardDailyChartStyle = .bars,
        cardLanguage: GitHubCardLanguage = .zhHans
    ) {
        self.enabled = enabled
        self.repository = repository
        self.deviceName = deviceName
        self.autoPublishDaily = autoPublishDaily
        self.autoPublishIntervalMinutes = Self.clampAutoPublishInterval(autoPublishIntervalMinutes)
        self.lastPublishedDay = lastPublishedDay
        self.lastPublishedAt = lastPublishedAt
        self.visibleSources = visibleSources
        self.hideZeroSources = hideZeroSources
        self.windowDays = GitHubCardRenderOptions.clampWindowDays(windowDays)
        self.showAPIValue = showAPIValue
        self.accentTheme = accentTheme
        self.dailyChartStyle = dailyChartStyle
        self.cardLanguage = cardLanguage
    }

    enum CodingKeys: String, CodingKey {
        case enabled, repository, deviceName, autoPublishDaily, autoPublishIntervalMinutes, lastPublishedDay, lastPublishedAt
        case visibleSources, hideZeroSources, windowDays, showAPIValue, accentTheme, dailyChartStyle, cardLanguage
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        self.repository = try c.decodeIfPresent(String.self, forKey: .repository) ?? Self.defaultRepository
        self.deviceName = try c.decodeIfPresent(String.self, forKey: .deviceName) ?? Self.defaultDeviceName
        self.autoPublishDaily = try c.decodeIfPresent(Bool.self, forKey: .autoPublishDaily) ?? false
        let rawInterval = try c.decodeIfPresent(Int.self, forKey: .autoPublishIntervalMinutes)
            ?? Self.defaultAutoPublishIntervalMinutes
        self.autoPublishIntervalMinutes = Self.clampAutoPublishInterval(rawInterval)
        self.lastPublishedDay = try c.decodeIfPresent(String.self, forKey: .lastPublishedDay)
        self.lastPublishedAt = try c.decodeIfPresent(Date.self, forKey: .lastPublishedAt)
        let decodedSources = try c.decodeIfPresent([GitHubCardSource].self, forKey: .visibleSources) ?? GitHubCardSource.allCases
        self.visibleSources = decodedSources.isEmpty ? GitHubCardSource.allCases : decodedSources
        self.hideZeroSources = try c.decodeIfPresent(Bool.self, forKey: .hideZeroSources) ?? false
        let rawDays = try c.decodeIfPresent(Int.self, forKey: .windowDays) ?? GitHubCardRenderOptions.defaultWindowDays
        self.windowDays = GitHubCardRenderOptions.clampWindowDays(rawDays)
        self.showAPIValue = try c.decodeIfPresent(Bool.self, forKey: .showAPIValue) ?? true
        self.accentTheme = try c.decodeIfPresent(GitHubCardAccentTheme.self, forKey: .accentTheme) ?? .ocean
        self.dailyChartStyle = try c.decodeIfPresent(GitHubCardDailyChartStyle.self, forKey: .dailyChartStyle) ?? .bars
        self.cardLanguage = try c.decodeIfPresent(GitHubCardLanguage.self, forKey: .cardLanguage) ?? .zhHans
    }

    public var renderOptions: GitHubCardRenderOptions {
        GitHubCardRenderOptions(
            visibleSources: visibleSources,
            hideZeroSources: hideZeroSources,
            windowDays: windowDays,
            showAPIValue: showAPIValue,
            accentTheme: accentTheme,
            dailyChartStyle: dailyChartStyle,
            language: cardLanguage
        )
    }

    public func isSourceVisible(_ source: GitHubCardSource) -> Bool {
        renderOptions.effectiveVisibleSources.contains(source)
    }

    public mutating func setSource(_ source: GitHubCardSource, visible: Bool) {
        var current = Set(renderOptions.effectiveVisibleSources)
        if visible {
            current.insert(source)
        } else if current.count > 1 {
            // Keep at least one agent selected so cards never render empty
            current.remove(source)
        }
        visibleSources = GitHubCardSource.allCases.filter { current.contains($0) }
    }

    /// Validates `owner/repo` format (alphanumeric, `.`, `_`, `-`).
    public var sanitizedRepository: String? {
        let trimmed = repository
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard trimmed.range(of: #"^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$"#, options: .regularExpression) != nil else {
            return nil
        }
        return trimmed
    }

    /// Safe filename stem for `tokenfield/data/<device>.jsonl` without traversal or path separators.
    public var sanitizedDeviceFilename: String {
        let trimmed = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        var out = ""
        var previousDash = false
        for scalar in trimmed.unicodeScalars {
            if allowed.contains(scalar) {
                out.unicodeScalars.append(scalar)
                previousDash = false
            } else if !previousDash && !out.isEmpty {
                out.append("-")
                previousDash = true
            }
        }
        let cleaned = out.trimmingCharacters(in: CharacterSet(charactersIn: "-_"))
        if cleaned.isEmpty { return "Mac" }
        return String(cleaned.prefix(48))
    }

    public var ledgerRelativePath: String {
        "tokenfield/data/\(sanitizedDeviceFilename).jsonl"
    }
}

public struct GitHubCardSourceTotal: Equatable, Sendable, Identifiable {
    public var id: GitHubCardSource { source }
    public var source: GitHubCardSource
    public var tokens: Int64

    public init(source: GitHubCardSource, tokens: Int64) {
        self.source = source
        self.tokens = max(0, tokens)
    }
}

public struct GitHubCardDailyPoint: Equatable, Sendable, Identifiable {
    public var id: String { date }
    public var date: String
    public var totalTokens: Int64
    /// Normalized 5-level intensity (0...4), aligned with `QuotaHeatmapEngine`.
    public var level: Int

    public init(date: String, totalTokens: Int64, level: Int) {
        self.date = date
        self.totalTokens = max(0, totalTokens)
        self.level = min(max(level, 0), 4)
    }
}

public struct GitHubCardSummary: Equatable, Sendable {
    public var referenceDate: String
    public var cumulativeTokens: Int64
    public var todayTokens: Int64
    public var equivalentAPIValue: Double?
    public var displayCurrency: Currency
    public var perSourceTotals: [GitHubCardSourceTotal]
    public var dailySeries: [GitHubCardDailyPoint]
    public var peakDayDate: String?
    public var peakDayTokens: Int64
    public var sevenDayAverageTokens: Int64
    public var activeDaysIn60: Int
    public var windowDays: Int
    public var windowTotalTokens: Int64
    public var currentStreakDays: Int
    public var longestStreakDays: Int

    public var activeDaysInWindow: Int { activeDaysIn60 }

    public init(
        referenceDate: String,
        cumulativeTokens: Int64,
        todayTokens: Int64,
        equivalentAPIValue: Double?,
        displayCurrency: Currency,
        perSourceTotals: [GitHubCardSourceTotal],
        dailySeries: [GitHubCardDailyPoint],
        peakDayDate: String?,
        peakDayTokens: Int64,
        sevenDayAverageTokens: Int64,
        activeDaysIn60: Int,
        windowDays: Int = GitHubCardRenderOptions.defaultWindowDays,
        windowTotalTokens: Int64 = 0,
        currentStreakDays: Int = 0,
        longestStreakDays: Int = 0
    ) {
        self.referenceDate = referenceDate
        self.cumulativeTokens = max(0, cumulativeTokens)
        self.todayTokens = max(0, todayTokens)
        self.equivalentAPIValue = equivalentAPIValue
        self.displayCurrency = displayCurrency
        self.perSourceTotals = perSourceTotals
        self.dailySeries = dailySeries
        self.peakDayDate = peakDayDate
        self.peakDayTokens = max(0, peakDayTokens)
        self.sevenDayAverageTokens = max(0, sevenDayAverageTokens)
        self.activeDaysIn60 = max(0, activeDaysIn60)
        self.windowDays = GitHubCardRenderOptions.clampWindowDays(windowDays)
        self.windowTotalTokens = max(0, windowTotalTokens)
        self.currentStreakDays = max(0, currentStreakDays)
        self.longestStreakDays = max(0, longestStreakDays)
    }
}

public enum GitHubCardTheme: String, CaseIterable, Sendable {
    case light
    case dark
}

public struct GitHubCardRenderBundle: Equatable, Sendable {
    public var summary: GitHubCardSummary
    public var statsLightSVG: String
    public var statsDarkSVG: String
    public var dailyLightSVG: String
    public var dailyDarkSVG: String
    public var deviceJSONL: String

    public init(
        summary: GitHubCardSummary,
        statsLightSVG: String,
        statsDarkSVG: String,
        dailyLightSVG: String,
        dailyDarkSVG: String,
        deviceJSONL: String
    ) {
        self.summary = summary
        self.statsLightSVG = statsLightSVG
        self.statsDarkSVG = statsDarkSVG
        self.dailyLightSVG = dailyLightSVG
        self.dailyDarkSVG = dailyDarkSVG
        self.deviceJSONL = deviceJSONL
    }
}
