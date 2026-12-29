import XCTest

@MainActor
extension XCUIElement {
    func requireExistence(
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        _ = try XCTUnwrap(
            exists || waitForExistence(timeout: timeout) ? self : nil,
            "Required UI element is unavailable: \(identifier)",
            file: file, line: line
        )
    }

    func waitForLabel(
        _ expected: String,
        timeout: TimeInterval = 20,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        _ = try XCTUnwrap(
            reachesLabel(expected, timeout: timeout) ? true : nil,
            "Timed out waiting for '\(expected)' on \(self). Observed '\(exists ? label : "<missing>")'",
            file: file, line: line
        )
    }

    func reachesLabel(_ expected: String, timeout: TimeInterval = 10) -> Bool {
        if exists && label == expected { return true }
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND label == %@", expected), object: self
        )
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    func requiredLabel(file: StaticString = #filePath, line: UInt = #line) throws -> String {
        try requireExistence(file: file, line: line)
        let value = label
        return try XCTUnwrap(
            value.isEmpty ? nil : value,
            "Required UI element has an empty label: \(identifier)",
            file: file, line: line
        )
    }

    func requiredInt(file: StaticString = #filePath, line: UInt = #line) throws -> Int {
        try XCTUnwrap(
            Int(try requiredLabel(file: file, line: line)),
            "Expected integer label from \(identifier)",
            file: file, line: line
        )
    }
}
