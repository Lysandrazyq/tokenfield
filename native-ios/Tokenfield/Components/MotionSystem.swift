import SwiftUI
#if os(macOS)
import AppKit
import QuartzCore
#endif

/// Tokenfield Continuum — Apple HIG (macOS Sequoia / Liquid Glass) spring motion + semantic surface system.
/// Built on WWDC "Animate with Springs" duration/bounce physics: zero-dizziness page transitions,
/// gliding matchedGeometry selection, zero-overshoot gauge arcs, and strict Reduce Motion degradation.
enum TokenfieldMotion {
    static let pageSpring = Animation.spring(response: 0.42, dampingFraction: 0.84)
    static let selectionSpring = Animation.spring(response: 0.34, dampingFraction: 0.72)
    static let islandSpring = Animation.spring(response: 0.38, dampingFraction: 0.74)
    static let interactiveSpring = Animation.spring(response: 0.28, dampingFraction: 0.72)
    static let pressSpring = Animation.spring(response: 0.22, dampingFraction: 0.64)
    static let meterSpring = Animation.spring(response: 0.68, dampingFraction: 0.82)
    static let panelSpring = Animation.spring(response: 0.34, dampingFraction: 0.78)
    static let snappySpring = Animation.spring(response: 0.26, dampingFraction: 0.74)
    static let gentleFade = Animation.easeOut(duration: 0.16)

    static func page(reduceMotion: Bool) -> Animation? {
        reduceMotion ? gentleFade : pageSpring
    }

    static func selection(reduceMotion: Bool) -> Animation? {
        reduceMotion ? gentleFade : selectionSpring
    }

    static func interactive(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : interactiveSpring
    }

    static func press(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : pressSpring
    }

    static func meter(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : meterSpring
    }

    static func island(reduceMotion: Bool) -> Animation? {
        reduceMotion ? gentleFade : islandSpring
    }

    static func panel(reduceMotion: Bool) -> Animation? {
        reduceMotion ? gentleFade : panelSpring
    }

    static func stagger(index: Int, reduceMotion: Bool) -> Animation? {
        guard !reduceMotion else { return gentleFade }
        let delay = min(Double(max(0, index)) * 0.045, 0.28)
        return Animation.spring(response: 0.44, dampingFraction: 0.80).delay(delay)
    }

    /// Fluid macOS 26/27 Liquid Glass directional transition: gentle spatial glide + micro depth scale.
    static func stageTransition(forward: Bool, reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        let enterY: CGFloat = forward ? 14 : -14
        let exitY: CGFloat = forward ? -10 : 10
        return .asymmetric(
            insertion: .opacity
                .combined(with: .offset(y: enterY))
                .combined(with: .scale(scale: 0.985, anchor: .center)),
            removal: .opacity
                .combined(with: .offset(y: exitY))
                .combined(with: .scale(scale: 0.992, anchor: .center))
        )
    }

    /// Horizontal sliding continuity for sub-panes (e.g. 实时进度 ↔ 额度趋势).
    static func paneTransition(forward: Bool, reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        let enterX: CGFloat = forward ? 16 : -16
        let exitX: CGFloat = forward ? -12 : 12
        return .asymmetric(
            insertion: .opacity
                .combined(with: .offset(x: enterX))
                .combined(with: .scale(scale: 0.988, anchor: .center)),
            removal: .opacity
                .combined(with: .offset(x: exitX))
        )
    }
}

/// Staggered spring entrance so Bento cards glide smoothly into place on first appearance.
struct ContinuumEntranceModifier: ViewModifier {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    func body(content: Content) -> some View {
        content
            .opacity(reduceMotion || appeared ? 1 : 0)
            .offset(y: reduceMotion || appeared ? 0 : 12)
            .scaleEffect(reduceMotion || appeared ? 1 : 0.982, anchor: .center)
            .onAppear {
                guard !appeared else { return }
                if reduceMotion {
                    appeared = true
                } else {
                    withAnimation(TokenfieldMotion.stagger(index: index, reduceMotion: false)) {
                        appeared = true
                    }
                }
            }
    }
}

extension View {
    func continuumEntrance(index: Int = 0) -> some View {
        modifier(ContinuumEntranceModifier(index: index))
    }
}

// MARK: - Full macOS 26/27 Liquid Glass Surface System (System-Regulated)

