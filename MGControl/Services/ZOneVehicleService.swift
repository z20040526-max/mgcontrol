import Foundation

actor ZOneVehicleService: VehicleServiceProtocol {
    private enum PendingCommand {
        case lock
        case sentry
    }

    private let client: APIClient
    private let parser: ZOneVehicleParser
    private let configuration: PersonalOnlineConfiguration
    private let keychain: KeychainStore
    private let clock: MGClock
    private var details: ZOneVehicleDetails?
    private var pendingCommands: [String: PendingCommand] = [:]

    init(
        client: APIClient,
        configuration: PersonalOnlineConfiguration,
        parser: ZOneVehicleParser = ZOneVehicleParser(),
        keychain: KeychainStore = KeychainStore(),
        clock: MGClock = SystemMGClock()
    ) {
        self.client = client
        self.configuration = configuration
        self.parser = parser
        self.keychain = keychain
        self.clock = clock
    }

    func fetchVehicle() async throws -> Vehicle {
        let vehicles = try await currentVehicles()
        guard let current = vehicles.first(where: { $0.currentVehicleFlag == true }) ?? vehicles.first else {
            throw VehicleServiceError.unavailable("当前账号没有可用车辆")
        }

        let simpleData = try await client.data(
            method: "POST",
            path: "/car/api/app/getSimpleVehicleInfo",
            body: VINRequest(vin: current.vin)
        )
        let simple = try parser.simpleVehicleInfo(from: simpleData)
        details = simple
        let imageURL = try? await fetchVehicleImage(details: simple)
        return parser.vehicle(from: simple, imageURL: imageURL)
    }

    func fetchStatus() async throws -> VehicleStatus {
        let details = try await vehicleDetails()
        let common = VehicleRequest(
            vin: details.vin,
            clientId: try clientIdentifier(),
            needSendMsg: 0,
            timestamp: timestamp()
        )

        async let telemetryRequest = client.data(
            method: "POST",
            path: "/biz/cvl/digitalMapping/queryMappingData",
            body: common
        )
        async let powerRequest = client.data(
            method: "GET",
            path: "/app/config/api/powerKeepOn/getStatus",
            query: ["vin": details.vin]
        )
        async let sentryRequest = client.data(
            method: "POST",
            path: "/csm/sentryMode/acquireSentryModeStatus",
            body: common
        )
        async let privilegeRequest = client.data(
            method: "POST",
            path: "/cca/api/getFullPrivilege",
            body: PrivilegeRequest(vin: details.vin, needParams: true)
        )
        async let otaRequest = client.data(
            method: "GET",
            path: "/car/ota/upgrade_task_query",
            query: ["vin": details.vin]
        )

        let telemetry = try await parser.telemetry(from: telemetryRequest)
        var status = parser.status(from: telemetry)

        if let data = try? await powerRequest,
           let power = try? parser.powerKeepOnStatus(from: data) {
            status.powerKeepOnRunning = power.isRunning
            status.petModeRunning = power.isPetModeRunning
        }
        if let data = try? await sentryRequest,
           let sentry = try? parser.sentryModeStatus(from: data) {
            status.sentryModeStatus = sentry.status
            status.sentryModeActiveStatus = sentry.activeStatus
        }
        if let data = try? await privilegeRequest,
           let privileges = try? parser.privileges(from: data) {
            status.privileges = privileges
        }
        if let data = try? await otaRequest {
            status.ota = try? parser.otaStatus(from: data)
        }
        if status.ota == nil, let version = details.srcVehGlobalFwVer {
            status.ota = VehicleOTAStatus(currentVersion: version)
        }
        return status
    }

    func fetchAlerts() async throws -> [VehicleAlert] {
        let details = try await vehicleDetails()
        let data = try await client.data(
            method: "POST",
            path: "/csm/sentryMode/acquireVehicleAlarmRecordsPage",
            body: AlarmPageRequest(current: 1, size: 20, vin: details.vin)
        )
        return try parser.alerts(from: data)
    }

    func send(_ command: VehicleCommand) async throws -> VehicleCommandReceipt {
        switch command {
        case .lock, .unlock:
            return try await submitLock(command)
        case .sentry(let enabled):
            return try await submitSentry(enabled: enabled)
        default:
            throw VehicleServiceError.unavailable("该控制未在本人抓包中确认，在线模式已禁用")
        }
    }

    func fetchCommandResult(for receipt: VehicleCommandReceipt) async throws -> VehicleCommandExecution {
        guard let id = receipt.eventID else { return .succeeded }
        let command = pendingCommands[id] ?? .lock
        let execution: ZOneControlResult.ExecutionState

        switch command {
        case .lock:
            let data = try await client.data(
                method: "GET",
                path: "/cvcc/controlDetail/vcResult",
                query: ["clientId": try clientIdentifier(), "eventId": id]
            )
            execution = try parser.controlResult(from: data).executionState
        case .sentry:
            guard let directiveID = Int(id) else { return .unknown }
            let data = try await client.data(
                method: "POST",
                path: "/csm/sentryMode/acquireDirectiveResult",
                body: DirectiveResultRequest(
                    directiveId: directiveID,
                    clientId: try clientIdentifier(),
                    needSendMsg: 0,
                    timestamp: timestamp()
                )
            )
            execution = try parser.sentryDirectiveResult(from: data).executionState
        }

        switch execution {
        case .pending:
            return .pending
        case .succeeded:
            pendingCommands.removeValue(forKey: id)
            return .succeeded
        case .failed(let message):
            pendingCommands.removeValue(forKey: id)
            return .failed(message: message)
        case .unknown:
            return .unknown
        }
    }

    func markAlertsRead() async throws {
        throw VehicleServiceError.unavailable("抓包未确认提醒已读接口")
    }

    private func submitLock(_ command: VehicleCommand) async throws -> VehicleCommandReceipt {
        let value: Int?
        switch command {
        case .lock: value = configuration.lockCommandValue
        case .unlock: value = configuration.unlockCommandValue
        default: value = nil
        }
        guard let value else {
            throw VehicleServiceError.unavailable("完成本人车辆锁车方向受控验证后才能使用该功能")
        }

        let body = LockRequest(
            application: LockApplication(vehLockSwitchState: value),
            clientId: try clientIdentifier(),
            needSendMsg: 0,
            timestamp: timestamp()
        )
        let event = try await submitControl(
            path: "/cvcc/controlDetail/lock",
            body: body,
            decode: parser.controlEvent
        )
        let id = String(event.eventId)
        pendingCommands[id] = .lock
        return VehicleCommandReceipt(eventID: id)
    }

    private func submitSentry(enabled: Bool) async throws -> VehicleCommandReceipt {
        guard let value = enabled ? configuration.sentryEnableActionValue : configuration.sentryDisableActionValue else {
            throw VehicleServiceError.unavailable("完成哨兵模式双向受控验证后才能使用该功能")
        }
        let details = try await vehicleDetails()
        let body = SentryRequest(
            action: value,
            clientId: try clientIdentifier(),
            needSendMsg: 0,
            timestamp: timestamp(),
            vin: details.vin
        )
        let event = try await submitControl(
            path: "/csm/sentryMode/configureServiceFlag",
            body: body,
            decode: parser.sentryDirectiveEvent
        )
        let id = String(event.directiveId)
        pendingCommands[id] = .sentry
        return VehicleCommandReceipt(eventID: id)
    }

    private func submitControl<Body: Encodable, Event>(
        path: String,
        body: Body,
        decode: (Data) throws -> Event
    ) async throws -> Event {
        do {
            let data = try await client.data(method: "POST", path: path, body: body, kind: .control)
            return try decode(data)
        } catch let error as RequestSigningError {
            throw error
        } catch let error as AuthenticationError {
            throw error
        } catch let error as ZOneParserError {
            throw VehicleServiceError.rejected(error.localizedDescription)
        } catch {
            throw VehicleServiceError.resultUnknown
        }
    }

    private func currentVehicles() async throws -> [ZOneVehicleDetails] {
        let data = try await client.data(method: "POST", path: "/car/api/app/currentVehicle")
        return try parser.currentVehicles(from: data)
    }

    private func vehicleDetails() async throws -> ZOneVehicleDetails {
        if let details { return details }
        let vehicles = try await currentVehicles()
        guard let current = vehicles.first(where: { $0.currentVehicleFlag == true }) ?? vehicles.first else {
            throw VehicleServiceError.unavailable("当前账号没有可用车辆")
        }
        details = current
        return current
    }

    private func fetchVehicleImage(details: ZOneVehicleDetails) async throws -> URL? {
        guard let modelId = details.modelId, let paintColor = details.paintColor else { return nil }
        let collectionData = try await client.data(
            method: "POST",
            path: "/open/cmda/picture/getCollectionByModelNew",
            body: PictureCollectionRequest(
                modelId: modelId,
                paintColor: paintColor,
                version: "3.0.0"
            )
        )
        let collection = try parser.pictureCollection(from: collectionData)
        let urlData = try await client.data(
            method: "POST",
            path: "/open/cmda/picture/downUrl",
            body: PictureURLRequest(
                fileName: collection.fileName,
                pictureType: collection.pictureType,
                remoteName: collection.remoteName
            )
        )
        return try parser.pictureURL(from: urlData)
    }

    private func clientIdentifier() throws -> String {
        let key = "zone-client-id"
        if let existing = try keychain.string(for: key) { return existing }
        let uppercase = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        let digits = Array("0123456789")
        let identifier = randomCharacters(count: 5, from: uppercase)
            + randomCharacters(count: 4, from: digits)
            + randomCharacters(count: 2, from: uppercase)
            + randomCharacters(count: 6, from: digits)
        try keychain.save(identifier, for: key)
        return identifier
    }

    private func randomCharacters(count: Int, from alphabet: [Character]) -> String {
        String((0..<count).compactMap { _ in alphabet.randomElement() })
    }

    private func timestamp() -> Int {
        Int(clock.now().timeIntervalSince1970 * 1_000)
    }
}

private struct VINRequest: Encodable {
    let vin: String
}

private struct VehicleRequest: Encodable {
    let vin: String
    let clientId: String
    let needSendMsg: Int
    let timestamp: Int
}

private struct PrivilegeRequest: Encodable {
    let vin: String
    let needParams: Bool
}

private struct AlarmPageRequest: Encodable {
    let current: Int
    let size: Int
    let vin: String
}

private struct LockApplication: Encodable {
    let vehLockSwitchState: Int
}

private struct LockRequest: Encodable {
    let application: LockApplication
    let clientId: String
    let needSendMsg: Int
    let timestamp: Int
}

private struct SentryRequest: Encodable {
    let action: Int
    let clientId: String
    let needSendMsg: Int
    let timestamp: Int
    let vin: String
}

private struct DirectiveResultRequest: Encodable {
    let directiveId: Int
    let clientId: String
    let needSendMsg: Int
    let timestamp: Int
}

private struct PictureCollectionRequest: Encodable {
    let modelId: Int
    let paintColor: String
    let version: String
}

private struct PictureURLRequest: Encodable {
    let fileName: String
    let pictureType: String
    let remoteName: String
}
