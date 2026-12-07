import Foundation

/// Composable workspace modes available in Tokenfield Open-Source Edition.
public enum WorkspaceMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case coreMonitoring = "core-monitoring"
    case billingPlanning = "billing-planning"

    public var id: String { rawValue }

    public var isLockedCore: Bool { self == .coreMonitoring }

    public var storageKey: String {
        switch self {
        case .coreMonitoring: return "features.core-monitoring.enabled.v1"
        case .billingPlanning: return "features.billing-planning.enabled.v1"
        }
    }

    public var title: String {
        switch self {
        case .coreMonitoring: return "核心监测与额度规划"
        case .billingPlanning: return "订阅账单与价格规划"
        }
    }

    public var subtitle: String {
        switch self {
        case .coreMonitoring:
            return "5 源 Agent 实时进度、菜单栏灵动胶囊、5h/7d 双弧额度环与 GitHub 主页卡片"
        case .billingPlanning:
            return "记录 AI 会员与余额账本、CNY/USD/JPY 多币种汇总、费用对比与月度账单"
        }
    }

    public var symbol: String {
        switch self {
        case .coreMonitoring: return "waveform.path.ecg"
        case .billingPlanning: return "doc.richtext"
        }
    }
}

/// One-click scene presets for the onboarding & Settings mode selector.
public enum WorkspaceModePreset: String, CaseIterable, Identifiable, Sendable {
    case minimal = "minimal"
    case billingFocus = "billing-focus"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .minimal: return "极简监测"
        case .billingFocus: return "监测 + 订阅账本"
        }
    }

    public var caption: String {
        switch self {
        case .minimal: return "仅保留实时进度、双弧额度与 GitHub 卡片"
        case .billingFocus: return "核心监测 + 订阅账单、比价与月报"
        }
    }

    public var enabledModes: Set<WorkspaceMode> {
        switch self {
        case .minimal:
            return [.coreMonitoring]
        case .billingFocus:
            return [.coreMonitoring, .billingPlanning]
        }
    }
}
