import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class VehicleStore {
    enum Mode {
        case demo
        case online
    }

    enum CommandPhase: Equatable {
        case idle
        case submitting
        case waiting
        case resultUnknown
    }

    enum ToastStyle: Equatable {
        case success
        case error
        case info
    }

    struct Toast: Identifiable, Equatable {
        let id = UUID()
        var text: String
        var style: ToastStyle
    }

    private let service: VehicleServiceProtocol
    private let authService: AuthService?
    private let clock: MGClock
    private let commandPollInterval: Duration
    private let maximumCommandPolls: Int
    private var sessionGeneration = 0

    let mode: Mode
    let capabilities: VehicleCapabilities
    var isLoggedIn = false
    var phoneNumber = ""
    var vehicle: Vehicle?
    var status: VehicleStatus?
    var alerts: [VehicleAlert] = []
    var isLoading = false
    var isRefreshing = false
    var isRequestingCode = false
    var busyTag: ControlTag?
    var commandPhase: CommandPhase = .idle
    var toast: Toast?

    init(
        service: VehicleServiceProtocol = MockVehicleService(),
        authService: AuthService? = nil,
        mode: Mode = .demo,
        capabilities: VehicleCapabilities = .demo,
        clock: MGClock = SystemMGClock(),
        commandPollInterval: Duration = .seconds(1),
        maximumCommandPolls: Int = 30
    ) {
        self.service = service
        self.authService = authService
        self.mode = mode
        self.capabilities = capabilities
        self.clock = clock
        self.commandPollInterval = commandPollInterval
        self.maximumCommandPolls = maximumCommandPolls
    }

    var isSending: Bool { busyTag != nil }
    var unreadAlertCount: Int { alerts.filter { !$0.isRead }.count }

    var maskedPhone: String {
        guard phoneNumber.count == 11 else { return phoneNumber }
        return String(phoneNumber.prefix(3)) + "****" + String(phoneNumber.suffix(4))
    }

    func restoreSession() async {
        guard mode == .online, !isLoggedIn, !isLoading, let authService else { return }
        isLoading = true
        do {
            _ = try await authService.validSession()
            sessionGeneration += 1
            isLoggedIn = true
            isLoading = false
            await loadAll()
        } catch {
            isLoading = false
        }
    }

    func login(phone: String, code: String) async {
        guard !isLoading else { return }
        isLoading = true

        do {
            if mode == .online {
                guard let authService else { throw AuthenticationError.configurationMissing }
                _ = try await authService.login(phone: phone, code: code)
            } else {
                try await clock.sleep(for: .milliseconds(150))
            }
            sessionGeneration += 1
            phoneNumber = phone
            isLoggedIn = true
            isLoading = false
            await loadAll()
        } catch {
            isLoading = false
            showToast(error.localizedDescription, style: .error)
        }
    }

    func requestCode(phone: String, captcha: CaptchaValidation) async -> Bool {
        guard mode == .online, let authService, !isRequestingCode else {
            showToast(AuthenticationError.configurationMissing.localizedDescription, style: .error)
            return false
        }
        isRequestingCode = true
        defer { isRequestingCode = false }
        do {
            try await authService.requestCode(phone: phone, captcha: captcha)
            showToast("验证码已发送", style: .success)
            return true
        } catch {
            showToast(error.localizedDescription, style: .error)
            return false
        }
    }

    func logout() {
        sessionGeneration += 1
        isLoggedIn = false
        phoneNumber = ""
        vehicle = nil
        status = nil
        alerts = []
        busyTag = nil
        commandPhase = .idle
        isLoading = false
        isRefreshing = false
        let authService = self.authService
        Task { await authService?.logout() }
    }

    func loadAll() async {
        guard !isLoading else { return }
        let generation = sessionGeneration
        isLoading = true
        defer {
            if sessionGeneration == generation { isLoading = false }
        }

        do {
            let fetchedVehicle = try await service.fetchVehicle()
            guard sessionGeneration == generation else { return }
            vehicle = fetchedVehicle

            async let statusRequest = service.fetchStatus()
            if capabilities.alerts {
                async let alertsRequest = service.fetchAlerts()
                let (fetchedStatus, fetchedAlerts) = try await (statusRequest, alertsRequest)
                guard sessionGeneration == generation else { return }
                status = fetchedStatus
                vehicle?.isOnline = fetchedStatus.isOnline
                alerts = fetchedAlerts
            } else {
                let fetchedStatus = try await statusRequest
                guard sessionGeneration == generation else { return }
                status = fetchedStatus
                vehicle?.isOnline = fetchedStatus.isOnline
                alerts = []
            }
        } catch {
            guard sessionGeneration == generation else { return }
            handle(error)
        }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        let generation = sessionGeneration
        isRefreshing = true
        defer {
            if sessionGeneration == generation { isRefreshing = false }
        }
        do {
            let refreshed = try await service.fetchStatus()
            guard sessionGeneration == generation else { return }
            status = refreshed
            vehicle?.isOnline = refreshed.isOnline
            if capabilities.alerts {
                alerts = try await service.fetchAlerts()
            }
            if commandPhase == .resultUnknown { commandPhase = .idle }
        } catch {
            guard sessionGeneration == generation else { return }
            handle(error)
        }
    }

    func send(_ command: VehicleCommand, tag: ControlTag, successText: String) async {
        guard busyTag == nil else { return }
        let generation = sessionGeneration
        busyTag = tag
        commandPhase = .submitting
        defer {
            if sessionGeneration == generation { busyTag = nil }
        }

        do {
            let receipt = try await service.send(command)
            guard sessionGeneration == generation else { return }

            if receipt.eventID != nil {
                commandPhase = .waiting
                let result = try await waitForCommand(receipt, generation: generation)
                guard sessionGeneration == generation else { return }
                switch result {
                case .succeeded:
                    break
                case .failed(let message):
                    throw VehicleServiceError.rejected(message)
                case .unknown, .pending:
                    throw VehicleServiceError.resultUnknown
                }
            }

            commandPhase = .idle
            showToast(successText, style: .success)
            await syncStatusAfterCommand(generation: generation)
        } catch {
            guard sessionGeneration == generation else { return }
            if isSubmissionUnavailable(error) {
                commandPhase = .idle
                handle(error)
                return
            }
            if let serviceError = error as? VehicleServiceError,
               case .rejected = serviceError {
                commandPhase = .idle
                handle(error)
                return
            }
            commandPhase = .resultUnknown
            showToast(VehicleServiceError.resultUnknown.localizedDescription, style: .error)
            await syncStatusAfterCommand(generation: generation)
        }
    }

    private func syncStatusAfterCommand(generation: Int) async {
        guard let synced = try? await service.fetchStatus(), sessionGeneration == generation else { return }
        status = synced
        vehicle?.isOnline = synced.isOnline
        if capabilities.alerts, let syncedAlerts = try? await service.fetchAlerts() {
            guard sessionGeneration == generation else { return }
            alerts = syncedAlerts
        }
    }

    private func waitForCommand(
        _ receipt: VehicleCommandReceipt,
        generation: Int
    ) async throws -> VehicleCommandExecution {
        for _ in 0..<maximumCommandPolls {
            try await clock.sleep(for: commandPollInterval)
            try Task.checkCancellation()
            guard sessionGeneration == generation else { throw CancellationError() }
            do {
                let result = try await service.fetchCommandResult(for: receipt)
                if result != .pending { return result }
            } catch {
                throw VehicleServiceError.resultUnknown
            }
        }
        return .unknown
    }

    private func isSubmissionUnavailable(_ error: Error) -> Bool {
        if let serviceError = error as? VehicleServiceError,
           case .unavailable = serviceError {
            return true
        }
        if error is RequestSigningError || error is AuthenticationError { return true }
        return false
    }

    private func handle(_ error: Error) {
        if let authError = error as? AuthenticationError {
            switch authError {
            case .signInRequired, .sessionExpired:
                isLoggedIn = false
            case .configurationMissing:
                break
            }
        }
        showToast(error.localizedDescription, style: .error)
    }

    func toggleLock() async {
        guard let isLocked = status?.isLocked else {
            showToast("当前车锁状态未知，请先刷新", style: .error)
            return
        }
        if isLocked {
            await send(.unlock, tag: .lock, successText: "车门已解锁")
        } else {
            await send(.lock, tag: .lock, successText: "车门已上锁")
        }
    }

    func togglePower() async {
        guard let isPoweredOn = status?.isPoweredOn else { return }
        await send(
            isPoweredOn ? .powerOff : .powerOn,
            tag: .power,
            successText: isPoweredOn ? "车辆已下电熄火" : "车辆已远程启动"
        )
    }

    func toggleClimate() async {
        guard let climateOn = status?.climateOn else { return }
        await send(
            .climate(on: !climateOn),
            tag: .climate,
            successText: climateOn ? "空调已关闭" : "空调已开启"
        )
    }

    func setTemperature(_ value: Double) async {
        await send(.temperature(value), tag: .temperature, successText: "空调温度已设为 \(Int(value))°C")
    }

    func toggleWindows() async {
        guard let openWindowCount = status?.openWindowCount else { return }
        let willOpen = openWindowCount == 0
        await send(
            .windows(open: willOpen),
            tag: .windows,
            successText: willOpen ? "车窗已打开" : "车窗已全部关闭"
        )
    }

    func toggleTrunk() async {
        guard let trunkOpen = status?.trunkOpen else { return }
        await send(
            .trunk(open: !trunkOpen),
            tag: .trunk,
            successText: trunkOpen ? "后备箱已关闭" : "后备箱已打开"
        )
    }

    func toggleSentry() async {
        guard let value = status?.sentryModeStatus, value == 1 || value == 2 else {
            showToast("当前哨兵模式状态未知，请先刷新", style: .error)
            return
        }
        let willEnable = value == 1
        await send(.sentry(enabled: willEnable), tag: .sentry, successText: willEnable ? "哨兵模式已开启" : "哨兵模式已关闭")
    }

    func horn() async {
        await send(.horn, tag: .horn, successText: "已鸣笛，请留意车辆方向")
    }

    func flash() async {
        await send(.flash, tag: .flash, successText: "已闪灯，请观察车辆灯光")
    }

    func markAlertsRead() async {
        guard capabilities.alertRead else { return }
        do {
            try await service.markAlertsRead()
            alerts = try await service.fetchAlerts()
        } catch {
            handle(error)
        }
    }

    func showToast(_ text: String, style: ToastStyle = .info) {
        let newToast = Toast(text: text, style: style)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            toast = newToast
        }

        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            guard let self, self.toast?.id == newToast.id else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                self.toast = nil
            }
        }
    }
}
