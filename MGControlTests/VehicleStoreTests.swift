import Foundation
import XCTest
@testable import MGControl

@MainActor
final class VehicleStoreTests: XCTestCase {
    func testOnlineCommandDoesNotOptimisticallyMutateStatus() async {
        let initialStatus = VehicleStatus(isLocked: false, isOnline: true)
        let synchronizedStatus = VehicleStatus(isLocked: true, isOnline: true)
        let service = VehicleServiceStub(
            initialStatus: initialStatus,
            synchronizedStatus: synchronizedStatus,
            shouldSuspendSend: true
        )
        let store = makeStore(service: service, status: initialStatus)

        let command = Task { await store.toggleLock() }
        await service.waitForSendToStart()

        XCTAssertEqual(store.status, initialStatus)
        XCTAssertEqual(store.commandPhase, .submitting)
        XCTAssertTrue(store.isSending)

        await service.resumeSend()
        await command.value

        XCTAssertEqual(store.status, synchronizedStatus)
        XCTAssertEqual(store.commandPhase, .idle)
        XCTAssertFalse(store.isSending)
        let sendCount = await service.sendCallCount
        let statusFetchCount = await service.statusFetchCallCount
        XCTAssertEqual(sendCount, 1)
        XCTAssertEqual(statusFetchCount, 1)
    }

    func testRepeatedOnlineCommandWhileBusySubmitsOnlyOnce() async {
        let initialStatus = VehicleStatus(isLocked: false, isOnline: true)
        let service = VehicleServiceStub(
            initialStatus: initialStatus,
            synchronizedStatus: VehicleStatus(isLocked: true, isOnline: true),
            shouldSuspendSend: true
        )
        let store = makeStore(service: service, status: initialStatus)

        let firstCommand = Task { await store.toggleLock() }
        await service.waitForSendToStart()
        await store.toggleLock()

        let countAfterRepeatedTap = await service.sendCallCount
        XCTAssertEqual(countAfterRepeatedTap, 1)
        XCTAssertEqual(store.status, initialStatus)

        await service.resumeSend()
        await firstCommand.value

        let finalSendCount = await service.sendCallCount
        XCTAssertEqual(finalSendCount, 1)
        XCTAssertEqual(store.commandPhase, .idle)
    }

    func testPendingCommandThenSuccessUsesPollResultAndSynchronizesStatus() async {
        let initialStatus = VehicleStatus(isLocked: false, isOnline: true)
        let synchronizedStatus = VehicleStatus(isLocked: true, isOnline: true)
        let service = VehicleServiceStub(
            initialStatus: initialStatus,
            synchronizedStatus: synchronizedStatus,
            receipt: VehicleCommandReceipt(eventID: "fictional-event-1"),
            commandResults: [.pending, .succeeded]
        )
        let store = makeStore(service: service, status: initialStatus)

        await store.toggleLock()

        let sendCount = await service.sendCallCount
        let resultFetchCount = await service.resultFetchCallCount
        let statusFetchCount = await service.statusFetchCallCount
        XCTAssertEqual(sendCount, 1)
        XCTAssertEqual(resultFetchCount, 2)
        XCTAssertEqual(statusFetchCount, 1)
        XCTAssertEqual(store.status, synchronizedStatus)
        XCTAssertEqual(store.commandPhase, .idle)
        XCTAssertEqual(store.toast?.style, .success)
        XCTAssertEqual(store.toast?.text, "车门已上锁")
    }

    func testSubmissionFailureIsNotReplayedAndBecomesResultUnknown() async {
        let initialStatus = VehicleStatus(isLocked: false, isOnline: true)
        let service = VehicleServiceStub(
            initialStatus: initialStatus,
            synchronizedStatus: initialStatus,
            submissionError: APIClientError.httpStatus(503)
        )
        let store = makeStore(service: service, status: initialStatus)

        await store.toggleLock()

        let sendCount = await service.sendCallCount
        let resultFetchCount = await service.resultFetchCallCount
        let statusFetchCount = await service.statusFetchCallCount
        XCTAssertEqual(sendCount, 1)
        XCTAssertEqual(resultFetchCount, 0)
        XCTAssertEqual(statusFetchCount, 1)
        XCTAssertEqual(store.status, initialStatus)
        XCTAssertEqual(store.commandPhase, .resultUnknown)
        XCTAssertEqual(store.toast?.style, .error)
        XCTAssertEqual(
            store.toast?.text,
            VehicleServiceError.resultUnknown.localizedDescription
        )
    }

    private func makeStore(service: VehicleServiceStub, status: VehicleStatus) -> VehicleStore {
        let store = VehicleStore(
            service: service,
            mode: .online,
            capabilities: VehicleCapabilities(),
            clock: ImmediateTestClock(),
            commandPollInterval: .seconds(30),
            maximumCommandPolls: 3
        )
        store.status = status
        return store
    }
}

private actor VehicleServiceStub: VehicleServiceProtocol {
    private var status: VehicleStatus
    private let synchronizedStatus: VehicleStatus
    private let receipt: VehicleCommandReceipt
    private var commandResults: [VehicleCommandExecution]
    private let submissionError: Error?
    private let shouldSuspendSend: Bool

    private var sendContinuation: CheckedContinuation<Void, Never>?
    private var sendWaiters: [CheckedContinuation<Void, Never>] = []

    private(set) var sendCallCount = 0
    private(set) var resultFetchCallCount = 0
    private(set) var statusFetchCallCount = 0

    init(
        initialStatus: VehicleStatus,
        synchronizedStatus: VehicleStatus,
        receipt: VehicleCommandReceipt = .completed,
        commandResults: [VehicleCommandExecution] = [],
        submissionError: Error? = nil,
        shouldSuspendSend: Bool = false
    ) {
        self.status = initialStatus
        self.synchronizedStatus = synchronizedStatus
        self.receipt = receipt
        self.commandResults = commandResults
        self.submissionError = submissionError
        self.shouldSuspendSend = shouldSuspendSend
    }

    func fetchVehicle() async throws -> Vehicle {
        Vehicle(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            brand: "Test",
            name: "虚构车辆",
            model: "虚构型号",
            plateNumber: "TEST-ONLY",
            isOnline: true,
            imageURL: nil
        )
    }

    func fetchStatus() async throws -> VehicleStatus {
        statusFetchCallCount += 1
        return status
    }

    func fetchAlerts() async throws -> [VehicleAlert] {
        []
    }

    func send(_ command: VehicleCommand) async throws -> VehicleCommandReceipt {
        sendCallCount += 1
        let waiters = sendWaiters
        sendWaiters.removeAll()
        waiters.forEach { $0.resume() }

        if shouldSuspendSend {
            await withCheckedContinuation { continuation in
                sendContinuation = continuation
            }
        }
        if let submissionError {
            throw submissionError
        }
        status = synchronizedStatus
        return receipt
    }

    func fetchCommandResult(for receipt: VehicleCommandReceipt) async throws -> VehicleCommandExecution {
        resultFetchCallCount += 1
        guard !commandResults.isEmpty else { return .succeeded }
        return commandResults.removeFirst()
    }

    func markAlertsRead() async throws {}

    func waitForSendToStart() async {
        if sendCallCount > 0 { return }
        await withCheckedContinuation { continuation in
            sendWaiters.append(continuation)
        }
    }

    func resumeSend() {
        sendContinuation?.resume()
        sendContinuation = nil
    }
}
