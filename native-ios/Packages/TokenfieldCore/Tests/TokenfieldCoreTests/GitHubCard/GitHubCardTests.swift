import XCTest
@testable import TokenfieldCore

final class GitHubCardTests: XCTestCase {
    private var shanghaiCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        cal.locale = Locale(identifier: "en_US_POSIX")
        return cal
    }

    func testStatsAndDailySVGRenderExactNumbersAndStayStatic() {
        let cal = shanghaiCalendar
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 10, minute: 0))!

        let records: [GitHubCardDailyRecord] = [
            GitHubCardDailyRecord(
                date: "2026-11-20",
                claudeCode: 1_200_000,
                codex: 800_000,
                geminiCLI: 150_000,
                cursor: 250_000,
                antigravity: 600_000,
                estimatedCostUSD: 14.50
            ),
            GitHubCardDailyRecord(
                date: "2026-12-03",
                claudeCode: 500_000,
                codex: 3_500_000,
                geminiCLI: 200_000,
                cursor: 100_000,
                antigravity: 700_000,
                estimatedCostUSD: 22.00
            ),
            GitHubCardDailyRecord(
                date: "2026-12-06",
                claudeCode: 300_000,
                codex: 700_000,
                geminiCLI: 50_000,
                cursor: 150_000,
                antigravity: 900_000,
                estimatedCostUSD: 10.25
            )
        ]

        // Totals:
        // claudeCode = 2,000,000
        // codex      = 5,000,000
        // geminiCLI  =   400,000
        // cursor     =   500,000
        // antigravity= 2,200,000
        // cumulative = 10,100,000
        // today (12-06) = 2,100,000
        // peak in 60d = 2026-12-03 (5,000,000)
        // last 7 days (11-30..12-06) = (5,000,000 + 2,100,000) / 7 = 1,014,286 (rounded)
        // equivalent API value in USD = $46.75

        let settings = AppSettings(usdRate: 7.1, displayCurrency: .usd)
        let summary = GitHubCardAggregator.summarize(
            records: records,
            settings: settings,
            now: now,
            calendar: cal
        )

        XCTAssertEqual(summary.referenceDate, "2026-12-06")
        XCTAssertEqual(summary.cumulativeTokens, 10_100_000)
        XCTAssertEqual(summary.todayTokens, 2_100_000)
        XCTAssertEqual(summary.peakDayDate, "2026-12-03")
        XCTAssertEqual(summary.peakDayTokens, 5_000_000)
        XCTAssertEqual(summary.sevenDayAverageTokens, 1_014_286)
        XCTAssertEqual(summary.dailySeries.count, 60)
        XCTAssertEqual(summary.dailySeries.last?.date, "2026-12-06")
        XCTAssertEqual(summary.equivalentAPIValue ?? 0, 46.75, accuracy: 0.001)

        let statsLight = GitHubCardSVGRenderer.renderStatsCard(summary: summary, theme: .light)
        let statsDark = GitHubCardSVGRenderer.renderStatsCard(summary: summary, theme: .dark)
        let dailyLight = GitHubCardSVGRenderer.renderDailyCard(summary: summary, theme: .light)
        let dailyDark = GitHubCardSVGRenderer.renderDailyCard(summary: summary, theme: .dark)

        // Card A assertions (both themes)
        for svg in [statsLight, statsDark] {
            XCTAssertTrue(svg.contains("<svg"))
            XCTAssertTrue(svg.contains("width=\"500\""))
            XCTAssertTrue(svg.contains("10,100,000"))
            XCTAssertTrue(svg.contains("2,100,000"))
            XCTAssertTrue(svg.contains("$46.75"))
            XCTAssertTrue(svg.contains("Claude Code"))
            XCTAssertTrue(svg.contains("2,000,000"))
            XCTAssertTrue(svg.contains("Codex"))
            XCTAssertTrue(svg.contains("5,000,000"))
            XCTAssertTrue(svg.contains("Gemini CLI"))
            XCTAssertTrue(svg.contains("400,000"))
            XCTAssertTrue(svg.contains("Cursor"))
            XCTAssertTrue(svg.contains("500,000"))
            XCTAssertTrue(svg.contains("Antigravity"))
            XCTAssertTrue(svg.contains("2,200,000"))
            XCTAssertFalse(svg.lowercased().contains("<script"))
            XCTAssertFalse(svg.lowercased().contains("onload="))
            XCTAssertFalse(svg.lowercased().contains("javascript:"))
        }
        XCTAssertTrue(statsLight.contains("#FFFFFF"))
        XCTAssertTrue(statsDark.contains("#0E1015"))
        XCTAssertNotEqual(statsLight, statsDark)

        // Card B assertions (both themes)
        for svg in [dailyLight, dailyDark] {
            XCTAssertTrue(svg.contains("<svg"))
            XCTAssertTrue(svg.contains("width=\"500\""))
            XCTAssertTrue(svg.contains("height=\"312\""))
            XCTAssertTrue(svg.contains("2026-12-03"))
            XCTAssertTrue(svg.contains("5,000,000"))
            XCTAssertTrue(svg.contains("1,014,286"))
            XCTAssertFalse(svg.lowercased().contains("<script"))
            XCTAssertFalse(svg.lowercased().contains("onload="))
            // 60 daily bar rects tagged with data-day
            XCTAssertEqual(svg.components(separatedBy: "data-day=\"").count - 1, 60)
        }
        XCTAssertTrue(dailyLight.contains("#FFFFFF"))
        XCTAssertTrue(dailyDark.contains("#0E1015"))
        XCTAssertNotEqual(dailyLight, dailyDark)
    }

    func testJSONLLedgerIsIdempotentAndPreservesHistoricalDays() {
        let day1 = GitHubCardDailyRecord(
            date: "2026-12-04",
            claudeCode: 100_000,
            codex: 200_000,
            geminiCLI: 0,
            cursor: 50_000,
            antigravity: 150_000,
            estimatedCostUSD: 2.5
        )
        let day2Initial = GitHubCardDailyRecord(
            date: "2026-12-06",
            claudeCode: 10_000,
            codex: 20_000,
            geminiCLI: 5_000,
            cursor: 0,
            antigravity: 30_000,
            estimatedCostUSD: 0.4
        )
        let day2Updated = GitHubCardDailyRecord(
            date: "2026-12-06",
            claudeCode: 40_000,
            codex: 80_000,
            geminiCLI: 10_000,
            cursor: 20_000,
            antigravity: 100_000,
            estimatedCostUSD: 1.8
        )

        let firstJSONL = GitHubCardLedger.encodeJSONL([day2Initial, day1])
        let parsedFirst = GitHubCardLedger.parseJSONL(firstJSONL)
        XCTAssertEqual(parsedFirst.map(\.date), ["2026-12-04", "2026-12-06"])
        XCTAssertEqual(parsedFirst[1].total, 65_000)

        let upserted = GitHubCardLedger.upsert(existing: parsedFirst, updates: [day2Updated])
        XCTAssertEqual(upserted.count, 2)
        XCTAssertEqual(upserted[0], day1)
        XCTAssertEqual(upserted[1], day2Updated)
        XCTAssertEqual(upserted[1].total, 250_000)

        // Writing same update again yields byte-identical JSONL
        let secondJSONL = GitHubCardLedger.encodeJSONL(upserted)
        let thirdJSONL = GitHubCardLedger.encodeJSONL(
            GitHubCardLedger.upsert(existing: GitHubCardLedger.parseJSONL(secondJSONL), updates: [day2Updated])
        )
        XCTAssertEqual(secondJSONL, thirdJSONL)

        // Verify JSONL contains only aggregate numbers and never prompt/path keys
        XCTAssertEqual(secondJSONL.split(separator: "\n").count, 2)
        XCTAssertTrue(secondJSONL.contains("\"date\":\"2026-12-06\""))
        XCTAssertTrue(secondJSONL.contains("\"total\":250000"))
        XCTAssertFalse(secondJSONL.contains("prompt"))
        XCTAssertFalse(secondJSONL.contains("workspace"))
        XCTAssertFalse(secondJSONL.contains("/Users/"))
    }

    func testLocalTimezoneDayBoundaryDoesNotDriftToUTC() {
        let cal = shanghaiCalendar
        // 2026-12-06 00:30:00 +08:00 is 2026-12-05 16:30:00 UTC!
        let localEarlyMorning = cal.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 0, minute: 30))!

        let agyBridge = AntigravityQuotaBridgeSnapshot(
            source: "plugin-transcripts",
            updatedAt: localEarlyMorning,
            activeModel: "gemini-3.8-flash",
            todayUsage: AntigravityTokenUsageBucket(
                model: "gemini-3.8-flash",
                inputTokens: 800_000,
                outputTokens: 200_000,
                cacheReadTokens: 0,
                totalTokens: 1_000_000,
                requests: 12,
                lastActivityAt: localEarlyMorning
            )
        )
        let agySnapshot = AntigravityMonitorSnapshot(
            sessions: [],
            scannedAt: localEarlyMorning,
            warnings: 0,
            quotaBridge: agyBridge
        )

        let input = GitHubCardAggregationInput(
            codexSnapshot: nil,
            antigravitySnapshot: agySnapshot,
            claudeCodeSnapshot: nil,
            geminiCLISnapshot: nil,
            cursorSnapshot: nil,
            accounts: [],
            usages: [],
            catalog: .bundled,
            settings: AppSettings(usdRate: 7.1, displayCurrency: .cny)
        )

        let daily = GitHubCardAggregator.aggregate(input: input, now: localEarlyMorning, calendar: cal)
        XCTAssertEqual(daily.count, 1)
        XCTAssertEqual(daily.first?.date, "2026-12-06")
        XCTAssertEqual(daily.first?.antigravity, 1_000_000)
        XCTAssertEqual(daily.first?.total, 1_000_000)
    }

    func testUnpricedSourceCountsTokensWithoutFabricatingCost() {
        let cal = shanghaiCalendar
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 14, minute: 0))!

        // Custom Cursor account with no modelId and custom provider (no APIModel in catalog)
        let cursorAccount = Account(
            id: 42,
            name: "Cursor Pro",
            provider: "custom",
            billing: .subscription,
            monthlyCost: 20,
            currency: .usd,
            modelId: nil
        )
        let usage = Usage(id: 1, accountId: 42, day: "2026-12-06", count: 10, intensity: .code)

        let input = GitHubCardAggregationInput(
            codexSnapshot: nil,
            antigravitySnapshot: nil,
            claudeCodeSnapshot: nil,
            geminiCLISnapshot: nil,
            cursorSnapshot: nil,
            accounts: [cursorAccount],
            usages: [usage],
            catalog: .bundled,
            settings: AppSettings(usdRate: 7.1, displayCurrency: .usd)
        )

        let daily = GitHubCardAggregator.aggregate(input: input, now: now, calendar: cal)
        XCTAssertEqual(daily.count, 1)
        // UsageProfile.code = 20,000 input + 2,500 output = 22,500 * 10 = 225,000
        XCTAssertEqual(daily.first?.cursor, 225_000)
        XCTAssertEqual(daily.first?.total, 225_000)
        XCTAssertNil(daily.first?.estimatedCostUSD)

        let summary = GitHubCardAggregator.summarize(records: daily, settings: input.settings, now: now, calendar: cal)
        XCTAssertNil(summary.equivalentAPIValue)
        let svg = GitHubCardSVGRenderer.renderStatsCard(summary: summary, theme: .light)
        XCTAssertTrue(svg.contains("225,000"))
        XCTAssertTrue(svg.contains("—"))
    }

    func testConfigDefaultsSanitizationAndReadmeSnippet() {
        let cfg = GitHubCardConfig()
        XCTAssertFalse(cfg.enabled)
        XCTAssertFalse(cfg.autoPublishDaily)
        XCTAssertEqual(cfg.repository, "")
        XCTAssertEqual(cfg.deviceName, "Mac")
        XCTAssertNil(cfg.sanitizedRepository)
        XCTAssertEqual(cfg.sanitizedDeviceFilename, "Mac")

        var hostile = GitHubCardConfig(enabled: true, repository: "bad repo!!", deviceName: "../../etc/passwd")
        XCTAssertNil(hostile.sanitizedRepository)
        XCTAssertFalse(hostile.sanitizedDeviceFilename.contains("/"))
        XCTAssertFalse(hostile.sanitizedDeviceFilename.contains(".."))

        hostile.repository = "alice/alice"
        XCTAssertEqual(hostile.sanitizedRepository, "alice/alice")

        let md = GitHubCardReadmeSnippet.markdown(repository: cfg.repository)
        XCTAssertTrue(md.contains("<p align=\"center\">"))
        XCTAssertTrue(md.contains("<picture>"))
        XCTAssertTrue(md.contains("width=\"49%\""))
        XCTAssertTrue(md.contains("prefers-color-scheme: dark"))
        XCTAssertTrue(md.contains("tokenfield/stats-dark.svg"))
        XCTAssertTrue(md.contains("tokenfield/stats.svg"))
        XCTAssertTrue(md.contains("tokenfield/daily-dark.svg"))
        XCTAssertTrue(md.contains("tokenfield/daily.svg"))
    }

    func testBuildBundleMergesMultiDeviceAndFormatsLargeCNYValue() throws {
        let cal = shanghaiCalendar
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 18, minute: 0))!

        let existingMacMini = [
            GitHubCardDailyRecord(
                date: "2026-12-05",
                claudeCode: 1_000_000,
                codex: 0,
                geminiCLI: 0,
                cursor: 0,
                antigravity: 0,
                estimatedCostUSD: 100.0
            )
        ]
        let otherMacBook = [
            GitHubCardDailyRecord(
                date: "2026-12-05",
                claudeCode: 500_000,
                codex: 500_000,
                geminiCLI: 0,
                cursor: 0,
                antigravity: 0,
                estimatedCostUSD: 100.0
            )
        ]

        // Live Codex session on 2026-12-06 via CodexTelemetryAccumulator
        var acc = CodexTelemetryAccumulator(fileID: "rollout-2026-12-06")
        let tokenLine = """
        {"timestamp":"2026-12-06T09:00:00Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":400000,"cached_input_tokens":100000,"output_tokens":100000,"total_tokens":500000}}}}
        """.data(using: .utf8)!
        acc.consume(line: tokenLine, observedAt: now)
        let codexSnap = CodexMonitorSnapshot(
            sessions: [acc.snapshot(title: "Work")],
            quota: nil,
            scannedAt: now,
            warnings: 0,
            bytesRead: 256
        )

        let input = GitHubCardAggregationInput(
            codexSnapshot: codexSnap,
            accounts: [],
            usages: [],
            catalog: .bundled,
            settings: AppSettings(usdRate: 7.1, displayCurrency: .cny)
        )

        let bundle = GitHubCardAggregator.buildBundle(
            existingDeviceRecords: existingMacMini,
            otherDeviceLedgers: [otherMacBook],
            input: input,
            now: now,
            calendar: cal
        )

        // Combined across devices: 12-05 has 2,000,000; 12-06 has 500,000 => 2,500,000 total
        XCTAssertEqual(bundle.summary.cumulativeTokens, 2_500_000)
        XCTAssertEqual(bundle.summary.todayTokens, 500_000)
        // Device JSONL only stores current device's rows (12-05 1,000,000 + 12-06 500,000), not other device's
        let parsedDevice = GitHubCardLedger.parseJSONL(bundle.deviceJSONL)
        XCTAssertEqual(parsedDevice.count, 2)
        XCTAssertEqual(parsedDevice[0].total, 1_000_000)
        XCTAssertEqual(parsedDevice[1].total, 500_000)
        // CNY value = (200 USD from ledgers + live Codex session cost) * 7.1 > 1,420.00 -> formatted with comma separator
        let cnyValue = try XCTUnwrap(bundle.summary.equivalentAPIValue)
        XCTAssertGreaterThan(cnyValue, 1420.0)
        let expectedMoney = GitHubCardSVGRenderer.formatMoney(cnyValue, currency: .cny)
        XCTAssertTrue(expectedMoney.hasPrefix("¥1,4"))
        XCTAssertTrue(bundle.statsLightSVG.contains(expectedMoney))
        XCTAssertTrue(bundle.statsLightSVG.contains("2,500,000"))
        XCTAssertTrue(bundle.statsLightSVG.contains("500,000"))
    }

    func testCustomAgentsWindowDaysStreakThemeHeatmapAndBackwardsCompatConfig() throws {
        let cal = shanghaiCalendar
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 15, minute: 0))!

        let records: [GitHubCardDailyRecord] = [
            GitHubCardDailyRecord(date: "2026-12-03", claudeCode: 100_000, codex: 500_000, antigravity: 0, estimatedCostUSD: 6.0),
            GitHubCardDailyRecord(date: "2026-12-04", claudeCode: 0, codex: 1_000_000, antigravity: 200_000, estimatedCostUSD: 12.0),
            GitHubCardDailyRecord(date: "2026-12-05", claudeCode: 0, codex: 2_000_000, antigravity: 300_000, estimatedCostUSD: 23.0),
            GitHubCardDailyRecord(date: "2026-12-06", claudeCode: 0, codex: 1_500_000, antigravity: 500_000, estimatedCostUSD: 20.0)
        ]

        // Only show Codex + Antigravity + Cursor (hide zero sources -> only Codex & Antigravity rendered),
        // 14-day window, hide API cost -> Streak KPI, Violet theme, Heatmap style
        let options = GitHubCardRenderOptions(
            visibleSources: [.codex, .cursor, .antigravity],
            hideZeroSources: true,
            windowDays: 14,
            showAPIValue: false,
            accentTheme: .violet,
            dailyChartStyle: .heatmap
        )

        let summary = GitHubCardAggregator.summarize(
            records: records,
            settings: AppSettings(usdRate: 7.1, displayCurrency: .cny),
            options: options,
            now: now,
            calendar: cal
        )

        XCTAssertEqual(summary.windowDays, 14)
        XCTAssertEqual(summary.dailySeries.count, 14)
        XCTAssertEqual(summary.perSourceTotals.map(\.source), [.codex, .antigravity])
        XCTAssertEqual(summary.cumulativeTokens, 6_000_000)
        XCTAssertEqual(summary.todayTokens, 2_000_000)
        XCTAssertEqual(summary.currentStreakDays, 4)
        XCTAssertEqual(summary.longestStreakDays, 4)

        let statsDark = GitHubCardSVGRenderer.renderStatsCard(summary: summary, theme: .dark, options: options)
        XCTAssertTrue(statsDark.contains("连续活跃"))
        XCTAssertTrue(statsDark.contains("4 天"))
        XCTAssertFalse(statsDark.contains("等价 API 价值"))
        XCTAssertTrue(statsDark.contains("Codex"))
        XCTAssertTrue(statsDark.contains("Antigravity"))
        XCTAssertFalse(statsDark.contains("Claude Code"))
        XCTAssertFalse(statsDark.contains("Cursor"))
        XCTAssertTrue(statsDark.contains("#9C87F5")) // Violet dark accent

        let dailyLight = GitHubCardSVGRenderer.renderDailyCard(summary: summary, theme: .light, options: options)
        XCTAssertTrue(dailyLight.contains("近 14 天每日 Token 消耗"))
        XCTAssertEqual(dailyLight.components(separatedBy: "data-day=\"").count - 1, 14)
        XCTAssertTrue(dailyLight.contains("#6E56CF")) // Violet light accent
        XCTAssertFalse(dailyLight.lowercased().contains("<script"))

        // Backwards-compatible decoding of minimal JSON config (missing optional fields)
        let legacyJSON = #"{"enabled":true,"repository":"alice/alice","deviceName":"MacBook","autoPublishDaily":true}"#
        let decoded = try JSONDecoder().decode(GitHubCardConfig.self, from: Data(legacyJSON.utf8))
        XCTAssertTrue(decoded.enabled)
        XCTAssertEqual(decoded.repository, "alice/alice")
        XCTAssertEqual(decoded.visibleSources, GitHubCardSource.allCases)
        XCTAssertFalse(decoded.hideZeroSources)
        XCTAssertEqual(decoded.windowDays, 60)
        XCTAssertTrue(decoded.showAPIValue)
        XCTAssertEqual(decoded.accentTheme, .ocean)
        XCTAssertEqual(decoded.dailyChartStyle, .bars)

        // Ledger preservation: buildBundle with filtered sources still writes all 5 sources into deviceJSONL
        let bundle = GitHubCardAggregator.buildBundle(
            existingDeviceRecords: records,
            input: GitHubCardAggregationInput(),
            options: options,
            now: now,
            calendar: cal
        )
        let parsedLedger = GitHubCardLedger.parseJSONL(bundle.deviceJSONL)
        XCTAssertEqual(parsedLedger.first(where: { $0.date == "2026-12-03" })?.claudeCode, 100_000)

        // English SVG card rendering
        var enOptions = options
        enOptions.language = .en
        enOptions.showAPIValue = true
        let statsEN = GitHubCardSVGRenderer.renderStatsCard(summary: summary, theme: .light, options: enOptions)
        let dailyEN = GitHubCardSVGRenderer.renderDailyCard(summary: summary, theme: .dark, options: enOptions)
        XCTAssertTrue(statsEN.contains("Tokenfield · AI Token Usage"))
        XCTAssertTrue(statsEN.contains("Total Tokens"))
        XCTAssertTrue(statsEN.contains("Est. API Value"))
        XCTAssertTrue(statsEN.contains("Zero prompts uploaded"))
        XCTAssertTrue(dailyEN.contains("Last 14 Days Token Usage"))
        XCTAssertTrue(dailyEN.contains("Peak Day"))
        XCTAssertTrue(dailyEN.contains("Active Days"))
    }

    func testAntigravityMultiDayWithCacheReadsAndUpsertPreservesCodexHistory() throws {
        let cal = shanghaiCalendar
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 18, minute: 0))!

        let existingLedger = [
            GitHubCardDailyRecord(
                date: "2026-12-01",
                codex: 76_000_000,
                antigravity: 0,
                estimatedCostUSD: 14.5
            )
        ]

        let agySnapshot = AntigravityMonitorSnapshot(
            sessions: [],
            scannedAt: now,
            warnings: 0,
            quotaBridge: nil,
            dailyTokenUsage: [
                AntigravityDailyTokenUsage(
                    date: "2026-12-01",
                    model: "gemini-4-neon-high",
                    inputTokens: 4_000_000,
                    outputTokens: 500_000,
                    cacheReadTokens: 48_000_000,
                    totalTokens: 52_500_000,
                    requests: 120,
                    lastActivityAt: now
                ),
                AntigravityDailyTokenUsage(
                    date: "2026-12-07",
                    model: "gemini-4-neon-high",
                    inputTokens: 600_000,
                    outputTokens: 120_000,
                    cacheReadTokens: 9_500_000,
                    totalTokens: 10_220_000,
                    requests: 80,
                    lastActivityAt: now
                )
            ]
        )

        let input = GitHubCardAggregationInput(
            codexSnapshot: nil,
            antigravitySnapshot: agySnapshot,
            accounts: [],
            usages: [],
            catalog: .bundled,
            settings: AppSettings(usdRate: 7.1, displayCurrency: .cny)
        )

        let bundle = GitHubCardAggregator.buildBundle(
            existingDeviceRecords: existingLedger,
            input: input,
            now: now,
            calendar: cal
        )

        let merged = GitHubCardLedger.parseJSONL(bundle.deviceJSONL)
        XCTAssertEqual(merged.count, 2)
        XCTAssertEqual(merged[0].date, "2026-12-01")
        XCTAssertEqual(merged[0].codex, 76_000_000)
        XCTAssertEqual(merged[0].antigravity, 52_500_000)
        XCTAssertEqual(merged[0].total, 128_500_000)
        XCTAssertGreaterThan(merged[0].estimatedCostUSD ?? 0, 14.5)
        XCTAssertEqual(merged[1].date, "2026-12-07")
        XCTAssertEqual(merged[1].antigravity, 10_220_000)
        XCTAssertGreaterThan(merged[1].estimatedCostUSD ?? 0, 0)
        XCTAssertEqual(bundle.summary.cumulativeTokens, 138_720_000)
    }

    func testAggregateIncludesClaudeCodeAndGeminiCLIDailyTokensWithPricing() throws {
        let cal = shanghaiCalendar
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 19, minute: 30))!

        let claudeSnap = ClaudeCodeMonitorSnapshot(
            sessions: [],
            scannedAt: now,
            warnings: 0,
            dailyTokenUsage: [
                ClaudeCodeDailyTokenUsage(
                    date: "2026-12-06",
                    model: "claude-sonnet-4-5",
                    inputTokens: 100_000,
                    cacheCreationTokens: 200_000,
                    cacheReadTokens: 1_500_000,
                    outputTokens: 50_000,
                    requests: 18,
                    lastActivityAt: now
                ),
                ClaudeCodeDailyTokenUsage(
                    date: "2026-12-07",
                    model: "claude-sonnet-4-5",
                    inputTokens: 50_000,
                    cacheCreationTokens: 0,
                    cacheReadTokens: 500_000,
                    outputTokens: 20_000,
                    requests: 9,
                    lastActivityAt: now
                )
            ]
        )

        let geminiSnap = ExternalAgentMonitorSnapshot(
            source: .geminiCLI,
            sessions: [],
            lastUpdatedAt: now,
            dailyTokenUsage: [
                ExternalAgentDailyTokenUsage(
                    date: "2026-12-07",
                    model: "gemini-2.5-pro",
                    inputTokens: 400_000,
                    cachedTokens: 250_000,
                    outputTokens: 30_000,
                    thoughtsTokens: 20_000,
                    toolTokens: 0,
                    totalTokens: 450_000,
                    requests: 14,
                    lastActivityAt: now
                )
            ]
        )

        let input = GitHubCardAggregationInput(
            codexSnapshot: nil,
            antigravitySnapshot: nil,
            claudeCodeSnapshot: claudeSnap,
            geminiCLISnapshot: geminiSnap,
            cursorSnapshot: nil,
            accounts: [],
            usages: [],
            catalog: .bundled,
            settings: AppSettings(usdRate: 7.1, displayCurrency: .usd)
        )

        let records = GitHubCardAggregator.aggregate(input: input, now: now, calendar: cal)
        XCTAssertEqual(records.count, 2)
        XCTAssertEqual(records[0].date, "2026-12-06")
        XCTAssertEqual(records[0].claudeCode, 1_850_000)
        XCTAssertEqual(records[0].geminiCLI, 0)
        XCTAssertGreaterThan(records[0].estimatedCostUSD ?? 0, 0)

        XCTAssertEqual(records[1].date, "2026-12-07")
        XCTAssertEqual(records[1].claudeCode, 570_000)
        XCTAssertEqual(records[1].geminiCLI, 450_000)
        XCTAssertEqual(records[1].total, 1_020_000)
        XCTAssertGreaterThan(records[1].estimatedCostUSD ?? 0, 0)

        let summary = GitHubCardAggregator.summarize(records: records, settings: input.settings, now: now, calendar: cal)
        XCTAssertEqual(summary.cumulativeTokens, 2_870_000)
        XCTAssertEqual(summary.todayTokens, 1_020_000)
        XCTAssertNotNil(summary.equivalentAPIValue)
    }

    func testCustomAutoPublishIntervalClampsAndDecodesLegacyJSON() throws {
        XCTAssertEqual(GitHubCardConfig.clampAutoPublishInterval(5), 15)
        XCTAssertEqual(GitHubCardConfig.clampAutoPublishInterval(60), 60)
        XCTAssertEqual(GitHubCardConfig.clampAutoPublishInterval(99_999), 10_080)
        XCTAssertEqual(GitHubCardConfig.formatAutoPublishInterval(30), "每 30 分钟")
        XCTAssertEqual(GitHubCardConfig.formatAutoPublishInterval(180), "每 3 小时")
        XCTAssertEqual(GitHubCardConfig.formatAutoPublishInterval(1440), "每天一次（24 小时）")

        let legacyJSON = #"{"enabled":true,"repository":"alice/alice","deviceName":"Mac","autoPublishDaily":true}"#
        let decoded = try JSONDecoder().decode(GitHubCardConfig.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.clampedAutoPublishIntervalMinutes, 1440)
        XCTAssertEqual(decoded.autoPublishIntervalSeconds, 86_400)
    }
}
