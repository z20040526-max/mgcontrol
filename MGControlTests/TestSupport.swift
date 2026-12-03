import Foundation
import XCTest
@testable import MGControl

struct ImmediateTestClock: MGClock {
    let date: Date

    init(date: Date = Date(timeIntervalSince1970: 1_700_000_000)) {
        self.date = date
    }

    func now() -> Date {
        date
    }

    func sleep(for interval: Duration) async throws {
        try Task.checkCancellation()
    }
}

func expectThrows<Value>(
    _ expression: () async throws -> Value,
    file: StaticString = #filePath,
    line: UInt = #line,
    verify: (Error) -> Void = { _ in }
) async {
    do {
        _ = try await expression()
        XCTFail("预期操作抛出错误", file: file, line: line)
    } catch {
        verify(error)
    }
}
