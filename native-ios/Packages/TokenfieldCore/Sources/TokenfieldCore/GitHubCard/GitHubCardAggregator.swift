import Foundation

public struct GitHubCardAggregationInput: Sendable {
    public var codexSnapshot: CodexMonitorSnapshot?
    public var antigravitySnapshot: AntigravityMonitorSnapshot?
    public var claudeCodeSnapshot: ClaudeCodeMonitorSnapshot?
    public var geminiCLISnapshot: ExternalAgentMonitorSnapshot?
    public var cursorSnapshot: ExternalAgentMonitorSnapshot?
    public var accounts: [Account]
    public var usages: [Usage]
    public var catalog: Catalog
    public var settings: AppSettings

    public init(
        codexSnapshot: CodexMonitorSnapshot? = nil,
        antigravitySnapshot: AntigravityMonitorSnapshot? = nil,
        claudeCodeSnapshot: ClaudeCodeMonitorSnapshot? = nil,
        geminiCLISnapshot: ExternalAgentMonitorSnapshot? = nil,
        cursorSnapshot: ExternalAgentMonitorSnapshot? = nil,
        accounts: [Account] = [],
        usages: [Usage] = [],
        catalog: Catalog = .bundled,
        settings: AppSettings = AppSettings()
    ) {
        self.codexSnapshot = codexSnapshot
        self.antigravitySnapshot = antigravitySnapshot
        self.claudeCodeSnapshot = claudeCodeSnapshot
        self.geminiCLISnapshot = geminiCLISnapshot
        self.cursorSnapshot = cursorSnapshot
        self.accounts = accounts
        self.usages = usages
        self.catalog = catalog
        self.settings = settings
    }
}

