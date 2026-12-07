import Foundation

/// Pure static SVG renderer for Tokenfield GitHub Profile Cards.
/// Guarantees: no embedded scripts, no event handlers, no external resources, deterministic thousands formatting.
public enum GitHubCardSVGRenderer {
    public static let cardWidth: Int = 500
    public static let cardHeight: Int = 312

    private static let fontStack = "-apple-system, BlinkMacSystemFont, 'SF Pro Text', 'PingFang SC', 'Segoe UI', Helvetica, Arial, sans-serif"

    private struct Palette {
        let background: String
        let surface: String
        let border: String
        let divider: String
        let textPrimary: String
        let textSecondary: String
        let textMuted: String
        let accent: String
        let track: String
        let heatmap: [String] // levels 0...4

        static func forTheme(_ theme: GitHubCardTheme, accentTheme: GitHubCardAccentTheme) -> Palette {
            switch theme {
            case .light:
                return Palette(
                    background: "#FFFFFF",
                    surface: "#F6F8FA",
                    border: "#E5E7EB",
                    divider: "#E5E7EB",
                    textPrimary: "#111827",
                    textSecondary: "#4B5563",
                    textMuted: "#6B7280",
                    accent: accentTheme.accentHexLight,
                    track: "#EBEDF0",
                    heatmap: accentTheme.heatmapPalette(for: .light)
                )
            case .dark:
                return Palette(
                    background: "#0E1015",
                    surface: "#161A22",
                    border: "#262B36",
                    divider: "#262B36",
                    textPrimary: "#F3F4F6",
                    textSecondary: "#CBD5E1",
                    textMuted: "#94A3B8",
                    accent: accentTheme.accentHexDark,
                    track: "#1E2430",
                    heatmap: accentTheme.heatmapPalette(for: .dark)
                )
            }
        }
    }

    // MARK: - Formatting