struct ContinuumGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    var clear: Bool = false
    var interactive: Bool = false
    var tint: Color? = nil
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var isOffscreenSnapshot: Bool {
        #if DEBUG && os(macOS)
        return ProcessInfo.processInfo.environment["TOKENFIELD_SNAPSHOT_FILE"] != nil
        #else
        return false
        #endif
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if isOffscreenSnapshot {
            content
                .background((tint ?? Color.white.opacity(scheme == .dark ? 0.10 : 0.86)), in: shape)
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(scheme == .dark ? 0.22 : 0.90),
                                Color.primary.opacity(scheme == .dark ? 0.14 : 0.11)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.9
                    )
                    .allowsHitTesting(false)
                )
                .shadow(color: Color.black.opacity(scheme == .dark ? 0.22 : 0.045), radius: 8, y: 3)
        } else if reduceTransparency {
            content
                .background(
                    (tint ?? Color.nativeCardBackground),
                    in: shape
                )
                .overlay(
                    shape.strokeBorder(
                        Color.primary.opacity(contrast == .increased ? 0.34 : 0.16),
                        lineWidth: contrast == .increased ? 1.25 : 0.9
                    )
                    .allowsHitTesting(false)
                )
        } else if #available(macOS 26.0, iOS 26.0, *) {
            content
                .glassEffect(resolvedGlass, in: shape)
                .overlay {
                    if contrast == .increased {
                        shape.strokeBorder(Color.primary.opacity(0.32), lineWidth: 1.2)
                            .allowsHitTesting(false)
                    }
                }
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .background {
                    if let tint {
                        shape.fill(tint.opacity(0.16))
                    }
                }
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(scheme == .dark ? 0.20 : 0.58),
                                Color.primary.opacity(scheme == .dark ? 0.08 : 0.09)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: contrast == .increased ? 1.25 : 0.8
                    )
                    .allowsHitTesting(false)
                )
        }
    }

    @available(macOS 26.0, iOS 26.0, *)
    private var resolvedGlass: Glass {
        var base: Glass = clear ? .clear : .regular
        if let tint {
            base = base.tint(tint)
        }
        if interactive {
            base = base.interactive()
        }
        return base
    }
}

extension View {
    func continuumGlass<S: InsettableShape>(
        in shape: S,
        clear: Bool = false,
        interactive: Bool = false,
        tint: Color? = nil
    ) -> some View {
        modifier(ContinuumGlassModifier(shape: shape, clear: clear, interactive: interactive, tint: tint))
    }
}

struct ContinuumGlassCluster<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: () -> Content

    var body: some View {
        if #available(macOS 26.0, iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                HStack(spacing: spacing) { content() }
            }
        } else {
            HStack(spacing: spacing) { content() }
        }
    }
}

// MARK: - Unified Page Spine (One Continuous Track Across Every Screen)

