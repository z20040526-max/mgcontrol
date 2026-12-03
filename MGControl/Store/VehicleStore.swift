import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class VehicleStore {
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

    var isLoggedIn = false
    var phoneNumber = ""
    var vehicle: Vehicle?
    var status: VehicleStatus?
    var alerts: [VehicleAlert] = []
    var isLoading = false
    var busyTag: ControlTag?
    var toast: Toast?

    init(service: VehicleServiceProtocol = MockVehicleService()) {
        self.service = service
    }

    var isSending: Bool {
        busyTag != nil
    }

    var unreadAlertCount: Int {
        alerts.filter { !$0.isRead }.count
    }

    var maskedPhone: String {
        guard phoneNumber.count == 11 else { return phoneNumber }
        return String(phoneNumber.prefix(3)) + "****" + String(phoneNumber.suffix(4))
    }

    func login(phone: String, code: String) async {
        guard !isLoading else { return }
        isLoading = true

        try? await Task.sleep(nanoseconds: 450_000_000)

        phoneNumber = phone
        isLoggedIn = true
        isLoading = false

        await loadAll()
    }

    func logout() {
        isLoggedIn = false
        phoneNumber = ""
        vehicle = nil
        status = nil
        alerts = []
    }

    func loadAll() async {
        guard !isLoading else {
            await refresh()
            return
        }
        isLoading = true
        defer { isLoading = false }

        do {
            async let vehicleRequest = service.fetchVehicle()
            async let statusRequest = service.fetchStatus()
            async let alertsRequest = service.fetchAlerts()

            let (fetchedVehicle, fetchedStatus, fetchedAlerts) = try await (vehicleRequest, statusRequest, alertsRequest)
            vehicle = fetchedVehicle
            status = fetchedStatus
            alerts = fetchedAlerts
        } catch {
            showToast(error.localizedDescription, style: .error)
        }
    }

    func refresh() async {
        do {
            status = try await service.fetchStatus()
        } catch {
            showToast(error.localizedDescription, style: .error)
        }
    }

    func send(_ command: VehicleCommand, tag: ControlTag, successText: String) async {
        guard busyTag == nil else { return }
        busyTag = tag
        applyLocally(command)
        defer { busyTag = nil }

        do {
            try await service.send(command)

            async let statusRequest = service.fetchStatus()
            async let alertsRequest = service.fetchAlerts()

            status = try await statusRequest
            alerts = try await alertsRequest
            showToast(successText, style: .success)
        } catch {
            showToast(error.localizedDescription, style: .error)
            if let synced = try? await service.fetchStatus() {
                status = synced
            }
        }
    }

    private func applyLocally(_ command: VehicleCommand) {
        switch command {
        case .lock:
            status?.isLocked = true
        case .unlock:
            status?.isLocked = false
        case .powerOn:
            status?.isPoweredOn = true
        case .powerOff:
            status?.isPoweredOn = false
        case .climate(let on):
            status?.climateOn = on
        case .temperature(let value):
            status?.targetTemperature = min(max(value, 18), 30)
            status?.climateOn = true
        case .windows(let open):
            status?.windowFL = open
            status?.windowFR = open
            status?.windowRL = open
            status?.windowRR = open
        case .trunk(let open):
            status?.trunkOpen = open
        case .horn, .flash:
            break
        }
        status?.lastUpdated = Date()
    }

    func toggleLock() async {
        guard let status else { return }
        if status.isLocked {
            await send(.unlock, tag: .lock, successText: "车门已解锁")
        } else {
            await send(.lock, tag: .lock, successText: "车门已上锁")
        }
    }

    func togglePower() async {
        guard let status else { return }
        if status.isPoweredOn {
            await send(.powerOff, tag: .power, successText: "车辆已下电熄火")
        } else {
            await send(.powerOn, tag: .power, successText: "车辆已远程启动")
        }
    }

    func toggleClimate() async {
        guard let status else { return }
        await send(
            .climate(on: !status.climateOn),
            tag: .climate,
            successText: status.climateOn ? "空调已关闭" : "空调已开启"
        )
    }

    func setTemperature(_ value: Double) async {
        await send(.temperature(value), tag: .temperature, successText: "空调温度已设为 \(Int(value))°C")
    }

    func toggleWindows() async {
        guard let status else { return }
        let willOpen = status.openWindowCount == 0
        await send(
            .windows(open: willOpen),
            tag: .windows,
            successText: willOpen ? "车窗已打开" : "车窗已全部关闭"
        )
    }

    func toggleTrunk() async {
        guard let status else { return }
        let willOpen = !status.trunkOpen
        await send(
            .trunk(open: willOpen),
            tag: .trunk,
            successText: willOpen ? "后备箱已打开" : "后备箱已关闭"
        )
    }

    func horn() async {
        await send(.horn, tag: .horn, successText: "已鸣笛，请留意车辆方向")
    }

    func flash() async {
        await send(.flash, tag: .flash, successText: "已闪灯，请观察车辆灯光")
    }

    func markAlertsRead() async {
        do {
            try await service.markAlertsRead()
            alerts = try await service.fetchAlerts()
        } catch {
            showToast(error.localizedDescription, style: .error)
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
