#if os(macOS)
import SwiftUI
import TokenfieldCore

/// Full-width, interactive macOS 26/27 Liquid Glass 12-week consumption heatmap + 24h peak bar strip.
/// Shared across Overview (both Open Source & Pro) and API Budget Center (Pro).
struct ActivityHeatmapCard: View {
    let observations: [CodexQuotaObservation]
    let usages: [Usage]
    let now: Date
    var showHourlyDistribution: Bool = true
    var title: String = "近 12 周消耗热力图"
    var onOpenTrends: (() -> Void)? = nil

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoveredCell: HeatmapDayCell?
    @State private var hoveredHour: PeakHourBucket?

    var body: some View {
        let summary = QuotaHeatmapEngine.build(
            observations: observations,
            usages: usages,
            weeks: 12,
            now: now
        )
        let columns: [[HeatmapDayCell]] = stride(from: 0, to: summary.cells.count, by: 7).map { idx in
            Array(summary.cells[idx..<min(idx + 7, summary.cells.count)])
        }
        let maxHour = max(summary.hourlyDistribution.map(\.activityScore).max() ?? 0, 1)

        ContinuumCard(padding: 22, cornerRadius: 22, interactive: false) {
            // Header + Hover Readout + Legend
            HStack(alignment: .center, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "square.grid.3x3.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(BrandPalette.accent)
                    Text(LocalizedStringKey(title))
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.primary)
                        .accessibilityAddTraits(.isHeader)
                }

                if let cell = hoveredCell {
                    Text("\(cell.id) · 指数 \(Int(cell.score.rounded()))\(cell.capHits > 0 ? " · 触顶 \(cell.capHits) 次" : "")")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(BrandPalette.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3.5)
                        .background(BrandPalette.accent.opacity(0.12), in: Capsule())
                        .transition(.opacity.combined(with: .scale(scale: 0.94)))
                }

                Spacer(minLength: 8)

                HStack(spacing: 4) {
                    Text("低")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    ForEach(0..<5, id: \.self) { level in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(cellColor(level))
                            .frame(width: 11, height: 11)
                    }
                    Text("高")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                if let onOpenTrends {
                    Button(action: onOpenTrends) {
                        HStack(spacing: 3) {
                            Text("用量趋势")
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.bold))
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(BrandPalette.accent)
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 6)
                }
            }
            .animation(TokenfieldMotion.interactive(reduceMotion: reduceMotion), value: hoveredCell?.id)

            // Compact 4-Metric Strip (zero card-in-card clutter)
            CraftMetricStrip(items: [
                CraftMetricItem(
                    "近 12 周活跃",
                    value: "\(summary.activeDaysCount) 天",
                    detail: "连续活跃 \(summary.currentStreakDays) 天",
                    tone: BrandPalette.accent
                ),
                CraftMetricItem(
                    "窗口触顶",
                    value: "\(summary.totalCapHits) 次",
                    detail: "剩余 ≤5% 或撞墙",
                    tone: summary.totalCapHits > 0 ? BrandPalette.warning : .primary
                ),
                CraftMetricItem(
                    "主力高峰时段",
                    value: summary.peakHourLabel ?? "待统计",
                    detail: "按小时自动归集",
                    tone: .primary
                ),
                CraftMetricItem(
                    "统计周期",
                    value: "12 周",
                    detail: "每日按本地时区归集",
                    tone: .secondary
                )
            ])