struct ContinuumPageShell<Trailing: View, Content: View>: View {
    let eyebrow: String
    let title: String
    var subtitle: String? = nil
    var maximumWidth: CGFloat = 1120
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: (CGFloat) -> Content

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    init(
        eyebrow: String = "",
        title: String,
        subtitle: String? = nil,
        maximumWidth: CGFloat = 1120,
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() },
        @ViewBuilder content: @escaping (CGFloat) -> Content
    ) {
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.maximumWidth = maximumWidth
        self.trailing = trailing
        self.content = content
    }

    var body: some View {
        GeometryReader { geometry in
            #if os(macOS)
            let margin: CGFloat = 28
            #else
            let margin: CGFloat = NativeLayoutMetrics.pageInset
            #endif
            let width = max(0, min(maximumWidth, geometry.size.width - margin * 2))
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    content(width)
                }
                .frame(maxWidth: maximumWidth, alignment: .leading)
                .padding(.horizontal, margin)
                .padding(.top, 16)
                .padding(.bottom, 36)
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .nativeScrollDismissesKeyboard()
        }
        .background {
            #if os(macOS)
            Color.clear
            #else
            ContinuumCanvasBackdrop()
            #endif
        }
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 16) {
                headerCopy
                Spacer(minLength: 16)
                ContinuumGlassCluster(spacing: 8) {
                    trailing()
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                headerCopy
                ContinuumGlassCluster(spacing: 8) {
                    trailing()
                }
            }
        }
    }

    private var headerCopy: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(LocalizedStringKey(title))
                .font(.system(size: 24, weight: .bold, design: .default))
                .tracking(-0.35)
                .foregroundStyle(.primary)
            if let subtitle {
                Text(AppLocalization.localize(subtitle))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Anti-AI-Slop Craft Primitives (Hairline Metric Strip & Calm Status Dot)

struct CraftMetricItem: Identifiable {
    let id: String
    let label: String
    let value: String
    var detail: String? = nil
    var tone: Color = .primary

    init(_ label: String, value: String, detail: String? = nil, tone: Color = .primary) {
        self.id = label
        self.label = label
        self.value = value
        self.detail = detail
        self.tone = tone
    }
}

/// Hairline-separated horizontal metric strip with strict tabular figures and zero nested card-in-card clutter.
struct CraftMetricStrip: View {
    let items: [CraftMetricItem]
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    Rectangle()
                        .fill(BrandPalette.hairline(increasedContrast: contrast == .increased))
                        .frame(width: 1)
                        .padding(.vertical, 2)
                        .padding(.horizontal, 14)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(AppLocalization.localize(item.label))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(AppLocalization.localize(item.value))
                        .font(.system(size: 18, weight: .semibold, design: .default))
                        .monospacedDigit()
                        .foregroundStyle(item.tone)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    if let detail = item.detail, !detail.isEmpty {
                        Text(AppLocalization.localize(detail))
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

/// Quiet inline status indicator (6pt dot + 12pt medium label) replacing loud tinted capsules.
/// Supports subtle GPU-accelerated pulse for live telemetry states (honoring Reduce Motion).
struct CraftStatusDotLabel: View {
    let text: String
    let color: Color
    var pulsing: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            ContinuumPulseDot(color: color, active: pulsing, dotSize: 6)
            Text(LocalizedStringKey(text))
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
    }
}

/// Structured skeletal shimmer bar aligned with DESIGN.md loading state rules (honors Reduce Motion).
struct CraftSkeletonBar: View {
    var height: CGFloat = 12
    var cornerRadius: CGFloat = 6
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shimmer = false

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(Color.primary.opacity(shimmer ? 0.14 : 0.07))
            .frame(height: height)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                    shimmer = true
                }
            }
            .accessibilityHidden(true)
    }
}

/// Translucent macOS 26/27 window canvas with subtle ambient refraction layers so Liquid Glass cards
/// catch crisp specular rims instead of sitting on a flat macOS 15 grey backdrop.
struct ContinuumCanvasBackdrop: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if reduceTransparency {
            Color.nativePageBackground
                .ignoresSafeArea()
        } else {
            ZStack {
                Rectangle()
                    .fill(.ultraThinMaterial)
                LinearGradient(
                    colors: [
                        BrandPalette.accent.opacity(scheme == .dark ? 0.095 : 0.065),
                        Color.clear,
                        Color.teal.opacity(scheme == .dark ? 0.055 : 0.035)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [
                        BrandPalette.accent.opacity(scheme == .dark ? 0.11 : 0.06),
                        Color.clear
                    ],
                    center: .topTrailing,
                    startRadius: 20,
                    endRadius: 520
                )
            }
            .ignoresSafeArea()
        }
    }
}

// MARK: - Unified Liquid Glass Surface Card (System-Regulated)

struct ContinuumCard<Content: View>: View {
    var padding: CGFloat = 20
    var cornerRadius: CGFloat = 22
    var interactive: Bool = false
    @ViewBuilder var content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let fill: Color = {
            if reduceTransparency {
                return Color.nativeCardBackground
            }
            return scheme == .dark
                ? Color.white.opacity(0.068)
                : Color.white.opacity(0.84)
        }()