    public static func formatInteger(_ value: Int64) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = ","
        formatter.groupingSize = 3
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.string(from: NSNumber(value: max(0, value))) ?? "\(max(0, value))"
    }

    public static func formatMoney(_ value: Double?, currency: Currency) -> String {
        guard let value, value.isFinite else { return "—" }
        let safe = max(0, value)
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = ","
        formatter.groupingSize = 3
        formatter.locale = Locale(identifier: "en_US_POSIX")
        switch currency {
        case .cny:
            formatter.minimumFractionDigits = 2
            formatter.maximumFractionDigits = 2
            let num = formatter.string(from: NSNumber(value: safe)) ?? String(format: "%.2f", safe)
            return "¥\(num)"
        case .usd:
            formatter.minimumFractionDigits = 2
            formatter.maximumFractionDigits = 2
            let num = formatter.string(from: NSNumber(value: safe)) ?? String(format: "%.2f", safe)
            return "$\(num)"
        case .jpy:
            formatter.minimumFractionDigits = 0
            formatter.maximumFractionDigits = 0
            let num = formatter.string(from: NSNumber(value: safe.rounded())) ?? "\(Int(safe.rounded()))"
            return "JP¥\(num)"
        }
    }

    private static func escapeXML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    // MARK: - Card A: Totals & Per-Source Breakdown (`stats.svg` / `stats-dark.svg`)

    public static func renderStatsCard(
        summary: GitHubCardSummary,
        theme: GitHubCardTheme,
        options: GitHubCardRenderOptions = GitHubCardRenderOptions()
    ) -> String {
        let p = Palette.forTheme(theme, accentTheme: options.accentTheme)
        let isEN = options.language == .en
        let width = cardWidth
        let height = cardHeight

        let totalStr = formatInteger(summary.cumulativeTokens)
        let todayStr = formatInteger(summary.todayTokens)
        let refDate = escapeXML(summary.referenceDate)

        let thirdMetricLabel: String
        let thirdMetricValue: String
        if options.showAPIValue {
            thirdMetricLabel = isEN ? "Est. API Value" : "等价 API 价值"
            thirdMetricValue = escapeXML(formatMoney(summary.equivalentAPIValue, currency: summary.displayCurrency))
        } else {
            thirdMetricLabel = isEN ? "Active Streak" : "连续活跃"
            thirdMetricValue = isEN ? "\(summary.currentStreakDays)d" : "\(summary.currentStreakDays) 天"
        }

        let displayedSources = summary.perSourceTotals
        let rowCount = max(displayedSources.count, 1)
        let maxSourceTokens = max(displayedSources.map(\.tokens).max() ?? 0, 1)
        let totalDouble = Double(max(summary.cumulativeTokens, 1))

        // Dynamically balance vertical rhythm when user displays fewer than 5 agents
        let rowStep: Int
        let startY: Int
        let barHeight: Int
        switch rowCount {
        case 1:
            rowStep = 34; startY = 208; barHeight = 9
        case 2:
            rowStep = 38; startY = 192; barHeight = 8
        case 3:
            rowStep = 32; startY = 182; barHeight = 8
        case 4:
            rowStep = 28; startY = 176; barHeight = 7
        default:
            rowStep = 24; startY = 172; barHeight = 7
        }

        let barX = 148
        let barMaxWidth = 176.0
        let barRadius = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), Double(barHeight) / 2.0)

        var rowsSVG = ""
        for (idx, item) in displayedSources.enumerated() {
            let y = startY + idx * rowStep
            let dotColor = theme == .light ? item.source.accentHexLight : item.source.accentHexDark
            let label = escapeXML(item.source.displayName)
            let countText = formatInteger(item.tokens)
            let pct: String
            if summary.cumulativeTokens > 0 {
                let ratio = (Double(item.tokens) / totalDouble) * 100.0
                pct = String(format: "%.0f%%", locale: Locale(identifier: "en_US_POSIX"), ratio)
            } else {
                pct = "0%"
            }
            let barWidth: Double
            if item.tokens > 0 {
                barWidth = max(4.0, (Double(item.tokens) / Double(maxSourceTokens)) * barMaxWidth)
            } else {
                barWidth = 0
            }
            let barWStr = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), barWidth)
            let barY = y - barHeight - 1

            rowsSVG += """
              <circle cx="28" cy="\(y - 4)" r="4" fill="\(dotColor)"/>
              <text x="40" y="\(y)" fill="\(p.textPrimary)" font-size="12" font-weight="500">\(label)</text>
              <rect x="\(barX)" y="\(barY)" width="\(Int(barMaxWidth))" height="\(barHeight)" rx="\(barRadius)" fill="\(p.track)"/>
            """
            if barWidth > 0 {
                rowsSVG += """
                  <rect x="\(barX)" y="\(barY)" width="\(barWStr)" height="\(barHeight)" rx="\(barRadius)" fill="\(dotColor)"/>
                """
            }
            rowsSVG += """
              <text x="438" y="\(y)" text-anchor="end" fill="\(p.textPrimary)" font-size="12" font-weight="600" style="font-variant-numeric: tabular-nums;">\(countText)</text>
              <text x="476" y="\(y)" text-anchor="end" fill="\(p.textMuted)" font-size="11" style="font-variant-numeric: tabular-nums;">\(pct)</text>
            """
        }

        let sourceHeaderText = isEN
            ? "By Tool (\(displayedSources.count))"
            : "分来源小计（\(displayedSources.count) 工具）"
        let streakHintSVG: String
        if options.showAPIValue && summary.currentStreakDays > 0 {
            let label = isEN ? "\(summary.currentStreakDays)-day streak" : "连续活跃 \(summary.currentStreakDays) 天"
            streakHintSVG = "<text x=\"476\" y=\"153\" text-anchor=\"end\" fill=\"\(p.textMuted)\" font-size=\"11\" style=\"font-variant-numeric: tabular-nums;\">\(label)</text>"
        } else if !options.showAPIValue && summary.longestStreakDays > 0 {
            let label = isEN ? "Best \(summary.longestStreakDays)d" : "最长连续 \(summary.longestStreakDays) 天"
            streakHintSVG = "<text x=\"476\" y=\"153\" text-anchor=\"end\" fill=\"\(p.textMuted)\" font-size=\"11\" style=\"font-variant-numeric: tabular-nums;\">\(label)</text>"
        } else {
            streakHintSVG = ""
        }

        let cardTitle = isEN ? "Tokenfield · AI Token Usage" : "Tokenfield · AI Token 总量"
        let asOfText = isEN ? "As of \(refDate)" : "截至 \(refDate)"
        let totalLabel = isEN ? "Total Tokens" : "累计总 Token"
        let todayLabel = isEN ? "Today" : "今日 Token"
        let footerText = isEN
            ? "Local aggregates · Local timezone · Zero prompts uploaded"
            : "本地聚合统计 · 按本地时区划分日界 · 不含对话内容"

        return """
        <svg xmlns="http://www.w3.org/2000/svg" width="\(width)" height="\(height)" viewBox="0 0 \(width) \(height)" role="img" aria-label="Tokenfield AI Token Stats">
          <title>\(cardTitle) (\(refDate))</title>
          <rect x="0.5" y="0.5" width="\(width - 1)" height="\(height - 1)" rx="14" fill="\(p.background)" stroke="\(p.border)"/>
          <g font-family="\(fontStack)">
            <circle cx="28" cy="30" r="5" fill="\(p.accent)"/>
            <text x="40" y="34" fill="\(p.textPrimary)" font-size="14" font-weight="600">\(cardTitle)</text>
            <text x="476" y="34" text-anchor="end" fill="\(p.textMuted)" font-size="11">\(asOfText)</text>
            <line x1="24" y1="50" x2="476" y2="50" stroke="\(p.divider)" stroke-width="1"/>

            <rect x="24" y="64" width="452" height="68" rx="10" fill="\(p.surface)"/>
            <text x="40" y="85" fill="\(p.textMuted)" font-size="11" font-weight="500">\(totalLabel)</text>
            <text x="40" y="114" fill="\(p.textPrimary)" font-size="19" font-weight="700" style="font-variant-numeric: tabular-nums;">\(totalStr)</text>

            <line x1="202" y1="76" x2="202" y2="120" stroke="\(p.divider)" stroke-width="1"/>
            <text x="218" y="85" fill="\(p.textMuted)" font-size="11" font-weight="500">\(todayLabel)</text>
            <text x="218" y="114" fill="\(p.accent)" font-size="19" font-weight="700" style="font-variant-numeric: tabular-nums;">\(todayStr)</text>

            <line x1="348" y1="76" x2="348" y2="120" stroke="\(p.divider)" stroke-width="1"/>
            <text x="364" y="85" fill="\(p.textMuted)" font-size="11" font-weight="500">\(thirdMetricLabel)</text>
            <text x="364" y="114" fill="\(p.textPrimary)" font-size="19" font-weight="700" style="font-variant-numeric: tabular-nums;">\(thirdMetricValue)</text>

            <text x="24" y="153" fill="\(p.textMuted)" font-size="11" font-weight="600">\(sourceHeaderText)</text>
            \(streakHintSVG)
        \(rowsSVG)
            <text x="24" y="296" fill="\(p.textMuted)" font-size="10">\(footerText)</text>
          </g>
        </svg>
        """
    }

    // MARK: - Card B: Last N Days Daily Usage (`daily.svg` / `daily-dark.svg`)

    public static func renderDailyCard(
        summary: GitHubCardSummary,
        theme: GitHubCardTheme,
        options: GitHubCardRenderOptions = GitHubCardRenderOptions()
    ) -> String {
        let p = Palette.forTheme(theme, accentTheme: options.accentTheme)
        let isEN = options.language == .en
        let width = cardWidth
        let height = cardHeight
        let totalDays = max(summary.dailySeries.count, summary.windowDays)
        let avgWindowDays = min(7, totalDays)

        let peakTokensLabel: String
        let peakDateSub: String
        if let peakDate = summary.peakDayDate, summary.peakDayTokens > 0 {
            peakTokensLabel = formatInteger(summary.peakDayTokens)
            peakDateSub = escapeXML(peakDate)
        } else {
            peakTokensLabel = "—"
            peakDateSub = isEN ? "No data" : "暂无数据"
        }
        let avgTokensLabel = formatInteger(summary.sevenDayAverageTokens)
        let activeLabel = "\(summary.activeDaysInWindow) / \(totalDays)"

        // Legend (5 squares matching selected theme palette)
        var legendSVG = ""
        if isEN {
            legendSVG += "<text x=\"388\" y=\"34\" text-anchor=\"end\" fill=\"\(p.textMuted)\" font-size=\"10\">Less</text>"
            for level in 0..<5 {
                let lx = 394 + level * 11
                legendSVG += "<rect x=\"\(lx)\" y=\"25\" width=\"8.5\" height=\"8.5\" rx=\"2\" fill=\"\(p.heatmap[level])\"/>"
            }
            legendSVG += "<text x=\"452\" y=\"34\" fill=\"\(p.textMuted)\" font-size=\"10\">More</text>"
        } else {
            legendSVG += "<text x=\"398\" y=\"34\" text-anchor=\"end\" fill=\"\(p.textMuted)\" font-size=\"10\">低</text>"
            for level in 0..<5 {
                let lx = 404 + level * 12
                legendSVG += "<rect x=\"\(lx)\" y=\"25\" width=\"9\" height=\"9\" rx=\"2\" fill=\"\(p.heatmap[level])\"/>"
            }
            legendSVG += "<text x=\"468\" y=\"34\" fill=\"\(p.textMuted)\" font-size=\"10\">高</text>"
        }

        let chartSVG: String
        switch options.dailyChartStyle {
        case .bars:
            chartSVG = renderDailyBarsChart(summary: summary, palette: p)
        case .heatmap:
            chartSVG = renderDailyHeatmapGrid(summary: summary, palette: p)
        }

        let firstDate = escapeXML(summary.dailySeries.first?.date ?? "")
        let midDate = escapeXML(summary.dailySeries.isEmpty ? "" : summary.dailySeries[summary.dailySeries.count / 2].date)
        let lastDate = escapeXML(summary.dailySeries.last?.date ?? summary.referenceDate)

        let dailyTitle = isEN ? "Last \(totalDays) Days Token Usage" : "近 \(totalDays) 天每日 Token 消耗"
        let peakHeader = isEN ? "Peak Day" : "最高日"
        let avgHeader = isEN ? "\(avgWindowDays)-Day Average" : "近 \(avgWindowDays) 日均值"
        let avgUnit = isEN ? "tokens / day" : "tokens / 天"
        let activeHeader = isEN ? "Active Days" : "活跃天数"
        let activeSub = isEN ? "last \(totalDays) days" : "最近 \(totalDays) 天"
        let footerText = isEN
            ? "Local aggregates · Local timezone · Zero prompts uploaded"
            : "本地聚合统计 · 按本地时区划分日界 · 不含对话内容"

        return """
        <svg xmlns="http://www.w3.org/2000/svg" width="\(width)" height="\(height)" viewBox="0 0 \(width) \(height)" role="img" aria-label="Tokenfield \(totalDays)-Day Daily Token Usage">
          <title>Tokenfield · \(dailyTitle)</title>
          <rect x="0.5" y="0.5" width="\(width - 1)" height="\(height - 1)" rx="14" fill="\(p.background)" stroke="\(p.border)"/>
          <g font-family="\(fontStack)">
            <circle cx="28" cy="30" r="5" fill="\(p.accent)"/>
            <text x="40" y="34" fill="\(p.textPrimary)" font-size="14" font-weight="600">\(dailyTitle)</text>
            \(legendSVG)
            <line x1="24" y1="50" x2="476" y2="50" stroke="\(p.divider)" stroke-width="1"/>

            <rect x="24" y="64" width="452" height="68" rx="10" fill="\(p.surface)"/>
            <text x="40" y="83" fill="\(p.textMuted)" font-size="11" font-weight="500">\(peakHeader)</text>
            <text x="40" y="106" fill="\(p.textPrimary)" font-size="16" font-weight="700" style="font-variant-numeric: tabular-nums;">\(peakTokensLabel)</text>
            <text x="40" y="122" fill="\(p.textMuted)" font-size="10" style="font-variant-numeric: tabular-nums;">\(peakDateSub)</text>

            <line x1="202" y1="76" x2="202" y2="120" stroke="\(p.divider)" stroke-width="1"/>
            <text x="218" y="83" fill="\(p.textMuted)" font-size="11" font-weight="500">\(avgHeader)</text>
            <text x="218" y="106" fill="\(p.accent)" font-size="16" font-weight="700" style="font-variant-numeric: tabular-nums;">\(avgTokensLabel)</text>
            <text x="218" y="122" fill="\(p.textMuted)" font-size="10">\(avgUnit)</text>

            <line x1="358" y1="76" x2="358" y2="120" stroke="\(p.divider)" stroke-width="1"/>
            <text x="374" y="83" fill="\(p.textMuted)" font-size="11" font-weight="500">\(activeHeader)</text>
            <text x="374" y="106" fill="\(p.textPrimary)" font-size="16" font-weight="700" style="font-variant-numeric: tabular-nums;">\(activeLabel)</text>
            <text x="374" y="122" fill="\(p.textMuted)" font-size="10">\(activeSub)</text>

        \(chartSVG)
            <text x="24" y="274" fill="\(p.textMuted)" font-size="10" style="font-variant-numeric: tabular-nums;">\(firstDate)</text>
            <text x="250" y="274" text-anchor="middle" fill="\(p.textMuted)" font-size="10" style="font-variant-numeric: tabular-nums;">\(midDate)</text>
            <text x="476" y="274" text-anchor="end" fill="\(p.textMuted)" font-size="10" style="font-variant-numeric: tabular-nums;">\(lastDate)</text>
            <text x="24" y="296" fill="\(p.textMuted)" font-size="10">\(footerText)</text>
          </g>
        </svg>
        """
    }

    private static func renderDailyBarsChart(summary: GitHubCardSummary, palette p: Palette) -> String {
        let chartLeft = 24.0
        let chartWidth = 452.0
        let chartBottom = 256.0
        let chartMaxHeight = 104.0
        let count = max(summary.dailySeries.count, 1)
        let step = chartWidth / Double(count)
        let gap: Double
        if count <= 14 {
            gap = 6.0
        } else if count <= 35 {
            gap = 3.0
        } else if count <= 75 {
            gap = 2.0
        } else {
            gap = 0.8
        }
        let maxBarCap: Double = count <= 14 ? 26.0 : (count <= 30 ? 14.0 : 8.0)
        let barWidth = min(maxBarCap, max(1.6, step - gap))
        let rxStr = count <= 14 ? "4" : (count <= 75 ? "2" : "1")
        let maxTokens = Double(max(summary.peakDayTokens, 1))

        var out = "    <line x1=\"24\" y1=\"257\" x2=\"476\" y2=\"257\" stroke=\"\(p.divider)\" stroke-width=\"1\"/>\n"
        for (idx, point) in summary.dailySeries.enumerated() {
            let x = chartLeft + Double(idx) * step + (step - barWidth) / 2.0
            let h: Double
            if point.totalTokens <= 0 {
                h = 5.0
            } else {
                h = max(8.0, (Double(point.totalTokens) / maxTokens) * chartMaxHeight)
            }
            let y = chartBottom - h
            let fill = p.heatmap[min(max(point.level, 0), 4)]
            let xStr = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), x)
            let yStr = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), y)
            let wStr = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), barWidth)
            let hStr = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), h)
            let dayEsc = escapeXML(point.date)
            let tokEsc = formatInteger(point.totalTokens)
            out += "      <rect data-day=\"\(dayEsc)\" x=\"\(xStr)\" y=\"\(yStr)\" width=\"\(wStr)\" height=\"\(hStr)\" rx=\"\(rxStr)\" fill=\"\(fill)\"><title>\(dayEsc): \(tokEsc) tokens</title></rect>\n"
        }
        return out
    }

    private static func renderDailyHeatmapGrid(summary: GitHubCardSummary, palette p: Palette) -> String {
        let points = summary.dailySeries
        let count = max(points.count, 1)
        let boxLeft = 24.0
        let boxWidth = 452.0
        let boxTop = 148.0
        let boxHeight = 104.0

        // Choose visually balanced row count for any day range (7...180)
        let rows: Int
        if count <= 10 {
            rows = 1
        } else if count <= 21 {
            rows = 2
        } else if count <= 35 {
            rows = 3
        } else if count <= 70 {
            rows = 5
        } else {
            rows = 7
        }
        let cols = Int(ceil(Double(count) / Double(rows)))
        let gap: Double = cols > 20 ? 3.0 : (cols > 12 ? 4.0 : 6.0)
        let cellByWidth = (boxWidth - gap * Double(max(cols - 1, 0))) / Double(max(cols, 1))
        let cellByHeight = (boxHeight - gap * Double(max(rows - 1, 0))) / Double(max(rows, 1))
        let cellSize = max(5.0, min(cellByWidth, cellByHeight, 34.0))
        let gridWidth = Double(cols) * cellSize + Double(max(cols - 1, 0)) * gap
        let gridHeight = Double(rows) * cellSize + Double(max(rows - 1, 0)) * gap
        let originX = boxLeft + (boxWidth - gridWidth) / 2.0
        let originY = boxTop + (boxHeight - gridHeight) / 2.0
        let rx = min(5.0, max(1.8, cellSize * 0.24))
        let rxStr = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), rx)
        let sizeStr = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), cellSize)

        var out = "    <line x1=\"24\" y1=\"257\" x2=\"476\" y2=\"257\" stroke=\"\(p.divider)\" stroke-width=\"1\"/>\n"
        for (idx, point) in points.enumerated() {
            let col = idx / rows
            let row = idx % rows
            let x = originX + Double(col) * (cellSize + gap)
            let y = originY + Double(row) * (cellSize + gap)
            let fill = p.heatmap[min(max(point.level, 0), 4)]
            let xStr = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), x)
            let yStr = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), y)
            let dayEsc = escapeXML(point.date)
            let tokEsc = formatInteger(point.totalTokens)
            out += "      <rect data-day=\"\(dayEsc)\" x=\"\(xStr)\" y=\"\(yStr)\" width=\"\(sizeStr)\" height=\"\(sizeStr)\" rx=\"\(rxStr)\" fill=\"\(fill)\"><title>\(dayEsc): \(tokEsc) tokens</title></rect>\n"
        }
        return out
    }
}

public enum GitHubCardReadmeSnippet {
    /// Generates ready-to-paste GitHub profile README Markdown supporting light/dark mode
    /// with side-by-side full-width 2-column layout.
    public static func markdown(repository: String = GitHubCardConfig.defaultRepository) -> String {
        let trimmed = repository.trimmingCharacters(in: .whitespacesAndNewlines)
        let comment = trimmed.isEmpty ? "" : "<!-- Tokenfield GitHub Cards · \(trimmed) -->\n"
        return """
        \(comment)<p align="center">
          <picture>
            <source media="(prefers-color-scheme: dark)" srcset="tokenfield/stats-dark.svg" />
            <source media="(prefers-color-scheme: light)" srcset="tokenfield/stats.svg" />
            <img alt="Tokenfield AI Token Stats" src="tokenfield/stats.svg" width="49%" />
          </picture>
          <picture>
            <source media="(prefers-color-scheme: dark)" srcset="tokenfield/daily-dark.svg" />
            <source media="(prefers-color-scheme: light)" srcset="tokenfield/daily.svg" />
            <img alt="Tokenfield Daily Token Usage" src="tokenfield/daily.svg" width="49%" />
          </picture>
        </p>
        """
    }
}
