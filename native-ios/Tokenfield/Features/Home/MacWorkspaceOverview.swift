#if os(macOS)
import SwiftUI

// MARK: - Input contract

struct MacOverviewReading {
    let title: String
    let value: String?
    let detail: String?
    let stamp: String?
    let progress: Double?
    let warning: Bool
    var badge: String? = nil
}

// MARK: - Unified Adaptive Palette (Apple HIG System Blue)

private struct OverviewPalette {
    let dark: Bool
    let high: Bool

    init(_ scheme: ColorScheme, _ contrast: ColorSchemeContrast) {
        dark = scheme == .dark
        high = contrast == .increased
    }

    var accent: Color { BrandPalette.accent }
    var warning: Color { BrandPalette.warning }
    var hairline: Color { BrandPalette.hairline(increasedContrast: high) }
    var meterTrack: Color { BrandPalette.meterTrack(increasedContrast: high) }
}

private func spokenLabel(_ r: MacOverviewReading) -> String {
    [r.title, r.value ?? "等待上报", r.detail, r.stamp, r.warning ? "需要注意" : nil]
        .compactMap { $0 }
        .filter { !$0.isEmpty }
        .joined(separator: "，")
}

private func clamped(_ value: Double) -> Double {
    min(max(value, 0), 1)
}

// MARK: - Animated Meter

private struct Rail: View {
    let progress: Double?
    let fill: Color
    let track: Color
    var thickness: CGFloat = 5
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous).fill(track)
                if let progress, progress > 0 {
                    Capsule(style: .continuous)
                        .fill(fill)
                        .frame(width: max(thickness, geo.size.width * clamped(progress)))
                        .animation(TokenfieldMotion.meter(reduceMotion: reduceMotion), value: progress)
                }
            }
        }
        .frame(height: thickness)
        .accessibilityHidden(true)
    }
}

private struct Hairline: View {
    let vertical: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let p = OverviewPalette(scheme, contrast)
        Rectangle()
            .fill(p.hairline)
            .frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
            .frame(maxWidth: vertical ? nil : .infinity, maxHeight: vertical ? .infinity : nil)
            .accessibilityHidden(true)
    }
}

// MARK: - Unified Adaptive Quota Hero Card

