import XCTest
@testable import MacQuotaAlertsHarness
@testable import TokenfieldCore

@MainActor
final class QuotaResetReminderStoreTests: XCTestCase {
    func testOffDoesNotRequestPermissionAndConfirmationSchedulesOneAbsoluteDate() async {
        let f = Fixture()
        f.transport.permission = .notDetermined
        f.observe(primary: 3_600, secondary: 3_600)
        await f.store.refresh()
        XCTAssertEqual(f.transport.permissionRequests, 0)
        XCTAssertTrue(f.transport.pending.isEmpty)

        await f.store.setEnabled(true)
        XCTAssertEqual(f.transport.permissionRequests, 1)
        XCTAssertEqual(f.transport.pending.values.map(\.deliveryDate), [f.base.addingTimeInterval(3_600)])
        let request = f.transport.pending.values.first
        XCTAssertEqual(request?.destination, "codex-quota")
        XCTAssertEqual(request.flatMap { CodexQuotaNotificationRequest.route(for: $0.identifier) }, "codex-quota")
        XCTAssertEqual(request?.title, "Codex 两个额度窗口预计重置")
    }

    func testChangedResetReplacesOnlyObsoleteRequests() async {
        let f = Fixture()
        f.observe(primary: 3_600, secondary: 7_200)
        await f.store.setEnabled(true)
        XCTAssertEqual(f.transport.enqueued.count, 2)

        f.now = f.base.addingTimeInterval(20)
        f.observe(primary: 5_400, secondary: 7_200)
        await f.store.refresh()
        XCTAssertEqual(f.transport.enqueued.count, 3)
        XCTAssertEqual(Set(f.transport.pending.values.compactMap(\.deliveryDate)),
                       Set([5_400.0, 7_200.0].map(f.base.addingTimeInterval)))
    }

    func testStaleAndUnavailableReportsPreserveAlreadyQueuedRemindersAcrossLaunch() async {
        let f = Fixture()
        f.observe(primary: 3_600, secondary: nil)
        await f.store.setEnabled(true)
        let pending = f.transport.pending
        f.now = f.base.addingTimeInterval(450)
        f.store = f.makeStore()
        await f.store.refresh()
        f.observe(primary: 5_400, secondary: nil, reportAt: f.base)
        await f.store.refresh()
        f.observe(primary: nil, secondary: nil, healthy: false)
        await f.store.refresh()
        XCTAssertEqual(f.transport.pending, pending)
        XCTAssertEqual(f.transport.enqueued.count, 1)
    }

    func testRelaunchRestoresKnownFutureReminderWhenSystemQueueWasCleared() async {
        let f = Fixture()
        f.observe(primary: 3_600, secondary: nil)
        await f.store.setEnabled(true)
        let request = f.transport.pending.values.first
        XCTAssertNotNil(request)
        f.transport.pending.removeAll()

        f.now = f.base.addingTimeInterval(450)
        f.store = f.makeStore()
        f.observe(primary: 3_600, secondary: nil, reportAt: f.base)
        await f.store.refresh()

        XCTAssertEqual(f.transport.pending.values.first, request)
    }

    func testPastAndFutureReportsDoNotEnqueueAndNoCycleIsInferred() async {
        let f = Fixture()
        f.observe(primary: -20, secondary: nil)
        await f.store.setEnabled(true)
        f.observe(primary: 60, secondary: nil, reportAt: f.now.addingTimeInterval(10))
        await f.store.refresh()
        XCTAssertTrue(f.transport.pending.isEmpty)

        f.observe(primary: 60, secondary: nil)
        await f.store.refresh()
        XCTAssertEqual(f.transport.enqueued.count, 1)
        f.now = f.base.addingTimeInterval(61)
        f.transport.pending.removeAll()
        await f.store.refresh()
        XCTAssertTrue(f.transport.pending.isEmpty)
        XCTAssertEqual(f.transport.enqueued.count, 1)
    }

