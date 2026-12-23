@testable import MacHub
import XCTest

final class TopMemoryReaderTests: XCTestCase {
    private let output = """
    Processes: 620 total, 3 running, 617 sleeping, 3120 threads
    PhysMem: 15G used (2100M wired, 4G compressor), 400M unused.

    PID    MEM   COMMAND
    13862  830M  Claude Helper (R
    386    1.5G+ WindowServer
    28843  2048K 2.1.0
    """

    func testParsesRowsAfterHeaderInOrder() {
        let processes = TopMemoryReader.parse(output) { _ in nil }
        XCTAssertEqual(processes.map(\.id), [13862, 386, 28843])
        XCTAssertEqual(processes.map(\.bytes), [870_318_080, 1_610_612_736, 2_097_152])
        XCTAssertEqual(processes[0].name, "Claude Helper (R")
    }

    func testUsesFullNameOnlyWhenPathMatchesCommand() {
        let paths: [pid_t: String] = [
            13862: "/Applications/Claude.app/Contents/Frameworks/Claude Helper (Renderer).app/Contents/MacOS/Claude Helper (Renderer)",
            386: "/usr/bin/other",
        ]
        let processes = TopMemoryReader.parse(output) { paths[$0] }
        XCTAssertEqual(processes[0].name, "Claude Helper (Renderer)")
        XCTAssertEqual(processes[0].iconPath, "/Applications/Claude.app")
        XCTAssertEqual(processes[1].name, "WindowServer")
        XCTAssertEqual(processes[1].iconPath, "/usr/bin/other")
    }

    func testRejectsUnreadableOutput() {
        XCTAssertTrue(TopMemoryReader.parse("").isEmpty)
        XCTAssertTrue(TopMemoryReader.parse("PID MEM COMMAND\nabc 1M x\n12 N/A y").isEmpty)
    }

    /// อ่านจากเครื่องจริง: ได้ครบจำนวน และเรียงมาก → น้อย
    func testReadsLiveProcesses() async throws {
        let result = await TopMemoryReader.read(count: 5)
        let processes = try XCTUnwrap(result)
        XCTAssertEqual(processes.count, 5)
        XCTAssertEqual(processes.map(\.bytes), processes.map(\.bytes).sorted(by: >))
    }
}
