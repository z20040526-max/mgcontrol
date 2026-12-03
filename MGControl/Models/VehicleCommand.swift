import Foundation

enum VehicleCommand: Equatable {
    case lock
    case unlock
    case powerOn
    case powerOff
    case climate(on: Bool)
    case temperature(Double)
    case windows(open: Bool)
    case trunk(open: Bool)
    case horn
    case flash
    case sentry(enabled: Bool)
}

enum ControlTag: String {
    case lock
    case power
    case climate
    case temperature
    case windows
    case trunk
    case horn
    case flash
    case sentry
}

struct VehicleCommandReceipt: Equatable {
    let eventID: String?

    static let completed = VehicleCommandReceipt(eventID: nil)
}

enum VehicleCommandExecution: Equatable {
    case pending
    case succeeded
    case failed(message: String)
    case unknown
}

struct VehicleCapabilities: Equatable {
    var lock = false
    var power = false
    var climate = false
    var windows = false
    var trunk = false
    var hornAndFlash = false
    var sentryControl = false
    var alerts = false
    var alertRead = false

    static let demo = VehicleCapabilities(
        lock: true,
        power: true,
        climate: true,
        windows: true,
        trunk: true,
        hornAndFlash: true,
        sentryControl: true,
        alerts: true,
        alertRead: true
    )

    static func online(configuration: PersonalOnlineConfiguration) -> VehicleCapabilities {
        VehicleCapabilities(
            lock: configuration.hasVerifiedLockDirections,
            sentryControl: configuration.hasVerifiedSentryActions,
            alerts: true
        )
    }
}
