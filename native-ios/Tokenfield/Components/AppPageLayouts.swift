import SwiftUI

private enum PageMetrics {
    static let section: CGFloat = 20
    static let item: CGFloat = 12
    static let wideBreakpoint: CGFloat = 760
    static let ledgerBreakpoint: CGFloat = 700
}

private struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(LocalizedStringKey(text))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct Fill<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        NativeCard { content().frame(maxWidth: .infinity, alignment: .leading) }
    }
}

private struct AdaptivePair<Leading: View, Trailing: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder var leading: () -> Leading
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PageMetrics.item))
            : AnyLayout(HStackLayout(alignment: .top, spacing: PageMetrics.item))
        layout {
            leading().frame(maxWidth: .infinity, alignment: .leading)
            trailing().frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct WorkspaceOverviewLayout<Primary: View, Weekly: View, Budget: View, FollowUp: View>: View {
    let width: CGFloat
    let ready: Bool
    let syncLabel: String?
    let open: () -> Void
    @ViewBuilder var primary: () -> Primary
    @ViewBuilder var weekly: () -> Weekly
    @ViewBuilder var budget: () -> Budget
    @ViewBuilder var followUp: () -> FollowUp

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: PageMetrics.section) {
            header
            if ready {
                readouts
            } else {
                Text("连接同步文件夹后查看额度")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            followUp()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var header: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: PageMetrics.item))
        return layout {
            if let syncLabel {
                Text(LocalizedStringKey(syncLabel))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                SectionLabel(text: "额度与预算")
                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
            }
            Button("查看额度", action: open)
                .buttonStyle(.borderedProminent)
                .tint(BrandPalette.accent)
                .accessibilityIdentifier("home.codex")
        }
    }

    @ViewBuilder private var readouts: some View {
        if width >= PageMetrics.wideBreakpoint && !typeSize.isAccessibilitySize {
            HStack(alignment: .top, spacing: PageMetrics.item) {
                Fill(content: primary)
                    .frame(width: (width - PageMetrics.item) * 0.58)
                Fill(content: weekly)
            }
        } else {
            VStack(alignment: .leading, spacing: PageMetrics.item) {
                Fill(content: primary)
                Fill(content: weekly)
            }
        }
    }
}

#if os(iOS)
struct PhoneQuotaLayout<Primary: View, Weekly: View, Budget: View, Balances: View, Reminders: View>: View {
    let hasCodex: Bool
    let hasGateway: Bool
    let syncLabel: String?
    @ViewBuilder var primary: () -> Primary
    @ViewBuilder var weekly: () -> Weekly
    @ViewBuilder var budget: () -> Budget
    @ViewBuilder var balances: () -> Balances
    @ViewBuilder var reminders: () -> Reminders

    var body: some View {
        VStack(alignment: .leading, spacing: PageMetrics.section) {
            VStack(alignment: .leading, spacing: PageMetrics.item) {
                SectionLabel(text: "Codex")
                if let syncLabel {
                    Text(syncLabel).font(.footnote).foregroundStyle(.secondary)
                }
                if hasCodex {
                    Fill(content: primary)
                    Fill(content: weekly)
                } else {
                    waiting("等待 Codex 上报额度")
                }
            }

            reminders()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func waiting(_ text: String) -> some View {
        Fill {
            Text(text)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
#endif

struct LedgerPageLayout<Controls: View, Results: View, Details: View>: View {
    let width: CGFloat
    let title: String
    let subtitle: String?
    let footer: String?
    @ViewBuilder var controls: () -> Controls
    @ViewBuilder var results: () -> Results
    @ViewBuilder var details: () -> Details

    @Environment(\.dynamicTypeSize) private var typeSize

    private var isWide: Bool {
        width >= PageMetrics.ledgerBreakpoint && !typeSize.isAccessibilitySize
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PageMetrics.section) {
            if !title.isEmpty || subtitle != nil {
                VStack(alignment: .leading, spacing: 4) {
                    if !title.isEmpty {
                        Text(LocalizedStringKey(title)).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    }
                    if let subtitle {
                        Text(LocalizedStringKey(subtitle)).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }

            let layout = isWide
                ? AnyLayout(HStackLayout(alignment: .top, spacing: PageMetrics.section))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: PageMetrics.section))
            layout {
                VStack(alignment: .leading, spacing: PageMetrics.item) { controls() }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(width: isWide ? min(320, width * 0.35) : nil)
                VStack(alignment: .leading, spacing: PageMetrics.item) { results() }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(alignment: .leading, spacing: PageMetrics.item) { details() }
                .frame(maxWidth: .infinity, alignment: .leading)

            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