            // Adaptive Full-Width 12-Week Grid (eliminates huge right-side empty void)
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .trailing, spacing: 5) {
                    ForEach(["一", "", "三", "", "五", "", "日"], id: \.self) { label in
                        Text(label)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.tertiary)
                            .frame(maxHeight: .infinity)
                    }
                }
                .frame(width: 14)

                HStack(spacing: 5) {
                    ForEach(Array(columns.enumerated()), id: \.offset) { _, week in
                        VStack(spacing: 5) {
                            ForEach(week) { cell in
                                let isHovered = hoveredCell?.id == cell.id
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(cellColor(cell.level))
                                    .aspectRatio(1.45, contentMode: .fit)
                                    .frame(minHeight: 16, maxHeight: 24)
                                    .overlay {
                                        if isHovered {
                                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                .strokeBorder(Color.white.opacity(scheme == .dark ? 0.85 : 0.95), lineWidth: 1.4)
                                        } else if cell.capHits > 0 {
                                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                .strokeBorder(BrandPalette.warning.opacity(0.75), lineWidth: 1)
                                        }
                                    }
                                    .scaleEffect(isHovered && !reduceMotion ? 1.14 : 1.0)
                                    .zIndex(isHovered ? 2 : 0)
                                    .animation(TokenfieldMotion.interactive(reduceMotion: reduceMotion), value: isHovered)
                                    .onHover { hovering in
                                        if hovering {
                                            hoveredCell = cell
                                        } else if hoveredCell?.id == cell.id {
                                            hoveredCell = nil
                                        }
                                    }
                                    .help("\(cell.id) · 消耗指数 \(Int(cell.score.rounded()))\(cell.capHits > 0 ? " · 触顶 \(cell.capHits) 次" : "")")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .frame(maxWidth: .infinity)

            if showHourlyDistribution {
                Rectangle()
                    .fill(BrandPalette.hairline(increasedContrast: false))
                    .frame(height: 1)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("24 小时高峰时段分布")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if let h = hoveredHour {
                            Text(String(format: "%02d:00–%02d:00 · 活跃指数 %d", h.hour, (h.hour + 1) % 24, Int(h.activityScore.rounded())))
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(BrandPalette.accent)
                                .transition(.opacity)
                        }
                    }
                    .animation(TokenfieldMotion.interactive(reduceMotion: reduceMotion), value: hoveredHour?.hour)

                    HStack(alignment: .bottom, spacing: 5) {
                        ForEach(summary.hourlyDistribution) { bucket in
                            let ratio = bucket.activityScore > 0 ? max(0.10, bucket.activityScore / maxHour) : 0.05
                            let isHovered = hoveredHour?.hour == bucket.hour
                            VStack(spacing: 4) {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(barColor(bucket: bucket, maxHour: maxHour, isHovered: isHovered))
                                    .frame(height: max(4, 52 * ratio))
                                    .scaleEffect(y: isHovered && !reduceMotion ? 1.06 : 1.0, anchor: .bottom)
                                    .animation(TokenfieldMotion.interactive(reduceMotion: reduceMotion), value: isHovered)
                                if bucket.hour % 3 == 0 {
                                    Text("\(bucket.hour)")
                                        .font(.system(size: 10, weight: isHovered ? .semibold : .regular))
                                        .monospacedDigit()
                                        .foregroundStyle(isHovered ? Color.primary : Color.secondary)
                                } else {
                                    Text(" ")
                                        .font(.system(size: 10))
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                            .onHover { hovering in
                                if hovering {
                                    hoveredHour = bucket
                                } else if hoveredHour?.hour == bucket.hour {
                                    hoveredHour = nil
                                }
                            }
                        }
                    }
                    .frame(height: 70, alignment: .bottom)
                }
            }
        }
    }

    private func cellColor(_ level: Int) -> Color {
        switch level {
        case 0: return Color.primary.opacity(scheme == .dark ? 0.08 : 0.055)
        case 1: return BrandPalette.accent.opacity(0.24)
        case 2: return BrandPalette.accent.opacity(0.48)
        case 3: return BrandPalette.accent.opacity(0.74)
        default: return BrandPalette.accent
        }
    }

    private func barColor(bucket: PeakHourBucket, maxHour: Double, isHovered: Bool) -> Color {
        guard bucket.activityScore > 0 else {
            return Color.primary.opacity(scheme == .dark ? 0.09 : 0.06)
        }
        if isHovered { return BrandPalette.accent }
        return bucket.activityScore >= maxHour * 0.75
            ? BrandPalette.accent
            : BrandPalette.accent.opacity(0.58)
    }
}
#endif