    func testDisconnectAndSourceReconfirmationCancelAndWaitForNewReport() async {
        let f = Fixture()
        f.observe(primary: 3_600, secondary: nil)
        await f.store.setEnabled(true)
        f.store.updateContext(quota: nil, directory: nil, healthy: false, disconnected: true)
        await f.store.refresh()
        XCTAssertTrue(f.transport.pending.isEmpty)
        f.observe(primary: 3_600, secondary: nil)
        await f.store.refresh()
        XCTAssertTrue(f.transport.pending.isEmpty)

        f.now = f.base.addingTimeInterval(1)
        f.observe(primary: 3_600, secondary: nil)
        await f.store.refresh()
        XCTAssertEqual(f.transport.pending.count, 1)
        f.directory = URL(fileURLWithPath: "/tmp/quota-reset-test-other")
        f.observe(primary: 5_400, secondary: nil)
        await f.store.refresh()
        XCTAssertTrue(f.store.needsSourceConfirmation)
        XCTAssertTrue(f.transport.pending.isEmpty)
        await f.store.reconfirmSource()
        XCTAssertFalse(f.store.needsSourceConfirmation)
        XCTAssertTrue(f.transport.pending.isEmpty)
        f.now = f.base.addingTimeInterval(2)
        f.observe(primary: 5_400, secondary: nil)
        await f.store.refresh()
        XCTAssertEqual(f.transport.pending.values.first?.deliveryDate, f.base.addingTimeInterval(5_400))
        await f.store.reconfirmSource()
        XCTAssertTrue(f.transport.pending.isEmpty)
    }

    func testDeniedPermissionRemovesOnlyResetRequestsAndRefreshDoesNotAsk() async {
        let f = Fixture()
        f.observe(primary: 3_600, secondary: nil)
        await f.store.setEnabled(true)
        let low = CodexQuotaNotificationRequest(identifier: CodexQuotaNotificationRequest.prefix + "fixture",
                                                 title: "Low", body: "Fixture")
        f.transport.pending[low.identifier] = low
        f.transport.permission = .denied
        await f.store.refresh()
        XCTAssertEqual(f.store.permission, .denied)
        XCTAssertEqual(f.transport.pending, [low.identifier: low])
        XCTAssertEqual(f.transport.permissionRequests, 0)
        f.transport.permission = .allowed
        await f.store.refresh()
        XCTAssertEqual(f.transport.pending.count, 2)
    }

    func testLateEnqueueAfterDisableIsRemovedWithoutReenabling() async {
        let f = Fixture()
        f.observe(primary: 3_600, secondary: nil)
        f.transport.pauseEnqueue = true
        let enabling = Task { await f.store.setEnabled(true) }
        await f.transport.waitForEnqueue()
        let disabling = Task { await f.store.setEnabled(false) }
        while f.store.isEnabled { await Task.yield() }
        f.transport.resumeEnqueue()
        await enabling.value
        await disabling.value
        XCTAssertFalse(f.store.isEnabled)
        XCTAssertTrue(f.transport.pending.isEmpty)
    }

    func testTemporaryReadFailureKeepsAnInFlightValidReminder() async {
        let f = Fixture()
        f.observe(primary: 3_600, secondary: nil)
        f.transport.pauseEnqueue = true
        let enabling = Task { await f.store.setEnabled(true) }
        await f.transport.waitForEnqueue()
        f.observe(primary: nil, secondary: nil, healthy: false)
        f.transport.resumeEnqueue()
        await enabling.value
        await f.store.refresh()
        XCTAssertEqual(f.transport.pending.values.first?.deliveryDate, f.base.addingTimeInterval(3_600))
    }

    func testReconfirmWhileDisabledPreventsUsingPreviousAccountReport() async {
        let f = Fixture()
        f.observe(primary: 3_600, secondary: nil)
        await f.store.setEnabled(true)
        await f.store.setEnabled(false)
        f.now = f.base.addingTimeInterval(15)
        await f.store.reconfirmSource()
        await f.store.setEnabled(true)
        XCTAssertTrue(f.transport.pending.isEmpty)
        f.now = f.base.addingTimeInterval(16)
        f.observe(primary: 7_200, secondary: nil)
        await f.store.refresh()
        XCTAssertEqual(f.transport.pending.values.first?.deliveryDate, f.base.addingTimeInterval(7_200))
    }

    func testAnOlderReportCannotReplaceTheLatestScheduleAfterRelaunch() async {
        let f = Fixture()
        f.now = f.base.addingTimeInterval(20)
        f.observe(primary: 5_400, secondary: nil)
        await f.store.setEnabled(true)
        let pending = f.transport.pending
        f.store = f.makeStore()
        f.observe(primary: 3_600, secondary: nil, reportAt: f.base)
        await f.store.refresh()
        XCTAssertEqual(f.transport.pending, pending)
        XCTAssertEqual(f.transport.enqueued.count, 1)
    }
    func testWeeklyExhaustedSuppressesEarlierFiveHourResetNotification() async {
        let f = Fixture()
        f.observe(primary: 7_200, secondary: 172_800, primaryUsed: 0, secondaryUsed: 100)
        await f.store.setEnabled(true)
        XCTAssertEqual(f.transport.pending.count, 1)
        XCTAssertEqual(f.transport.pending.values.first?.deliveryDate, f.base.addingTimeInterval(172_800))
        XCTAssertEqual(f.transport.pending.values.first?.title, "Codex 额度预计恢复可用")
    }

