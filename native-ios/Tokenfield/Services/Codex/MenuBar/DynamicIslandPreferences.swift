#if os(macOS)
import Foundation
import Observation

@MainActor @Observable
final class DynamicIslandPreferences {
    enum Mode: String, CaseIterable {
        case menuBarCapsule
        case menuBarOnTask
        case systemLiveActivity
        case disabled

        var title: String {
            switch self {
            case .menuBarCapsule: return "菜单栏胶囊（推荐）"
            case .menuBarOnTask: return "仅任务时胶囊"
            case .systemLiveActivity: return "系统实时活动"
            case .disabled: return "关闭"
            }
        }

        var shortTitle: String {
            switch self {
            case .menuBarCapsule: return "常驻胶囊"
            case .menuBarOnTask: return "任务胶囊"
            case .systemLiveActivity: return "系统活动"
            case .disabled: return "停用"
            }
        }

        var detail: String {
            switch self {
            case .menuBarCapsule:
                return "使用原生加宽菜单栏胶囊（NSStatusItem），自动显示在 Bartender 7 的「新项目在此处」（> 右侧常驻可见），点击展开实时进度与额度面板，不会触发 Bartender 隐藏栏。"
            case .menuBarOnTask:
                return "仅在 Antigravity 或 Codex 执行任务及刚完成时显示菜单栏灵动胶囊，空闲后自动收起。"
            case .systemLiveActivity:
                return "调用 macOS 系统原生 ActivityKit 实时活动（未启用 Bartender 时可用）。"
            case .disabled:
                return "关闭顶部灵动胶囊与系统实时活动。"
            }
        }
    }

    private let defaults: UserDefaults
    private let modeKey = "dynamic-island.capsule-mode.v4"

    var mode: Mode {
        didSet {
            defaults.set(mode.rawValue, forKey: modeKey)
            onChange?()
        }
    }

    var isNativeActive = false
    var areSystemActivitiesEnabled = true
    var statusText = "正在初始化菜单栏灵动胶囊…"

    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored var onPreview: (() -> Void)?

    func previewIsland() {
        onPreview?()
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let raw = defaults.string(forKey: modeKey), let saved = Mode(rawValue: raw) {
            self.mode = saved
        } else {
            self.mode = .menuBarCapsule
        }
    }
}
#endif
