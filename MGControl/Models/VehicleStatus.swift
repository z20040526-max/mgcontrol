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

    var id: String {
        position.rawValue
    }

    var isAbnormal: Bool {
        bar < 2.3 || bar > 2.8
    }
}

struct VehicleStatus: Equatable {
    var batteryLevel: Int = 78
    var rangeKm: Int = 412
    var isCharging: Bool = false
    var isLocked: Bool = true
    var isPoweredOn: Bool = false
    var climateOn: Bool = false
    var targetTemperature: Double = 24
    var indoorTemperature: Double = 33
    var trunkOpen: Bool = false
    var windowFL: Bool = true
    var windowFR: Bool = false
    var windowRL: Bool = false
    var windowRR: Bool = false
    var tirePressures: [TirePressure] = [
        TirePressure(position: .frontLeft, bar: 2.4),
        TirePressure(position: .frontRight, bar: 2.4),
        TirePressure(position: .rearLeft, bar: 2.2),
        TirePressure(position: .rearRight, bar: 2.4)
    ]
    var odometerKm: Int = 12680
    var twelveVolt: Double = 12.4
    var latitude: Double = 31.2304
    var longitude: Double = 121.4737
    var address: String = "上海市黄浦区人民大道 200 号"
    var lastUpdated: Date = Date()
    var isMoving: Bool = false

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var openWindowCount: Int {
        [windowFL, windowFR, windowRL, windowRR].filter { $0 }.count
    }

    var windowSummary: String {
        openWindowCount == 0 ? "全部关闭" : "\(openWindowCount) 扇开启"
    }

    var lowTireCount: Int {
        tirePressures.filter(\.isAbnormal).count
    }
}