/// Deterministic, privacy-safe JSONL reader/writer for `tokenfield/data/<device>.jsonl`.
public enum GitHubCardLedger {
    public static func parseJSONL(_ text: String) -> [GitHubCardDailyRecord] {
        var byDate: [String: GitHubCardDailyRecord] = [:]
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  let data = trimmed.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let date = obj["date"] as? String,
                  isValidDayString(date) else {
                continue
            }
            let sourcesObj = obj["sources"] as? [String: Any]
            let claude = readInt64(sourcesObj?["claude_code"] ?? obj["claude_code"])
            let codex = readInt64(sourcesObj?["codex"] ?? obj["codex"])
            let gemini = readInt64(sourcesObj?["gemini_cli"] ?? obj["gemini_cli"])
            let cursor = readInt64(sourcesObj?["cursor"] ?? obj["cursor"])
            let agy = readInt64(sourcesObj?["antigravity"] ?? obj["antigravity"])
            let cost = readDouble(obj["estimated_cost_usd"])
            byDate[date] = GitHubCardDailyRecord(
                date: date,
                claudeCode: claude,
                codex: codex,
                geminiCLI: gemini,
                cursor: cursor,
                antigravity: agy,
                estimatedCostUSD: cost
            )
        }
        return byDate.values.sorted { $0.date < $1.date }
    }

    public static func encodeJSONL(_ records: [GitHubCardDailyRecord]) -> String {
        var deduped: [String: GitHubCardDailyRecord] = [:]
        for record in records where isValidDayString(record.date) {
            deduped[record.date] = record
        }
        let sorted = deduped.values.sorted { $0.date < $1.date }
        guard !sorted.isEmpty else { return "" }
        let lines = sorted.map(encodeLine)
        return lines.joined(separator: "\n") + "\n"
    }

    /// Upserts daily updates while preserving non-zero per-source history from older dates
    /// so backfilling one source (e.g., Antigravity) never erases another source (e.g., Codex).
    public static func upsert(
        existing: [GitHubCardDailyRecord],
        updates: [GitHubCardDailyRecord]
    ) -> [GitHubCardDailyRecord] {
        var byDate: [String: GitHubCardDailyRecord] = [:]
        for rec in existing where isValidDayString(rec.date) {
            byDate[rec.date] = rec
        }
        for rec in updates where isValidDayString(rec.date) {
            if let prev = byDate[rec.date] {
                let mergedClaude = max(prev.claudeCode, rec.claudeCode)
                let mergedCodex = max(prev.codex, rec.codex)
                let mergedGemini = max(prev.geminiCLI, rec.geminiCLI)
                let mergedCursor = max(prev.cursor, rec.cursor)
                let mergedAgy = max(prev.antigravity, rec.antigravity)

                // Reconcile estimated USD cost: when both records carry disjoint newly-added sources, sum;
                // otherwise take the higher refreshed estimate so repeated publishes remain idempotent.
                let prevCost = prev.estimatedCostUSD ?? 0
                let nextCost = rec.estimatedCostUSD ?? 0
                let mergedCost: Double?
                if prevCost <= 0 && nextCost <= 0 {
                    mergedCost = nil
                } else {
                    let prevHasDisjointNonZero = (prev.codex > 0 && rec.codex == 0)
                        || (prev.claudeCode > 0 && rec.claudeCode == 0)
                        || (prev.geminiCLI > 0 && rec.geminiCLI == 0)
                        || (prev.cursor > 0 && rec.cursor == 0)
                        || (prev.antigravity > 0 && rec.antigravity == 0)
                    let nextHasDisjointNonZero = (rec.codex > 0 && prev.codex == 0)
                        || (rec.claudeCode > 0 && prev.claudeCode == 0)
                        || (rec.geminiCLI > 0 && prev.geminiCLI == 0)
                        || (rec.cursor > 0 && prev.cursor == 0)
                        || (rec.antigravity > 0 && prev.antigravity == 0)
                    if prevHasDisjointNonZero && nextHasDisjointNonZero {
                        mergedCost = prevCost + nextCost
                    } else {
                        mergedCost = max(prevCost, nextCost)
                    }
                }
                byDate[rec.date] = GitHubCardDailyRecord(
                    date: rec.date,
                    claudeCode: mergedClaude,
                    codex: mergedCodex,
                    geminiCLI: mergedGemini,
                    cursor: mergedCursor,
                    antigravity: mergedAgy,
                    estimatedCostUSD: mergedCost
                )
            } else {
                byDate[rec.date] = rec
            }
        }
        return byDate.values.sorted { $0.date < $1.date }
    }

    /// Sums daily records across multiple device JSONL files for combined profile card rendering.
    public static func mergeAcrossDevices(_ ledgers: [[GitHubCardDailyRecord]]) -> [GitHubCardDailyRecord] {
        var byDate: [String: GitHubCardDailyRecord] = [:]
        for ledger in ledgers {
            for rec in ledger where isValidDayString(rec.date) {
                var acc = byDate[rec.date] ?? GitHubCardDailyRecord(date: rec.date)
                acc.addTokens(rec.claudeCode, for: .claudeCode)
                acc.addTokens(rec.codex, for: .codex)
                acc.addTokens(rec.geminiCLI, for: .geminiCLI)
                acc.addTokens(rec.cursor, for: .cursor)
                acc.addTokens(rec.antigravity, for: .antigravity)
                if let cost = rec.estimatedCostUSD {
                    acc.addEstimatedCostUSD(cost)
                }
                byDate[rec.date] = acc
            }
        }
        return byDate.values.sorted { $0.date < $1.date }
    }

    private static func encodeLine(_ r: GitHubCardDailyRecord) -> String {
        var parts: [String] = [
            "\"date\":\"\(r.date)\"",
            "\"claude_code\":\(r.claudeCode)",
            "\"codex\":\(r.codex)",
            "\"gemini_cli\":\(r.geminiCLI)",
            "\"cursor\":\(r.cursor)",
            "\"antigravity\":\(r.antigravity)",
            "\"total\":\(r.total)"
        ]
        if let cost = r.estimatedCostUSD, cost.isFinite, cost > 0 {
            let formatted = String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), cost)
            parts.append("\"estimated_cost_usd\":\(trimTrailingZeros(formatted))")
        }
        return "{\(parts.joined(separator: ","))}"
    }

    private static func trimTrailingZeros(_ number: String) -> String {
        guard number.contains(".") else { return number }
        var s = number
        while s.last == "0" { s.removeLast() }
        if s.last == "." { s.removeLast() }
        return s
    }

    private static func isValidDayString(_ day: String) -> Bool {
        day.count == 10 && DateCodec.date(day) != nil
    }

    private static func readInt64(_ raw: Any?) -> Int64 {
        if let v = raw as? Int64 { return max(0, v) }
        if let v = raw as? Int { return max(0, Int64(v)) }
        if let v = raw as? Double, v.isFinite { return max(0, Int64(v.rounded())) }
        if let v = raw as? NSNumber { return max(0, v.int64Value) }
        return 0
    }

    private static func readDouble(_ raw: Any?) -> Double? {
        if let v = raw as? Double, v.isFinite, v > 0 { return v }
        if let v = raw as? NSNumber {
            let d = v.doubleValue
            return (d.isFinite && d > 0) ? d : nil
        }
        return nil
    }
}

