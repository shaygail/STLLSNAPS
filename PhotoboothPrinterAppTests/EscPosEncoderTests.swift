import XCTest
@testable import PhotoboothPrinterApp

final class EscPosEncoderTests: XCTestCase {
    func testInitializeBytes() {
        XCTAssertEqual(EscPosEncoder.initialize(), Data([0x1B, 0x40]))
    }

    func testAlignCommands() {
        XCTAssertEqual(EscPosEncoder.alignLeft(), Data([0x1B, 0x61, 0x00]))
        XCTAssertEqual(EscPosEncoder.alignCenter(), Data([0x1B, 0x61, 0x01]))
    }

    func testDashedRuleAndFeedLines() {
        let rule = EscPosEncoder.dashedRule(columns: 4)
        XCTAssertEqual(String(data: rule, encoding: .utf8), "----\n")
        XCTAssertEqual(EscPosEncoder.feedLines(3), Data([0x0A, 0x0A, 0x0A]))
    }

    func testAutoCutRespectsProfile() {
        let supported = EscPosEncoder.appendAutoCutIfNeeded(profile: .pos8360L, enabled: true)
        XCTAssertFalse(supported.isEmpty)
        XCTAssertTrue(supported.contains(EscPosEncoder.cutFull()))
        XCTAssertFalse(supported.contains(EscPosEncoder.cutPartial()))
        XCTAssertFalse(supported.contains(EscPosEncoder.cutFallbackA()))
        XCTAssertFalse(supported.contains(EscPosEncoder.cutFallbackB()))

        let disabled = EscPosEncoder.appendAutoCutIfNeeded(profile: .pos8360L, enabled: false)
        XCTAssertTrue(disabled.isEmpty)
    }

    func testPrintDensityCommand() {
        XCTAssertEqual(EscPosEncoder.printDensity(.ultraLight), Data([0x12, 0x23, 0]))
        XCTAssertEqual(EscPosEncoder.printDensity(.light), Data([0x12, 0x23, 8]))
        XCTAssertEqual(EscPosEncoder.printDensity(.medium), Data([0x12, 0x23, 20]))
        XCTAssertEqual(EscPosEncoder.printDensity(.dark), Data([0x12, 0x23, 70]))
    }
}