        VStack(alignment: .leading, spacing: 16) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(padding)
        // Per Apple macOS 26 HIG ("Liquid Glass"), content-layer cards inside ScrollViews use
        // luminous elevated translucent surfaces (reserving `.glassEffect` for floating controls,
        // buttons, segmented pills & navigation chrome) to avoid costly per-frame RenderBox resampling.
        .background(fill, in: shape)
        .overlay {
            shape.strokeBorder(
                LinearGradient(
                    colors: [
                        Color.white.opacity(scheme == .dark ? 0.16 : 0.88),
                        Color.primary.opacity(contrast == .increased ? 0.24 : (scheme == .dark ? 0.08 : 0.085))
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: contrast == .increased ? 1.2 : 0.85
            )
            .allowsHitTesting(false)
        }
        .overlay {
            if interactive {
                shape
                    .strokeBorder(
                        BrandPalette.accent.opacity(isHovered ? (scheme == .dark ? 0.34 : 0.24) : 0),
                        lineWidth: 1.0
                    )
                    .allowsHitTesting(false)
            }
        }
        .shadow(
            color: Color.black.opacity(scheme == .dark ? 0.22 : 0.042),
            radius: 10,
            y: 3
        )
        .scaleEffect(interactive && isHovered && !reduceMotion ? 1.004 : 1)
        .animation(TokenfieldMotion.interactive(reduceMotion: reduceMotion), value: isHovered)
        #if os(macOS)
        .onHover { hovering in
            if interactive { isHovered = hovering }
        }
        #endif
    }
}

/// No-op lightweight scroll band (avoids per-pixel scrollTransition relayout on large Liquid Glass cards).
struct ContinuumScrollBand: ViewModifier {
    func body(content: Content) -> some View {
        content
    }
}

extension View {
    func continuumScrollBand() -> some View {
        modifier(ContinuumScrollBand())
    }
}

// MARK: - Interactive Gliding Segmented Pill Control

struct CohesiveSegmentedBar<Option: Hashable>: View {
    struct Item: Identifiable {
        let value: Option
        let title: String
        let symbol: String?
        var id: Option { value }

        init(_ value: Option, title: String, symbol: String? = nil) {
            self.value = value
            self.title = title
            self.symbol = symbol
        }
    }

    let items: [Item]
    @Binding var selection: Option
    @Namespace private var highlightNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if #available(macOS 26.0, iOS 26.0, *) {
            Picker("", selection: Binding(
                get: { selection },
                set: { newValue in
                    withAnimation(TokenfieldMotion.selection(reduceMotion: reduceMotion)) {
                        selection = newValue
                    }
                }
            )) {
                ForEach(items) { item in
                    if let symbol = item.symbol {
                        Label(LocalizedStringKey(item.title), systemImage: symbol)
                            .tag(item.value)
                    } else {
                        Text(LocalizedStringKey(item.title))
                            .tag(item.value)
                    }
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            #if os(macOS)
            .controlSize(.large)
            #endif
        } else {
            legacyCapsuleBar
        }
    }

