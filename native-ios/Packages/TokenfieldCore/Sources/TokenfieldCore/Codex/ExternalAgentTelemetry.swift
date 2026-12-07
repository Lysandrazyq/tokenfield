import Foundation

/// Privacy-safe read-only session snapshot for additional local AI tools (Gemini CLI & Cursor).
/// Never stores chat prompts, file contents, command arguments, or tool outputs.
public struct ExternalAgentSessionSnapshot: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let source: DevTaskSource
    public let title: String
    public let workspaceName: String?
    public let startedAt: Date?
    public let lastActivityAt: Date?
    public let activities: [CodexActivity]
    private let recordedPhase: CodexTaskPhase

    public init(
        id: String,
        source: DevTaskSource,
        title: String,
        workspaceName: String? = nil,
        startedAt: Date? = nil,
        lastActivityAt: Date? = nil,
        activities: [CodexActivity] = [],
        phase: CodexTaskPhase
    ) {
        self.id = id
        self.source = source
        self.title = title
        self.workspaceName = workspaceName
        self.startedAt = startedAt
        self.lastActivityAt = lastActivityAt
        self.activities = activities
        self.recordedPhase = phase
    }

    public func phase(at now: Date) -> CodexTaskPhase {
        guard let lastActivityAt else { return recordedPhase }
        let age = now.timeIntervalSince(lastActivityAt)
        switch recordedPhase {
        case .running:
            return age <= 90 ? .running : .completed
        case .waitingForApproval, .waitingForInput:
            return age <= 300 ? recordedPhase : .quiet
        case .completed, .stopped, .quiet, .unknown:
            return recordedPhase
        }
    }
}

public struct ExternalAgentMonitorSnapshot: Equatable, Sendable {
    public let source: DevTaskSource
    public let sessions: [ExternalAgentSessionSnapshot]
    public let lastUpdatedAt: Date

    public init(source: DevTaskSource, sessions: [ExternalAgentSessionSnapshot], lastUpdatedAt: Date) {
        self.source = source
        self.sessions = sessions
        self.lastUpdatedAt = lastUpdatedAt
    }

    public static func empty(source: DevTaskSource, at now: Date = Date()) -> Self {
        Self(source: source, sessions: [], lastUpdatedAt: now)
    }
}

