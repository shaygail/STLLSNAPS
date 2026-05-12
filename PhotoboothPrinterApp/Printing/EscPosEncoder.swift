import Foundation

enum EscPosEncoder {
    static func initialize() -> Data { Data([0x1B, 0x40]) } // ESC @

    static func alignLeft() -> Data { Data([0x1B, 0x61, 0x00]) } // ESC a 0

    static func alignCenter() -> Data { Data([0x1B, 0x61, 0x01]) } // ESC a 1

    static func textLine(_ text: String) -> Data {
        let line = (text + "\n").data(using: .utf8) ?? Data()
        return line
    }

    static func dashedRule(columns: Int = 32) -> Data {
        textLine(String(repeating: "-", count: max(1, columns)))
    }

    static func feedLines(_ count: Int) -> Data {
        Data(repeating: 0x0A, count: max(0, count))
    }

    static func dotFeed(_ dots: UInt8) -> Data { Data([0x1B, 0x4A, dots]) } // ESC J

    static func printDensity(_ density: PrintDensity) -> Data {
        // DC2 # n (widely supported on low-cost thermal printers).
        Data([0x12, 0x23, density.escPosLevel])
    }

    static func cutFull() -> Data { Data([0x1D, 0x56, 0x00]) } // GS V 0

    static func cutPartial() -> Data { Data([0x1D, 0x56, 0x01]) } // GS V 1

    static func cutFallbackA() -> Data { Data([0x1D, 0x56, 0x41, 0x00]) } // GS V A n

    static func cutFallbackB() -> Data { Data([0x1D, 0x56, 0x42, 0x00]) } // GS V B n

    static func appendAutoCutIfNeeded(profile: PrinterProfile, enabled: Bool) -> Data {
        guard enabled, profile.supportsAutoCut else { return Data() }
        // One feed burst, then exactly one GS V full-cut command (0x1D 0x56 0x00). Extra dot feeds / trailing
        // feeds can cause some firmwares to advance or cut more than once.
        var payload = Data()
        payload += feedLines(4)
        payload += cutFull()
        return payload
    }
}
