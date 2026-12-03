import Foundation

struct ZOneAPIResponse<Value: Decodable>: Decodable {
    let code: Int
    let message: String?
    let data: Value?
}

enum ZOneParserError: LocalizedError {
    case api(code: Int, message: String)
    case missingData

    var errorDescription: String? {
        switch self {
        case .api(let code, let message):
            return "车辆服务返回错误（\(code)）：\(message)"
        case .missingData:
            return "车辆服务未返回数据"
        }
    }
}

struct ZOneVehicleDetails: Decodable {
    let vin: String
    let licensePlate: String?
    let saleModelName: String?
    let currentVehicleFlag: Bool?
    let modelId: Int?
    let paintColor: String?
    let paintColorCode: String?
    let srcVehGlobalFwVer: String?
    let downUrl: String?
}

struct ZOnePowerKeepOnStatus: Decodable {
    let isRunning: Bool
    let isPetModeRunning: Bool
}

struct ZOneSentryModeStatus: Decodable {
    let status: Int
    let activeStatus: Int
    let statusUpdateTime: Int?
    let activeStatusUpdateTime: Int?
}

struct ZOneControlEvent: Decodable {
    let eventId: Int
}

struct ZOneControlCheck: Decodable {
    let state: Int
    let message: String?
    let extendMessage: String?
    let errorCode: Int?
}

struct ZOneControlResult: Decodable {
    enum ExecutionState: Equatable {
        case pending
        case succeeded
        case failed(message: String)
        case unknown
    }

    struct Status: Decodable {
        let sim: ZOneControlCheck?
        let isOnline: ZOneControlCheck?
        let constraint: ZOneControlCheck?
        let controlResult: ZOneControlCheck?
    }

    let eventId: Int
    let status: Status?

    var executionState: ExecutionState {
        guard let result = status?.controlResult else { return .unknown }
        switch result.state {
        case -1:
            return .pending
        case 0 where result.errorCode == 0:
            return .succeeded
        case 0:
            return .failed(message: result.message ?? "控制失败")
        default:
            return .failed(message: result.message ?? "控制失败")
        }
    }
}

struct ZOneSentryDirectiveEvent: Decodable {
    let directiveId: Int
}

struct ZOneSentryDirectiveResult: Decodable {
    struct Result: Decodable {
        let sentryModeSetResp: Int?
    }

    let status: Int
    let result: Result?

    var executionState: ZOneControlResult.ExecutionState {
        switch status {
        case 1:
            return .pending
        case 8 where result?.sentryModeSetResp == 1:
            return .succeeded
        case 8:
            return .failed(message: "哨兵模式设置失败")
        default:
            return .unknown
        }
    }
}

struct ZOnePrivilege: Decodable {
    let id: String
    let code: String
    let name: String
    let mobileAvailable: Int?
    let vehicleAvailable: Int?
}

struct ZOnePrivilegeData: Decodable {
    let privileges: [ZOnePrivilege]
}

struct ZOneOTAData: Decodable {
    let taskStatus: Int?
    let releaseNotesUrl: String?
    let srcVehGlobalFwVer: String?
    let targetVehGlobalFwVer: String?
}

struct ZOnePictureCollection: Decodable {
    let fileName: String
    let remoteName: String
    let pictureType: String
}

struct ZOnePictureURL: Decodable {
    let url: String
}

struct ZOneAlarmPage: Decodable {
    struct Record: Decodable {
        let alarmEventLevel: Int
        let alarmEventPhotoURL: String?
        let alarmFileId: String
        let alarmEventTime: Int
    }

    let records: [Record]?
}

enum ZOneJSONValue: Decodable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case object([String: ZOneJSONValue])
    case array([ZOneJSONValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([String: ZOneJSONValue].self) {
            self = .object(value)
        } else {
            self = .array(try container.decode([ZOneJSONValue].self))
        }
    }

    var doubleValue: Double? {
        switch self {
        case .number(let value):
            return value
        case .string(let value):
            return Double(value)
        default:
            return nil
        }
    }

    var intValue: Int? {
        guard let value = doubleValue else { return nil }
        return Int(exactly: value.rounded())
    }

    var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }
}

struct ZOneTelemetry: Decodable {
    let fields: [String: ZOneJSONValue]

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        fields = try container.decode([String: ZOneJSONValue].self)
    }

    func value(for key: String) -> ZOneJSONValue? {
        fields[key]
    }

    func double(for key: String) -> Double? {
        fields[key]?.doubleValue
    }

    func integer(for key: String) -> Int? {
        fields[key]?.intValue
    }

    func string(for key: String) -> String? {
        fields[key]?.stringValue
    }

    func date(for keys: [String]) -> Date? {
        for key in keys {
            guard let value = fields[key] else { continue }
            if let seconds = value.doubleValue {
                return Date(timeIntervalSince1970: seconds > 10_000_000_000 ? seconds / 1_000 : seconds)
            }
            if let text = value.stringValue {
                let formatter = ISO8601DateFormatter()
                if let date = formatter.date(from: text) { return date }
            }
        }
        return nil
    }
}

