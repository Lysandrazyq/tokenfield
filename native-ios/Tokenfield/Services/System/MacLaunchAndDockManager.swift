#if os(macOS)
import AppKit
import Foundation
import Observation
import ServiceManagement

/// Manages macOS Dock visibility (LSUIElement / accessory mode) and reliable silent Launch-at-Login
/// without ever registering `/usr/bin/open` as a LaunchAgent.
@MainActor @Observable
final class MacLaunchAndDockManager {
    static let shared = MacLaunchAndDockManager()

    enum LaunchBackend: Equatable {
        case disabled
        case launchAgent
        case smAppServiceEnabled
        case smAppServiceRequiresApproval
    }

    private let defaults: UserDefaults
    private let hideDockKey = "app.hide-dock-icon.v1"
    private let launchAgentLabel = "space.lysandra.quotakeeper.capsule"

    var hideDockIcon: Bool {
        didSet {
            defaults.set(hideDockIcon, forKey: hideDockKey)
            applyDockPolicy()
        }
    }

    private(set) var launchBackend: LaunchBackend = .disabled
    private(set) var isUpdatingLaunch = false
    var launchIssue: String?

    var isLaunchAtLoginEnabled: Bool {
        launchBackend != .disabled
    }

    var requiresSystemApproval: Bool {
        launchBackend == .smAppServiceRequiresApproval
    }

    var launchStatusSummary: String {
        switch launchBackend {
        case .launchAgent:
            return "已启用 · 登录后静默拉起菜单栏灵动胶囊（不弹出主窗口）"
        case .smAppServiceEnabled:
            return "已启用 · 登录 macOS 后自动在后台启动菜单栏胶囊"
        case .smAppServiceRequiresApproval:
            return "需要在系统「登录项与扩展」中允许开启"
        case .disabled:
            return "登录 macOS 后自动在后台启动菜单栏灵动胶囊，不打扰桌面"
        }
    }

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if defaults.object(forKey: hideDockKey) == nil {
            self.hideDockIcon = true
            defaults.set(true, forKey: hideDockKey)
        } else {
            self.hideDockIcon = defaults.bool(forKey: hideDockKey)
        }
        cleanupLegacyOpenLaunchAgentIfPresent()
        refreshLaunchStatus()
    }

    func applyDockPolicy() {
        guard let app = NSApp else { return }
        let target: NSApplication.ActivationPolicy = hideDockIcon ? .accessory : .regular
        if app.activationPolicy() != target {
            app.setActivationPolicy(target)
        }
        if target == .regular {
            app.activate(ignoringOtherApps: true)
        }
    }

    static func isSilentBackgroundLaunch() -> Bool {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--background") { return true }
        // Never suppress the window for interactive local preview runs unless --background was explicitly requested.
        if Bundle.main.bundleIdentifier == "space.lysandra.quotakeeper.localrun" {
            return false
        }
        if let event = NSAppleEventManager.shared().currentAppleEvent,
           event.eventID == kAEOpenApplication,
           event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem {
            return true
        }
        return false
    }

    func refreshLaunchStatus() {
        if let plistURL = launchAgentURL(), FileManager.default.fileExists(atPath: plistURL.path) {
            launchBackend = .launchAgent
            return
        }
        switch SMAppService.mainApp.status {
        case .enabled:
            launchBackend = .smAppServiceEnabled
        case .requiresApproval:
            launchBackend = .smAppServiceRequiresApproval
        default:
            launchBackend = .disabled
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) async {
        guard !isUpdatingLaunch else { return }
        isUpdatingLaunch = true
        launchIssue = nil
        defer {
            refreshLaunchStatus()
            isUpdatingLaunch = false
        }

        if enabled {
            // 1. Prefer native SMAppService login item first so macOS attributes it directly to 「额度终端」
            //    without creating a separate LaunchAgent or popping a background-item notification for `open`.
            do {
                try SMAppService.mainApp.register()
                removeLaunchAgentPlist()
                return
            } catch {
                let current = SMAppService.mainApp.status
                if current == .enabled || current == .requiresApproval {
                    removeLaunchAgentPlist()
                    return
                }
            }
            // 2. Fallback only when SMAppService rejects an ad-hoc build: invoke the app executable directly
            //    with AssociatedBundleIdentifiers (never `/usr/bin/open`).
            if !writeLaunchAgentPlist() {
                launchIssue = "未能启用开机自启，请确认「额度终端.app」位于「应用程序」目录或在系统设置 → 登录项中添加。"
            }
        } else {
            removeLaunchAgentPlist()
            if SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval {
                do {
                    try await SMAppService.mainApp.unregister()
                } catch {
                    if SMAppService.mainApp.status != .notRegistered {
                        launchIssue = "未能关闭系统登录项，请在系统设置中关闭。"
                    }
                }
            }
        }
    }

    func openSystemLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    private func launchAgentURL() -> URL? {
        guard let home = CodexMonitorStore.userHomeDirectory() else { return nil }
        return home
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("LaunchAgents", isDirectory: true)
            .appendingPathComponent("\(launchAgentLabel).plist")
    }

    private func targetAppPath() -> String {
        let formal = "/Applications/额度终端.app"
        if FileManager.default.fileExists(atPath: formal) {
            return formal
        }
        if Bundle.main.bundleIdentifier != "space.lysandra.quotakeeper.localrun" {
            return Bundle.main.bundleURL.path
        }
        return formal
    }

    private func writeLaunchAgentPlist() -> Bool {
        guard let url = launchAgentURL() else { return false }
        let executablePath = URL(fileURLWithPath: targetAppPath())
            .appendingPathComponent("Contents/MacOS/TokenfieldMac")
            .path
        let plist: [String: Any] = [
            "Label": launchAgentLabel,
            "AssociatedBundleIdentifiers": ["space.lysandra.quotakeeper"],
            "ProgramArguments": [
                executablePath,
                "--background"
            ],
            "RunAtLoad": true,
            "LimitLoadToSessionType": "Aqua"
        ]
        do {
            let dir = url.deletingLastPathComponent()
            if !FileManager.default.fileExists(atPath: dir.path) {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            }
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    private func cleanupLegacyOpenLaunchAgentIfPresent() {
        guard let url = launchAgentURL(),
              let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8),
              text.contains("/usr/bin/open") else { return }
        try? FileManager.default.removeItem(at: url)
    }

    private func removeLaunchAgentPlist() {
        guard let url = launchAgentURL() else { return }
        try? FileManager.default.removeItem(at: url)
    }
}
#endif
