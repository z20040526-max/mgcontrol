import Foundation
import XCTest
@testable import MGControl

final class ZOneVehicleParserTests: XCTestCase {
    private let parser = ZOneVehicleParser()

    func testStatusMapsFictionalTelemetry() throws {
        let telemetry = """
        {
          "IsConnected": 1,
          "bmsPackSOCDsp": "78.4",
          "rmnDrvngDist": 3212,
          "bmsChrgSts": 1,
          "vehLckSts": 3,
          "sysPwrMd": 0,
          "rmtACSts": 1,
          "acAPPDrvrTemDspCmd": "22.5",
          "acInCarTem": 27.5,
          "bntOpenSts": 1,
          "flWndOpenSts": 0,
          "frWndOpenSts": 1,
          "rlWndOpenSts": 255,
          "rrWndOpenSts": 2,
          "flTirePrs": "240",
          "frTirePrs": 241,
          "rlTirePrs": "239",
          "rrTirePrs": 242,
          "vehOdo": "12345.6",
          "latitude": 31230400,
          "longitude": 121473700,
          "UpdateTime": 1700000000000
        }
        """

        let status = try parser.status(from: responseData(telemetry))

        XCTAssertEqual(status.isOnline, true)
        XCTAssertEqual(status.batteryLevel, 78)
        XCTAssertEqual(status.rangeKm, 321)
        XCTAssertEqual(status.isCharging, true)
        XCTAssertEqual(status.isLocked, true)
        XCTAssertEqual(status.isPoweredOn, false)
        XCTAssertEqual(status.climateOn, true)
        XCTAssertEqual(status.targetTemperature, 22.5)
        XCTAssertEqual(status.indoorTemperature, 27.5)
        XCTAssertEqual(status.trunkOpen, true)
        XCTAssertEqual(status.windowFL, false)
        XCTAssertEqual(status.windowFR, true)
        XCTAssertNil(status.windowRL)
        XCTAssertEqual(status.windowRR, true)
        XCTAssertEqual(status.odometerKm, 12346)
        XCTAssertEqual(status.latitude ?? -1, 31.2304, accuracy: 0.000_001)
        XCTAssertEqual(status.longitude ?? -1, 121.4737, accuracy: 0.000_001)
        XCTAssertEqual(status.lastUpdated, Date(timeIntervalSince1970: 1_700_000_000))

        XCTAssertEqual(status.tirePressures.count, 4)
        let expectedTireIDs = ["左前", "右前", "左后", "右后"]
        let expectedPressures = [2.4, 2.41, 2.39, 2.42]
        for (index, tire) in status.tirePressures.enumerated() {
            XCTAssertEqual(tire.id, expectedTireIDs[index])
            XCTAssertEqual(tire.bar, expectedPressures[index], accuracy: 0.000_001)
        }
    }

    func testStatusPreservesBaseForMissingOrUnknownFields() throws {
        let tires = [
            TirePressure(position: .frontLeft, bar: 2.4),
            TirePressure(position: .frontRight, bar: 2.4),
            TirePressure(position: .rearLeft, bar: 2.4),
            TirePressure(position: .rearRight, bar: 2.4)
        ]
        let base = VehicleStatus(
            batteryLevel: 66,
            rangeKm: 222,
            isCharging: true,
            isLocked: true,
            isPoweredOn: true,
            climateOn: true,
            targetTemperature: 21,
            indoorTemperature: 23,
            trunkOpen: false,
            windowFL: false,
            windowFR: true,
            windowRL: false,
            windowRR: true,
            tirePressures: tires,
            odometerKm: 888,
            twelveVolt: 12.6,
            latitude: 10,
            longitude: 20,
            address: "虚构地址",
            lastUpdated: Date(timeIntervalSince1970: 1234),
            isMoving: false,
            powerKeepOnRunning: true,
            petModeRunning: false,
            sentryModeStatus: 1,
            sentryModeActiveStatus: 2,
            isOnline: true
        )
        let unknownValues = """
        {
          "bmsChrgSts": 9,
          "vehLckSts": 1,
          "sysPwrMd": 9,
          "rmtACSts": 9,
          "bntOpenSts": 255,
          "flWndOpenSts": 255,
          "frWndOpenSts": 255,
          "rlWndOpenSts": 255,
          "rrWndOpenSts": 255,
          "flTirePrs": 0,
          "frTirePrs": 0,
          "rlTirePrs": 0,
          "rrTirePrs": 0,
          "latitude": 91000000000,
          "longitude": 181000000000,
          "futureUnknownField": "虚构值"
        }
        """

        XCTAssertEqual(try parser.status(from: responseData("{}"), updating: base), base)
        XCTAssertEqual(try parser.status(from: responseData(unknownValues), updating: base), base)
    }

    func testControlResultMapsPendingSuccessAndFailure() throws {
        let pending = try parser.controlResult(from: responseData("""
        {
          "eventId": 101,
          "status": {
            "controlResult": { "state": -1 }
          }
        }
        """))
        let succeeded = try parser.controlResult(from: responseData("""
        {
          "eventId": 102,
          "status": {
            "controlResult": { "state": 0, "errorCode": 0 }
          }
        }
        """))
        let failed = try parser.controlResult(from: responseData("""
        {
          "eventId": 103,
          "status": {
            "controlResult": {
              "state": 0,
              "errorCode": 9001,
              "message": "虚构拒绝原因"
            }
          }
        }
        """))

        XCTAssertEqual(pending.executionState, .pending)
        XCTAssertEqual(succeeded.executionState, .succeeded)
        XCTAssertEqual(failed.executionState, .failed(message: "虚构拒绝原因"))
    }

    func testControlResultWithoutControlCheckIsUnknown() throws {
        let result = try parser.controlResult(from: responseData("""
        {
          "eventId": 104,
          "status": {}
        }
        """))

        XCTAssertEqual(result.executionState, .unknown)
    }

    private func responseData(_ data: String) -> Data {
        let json = #"{"code":200,"message":"虚构响应","data":\#(data)}"#
        return Data(json.utf8)
    }
}
