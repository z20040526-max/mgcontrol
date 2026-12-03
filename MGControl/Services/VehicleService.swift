import Foundation

enum VehicleServiceError: LocalizedError {
    case offline
    case rejected(String)
    case unavailable(String)
    case resultUnknown

    var errorDescription: String? {
        switch self {
        case .offline:
            return "车辆当前离线，请检查网络后重试"
        case .rejected(let reason):
            return reason
        case .unavailable(let reason):
            return reason
        case .resultUnknown:
            return "指令结果未知，请刷新车辆状态确认，切勿重复操作"
        }
    }
}

protocol VehicleServiceProtocol {
    func fetchVehicle() async throws -> Vehicle
    func fetchStatus() async throws -> VehicleStatus
    func fetchAlerts() async throws -> [VehicleAlert]
    func send(_ command: VehicleCommand) async throws -> VehicleCommandReceipt
    func fetchCommandResult(for receipt: VehicleCommandReceipt) async throws -> VehicleCommandExecution
    func markAlertsRead() async throws
}
