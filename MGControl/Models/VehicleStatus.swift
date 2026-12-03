import CoreLocation
import Foundation

struct TirePressure: Identifiable, Equatable {
    enum Position: String, CaseIterable, Identifiable {
        case frontLeft = "左前"
        case frontRight = "右前"
        case rearLeft = "左后"
        case rearRight = "右后"

        var id: String { rawValue }
    }

    let position: Position
    var bar: Double

    var id: String { position.rawValue }
    var isAbnormal: Bool { bar < 2.3 || bar > 2.8 }
}

struct VehiclePrivilege: Identifiable, Equatable {
    let id: String
    let code: String
    let name: String
    let mobileAvailable: Bool?
    let vehicleAvailable: Bool?
}

struct VehicleOTAStatus: Equatable {
    var currentVersion: String?
    var targetVersion: String?
    var taskStatus: Int?
    var releaseNotesURL: URL?
}

struct VehicleStatus: Equatable {
    var batteryLevel: Int?
    var rangeKm: Int?
    var isCharging: Bool?
    var isLocked: Bool?
    var isPoweredOn: Bool?
    var climateOn: Bool?
    var targetTemperature: Double?
    var indoorTemperature: Double?
    var trunkOpen: Bool?
    var windowFL: Bool?
    var windowFR: Bool?
    var windowRL: Bool?
    var windowRR: Bool?
    var tirePressures: [TirePressure] = []
    var odometerKm: Int?
    var twelveVolt: Double?
    var latitude: Double?
    var longitude: Double?
    var address: String?
    var lastUpdated: Date?
    var isMoving: Bool?
    var powerKeepOnRunning: Bool?
    var petModeRunning: Bool?
    var sentryModeStatus: Int?
    var sentryModeActiveStatus: Int?
    var privileges: [VehiclePrivilege] = []
    var ota: VehicleOTAStatus?
    var isOnline: Bool?

    init(
        batteryLevel: Int? = nil,
        rangeKm: Int? = nil,
        isCharging: Bool? = nil,
        isLocked: Bool? = nil,
        isPoweredOn: Bool? = nil,
        climateOn: Bool? = nil,
        targetTemperature: Double? = nil,
        indoorTemperature: Double? = nil,
        trunkOpen: Bool? = nil,
        windowFL: Bool? = nil,
        windowFR: Bool? = nil,
        windowRL: Bool? = nil,
        windowRR: Bool? = nil,
        tirePressures: [TirePressure] = [],
        odometerKm: Int? = nil,
        twelveVolt: Double? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        address: String? = nil,
        lastUpdated: Date? = nil,
        isMoving: Bool? = nil,
        powerKeepOnRunning: Bool? = nil,
        petModeRunning: Bool? = nil,
        sentryModeStatus: Int? = nil,
        sentryModeActiveStatus: Int? = nil,
        privileges: [VehiclePrivilege] = [],
        ota: VehicleOTAStatus? = nil,
        isOnline: Bool? = nil
    ) {
        self.batteryLevel = batteryLevel
        self.rangeKm = rangeKm
        self.isCharging = isCharging
        self.isLocked = isLocked
        self.isPoweredOn = isPoweredOn
        self.climateOn = climateOn
        self.targetTemperature = targetTemperature
        self.indoorTemperature = indoorTemperature
        self.trunkOpen = trunkOpen
        self.windowFL = windowFL
        self.windowFR = windowFR
        self.windowRL = windowRL
        self.windowRR = windowRR
        self.tirePressures = tirePressures
        self.odometerKm = odometerKm
        self.twelveVolt = twelveVolt
        self.latitude = latitude
        self.longitude = longitude
        self.address = address
        self.lastUpdated = lastUpdated
        self.isMoving = isMoving
        self.powerKeepOnRunning = powerKeepOnRunning
        self.petModeRunning = petModeRunning
        self.sentryModeStatus = sentryModeStatus
        self.sentryModeActiveStatus = sentryModeActiveStatus
        self.privileges = privileges
        self.ota = ota
        self.isOnline = isOnline
    }

    static let demo = VehicleStatus(
        batteryLevel: 78,
        rangeKm: 412,
        isCharging: false,
        isLocked: true,
        isPoweredOn: false,
        climateOn: false,
        targetTemperature: 24,
        indoorTemperature: 33,
        trunkOpen: false,
        windowFL: true,
        windowFR: false,
        windowRL: false,
        windowRR: false,
        tirePressures: [
            TirePressure(position: .frontLeft, bar: 2.4),
            TirePressure(position: .frontRight, bar: 2.4),
            TirePressure(position: .rearLeft, bar: 2.2),
            TirePressure(position: .rearRight, bar: 2.4)
        ],
        odometerKm: 12680,
        twelveVolt: 12.4,
        latitude: 31.2304,
        longitude: 121.4737,
        address: "上海市黄浦区人民大道 200 号",
        lastUpdated: Date(),
        isMoving: false,
        powerKeepOnRunning: false,
        petModeRunning: false,
        sentryModeStatus: 1,
        sentryModeActiveStatus: 2,
        isOnline: true
    )

    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var openWindowCount: Int? {
        let windows = [windowFL, windowFR, windowRL, windowRR]
        guard windows.allSatisfy({ $0 != nil }) else { return nil }
        return windows.compactMap { $0 }.filter { $0 }.count
    }

    var windowSummary: String {
        guard let openWindowCount else { return "未知" }
        return openWindowCount == 0 ? "全部关闭" : "\(openWindowCount) 扇开启"
    }

    var lowTireCount: Int {
        tirePressures.filter(\.isAbnormal).count
    }
}
