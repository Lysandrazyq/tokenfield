#if os(macOS)
import Foundation
import Observation
import TokenfieldCore

@MainActor @Observable
final class AntigravityMonitorStore {
    private let engine: LocalDirectoryMonitorEngine<AntigravityMonitorSnapshot, AntigravityLogReader>

    var snapshot: AntigravityMonitorSnapshot? { engine.snapshot }
    var directory: URL? { engine.directory }
    var issue: String? { engine.issue }
    var isExplicitlyDisconnected: Bool { engine.isExplicitlyDisconnected }
    var hasHealthyLog: Bool { engine.hasHealthyLog }
    var isRefreshing: Bool { engine.isRefreshing }
    var isConnecting: Bool { engine.isConnecting }
    var automaticallyConnected: Bool { engine.automaticallyConnected }

    var onStatusChange: (() -> Void)? {
        get { engine.onStatusChange }
        set { engine.onStatusChange = newValue }
    }

    init(
        defaults: UserDefaults = .standard,
        resolver: (@Sendable (Data) async throws -> URL)? = nil,
        discovery: (@Sendable () async throws -> URL?)? = nil,
        bookmarkCreator: (@Sendable (URL) throws -> Data)? = nil
    ) {
        let config = LocalDirectoryMonitorEngine<AntigravityMonitorSnapshot, AntigravityLogReader>.Configuration(
            bookmarkKey: "antigravity.monitor.readonly-folder.v1",
            automaticDisabledKey: "antigravity.monitor.automatic-disabled.v1",
            panelTitle: "连接本机 Antigravity",
            panelMessage: "选择 Antigravity 数据目录（通常为 ~/.gemini/antigravity）。仅提取任务阶段和活动类型，不读取对话正文。可按 ⌘⇧G 输入路径。",
            defaultRelativePath: ".gemini/antigravity",
            staleBookmarkMessage: "Antigravity 目录授权已失效，请重新选择 ~/.gemini/antigravity。",
            automaticFailureMessage: "暂时读不到 Antigravity 任务状态，可点「选择目录」授权。",
            manualFailurePrefix: "无法连接 Antigravity 目录：",
            replacementFailurePrefix: "新目录连接失败，仍使用原来的 Antigravity 目录。",
            refreshIssuePrefix: "Antigravity 读取暂停，请检查目录授权或重新连接。",
            idleHeartbeatSeconds: 15.0,
            makeReader: { AntigravityLogReader(rootURL: $0) },
            refreshReader: { try await $0.refresh() },
            watchTargets: { await $0.watchTargets() },
            hasActiveSession: { snapshot, now in
                snapshot.sessions.contains { [.running, .waitingForApproval, .waitingForInput].contains($0.phase(at: now)) }
            }
        )
        let discover = discovery ?? {
            await Task.detached(priority: .utility) {
                if let custom = ProcessInfo.processInfo.environment["TOKENFIELD_ANTIGRAVITY_DIR"], !custom.isEmpty {
                    let url = URL(fileURLWithPath: custom, isDirectory: true)
                    return FileManager.default.fileExists(atPath: url.path) ? url : nil
                }
                guard let home = CodexMonitorStore.userHomeDirectory() else { return nil }
                let root = home
                    .appendingPathComponent(".gemini", isDirectory: true)
                    .appendingPathComponent("antigravity", isDirectory: true)
                let db = root.appendingPathComponent("conversation_summaries.db")
                let brain = root.appendingPathComponent("brain", isDirectory: true)
                let fm = FileManager.default
                return (fm.fileExists(atPath: db.path) || fm.fileExists(atPath: brain.path)) ? root : nil
            }.value
        }
        engine = LocalDirectoryMonitorEngine(
            config: config,
            defaults: defaults,
            resolver: resolver,
            discovery: discover,
            bookmarkCreator: bookmarkCreator
        )
    }

    func connectAutomatically() async { await engine.connectAutomatically() }
    func restore() async { await engine.restore() }
    func chooseDirectory() { engine.chooseDirectory() }
    func connectSelectedDirectory(_ url: URL) async { await engine.connectSelectedDirectory(url) }
    func refresh() async { await engine.refresh() }
    func setForeground(_ value: Bool) { engine.setForeground(value) }
    func disconnect() { engine.disconnect() }
}
#endif