    func testFiveHourExhaustedSuppressesEarlierWeeklyResetNotification() async {
        let f = Fixture()
        f.observe(primary: 14_400, secondary: 3_600, primaryUsed: 100, secondaryUsed: 40)
        await f.store.setEnabled(true)
        XCTAssertEqual(f.transport.pending.count, 1)
        XCTAssertEqual(f.transport.pending.values.first?.deliveryDate, f.base.addingTimeInterval(14_400))
        XCTAssertEqual(f.transport.pending.values.first?.title, "Codex 额度预计恢复可用")
    }

    func testBothExhaustedSchedulesOnlyTheLatestResetDate() async {
        let f = Fixture()
        f.observe(primary: 7_200, secondary: 172_800, primaryUsed: 100, secondaryUsed: 100)
        await f.store.setEnabled(true)
        XCTAssertEqual(f.transport.pending.count, 1)
        XCTAssertEqual(f.transport.pending.values.first?.deliveryDate, f.base.addingTimeInterval(172_800))

        f.now = f.base.addingTimeInterval(30)
        f.observe(primary: 14_400, secondary: 3_600, primaryUsed: 100, secondaryUsed: 100)
        await f.store.refresh()
        XCTAssertEqual(f.transport.pending.count, 1)
        XCTAssertEqual(f.transport.pending.values.first?.deliveryDate, f.base.addingTimeInterval(14_400))
    }
}

@MainActor
private final class Fixture {
    let base = Date(timeIntervalSince1970: 1_800_000_000)
    let defaults = UserDefaults(suiteName: "quota-reset-test-" + UUID().uuidString)!
    let transport = ResetTransport()
    var now = Date(timeIntervalSince1970: 1_800_000_000)
    var directory = URL(fileURLWithPath: "/tmp/quota-reset-test")
    lazy var store = makeStore()

    func makeStore() -> CodexQuotaResetReminderStore {
        CodexQuotaResetReminderStore(defaults: defaults, transport: transport, now: { [unowned self] in now })
    }

    func observe(primary: TimeInterval?, secondary: TimeInterval?, primaryUsed: Double = 21, secondaryUsed: Double = 32, reportAt: Date? = nil, healthy: Bool = true) {
        let quota = CodexQuotaSnapshot(reportedAt: reportAt ?? now, limitID: nil, plan: nil,
            primary: primary.map { .init(usedPercent: primaryUsed, durationMinutes: 300, resetsAt: base.addingTimeInterval($0)) },
            secondary: secondary.map { .init(usedPercent: secondaryUsed, durationMinutes: 10_080, resetsAt: base.addingTimeInterval($0)) })
        store.updateContext(quota: quota, directory: directory, healthy: healthy, disconnected: false)
    }
}

@MainActor
private final class ResetTransport: CodexQuotaResetNotificationTransport {
    var permission: CodexQuotaNotificationPermission = .allowed
    var permissionRequests = 0
    var enqueued: [CodexQuotaNotificationRequest] = []
    var pending: [String: CodexQuotaNotificationRequest] = [:]
    var pauseEnqueue = false
    private var inFlight: CheckedContinuation<Void, Never>?
    private var enqueueWaiter: CheckedContinuation<Void, Never>?

    func authorization() async -> CodexQuotaNotificationPermission { permission }
    func requestAuthorization() async throws -> CodexQuotaNotificationPermission {
        permissionRequests += 1
        permission = .allowed
        return permission
    }
    func enqueue(_ request: CodexQuotaNotificationRequest) async throws {
        enqueued.append(request)
        if pauseEnqueue {
            await withCheckedContinuation {
                inFlight = $0
                enqueueWaiter?.resume()
                enqueueWaiter = nil
            }
        }
        pending[request.identifier] = request
    }
    func cancelPending(prefix: String) async {
        pending = pending.filter { !$0.key.hasPrefix(prefix) }
    }
    func cancelPending(identifier: String) async { pending.removeValue(forKey: identifier) }
    func pendingResetReminders() async -> [String: Date] {
        pending.filter { $0.key.hasPrefix(CodexQuotaNotificationRequest.resetPrefix) }.compactMapValues(\.deliveryDate)
    }
    func waitForEnqueue() async {
        if inFlight == nil { await withCheckedContinuation { enqueueWaiter = $0 } }
    }
    func resumeEnqueue() {
        pauseEnqueue = false
        inFlight?.resume()
        inFlight = nil
    }
}
