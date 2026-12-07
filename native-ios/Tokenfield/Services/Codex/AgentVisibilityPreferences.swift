import Foundation
import Observation
import SwiftUI
import TokenfieldCore

/// Controls which AI Agent sources are shown & monitored across Tokenfield
/// (Dashboard, Menu Bar capsule, Quick Dispatch, Availability Calendar, Quick Switcher, Sentinel & Digest).
@MainActor
@Observable
final class AgentVisibilityPreferences {
    private static let storageKey = "agent.visibility.enabled.v1"

    private let defaults: UserDefaults
    private var enabledMap: [String: Bool]
    var onChange: (() -> Void)?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let saved = defaults.dictionary(forKey: Self.storageKey) as? [String: Bool] {
            self.enabledMap = saved
        } else {
            self.enabledMap = [:]
        }
    }

    func isEnabled(_ source: DevTaskSource) -> Bool {
        enabledMap[source.rawValue] ?? true
    }

    func setEnabled(_ source: DevTaskSource, _ enabled: Bool) {
        guard isEnabled(source) != enabled else { return }
        enabledMap[source.rawValue] = enabled
        defaults.set(enabledMap, forKey: Self.storageKey)
        onChange?()
    }

    var enabledSources: [DevTaskSource] {
        DevTaskSource.allCases.filter { isEnabled($0) }
    }

    func binding(for source: DevTaskSource) -> Binding<Bool> {
        Binding(
            get: { self.isEnabled(source) },
            set: { self.setEnabled(source, $0) }
        )
    }

    static func subtitle(for source: DevTaskSource) -> String {
        switch source {
        case .antigravity: return "Antigravity 本地实时进度与 5h / 7d 周期"
        case .codex: return "Codex 本地会话、5h / 7d 额度与防浪费提醒"
        case .claudeCode: return "Claude Code（~/.claude）只读进度监测"
        case .geminiCLI: return "Gemini CLI（~/.gemini/tmp）只读进度监测"
        case .cursor: return "Cursor 工作区活跃状态只读监测"
        }
    }
}