/// Read-only Gemini CLI local log reader (`~/.gemini/tmp`).
/// Scans recent `chats/session-*.json` or `logs.json` metadata with `(size, mtime)` caching so idle CPU/I/O is zero.
public actor GeminiCLILogReader {
    private struct FileFingerprint: Equatable {
        let size: UInt64
        let modifiedAt: Date
    }

    private let rootURL: URL
    private var cache: [String: (fingerprint: FileFingerprint, session: ExternalAgentSessionSnapshot)] = [:]

    public init(rootURL: URL) {
        self.rootURL = rootURL
    }

    public func watchTargets() -> [URL] {
        var urls: [URL] = [rootURL]
        let fm = FileManager.default
        let tmpDir = rootURL.lastPathComponent == "tmp" ? rootURL : rootURL.appendingPathComponent("tmp", isDirectory: true)
        if fm.fileExists(atPath: tmpDir.path) {
            urls.append(tmpDir)
            if let children = try? fm.contentsOfDirectory(at: tmpDir, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) {
                let recent = children.sorted { lhs, rhs in
                    let ld = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    let rd = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    return ld > rd
                }
                for folder in recent.prefix(4) {
                    let chats = folder.appendingPathComponent("chats", isDirectory: true)
                    if fm.fileExists(atPath: chats.path) { urls.append(chats) }
                    else { urls.append(folder) }
                }
            }
        }
        return urls
    }

    public func refresh(now: Date = Date()) throws -> ExternalAgentMonitorSnapshot {
        let fm = FileManager.default
        let tmpDir = rootURL.lastPathComponent == "tmp" ? rootURL : rootURL.appendingPathComponent("tmp", isDirectory: true)
        guard fm.fileExists(atPath: tmpDir.path) else {
            return .empty(source: .geminiCLI, at: now)
        }

        var candidates: [(url: URL, workspace: String, fp: FileFingerprint)] = []
        let projectDirs = (try? fm.contentsOfDirectory(at: tmpDir, includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey], options: [.skipsHiddenFiles])) ?? []

        for dir in projectDirs {
            let wsName = dir.lastPathComponent
            let chatsDir = dir.appendingPathComponent("chats", isDirectory: true)
            if let chatFiles = try? fm.contentsOfDirectory(at: chatsDir, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey], options: [.skipsHiddenFiles]) {
                for file in chatFiles where file.pathExtension == "json" {
                    guard let vals = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
                          let mtime = vals.contentModificationDate else { continue }
                    candidates.append((file, wsName, FileFingerprint(size: UInt64(vals.fileSize ?? 0), modifiedAt: mtime)))
                }
            }
            let logsFile = dir.appendingPathComponent("logs.json")
            if let vals = try? logsFile.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
               let mtime = vals.contentModificationDate {
                candidates.append((logsFile, wsName, FileFingerprint(size: UInt64(vals.fileSize ?? 0), modifiedAt: mtime)))
            }
        }

        candidates.sort { $0.fp.modifiedAt > $1.fp.modifiedAt }
        let topCandidates = Array(candidates.prefix(12))
        var activeKeys = Set<String>()
        var sessions: [ExternalAgentSessionSnapshot] = []

        for item in topCandidates {
            let key = item.url.path
            activeKeys.insert(key)
            if let cached = cache[key], cached.fingerprint == item.fp {
                sessions.append(cached.session)
                continue
            }
            let parsed = parseGeminiSessionFile(url: item.url, workspace: item.workspace, modifiedAt: item.fp.modifiedAt, now: now)
            cache[key] = (item.fp, parsed)
            sessions.append(parsed)
        }

        cache = cache.filter { activeKeys.contains($0.key) }
        sessions.sort { ($0.lastActivityAt ?? .distantPast) > ($1.lastActivityAt ?? .distantPast) }
        return ExternalAgentMonitorSnapshot(source: .geminiCLI, sessions: sessions, lastUpdatedAt: now)
    }

    private func parseGeminiSessionFile(url: URL, workspace: String, modifiedAt: Date, now: Date) -> ExternalAgentSessionSnapshot {
        let shortWS = workspace.count > 14 ? String(workspace.prefix(14)) : workspace
        let defaultTitle = "Gemini CLI · \(shortWS)"
        var startedAt: Date? = modifiedAt
        var lastKind: CodexActivity.Kind = .message
        var lastModule: String? = "Gemini CLI"
        var lastDetail = "处理终端对话"
        var phase: CodexTaskPhase = now.timeIntervalSince(modifiedAt) <= 45 ? .running : .completed

        if let data = try? Data(contentsOf: url, options: [.mappedIfSafe]),
           data.count <= 2_000_000,
           let raw = try? JSONSerialization.jsonObject(with: data) {
            if let dict = raw as? [String: Any] {
                if let s = dict["startTime"] as? String, let d = DateCodec.date(s) { startedAt = d }
                if let messages = dict["messages"] as? [[String: Any]], let last = messages.last {
                    let typeStr = (last["type"] as? String ?? last["role"] as? String ?? "").lowercased()
                    if let toolCalls = last["toolCalls"] as? [[String: Any]], let lastTool = toolCalls.last {
                        let name = (lastTool["name"] as? String ?? "工具").trimmingCharacters(in: .whitespacesAndNewlines)
                        lastKind = name.localizedCaseInsensitiveContains("shell") || name.localizedCaseInsensitiveContains("command") ? .command : .tool
                        lastModule = "Gemini · \(name)"
                        lastDetail = lastKind == .command ? "执行终端命令" : "调用 \(name)"
                    } else if typeStr == "user" {
                        lastKind = .thinking
                        lastDetail = "正在分析用户指令"
                        if let ts = last["timestamp"] as? String, let d = DateCodec.date(ts) { startedAt = d }
                    } else if typeStr == "gemini" || typeStr == "model" {
                        lastKind = .message
                        lastDetail = "生成回复"
                        if now.timeIntervalSince(modifiedAt) > 25 { phase = .completed }
                    }
                }
            }
        }

        let activity = CodexActivity(
            timestamp: modifiedAt,
            kind: lastKind,
            module: lastModule,
            detail: lastDetail
        )
        return ExternalAgentSessionSnapshot(
            id: url.path,
            source: .geminiCLI,
            title: defaultTitle,
            workspaceName: shortWS,
            startedAt: startedAt,
            lastActivityAt: modifiedAt,
            activities: [activity],
            phase: phase
        )
    }
}