/// Aggregates existing in-app Tokenfield telemetry & ledger usage into daily records and card summaries.
/// Strictly uses user local timezone day boundaries (`DateCodec.day(_:calendar:)`).
public enum GitHubCardAggregator {
    public static func aggregate(
        input: GitHubCardAggregationInput,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [GitHubCardDailyRecord] {
        let cal = DateCodec.gregorianCalendar(calendar)
        let accountsByID = Dictionary(uniqueKeysWithValues: input.accounts.map { ($0.id, $0) })

        // Track per-day per-source tokens and USD costs separately for ledger vs live telemetry,
        // then take the max per (day, source) to avoid double counting when both exist.
        struct Bucket {
            var tokens: Int64 = 0
            var costUSD: Double = 0
            var hasCost = false
        }
        struct DaySourceKey: Hashable {
            let day: String
            let source: GitHubCardSource
        }

        var ledgerBuckets: [DaySourceKey: Bucket] = [:]
        var liveBuckets: [DaySourceKey: Bucket] = [:]

        // 1. Existing ledger Usage entries (same source as 12-week heatmap)
        for entry in input.usages {
            guard entry.count > 0,
                  entry.day.count == 10,
                  DateCodec.date(entry.day) != nil,
                  let account = accountsByID[entry.accountId],
                  let source = mapAccountToSource(account) else {
                continue
            }
            let profile = UsageProfile.profile(for: entry.intensity)
            let tokens = Int64(((profile.input + profile.output) * Double(entry.count)).rounded())
            let key = DaySourceKey(day: entry.day, source: source)
            var bucket = ledgerBuckets[key] ?? Bucket()
            bucket.tokens += max(0, tokens)

            if let model = resolveModel(for: account, catalog: input.catalog) {
                let rawCost = Finance.costPerUse(profile: profile, model: model) * Double(entry.count)
                let usdCost = Finance.convert(rawCost, from: model.currency, to: .usd, settings: input.settings)
                if usdCost.isFinite, usdCost > 0 {
                    bucket.costUSD += usdCost
                    bucket.hasCost = true
                }
            }
            ledgerBuckets[key] = bucket
        }

        // 2. Existing Codex live session snapshots (already parsed by CodexLogReader)
        for session in input.codexSnapshot?.sessions ?? [] {
            guard let tokens = session.tokens else { continue }
            let total = tokens.total ?? max(0, (tokens.input ?? 0) + (tokens.output ?? 0))
            guard total > 0 else { continue }
            let stamp = session.lastActivityAt ?? session.startedAt ?? now
            let day = DateCodec.day(stamp, calendar: cal)
            let key = DaySourceKey(day: day, source: .codex)
            var bucket = liveBuckets[key] ?? Bucket()
            bucket.tokens += total

            if let model = resolveModelByName(session.model, fallbackProvider: "chatgpt", catalog: input.catalog) {
                let usdCost = tokenCostUSD(
                    inputTokens: tokens.input ?? total,
                    cachedInputTokens: tokens.cachedInput ?? 0,
                    outputTokens: tokens.output ?? 0,
                    model: model,
                    settings: input.settings
                )
                if usdCost > 0 {
                    bucket.costUSD += usdCost
                    bucket.hasCost = true
                }
            }
            liveBuckets[key] = bucket
        }

        // 3. Antigravity daily token usage (native transcript scan + plugin bridge daily/today fallback)
        var agyByDay: [String: AntigravityDailyTokenUsage] = [:]
        for item in input.antigravitySnapshot?.dailyTokenUsage ?? [] where item.effectiveTotalTokens > 0 {
            if let existing = agyByDay[item.date], existing.effectiveTotalTokens >= item.effectiveTotalTokens {
                continue
            }
            agyByDay[item.date] = item
        }
        if let bridge = input.antigravitySnapshot?.quotaBridge {
            for item in bridge.dailyUsage ?? [] where item.effectiveTotalTokens > 0 {
                if let existing = agyByDay[item.date], existing.effectiveTotalTokens >= item.effectiveTotalTokens {
                    continue
                }
                agyByDay[item.date] = item
            }
            if let todayUsage = bridge.todayUsage, todayUsage.effectiveTotalTokens > 0 {
                let stamp = todayUsage.lastActivityAt ?? bridge.updatedAt ?? now
                let day = DateCodec.day(stamp, calendar: cal)
                let fallback = AntigravityDailyTokenUsage(
                    date: day,
                    model: todayUsage.model ?? bridge.activeModel,
                    inputTokens: Int64(max(0, todayUsage.inputTokens)),
                    outputTokens: Int64(max(0, todayUsage.outputTokens)),
                    cacheReadTokens: Int64(max(0, todayUsage.cacheReadTokens)),
                    totalTokens: todayUsage.effectiveTotalTokens,
                    requests: todayUsage.requests,
                    lastActivityAt: stamp
                )
                if let existing = agyByDay[day] {
                    if fallback.effectiveTotalTokens > existing.effectiveTotalTokens {
                        agyByDay[day] = fallback
                    }
                } else {
                    agyByDay[day] = fallback
                }
            }
        }

        let todayKey = DateCodec.day(now, calendar: cal)
        for (day, agyDay) in agyByDay {
            let totalTokens = agyDay.effectiveTotalTokens
            guard totalTokens > 0 else { continue }
            let key = DaySourceKey(day: day, source: .antigravity)
            var bucket = liveBuckets[key] ?? Bucket()
            bucket.tokens += totalTokens

            let modelName = agyDay.model ?? input.antigravitySnapshot?.quotaBridge?.activeModel
            let fallbackProvider = inferAntigravityFallbackProvider(modelName)
            if let model = resolveModelByName(modelName, fallbackProvider: fallbackProvider, catalog: input.catalog) {
                let usdCost = tokenCostUSD(
                    inputTokens: agyDay.inputTokens,
                    cachedInputTokens: agyDay.cacheReadTokens,
                    outputTokens: agyDay.outputTokens,
                    model: model,
                    settings: input.settings,
                    inputIncludesCached: false
                )
                if usdCost > 0 {
                    bucket.costUSD += usdCost
                    bucket.hasCost = true
                }
            } else if day == todayKey,
                      let five = input.antigravitySnapshot?.quotaBridge?.fiveHour,
                      five.isCurrent(at: now),
                      let bridgeCost = five.estimatedCostUSD,
                      bridgeCost.isFinite, bridgeCost > 0 {
                bucket.costUSD += bridgeCost
                bucket.hasCost = true
            }
            liveBuckets[key] = bucket
        }

        // 4. Claude Code daily token usage (deduplicated local JSONL scan)
        for item in input.claudeCodeSnapshot?.dailyTokenUsage ?? [] where item.effectiveTotalTokens > 0 {
            let key = DaySourceKey(day: item.date, source: .claudeCode)
            var bucket = liveBuckets[key] ?? Bucket()
            bucket.tokens += item.effectiveTotalTokens

            if let model = resolveModelByName(item.model, fallbackProvider: "claude", catalog: input.catalog) {
                let usdCost = claudeTokenCostUSD(
                    inputTokens: item.inputTokens,
                    cacheCreationTokens: item.cacheCreationTokens,
                    cacheReadTokens: item.cacheReadTokens,
                    outputTokens: item.outputTokens,
                    model: model,
                    settings: input.settings
                )
                if usdCost > 0 {
                    bucket.costUSD += usdCost
                    bucket.hasCost = true
                }
            }
            liveBuckets[key] = bucket
        }

        // 5. Gemini CLI daily token usage (local ~/.gemini/tmp/*/chats/*.json scan)
        for item in input.geminiCLISnapshot?.dailyTokenUsage ?? [] where item.effectiveTotalTokens > 0 {
            let key = DaySourceKey(day: item.date, source: .geminiCLI)
            var bucket = liveBuckets[key] ?? Bucket()
            bucket.tokens += item.effectiveTotalTokens

            if let model = resolveModelByName(item.model, fallbackProvider: "gemini", catalog: input.catalog) {
                let effectiveInput = max(max(0, item.inputTokens), max(0, item.cachedTokens))
                let effectiveOutput = max(0, item.outputTokens) + max(0, item.thoughtsTokens) + max(0, item.toolTokens)
                let usdCost = tokenCostUSD(
                    inputTokens: effectiveInput,
                    cachedInputTokens: item.cachedTokens,
                    outputTokens: effectiveOutput,
                    model: model,
                    settings: input.settings,
                    inputIncludesCached: true
                )
                if usdCost > 0 {
                    bucket.costUSD += usdCost
                    bucket.hasCost = true
                }
            }
            liveBuckets[key] = bucket
        }

        // Merge ledger & live buckets per (day, source)
        let allKeys = Set(ledgerBuckets.keys).union(liveBuckets.keys)
        var byDate: [String: GitHubCardDailyRecord] = [:]
        for key in allKeys {
            let l = ledgerBuckets[key]
            let r = liveBuckets[key]
            let chosen: Bucket
            switch (l, r) {
            case let (lhs?, rhs?):
                chosen = rhs.tokens >= lhs.tokens ? rhs : lhs
            case let (lhs?, nil):
                chosen = lhs
            case let (nil, rhs?):
                chosen = rhs
            case (nil, nil):
                continue
            }
            guard chosen.tokens > 0 else { continue }
            var rec = byDate[key.day] ?? GitHubCardDailyRecord(date: key.day)
            rec.addTokens(chosen.tokens, for: key.source)
            if chosen.hasCost && chosen.costUSD > 0 {
                rec.addEstimatedCostUSD(chosen.costUSD)
            }
            byDate[key.day] = rec
        }

        return byDate.values.sorted { $0.date < $1.date }
    }

    public static func summarize(
        records: [GitHubCardDailyRecord],
        settings: AppSettings = AppSettings(),
        options: GitHubCardRenderOptions = GitHubCardRenderOptions(),
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> GitHubCardSummary {
        let cal = DateCodec.gregorianCalendar(calendar)
        let todayStart = cal.startOfDay(for: now)
        let todayStr = DateCodec.day(todayStart, calendar: cal)
        let selectedSources = options.effectiveVisibleSources
        let windowDays = options.clampedWindowDays

        var recordByDate: [String: GitHubCardDailyRecord] = [:]
        var cumulative: Int64 = 0
        var sourceSums: [GitHubCardSource: Int64] = [:]
        var totalCostUSD: Double = 0
        var hasAnyCost = false
        var activeDatesSet: Set<String> = []

        for rec in records {
            recordByDate[rec.date] = rec
            let selectedDayTotal = rec.total(for: selectedSources)
            cumulative += selectedDayTotal
            if selectedDayTotal > 0 {
                activeDatesSet.insert(rec.date)
            }
            for source in selectedSources {
                sourceSums[source, default: 0] += rec.tokens(for: source)
            }
            if let cost = rec.estimatedCostUSD, cost.isFinite, cost > 0 {
                if selectedSources.count == GitHubCardSource.allCases.count || selectedDayTotal == rec.total {
                    totalCostUSD += cost
                    hasAnyCost = true
                } else if rec.total > 0 && selectedDayTotal > 0 {
                    let ratio = Double(selectedDayTotal) / Double(rec.total)
                    totalCostUSD += cost * ratio
                    hasAnyCost = true
                }
            }
        }

        let todayTokens = recordByDate[todayStr]?.total(for: selectedSources) ?? 0
        let allSelectedSourceTotals = selectedSources.map {
            GitHubCardSourceTotal(source: $0, tokens: sourceSums[$0] ?? 0)
        }
        let perSource: [GitHubCardSourceTotal]
        if options.hideZeroSources {
            let nonZero = allSelectedSourceTotals.filter { $0.tokens > 0 }
            perSource = nonZero.isEmpty ? Array(allSelectedSourceTotals.prefix(1)) : nonZero
        } else {
            perSource = allSelectedSourceTotals
        }

        let equivalentAPIValue: Double? = hasAnyCost
            ? Finance.convert(totalCostUSD, from: .usd, to: settings.displayCurrency, settings: settings)
            : nil

        // Build exact N-day local-timezone series ending today
        var rawPoints: [(date: String, tokens: Int64)] = []
        rawPoints.reserveCapacity(windowDays)
        for offset in stride(from: -(windowDays - 1), through: 0, by: 1) {
            guard let dayDate = cal.date(byAdding: .day, value: offset, to: todayStart) else { continue }
            let dayKey = DateCodec.day(dayDate, calendar: cal)
            let tokens = recordByDate[dayKey]?.total(for: selectedSources) ?? 0
            rawPoints.append((dayKey, tokens))
        }

        let windowTotalTokens = rawPoints.reduce(Int64(0)) { $0 + $1.tokens }
        let peakEntry = rawPoints.max { lhs, rhs in
            lhs.tokens == rhs.tokens ? lhs.date < rhs.date : lhs.tokens < rhs.tokens
        }
        let peakTokens = peakEntry?.tokens ?? 0
        let peakDate = peakTokens > 0 ? peakEntry?.date : nil
        let maxTokensDouble = Double(max(peakTokens, 1))

        let dailySeries: [GitHubCardDailyPoint] = rawPoints.map { item in
            let level: Int
            if item.tokens <= 0 {
                level = 0
            } else {
                let ratio = Double(item.tokens) / maxTokensDouble
                if ratio >= 0.75 { level = 4 }
                else if ratio >= 0.45 { level = 3 }
                else if ratio >= 0.20 { level = 2 }
                else { level = 1 }
            }
            return GitHubCardDailyPoint(date: item.date, totalTokens: item.tokens, level: level)
        }

        let avgWindow = min(7, rawPoints.count)
        let lastSlice = rawPoints.suffix(avgWindow)
        let lastSliceSum = lastSlice.reduce(Int64(0)) { $0 + $1.tokens }
        let sevenDayAvg = Int64((Double(lastSliceSum) / Double(max(lastSlice.count, 1))).rounded())
        let activeDays = dailySeries.filter { $0.totalTokens > 0 }.count

        let streaks = computeStreaks(activeDates: activeDatesSet, todayStart: todayStart, calendar: cal)

        return GitHubCardSummary(
            referenceDate: todayStr,
            cumulativeTokens: cumulative,
            todayTokens: todayTokens,
            equivalentAPIValue: equivalentAPIValue,
            displayCurrency: settings.displayCurrency,
            perSourceTotals: perSource,
            dailySeries: dailySeries,
            peakDayDate: peakDate,
            peakDayTokens: peakTokens,
            sevenDayAverageTokens: sevenDayAvg,
            activeDaysIn60: activeDays,
            windowDays: windowDays,
            windowTotalTokens: windowTotalTokens,
            currentStreakDays: streaks.current,
            longestStreakDays: streaks.longest
        )
    }

    public static func buildBundle(
        existingDeviceRecords: [GitHubCardDailyRecord],
        otherDeviceLedgers: [[GitHubCardDailyRecord]] = [],
        input: GitHubCardAggregationInput,
        options: GitHubCardRenderOptions = GitHubCardRenderOptions(),
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> GitHubCardRenderBundle {
        let freshRecords = aggregate(input: input, now: now, calendar: calendar)
        let mergedDevice = GitHubCardLedger.upsert(existing: existingDeviceRecords, updates: freshRecords)
        let allCombined = otherDeviceLedgers.isEmpty
            ? mergedDevice
            : GitHubCardLedger.mergeAcrossDevices([mergedDevice] + otherDeviceLedgers)
        let summary = summarize(
            records: allCombined,
            settings: input.settings,
            options: options,
            now: now,
            calendar: calendar
        )
        return GitHubCardRenderBundle(
            summary: summary,
            statsLightSVG: GitHubCardSVGRenderer.renderStatsCard(summary: summary, theme: .light, options: options),
            statsDarkSVG: GitHubCardSVGRenderer.renderStatsCard(summary: summary, theme: .dark, options: options),
            dailyLightSVG: GitHubCardSVGRenderer.renderDailyCard(summary: summary, theme: .light, options: options),
            dailyDarkSVG: GitHubCardSVGRenderer.renderDailyCard(summary: summary, theme: .dark, options: options),
            deviceJSONL: GitHubCardLedger.encodeJSONL(mergedDevice)
        )
    }

    private static func computeStreaks(
        activeDates: Set<String>,
        todayStart: Date,
        calendar: Calendar
    ) -> (current: Int, longest: Int) {
        guard !activeDates.isEmpty else { return (0, 0) }
        let todayKey = DateCodec.day(todayStart, calendar: calendar)
        var current = 0
        var cursorDate: Date? = activeDates.contains(todayKey)
            ? todayStart
            : calendar.date(byAdding: .day, value: -1, to: todayStart)
        while let d = cursorDate {
            let key = DateCodec.day(d, calendar: calendar)
            guard activeDates.contains(key) else { break }
            current += 1
            cursorDate = calendar.date(byAdding: .day, value: -1, to: d)
        }

        let sortedDates = activeDates.compactMap { DateCodec.date($0) }.sorted()
        var longest = 0
        var run = 0
        var prev: Date?
        for d in sortedDates {
            if let p = prev,
               let nextExpected = calendar.date(byAdding: .day, value: 1, to: p),
               calendar.isDate(nextExpected, inSameDayAs: d) {
                run += 1
            } else {
                run = 1
            }
            if run > longest { longest = run }
            prev = d
        }
        return (current, longest)
    }

    // MARK: - Helpers

    private static func mapAccountToSource(_ account: Account) -> GitHubCardSource? {
        let nameLower = account.name.lowercased()
        let providerLower = account.provider.lowercased()
        if nameLower.contains("antigravity") { return .antigravity }
        if nameLower.contains("cursor") { return .cursor }
        if nameLower.contains("claude") || providerLower == "claude" { return .claudeCode }
        if nameLower.contains("codex") || providerLower == "chatgpt" || providerLower == "openai" { return .codex }
        if nameLower.contains("gemini") || providerLower == "gemini" { return .geminiCLI }
        return nil
    }

    private static func resolveModel(for account: Account, catalog: Catalog) -> APIModel? {
        if let id = account.modelId, let exact = catalog.models.first(where: { $0.id == id }) {
            return exact
        }
        let providerModels = catalog.models(for: account.provider)
        return providerModels.first(where: { $0.tier == "balanced" }) ?? providerModels.first
    }

    private static func resolveModelByName(
        _ rawName: String?,
        fallbackProvider: String?,
        catalog: Catalog
    ) -> APIModel? {
        if let rawName = rawName?.trimmingCharacters(in: .whitespacesAndNewlines), !rawName.isEmpty {
            let needle = rawName.lowercased()
            if let exact = catalog.models.first(where: {
                $0.id.lowercased() == needle || $0.name.lowercased() == needle
            }) {
                return exact
            }
            if let partial = catalog.models.first(where: {
                needle.contains($0.id.lowercased()) || $0.id.lowercased().contains(needle)
            }) {
                return partial
            }
        }
        if let provider = fallbackProvider {
            let models = catalog.models(for: provider)
            return models.first(where: { $0.tier == "balanced" }) ?? models.first
        }
        return nil
    }

    private static func inferAntigravityFallbackProvider(_ rawName: String?) -> String {
        let lower = (rawName ?? "").lowercased()
        if lower.contains("claude") { return "claude" }
        if lower.contains("gpt") || lower.contains("codex") || lower.contains("o3") || lower.contains("o4") { return "chatgpt" }
        return "gemini"
    }

    private static func claudeTokenCostUSD(
        inputTokens: Int64,
        cacheCreationTokens: Int64,
        cacheReadTokens: Int64,
        outputTokens: Int64,
        model: APIModel,
        settings: AppSettings
    ) -> Double {
        let baseIn = max(0, inputTokens)
        let cacheWrite = max(0, cacheCreationTokens)
        let cacheRead = max(0, cacheReadTokens)
        let out = max(0, outputTokens)
        let cachedPrice = model.cachedInput ?? (model.input * 0.1)
        let cacheWritePrice = model.input * 1.25
        let raw = (
            Double(baseIn) * model.input
            + Double(cacheWrite) * cacheWritePrice
            + Double(cacheRead) * cachedPrice
            + Double(out) * model.output
        ) / 1_000_000.0
        return Finance.convert(raw, from: model.currency, to: .usd, settings: settings)
    }

    private static func tokenCostUSD(
        inputTokens: Int64,
        cachedInputTokens: Int64,
        outputTokens: Int64,
        model: APIModel,
        settings: AppSettings,
        inputIncludesCached: Bool = true
    ) -> Double {
        let cached: Int64
        let uncached: Int64
        if inputIncludesCached {
            let totalIn = max(0, inputTokens)
            cached = min(totalIn, max(0, cachedInputTokens))
            uncached = max(0, totalIn - cached)
        } else {
            uncached = max(0, inputTokens)
            cached = max(0, cachedInputTokens)
        }
        let out = max(0, outputTokens)
        let cachedPrice = model.cachedInput ?? model.input
        let raw = (Double(uncached) * model.input + Double(cached) * cachedPrice + Double(out) * model.output) / 1_000_000.0
        return Finance.convert(raw, from: model.currency, to: .usd, settings: settings)
    }
}