private struct QuotaHero: View {
    let tag: String
    let reading: MacOverviewReading
    let footnote: String?
    let compact: Bool
    let onOpen: () -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .largeTitle) private var digitSize: CGFloat = 56

    var body: some View {
        let p = OverviewPalette(scheme, contrast)
        let signal = reading.warning ? p.warning : p.accent
        let size = compact ? digitSize * 0.84 : digitSize
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)

        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 8) {
                    Text("Codex")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text(AppLocalization.localize(reading.title))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let badge = reading.badge {
                        CraftStatusDotLabel(text: badge, color: signal)
                    } else if reading.warning, reading.value != nil {
                        CraftStatusDotLabel(text: "余量偏低", color: signal)
                    }
                }
                .accessibilityHidden(true)

                Spacer(minLength: 12)

                Button(action: onOpen) {
                    HStack(spacing: 4) {
                        Text("实时详情")
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.semibold))
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(BrandPalette.accent)
                }
                .buttonStyle(.plain)
                .help("打开实时进度与额度详情")
                .accessibilityLabel("查看额度")
                .accessibilityIdentifier("home.codex")
            }

            Spacer(minLength: compact ? 12 : 16)

            VStack(alignment: .leading, spacing: compact ? 10 : 14) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .lastTextBaseline, spacing: 18) {
                        heroValue(p, signal: signal, size: size)
                        Spacer(minLength: 12)
                        resetBlock(alignment: .trailing)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        heroValue(p, signal: signal, size: size)
                        resetBlock(alignment: .leading)
                    }
                }
                Rail(progress: reading.progress, fill: signal, track: p.meterTrack, thickness: 4.5)

                if let footnote {
                    Text(AppLocalization.localize(footnote))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenLabel(reading))
            .accessibilityIdentifier("home.quota.five-hour")
            .accessibilitySortPriority(1)
        }
        .padding(compact ? 18 : 22)
        .frame(maxWidth: .infinity, maxHeight: compact ? nil : .infinity, alignment: .topLeading)
        .continuumGlass(in: shape, interactive: true)
        .cohesiveInteractive(cornerRadius: 20)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func heroValue(_ p: OverviewPalette, signal: Color, size: CGFloat) -> some View {
        if let raw = reading.value {
            let value = raw.trimmingCharacters(in: .whitespaces)
            let number = value.hasSuffix("%") ? String(value.dropLast()) : ""
            if !number.isEmpty, number.allSatisfy({ $0.isNumber || $0 == "." }) {
                (
                    Text(number)
                        .font(.system(size: size, weight: .bold, design: .default))
                        .tracking(-size * 0.025)
                        .foregroundStyle(reading.warning ? signal : Color.primary)
                    + Text("%")
                        .font(.system(size: size * 0.40, weight: .semibold, design: .default))
                        .foregroundStyle(reading.warning ? signal.opacity(0.75) : Color.secondary)
                )
                .monospacedDigit()
                .modifier(NativeNumericFeedback())
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            } else {
                Text(AppLocalization.localize(value))
                    .font(.system(size: size * 0.50, weight: .semibold, design: .default))
                    .monospacedDigit()
                    .modifier(NativeNumericFeedback())
                    .foregroundStyle(reading.warning ? signal : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        } else {
            Text("等待上报")
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }

    @ViewBuilder
    private func resetBlock(alignment: HorizontalAlignment) -> some View {
        let textAlignment: TextAlignment = alignment == .trailing ? .trailing : .leading
        VStack(alignment: alignment, spacing: 4) {
            if let stamp = reading.stamp {
                Text(AppLocalization.localize(stamp))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(textAlignment)
            }
            if let detail = reading.detail {
                Text(AppLocalization.localize(detail))
                    .font(.headline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(textAlignment)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Secondary Precision Readings

private struct SecondaryReading: View {
    let reading: MacOverviewReading
    let showRing: Bool

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .title) private var valueSize: CGFloat = 22

    var body: some View {
        let p = OverviewPalette(scheme, contrast)
        let tone = reading.warning ? p.warning : p.accent

        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(AppLocalization.localize(reading.title))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 6)
                if let stamp = reading.stamp {
                    Text(AppLocalization.localize(stamp))
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }

            HStack(alignment: .center, spacing: 10) {
                if let value = reading.value {
                    Text(AppLocalization.localize(value))
                        .font(.system(size: valueSize, weight: .bold, design: .default))
                        .monospacedDigit()
                        .modifier(NativeNumericFeedback())
                        .foregroundStyle(reading.warning ? p.warning : Color.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                } else {
                    Text("等待上报")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
            }

            if reading.progress != nil {
                Rail(progress: reading.progress, fill: tone, track: p.meterTrack, thickness: 3.5)
            }

            if let detail = reading.detail {
                Text(AppLocalization.localize(detail))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel(reading))
    }
}

// MARK: - Overview Bento Deck

struct MacWorkspaceOverview<Cycle: View>: View {
    let width: CGFloat
    let heroTag: String
    let heroReading: MacOverviewReading
    let heroFootnote: String?
    let secondaryTop: MacOverviewReading?
    let antigravityReading: MacOverviewReading
    let liveStatus: String
    let liveDetail: String?
    let liveActive: Bool
    let liveNeedsAttention: Bool
    let onOpenQuota: () -> Void
    let onOpenTrends: (() -> Void)?
    @ViewBuilder let cycle: () -> Cycle

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var compact: Bool { width < 680 }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            quotaBand
                .continuumScrollBand()
            activity
                .continuumScrollBand()
        }
        .frame(width: width, alignment: .topLeading)
    }

    @ViewBuilder
    private var quotaBand: some View {
        if compact {
            VStack(alignment: .leading, spacing: 14) {
                QuotaHero(tag: heroTag, reading: heroReading, footnote: heroFootnote, compact: true, onOpen: onOpenQuota)
                ContinuumCard(padding: 18, cornerRadius: 20) {
                    if let secondaryTop {
                        HStack(alignment: .top, spacing: 16) {
                            SecondaryReading(reading: secondaryTop, showRing: true)
                            Hairline(vertical: true)
                            SecondaryReading(reading: antigravityReading, showRing: false)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    } else {
                        SecondaryReading(reading: antigravityReading, showRing: false)
                    }
                }
            }
        } else {
            HStack(alignment: .top, spacing: 16) {
                QuotaHero(tag: heroTag, reading: heroReading, footnote: heroFootnote, compact: false, onOpen: onOpenQuota)
                ContinuumCard(padding: 20, cornerRadius: 20) {
                    VStack(alignment: .leading, spacing: 0) {
                        if let secondaryTop {
                            SecondaryReading(reading: secondaryTop, showRing: true)
                            Hairline(vertical: false)
                                .padding(.vertical, 14)
                        }
                        SecondaryReading(reading: antigravityReading, showRing: false)
                        Spacer(minLength: 0)
                    }
                }
                .frame(width: 300)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var activity: some View {
        let p = OverviewPalette(scheme, contrast)
        let layout = compact
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 0))

        return ContinuumCard(padding: 0, cornerRadius: 20, interactive: true) {
            layout {
                if compact {
                    livePane(p)
                    Hairline(vertical: false)
                    cyclePane
                } else {
                    cyclePane
                    Hairline(vertical: true)
                    livePane(p)
                        .frame(width: 286, alignment: .topLeading)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var cyclePane: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "chart.xyaxis.line")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(BrandPalette.accent)
                    Text("Codex 额度周期")
                        .font(.subheadline.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: 8)
                if let onOpenTrends {
                    Button(action: onOpenTrends) {
                        HStack(spacing: 3) {
                            Text("用量趋势")
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.bold))
                        }
                        .font(.callout.weight(.medium))
                        .foregroundStyle(BrandPalette.accent)
                    }
                    .buttonStyle(.plain)
                    .help("打开 Codex 额度趋势")
                    .accessibilityLabel("用量趋势")
                    .accessibilityIdentifier("home.trends")
                }
            }
            cycle()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func livePane(_ p: OverviewPalette) -> some View {
        let statusTone = liveNeedsAttention ? p.warning : (liveActive ? p.accent : Color.secondary)
        let status = VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ContinuumPulseDot(color: statusTone, active: liveActive, dotSize: 7)
                Text("实时开发进度")
                    .font(.subheadline.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if liveActive {
                    ContinuumWaveBars(color: statusTone, active: !liveNeedsAttention, barHeight: 11)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if liveNeedsAttention {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(p.warning)
                }
                Text(AppLocalization.localize(liveStatus))
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(liveNeedsAttention ? p.warning : Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let liveDetail {
                Text(AppLocalization.localize(liveDetail))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(TokenfieldMotion.interactive(reduceMotion: reduceMotion), value: liveStatus)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            ["实时进度", liveStatus, liveDetail, liveNeedsAttention ? "需要处理" : nil]
                .compactMap { $0 }
                .joined(separator: "，")
        )

        if compact {
            HStack(alignment: .center, spacing: 14) {
                status
                Spacer(minLength: 8)
                liveButton
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                status
                Spacer(minLength: 4)
                liveButton
            }
            .padding(20)
        }
    }

    private var liveButton: some View {
        Button(action: onOpenQuota) {
            HStack(spacing: 5) {
                Text(LocalizedStringKey(liveActive ? "查看实时进度" : "打开实时看板"))
                Image(systemName: "arrow.up.right")
                    .font(.caption2.weight(.bold))
            }
        }
        .buttonStyle(ContinuumGlassButtonStyle(prominent: false))
        .help("查看 Antigravity 与 Codex 的实时任务状态")
        .accessibilityIdentifier("home.live-progress")
    }
}

// MARK: - Empty ledger

struct MacEmptyLedger: View {
    let onAdd: () -> Void
    let onCompare: () -> Void
    let onImport: () -> Void

    init(onAdd: @escaping () -> Void, onCompare: @escaping () -> Void, onImport: @escaping () -> Void) {
        self.onAdd = onAdd
        self.onCompare = onCompare
        self.onImport = onImport
    }

    var body: some View {
        ContinuumCard(padding: 22, cornerRadius: 20) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(BrandPalette.accent.opacity(0.12))
                        .frame(width: 44, height: 44)
                    Image(systemName: "rectangle.stack.badge.plus")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(BrandPalette.accent)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("还没有订阅账户")
                        .font(.title3.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    Text("连接本机工具后会自动导入，也可手动添加你在用的 AI 服务。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { addButton; compareButton; importButton }
                VStack(alignment: .leading, spacing: 10) {
                    addButton
                    HStack(spacing: 10) { compareButton; importButton }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var addButton: some View {
        Button(action: onAdd) {
            Label("添加服务", systemImage: "plus")
        }
        .buttonStyle(ContinuumGlassButtonStyle(prominent: true))
        .accessibilityIdentifier("home.empty-add-account")
    }

    private var compareButton: some View {
        Button(action: onCompare) {
            Label("费用对比", systemImage: "chart.bar.xaxis")
        }
        .buttonStyle(ContinuumGlassButtonStyle())
        .accessibilityIdentifier("home.compare")
    }

    private var importButton: some View {
        Button(action: onImport) {
            Label("导入备份", systemImage: "square.and.arrow.down")
        }
        .buttonStyle(ContinuumGlassButtonStyle())
        .accessibilityIdentifier("home.import-backup")
    }
}
#endif