    private var legacyCapsuleBar: some View {
        HStack(spacing: 3) {
            ForEach(items) { item in
                let selected = selection == item.value
                Button {
                    withAnimation(TokenfieldMotion.selection(reduceMotion: reduceMotion)) {
                        selection = item.value
                    }
                } label: {
                    HStack(spacing: 5) {
                        if let symbol = item.symbol {
                            Image(systemName: symbol)
                                .font(.caption.weight(.semibold))
                        }
                        Text(LocalizedStringKey(item.title))
                            .font(.subheadline.weight(selected ? .semibold : .medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(selected ? BrandPalette.accent : Color.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .zIndex(1)
                    .animation(.easeInOut(duration: 0.20), value: selected)
                    .background {
                        if selected {
                            Capsule(style: .continuous)
                                .fill(scheme == .dark ? Color.white.opacity(0.14) : Color.white.opacity(0.92))
                                .overlay {
                                    Capsule(style: .continuous)
                                        .fill(BrandPalette.accent.opacity(scheme == .dark ? 0.18 : 0.10))
                                }
                                .overlay {
                                    Capsule(style: .continuous)
                                        .strokeBorder(
                                            BrandPalette.accent.opacity(scheme == .dark ? 0.34 : 0.24),
                                            lineWidth: 0.75
                                        )
                                }
                                .shadow(
                                    color: Color.black.opacity(scheme == .dark ? 0.24 : 0.08),
                                    radius: 3.5,
                                    y: 1
                                )
                                .matchedGeometryEffect(id: "cohesive-segment-pill", in: highlightNamespace)
                        }
                    }
                    .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            Capsule(style: .continuous)
                .fill(Color.primary.opacity(scheme == .dark ? 0.09 : 0.055))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Color.primary.opacity(scheme == .dark ? 0.14 : 0.09), lineWidth: 0.75)
        )
    }
}

/// Native macOS 26/27 interactive Liquid Glass tactile pill button.
struct ContinuumGlassButtonStyle: ButtonStyle {
    var prominent: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 7.5)
            .continuumGlass(
                in: Capsule(style: .continuous),
                interactive: true,
                tint: prominent ? BrandPalette.control : nil
            )
            .opacity(configuration.isPressed ? 0.86 : 1.0)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1.0)
            .animation(TokenfieldMotion.press(reduceMotion: reduceMotion), value: configuration.isPressed)
            .animation(.easeInOut(duration: 0.22), value: prominent)
            .contentShape(Capsule(style: .continuous))
    }
}

// MARK: - Precision Circular Ring Gauge & Live Pulse Motifs

struct ContinuumRingGauge: View {
    let progress: Double?
    let tint: Color
    var track: Color = Color.primary.opacity(0.10)
    var size: CGFloat = 52
    var lineWidth: CGFloat = 5
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var clampedProgress: Double {
        guard let progress, progress.isFinite else { return 0 }
        return min(max(progress, 0), 1)
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(track, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            if progress != nil {
                Circle()
                    .trim(from: 0, to: clampedProgress)
                    .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(TokenfieldMotion.meter(reduceMotion: reduceMotion), value: clampedProgress)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Asymmetric dual-window ring inspired by the official Codex desktop gauge:
/// shorter top arc (~104 deg, centered at 12 o'clock) for the 5h window,
/// longer bottom arc (~196 deg, centered at 6 o'clock) for the 7d window — deliberately not 5:5.
/// Both arcs fill left-to-right so remaining progress reads consistently across Codex and Antigravity.
struct SplitQuotaArcRing: View {
    let topProgress: Double?
    let bottomProgress: Double?
    let topTint: Color
    let bottomTint: Color
    var track: Color = Color.primary.opacity(0.11)
    var size: CGFloat = 46
    var lineWidth: CGFloat = 4.5
    var centerSymbol: String? = nil
    var centerTint: Color = Color.primary.opacity(0.24)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    // 104 deg top (5h) + 30 deg gap + 196 deg bottom (7d) + 30 deg gap = 360 deg.
    private static let topSpan: Double = 104.0 / 360.0
    private static let bottomSpan: Double = 196.0 / 360.0
    private static let topStartDegrees: Double = -142.0
    private static let bottomMirrorStartDegrees: Double = -8.0

    private func clamped(_ value: Double?) -> Double? {
        guard let value, value.isFinite else { return nil }
        return min(max(value, 0), 1)
    }

    var body: some View {
        let top = clamped(topProgress)
        let bottom = clamped(bottomProgress)
        let topDisplay = (appeared || reduceMotion) ? top : (top != nil ? 0 : nil)
        let bottomDisplay = (appeared || reduceMotion) ? bottom : (bottom != nil ? 0 : nil)

        return ZStack {
            // Top 5h track (left-to-right across 12 o'clock)
            Circle()
                .trim(from: 0, to: Self.topSpan)
                .stroke(track, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(Self.topStartDegrees))

            if let topDisplay, topDisplay > 0 {
                Circle()
                    .trim(from: 0, to: Self.topSpan * max(topDisplay, 0.02))
                    .stroke(topTint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(Self.topStartDegrees))
                    .animation(TokenfieldMotion.meter(reduceMotion: reduceMotion), value: topDisplay)
            }

            // Bottom 7d track (left-to-right across 6 o'clock via horizontal mirror)
            Circle()
                .trim(from: 0, to: Self.bottomSpan)
                .stroke(track, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(Self.bottomMirrorStartDegrees))
                .scaleEffect(x: -1, y: 1)

            if let bottomDisplay, bottomDisplay > 0 {
                Circle()
                    .trim(from: 0, to: Self.bottomSpan * max(bottomDisplay, 0.02))
                    .stroke(bottomTint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(Self.bottomMirrorStartDegrees))
                    .scaleEffect(x: -1, y: 1)
                    .animation(TokenfieldMotion.meter(reduceMotion: reduceMotion), value: bottomDisplay)
            }

            if let centerSymbol {
                Image(systemName: centerSymbol)
                    .font(.system(size: size * 0.28, weight: .semibold))
                    .foregroundStyle(centerTint)
            } else {
                RoundedRectangle(cornerRadius: size * 0.08, style: .continuous)
                    .fill(centerTint)
                    .frame(width: size * 0.24, height: size * 0.24)
                    .rotationEffect(.degrees(45))
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            guard !appeared else { return }
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(TokenfieldMotion.meterSpring.delay(0.06)) {
                    appeared = true
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Zero-CPU WindowServer CoreAnimation pulse indicator on macOS.
/// Animates directly inside CoreAnimation/WindowServer (`CABasicAnimation` on standalone `CALayer`),
/// producing 0 SwiftUI `UpdateCycle` wakeups and 0 AppKit `NSDisplayCycleFlush` relayouts.
struct ContinuumPulseDot: View {
    let color: Color
    let active: Bool
    var dotSize: CGFloat = 7
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        #if os(macOS)
        CALayerPulseDotRepresentable(
            color: NSColor(color),
            active: active && !reduceMotion,
            dotSize: dotSize
        )
        .frame(width: dotSize * 2.2, height: dotSize * 2.2)
        .accessibilityHidden(true)
        #else
        ZStack {
            if active {
                Circle()
                    .fill(color.opacity(0.22))
                    .frame(width: dotSize * 2.0, height: dotSize * 2.0)
            }
            Circle()
                .fill(color)
                .frame(width: dotSize, height: dotSize)
        }
        .frame(width: dotSize * 2.2, height: dotSize * 2.2)
        .accessibilityHidden(true)
        #endif
    }
}

/// Zero-CPU WindowServer CoreAnimation 3-bar equalizer wave on macOS.
/// Animates `transform.scale.y` purely on WindowServer GPU with 0% main-thread CPU overhead.
struct ContinuumWaveBars: View {
    let color: Color
    let active: Bool
    var barHeight: CGFloat = 12
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        #if os(macOS)
        CALayerWaveBarsRepresentable(
            color: NSColor(color.opacity(active ? 0.94 : 0.42)),
            active: active && !reduceMotion,
            barHeight: barHeight
        )
        .frame(width: 12, height: barHeight)
        .accessibilityHidden(true)
        #else
        Image(systemName: "waveform")
            .font(.system(size: barHeight, weight: .semibold))
            .foregroundStyle(color.opacity(active ? 0.94 : 0.42))
            .frame(height: barHeight)
            .accessibilityHidden(true)
        #endif
    }
}

#if os(macOS)
private struct CALayerPulseDotRepresentable: NSViewRepresentable {
    let color: NSColor
    let active: Bool
    let dotSize: CGFloat

    func makeNSView(context: Context) -> PulseDotHostView {
        let view = PulseDotHostView()
        view.configure(color: color, active: active, dotSize: dotSize)
        return view
    }

    func updateNSView(_ nsView: PulseDotHostView, context: Context) {
        nsView.configure(color: color, active: active, dotSize: dotSize)
    }

    final class PulseDotHostView: NSView {
        private let haloLayer = CALayer()
        private let coreLayer = CALayer()
        private var currentActive: Bool?
        private var currentDotSize: CGFloat = 0
        private var currentCGColor: CGColor?

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            wantsLayer = true
            layer?.masksToBounds = false
            layer?.addSublayer(haloLayer)
            layer?.addSublayer(coreLayer)
        }

        required init?(coder: NSCoder) { nil }

        override var intrinsicContentSize: NSSize {
            let side = currentDotSize * 2.2
            return NSSize(width: side, height: side)
        }

        override func layout() {
            super.layout()
            layoutCircles()
        }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            if let cg = currentCGColor {
                coreLayer.backgroundColor = cg
                haloLayer.backgroundColor = cg
            }
        }

        private func layoutCircles() {
            let center = CGPoint(x: bounds.midX, y: bounds.midY)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let d = max(4, currentDotSize)
            coreLayer.bounds = CGRect(x: 0, y: 0, width: d, height: d)
            coreLayer.position = center
            coreLayer.cornerRadius = d / 2

            haloLayer.bounds = CGRect(x: 0, y: 0, width: d, height: d)
            haloLayer.position = center
            haloLayer.cornerRadius = d / 2
            CATransaction.commit()
        }

        func configure(color: NSColor, active: Bool, dotSize: CGFloat) {
            let cg = color.cgColor
            let needsLayout = abs(dotSize - currentDotSize) > 0.1
            currentDotSize = dotSize
            currentCGColor = cg

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            coreLayer.backgroundColor = cg
            haloLayer.backgroundColor = cg
            haloLayer.isHidden = !active
            CATransaction.commit()

            if needsLayout {
                layoutCircles()
                invalidateIntrinsicContentSize()
            }

            guard currentActive != active else { return }
            currentActive = active
            haloLayer.removeAnimation(forKey: "tokenfield.pulse")
            if active {
                let scale = CABasicAnimation(keyPath: "transform.scale")
                scale.fromValue = 1.0
                scale.toValue = 2.15

                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = 0.42
                fade.toValue = 0.0

                let group = CAAnimationGroup()
                group.animations = [scale, fade]
                group.duration = 1.65
                group.repeatCount = .infinity
                group.timingFunction = CAMediaTimingFunction(name: .easeOut)
                group.isRemovedOnCompletion = false
                haloLayer.add(group, forKey: "tokenfield.pulse")
            } else {
                haloLayer.opacity = 0
            }
        }
    }
}

private struct CALayerWaveBarsRepresentable: NSViewRepresentable {
    let color: NSColor
    let active: Bool
    let barHeight: CGFloat

    func makeNSView(context: Context) -> WaveBarsHostView {
        let view = WaveBarsHostView()
        view.configure(color: color, active: active, barHeight: barHeight)
        return view
    }

    func updateNSView(_ nsView: WaveBarsHostView, context: Context) {
        nsView.configure(color: color, active: active, barHeight: barHeight)
    }

    final class WaveBarsHostView: NSView {
        private let bars: [CALayer] = [CALayer(), CALayer(), CALayer()]
        private var currentActive: Bool?
        private var currentBarHeight: CGFloat = 0

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            wantsLayer = true
            layer?.masksToBounds = false
            for bar in bars {
                bar.anchorPoint = CGPoint(x: 0.5, y: 0.0)
                layer?.addSublayer(bar)
            }
        }

        required init?(coder: NSCoder) { nil }

        override func layout() {
            super.layout()
            layoutBars()
        }

        private func layoutBars() {
            let h = max(8, currentBarHeight)
            let barW: CGFloat = 2.2
            let gap: CGFloat = 2.2
            let totalW = barW * 3 + gap * 2
            let startX = (bounds.width - totalW) / 2
            let baseY = (bounds.height - h) / 2
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for (idx, bar) in bars.enumerated() {
                bar.bounds = CGRect(x: 0, y: 0, width: barW, height: h)
                bar.position = CGPoint(x: startX + CGFloat(idx) * (barW + gap) + barW / 2, y: baseY)
                bar.cornerRadius = barW / 2
            }
            CATransaction.commit()
        }

        func configure(color: NSColor, active: Bool, barHeight: CGFloat) {
            let cg = color.cgColor
            let needsLayout = abs(barHeight - currentBarHeight) > 0.1
            currentBarHeight = barHeight

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for bar in bars {
                bar.backgroundColor = cg
            }
            CATransaction.commit()

            if needsLayout {
                layoutBars()
            }

            guard currentActive != active else { return }
            currentActive = active

            let restScales: [CGFloat] = [0.42, 0.72, 0.52]
            let phases: [Double] = [0.0, 0.22, 0.44]
            for (idx, bar) in bars.enumerated() {
                bar.removeAnimation(forKey: "tokenfield.wave")
                if active {
                    let anim = CABasicAnimation(keyPath: "transform.scale.y")
                    anim.fromValue = 0.28
                    anim.toValue = idx == 1 ? 1.0 : 0.84
                    anim.duration = 0.58 + Double(idx) * 0.08
                    anim.autoreverses = true
                    anim.repeatCount = .infinity
                    anim.timeOffset = phases[idx]
                    anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                    anim.isRemovedOnCompletion = false
                    bar.add(anim, forKey: "tokenfield.wave")
                } else {
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    bar.transform = CATransform3DMakeScale(1, restScales[idx], 1)
                    CATransaction.commit()
                }
            }
        }
    }
}
#endif

struct CohesiveInteractiveSurface: ViewModifier {
    var cornerRadius: CGFloat = 16
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(isHovered ? 0.45 : 0),
                                BrandPalette.accent.opacity(isHovered ? 0.24 : 0)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
                    .allowsHitTesting(false)
            }
            .offset(y: isHovered && !reduceMotion ? -1.5 : 0)
            .scaleEffect(isHovered && !reduceMotion ? 1.008 : 1)
            .animation(TokenfieldMotion.interactive(reduceMotion: reduceMotion), value: isHovered)
            #if os(macOS)
            .onHover { isHovered = $0 }
            #endif
    }
}

extension View {
    func cohesiveInteractive(cornerRadius: CGFloat = 14) -> some View {
        modifier(CohesiveInteractiveSurface(cornerRadius: cornerRadius))
    }
}
