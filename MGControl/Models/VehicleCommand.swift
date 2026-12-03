import Foundation

enum VehicleCommand {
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
}
