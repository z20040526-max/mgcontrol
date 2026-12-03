import Foundation

enum VehicleServiceError: LocalizedError {
    case offline
    case rejected(String)

    var errorDescription: String? {
        switch self {
        case .offline:
            return "车辆当前离线，请检查网络后重试"
        case .rejected(let reason):
            return reason
        }
    }
}

protocol VehicleServiceProtocol {
    func fetchVehicle() async throws -> Vehicle
    func fetchStatus() async throws -> VehicleStatus
    func fetchAlerts() async throws -> [VehicleAlert]
    func send(_ command: VehicleCommand) async throws
    func markAlertsRead() async throws
}