struct ZOneVehicleParser {
    let remainingDistanceUnitsPerKilometer: Double
    let tirePressureUnitsPerBar: Double

    init(
        remainingDistanceUnitsPerKilometer: Double = 10,
        tirePressureUnitsPerBar: Double = 100
    ) {
        self.remainingDistanceUnitsPerKilometer = remainingDistanceUnitsPerKilometer
        self.tirePressureUnitsPerBar = tirePressureUnitsPerBar
    }

    func currentVehicles(from data: Data) throws -> [ZOneVehicleDetails] {
        try decode([ZOneVehicleDetails].self, from: data)
    }

    func simpleVehicleInfo(from data: Data) throws -> ZOneVehicleDetails {
        try decode(ZOneVehicleDetails.self, from: data)
    }

    func telemetry(from data: Data) throws -> ZOneTelemetry {
        try decode(ZOneTelemetry.self, from: data)
    }

    func powerKeepOnStatus(from data: Data) throws -> ZOnePowerKeepOnStatus {
        try decode(ZOnePowerKeepOnStatus.self, from: data)
    }

    func sentryModeStatus(from data: Data) throws -> ZOneSentryModeStatus {
        try decode(ZOneSentryModeStatus.self, from: data)
    }

    func controlEvent(from data: Data) throws -> ZOneControlEvent {
        try decode(ZOneControlEvent.self, from: data)
    }

    func controlResult(from data: Data) throws -> ZOneControlResult {
        try decode(ZOneControlResult.self, from: data)
    }

    func sentryDirectiveEvent(from data: Data) throws -> ZOneSentryDirectiveEvent {
        try decode(ZOneSentryDirectiveEvent.self, from: data)
    }

    func sentryDirectiveResult(from data: Data) throws -> ZOneSentryDirectiveResult {
        try decode(ZOneSentryDirectiveResult.self, from: data)
    }

    func privileges(from data: Data) throws -> [VehiclePrivilege] {
        try decode(ZOnePrivilegeData.self, from: data).privileges.map {
            VehiclePrivilege(
                id: $0.id,
                code: $0.code,
                name: $0.name,
                mobileAvailable: availability($0.mobileAvailable),
                vehicleAvailable: availability($0.vehicleAvailable)
            )
        }
    }

    func otaStatus(from data: Data) throws -> VehicleOTAStatus {
        let ota = try decode(ZOneOTAData.self, from: data)
        return VehicleOTAStatus(
            currentVersion: ota.srcVehGlobalFwVer,
            targetVersion: ota.targetVehGlobalFwVer,
            taskStatus: ota.taskStatus,
            releaseNotesURL: ota.releaseNotesUrl.flatMap(URL.init(string:))
        )
    }

    func pictureCollection(from data: Data) throws -> ZOnePictureCollection {
        try decode(ZOnePictureCollection.self, from: data)
    }

    func pictureURL(from data: Data) throws -> URL {
        let result = try decode(ZOnePictureURL.self, from: data)
        guard let url = URL(string: result.url), url.scheme?.lowercased() == "https" else {
            throw ZOneParserError.missingData
        }
        return url
    }

    func alerts(from data: Data) throws -> [VehicleAlert] {
        try decode(ZOneAlarmPage.self, from: data).records?.map { record in
            VehicleAlert(
                code: record.alarmFileId,
                title: "哨兵模式告警",
                message: "车辆记录了一条哨兵模式事件（级别 \(record.alarmEventLevel)）。",
                date: Date(timeIntervalSince1970: TimeInterval(record.alarmEventTime) / 1_000),
                level: .info,
                isRead: true,
                imageURL: record.alarmEventPhotoURL.flatMap(URL.init(string:))
            )
        } ?? []
    }

    func vehicle(
        from details: ZOneVehicleDetails,
        telemetry: ZOneTelemetry? = nil,
        imageURL: URL? = nil
    ) -> Vehicle {
        let model = details.saleModelName ?? "MG 车辆"
        let isOnline = telemetry.map {
            $0.integer(for: "IsConnected") == 1 || $0.integer(for: "IsOnLine") == 1
        }
        return Vehicle(
            id: UUID(),
            brand: "MG",
            name: model,
            model: model,
            plateNumber: details.licensePlate ?? "未登记",
            isOnline: isOnline,
            imageURL: imageURL ?? details.downUrl.flatMap(URL.init(string:))
        )
    }

