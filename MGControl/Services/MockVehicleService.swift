import Foundation

actor MockVehicleService: VehicleServiceProtocol {
    private let vehicle = Vehicle.demo
    private var status = VehicleStatus()
    private var alerts = VehicleAlert.samples
    private let latencyNanos: UInt64 = 650_000_000

    func fetchVehicle() async throws -> Vehicle {
        try await delay()
        guard vehicle.isOnline else { throw VehicleServiceError.offline }
        return vehicle
    }

    func fetchStatus() async throws -> VehicleStatus {
        try await delay(short: true)
        status.lastUpdated = Date()
        return status
    }

    func fetchAlerts() async throws -> [VehicleAlert] {
        try await delay(short: true)
        return alerts
    }

    func send(_ command: VehicleCommand) async throws {
        try await delay()

        switch command {
        case .lock:
            status.isLocked = true
        case .unlock:
            status.isLocked = false
        case .powerOn:
            status.isPoweredOn = true
        case .powerOff:
            status.isPoweredOn = false
        case .climate(let on):
            status.climateOn = on
        case .temperature(let value):
            status.targetTemperature = min(max(value, 18), 30)
            status.climateOn = true
        case .windows(let open):
            status.windowFL = open
            status.windowFR = open
            status.windowRL = open
            status.windowRR = open
        case .trunk(let open):
            status.trunkOpen = open
        case .horn, .flash:
            break
        }

        status.lastUpdated = Date()
        syncDynamicAlerts()
    }

    func markAlertsRead() async throws {
        try await delay(short: true)
        for index in alerts.indices {
            alerts[index].isRead = true
        }
    }

    private func syncDynamicAlerts() {
        upsertAlert(
            code: "window",
            active: status.openWindowCount > 0,
            title: "车窗未关闭",
            message: "检测到 \(status.openWindowCount) 扇车窗处于开启状态，建议及时关闭。",
            level: .warning
        )
        upsertAlert(
            code: "trunk",
            active: status.trunkOpen,
            title: "后备箱未关闭",
            message: "后备箱当前处于打开状态，请确认是否已关闭。",
            level: .warning
        )
    }

    private func upsertAlert(
        code: String,
        active: Bool,
        title: String,
        message: String,
        level: VehicleAlert.Level
    ) {
        guard active else {
            alerts.removeAll { $0.code == code }
            return
        }

        if let index = alerts.firstIndex(where: { $0.code == code }) {
            alerts[index].message = message
            alerts[index].date = Date()
            alerts[index].isRead = false
        } else {
            alerts.insert(
                VehicleAlert(code: code, title: title, message: message, level: level),
                at: 0
            )
        }
    }

    private func delay(short: Bool = false) async throws {
        let nanos = short ? latencyNanos / 2 : latencyNanos
        try await Task.sleep(nanoseconds: nanos)
    }
}