/// Read-only Cursor workspace activity reader (`~/Library/Application Support/Cursor/User/workspaceStorage`).
/// Inspects only `workspace.json` folder basename and `state.vscdb` mtime — zero DB copy, zero source/chat inspection.
public actor CursorWorkspaceLogReader {
    private struct FolderFingerprint: Equatable {
        let modifiedAt: Date
        let size: UInt64
    }

    private let rootURL: URL
    private var nameCache: [String: String] = [:]
    private var sessionCache: [String: (fp: FolderFingerprint, session: ExternalAgentSessionSnapshot)] = [:]

    public init(rootURL: URL) {
        self.rootURL = rootURL
    }

    public func watchTargets() -> [URL] {
        let storageDir = resolveStorageDirectory()
        var urls: [URL] = [storageDir]
        let fm = FileManager.default
        if let dirs = try? fm.contentsOfDirectory(at: storageDir, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) {
            let recent = dirs.sorted { lhs, rhs in
                let ld = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let rd = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return ld > rd
            }
            urls.append(contentsOf: recent.prefix(4))
        }
        return urls
    }

    public func refresh(now: Date = Date()) throws -> ExternalAgentMonitorSnapshot {
        let fm = FileManager.default
        let storageDir = resolveStorageDirectory()
        guard fm.fileExists(atPath: storageDir.path) else {
            return .empty(source: .cursor, at: now)
        }

        let folders = (try? fm.contentsOfDirectory(at: storageDir, includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey], options: [.skipsHiddenFiles])) ?? []
        var candidates: [(folder: URL, fp: FolderFingerprint)] = []

        for folder in folders {
            let dbFile = folder.appendingPathComponent("state.vscdb")
            let walFile = folder.appendingPathComponent("state.vscdb-wal")
            let target = fm.fileExists(atPath: walFile.path) ? walFile : dbFile
            guard let vals = try? target.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
                  let mtime = vals.contentModificationDate else { continue }
            candidates.append((folder, FolderFingerprint(modifiedAt: mtime, size: UInt64(vals.fileSize ?? 0))))
        }

        candidates.sort { $0.fp.modifiedAt > $1.fp.modifiedAt }
        let top = Array(candidates.prefix(10))
        var activeKeys = Set<String>()
        var sessions: [ExternalAgentSessionSnapshot] = []

        for item in top {
            let key = item.folder.lastPathComponent
            activeKeys.insert(key)
            if let cached = sessionCache[key], cached.fp == item.fp {
                sessions.append(cached.session)
                continue
            }

            let wsName = workspaceName(for: item.folder, key: key)
            let isLive = now.timeIntervalSince(item.fp.modifiedAt) <= 45
            let activity = CodexActivity(
                timestamp: item.fp.modifiedAt,
                kind: isLive ? .fileChange : .completed,
                module: "Cursor 工作区",
                detail: isLive ? "正在编辑 / Agent 协作" : "工作区已静默"
            )
            let snap = ExternalAgentSessionSnapshot(
                id: "cursor-\(key)",
                source: .cursor,
                title: wsName,
                workspaceName: wsName,
                startedAt: item.fp.modifiedAt,
                lastActivityAt: item.fp.modifiedAt,
                activities: [activity],
                phase: isLive ? .running : .completed
            )
            sessionCache[key] = (item.fp, snap)
            sessions.append(snap)
        }

        sessionCache = sessionCache.filter { activeKeys.contains($0.key) }
        return ExternalAgentMonitorSnapshot(source: .cursor, sessions: sessions, lastUpdatedAt: now)
    }

    private func resolveStorageDirectory() -> URL {
        let fm = FileManager.default
        if rootURL.lastPathComponent == "workspaceStorage" { return rootURL }
        let direct = rootURL.appendingPathComponent("workspaceStorage", isDirectory: true)
        if fm.fileExists(atPath: direct.path) { return direct }
        let nested = rootURL.appendingPathComponent("User/workspaceStorage", isDirectory: true)
        if fm.fileExists(atPath: nested.path) { return nested }
        return rootURL
    }

    private func workspaceName(for folder: URL, key: String) -> String {
        if let cached = nameCache[key] { return cached }
        let wsFile = folder.appendingPathComponent("workspace.json")
        if let data = try? Data(contentsOf: wsFile),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let folderURI = obj["folder"] as? String {
            let decoded = URL(string: folderURI)?.lastPathComponent ?? URL(fileURLWithPath: folderURI).lastPathComponent
            let cleaned = decoded.removingPercentEncoding ?? decoded
            if !cleaned.isEmpty {
                nameCache[key] = cleaned
                return cleaned
            }
        }
        let fallback = "Cursor · \(key.prefix(8))"
        nameCache[key] = fallback
        return fallback
    }
}