    func status(from data: Data, updating base: VehicleStatus = VehicleStatus()) throws -> VehicleStatus {
        status(from: try telemetry(from: data), updating: base)
    }

    func status(from telemetry: ZOneTelemetry, updating base: VehicleStatus = VehicleStatus()) -> VehicleStatus {
        var status = base

        if let connected = telemetry.integer(for: "IsConnected") ?? telemetry.integer(for: "IsOnLine") {
            status.isOnline = connected == 1
        }
        if let battery = telemetry.double(for: "bmsPackSOCDsp") {
            status.batteryLevel = min(max(Int(battery.rounded()), 0), 100)
        }
        if let distance = telemetry.double(for: "rmnDrvngDist") {
            status.rangeKm = Int((distance / remainingDistanceUnitsPerKilometer).rounded())
        }
        if let charging = binaryState(telemetry.integer(for: "bmsChrgSts")) {
            status.isCharging = charging
        }
        // Captured telemetry uses 0 and 3 for unlocked and locked states.
        if let locked = lockState(telemetry.integer(for: "vehLckSts")) {
            status.isLocked = locked
        }
        if let power = binaryState(telemetry.integer(for: "sysPwrMd")) {
            status.isPoweredOn = power
        }
        if let climate = binaryState(telemetry.integer(for: "rmtACSts")) {
            status.climateOn = climate
        }
        if let target = telemetry.double(for: "acAPPDrvrTemDspCmd") {
            status.targetTemperature = target
        }
        if let indoor = telemetry.double(for: "acInCarTem") {
            status.indoorTemperature = indoor
        }
        if let trunk = openState(telemetry.integer(for: "bntOpenSts") ?? telemetry.integer(for: "pwrLftgtSts")) {
            status.trunkOpen = trunk
        }

        status.windowFL = openState(telemetry.integer(for: "flWndOpenSts")) ?? status.windowFL
        status.windowFR = openState(telemetry.integer(for: "frWndOpenSts")) ?? status.windowFR
        status.windowRL = openState(telemetry.integer(for: "rlWndOpenSts")) ?? status.windowRL
        status.windowRR = openState(telemetry.integer(for: "rrWndOpenSts")) ?? status.windowRR

        let tireKeys: [(TirePressure.Position, String)] = [
            (.frontLeft, "flTirePrs"),
            (.frontRight, "frTirePrs"),
            (.rearLeft, "rlTirePrs"),
            (.rearRight, "rrTirePrs")
        ]
        let tires = tireKeys.compactMap { position, key -> TirePressure? in
            guard let rawValue = telemetry.double(for: key), rawValue > 0 else { return nil }
            return TirePressure(position: position, bar: rawValue / tirePressureUnitsPerBar)
        }
        if tires.count == tireKeys.count {
            status.tirePressures = tires
        }

        if let odometer = telemetry.double(for: "vehOdo") {
            status.odometerKm = Int(odometer.rounded())
        }
        if let latitude = normalizedDegrees(telemetry.double(for: "latitude"), limit: 90) {
            status.latitude = latitude
        }
        if let longitude = normalizedDegrees(telemetry.double(for: "longitude"), limit: 180) {
            status.longitude = longitude
        }
        if let updated = telemetry.date(for: ["UpdateTime", "timestamp", "timestamp1"]) {
            status.lastUpdated = updated
        }

        return status
    }

    private func decode<Value: Decodable>(_ type: Value.Type, from data: Data) throws -> Value {
        let response = try JSONDecoder().decode(ZOneAPIResponse<Value>.self, from: data)
        guard response.code == 200 else {
            throw ZOneParserError.api(code: response.code, message: response.message ?? "未知错误")
        }
        guard let value = response.data else {
            throw ZOneParserError.missingData
        }
        return value
    }

    private func availability(_ value: Int?) -> Bool? {
        switch value {
        case 0: return false
        case 1: return true
        default: return nil
        }
    }

    private func binaryState(_ value: Int?) -> Bool? {
        switch value {
        case 0: return false
        case 1: return true
        default: return nil
        }
    }

    private func lockState(_ value: Int?) -> Bool? {
        switch value {
        case 0: return false
        case 3: return true
        default: return nil
        }
    }

    private func openState(_ value: Int?) -> Bool? {
        guard let value, value != 255 else { return nil }
        return value != 0
    }

    private func normalizedDegrees(_ value: Double?, limit: Double) -> Double? {
        guard let value else { return nil }
        let normalized = abs(value) <= limit ? value : value / 1_000_000
        return abs(normalized) <= limit ? normalized : nil
    }
}
