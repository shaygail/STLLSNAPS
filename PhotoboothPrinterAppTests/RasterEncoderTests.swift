import XCTest
import UIKit
@testable import PhotoboothPrinterApp

final class RasterEncoderTests: XCTestCase {
    func testPrepareImageForPrintingPrefixesDensityAndRasterHeader() throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 60))
        let image = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 120, height: 60))
            UIColor.black.setFill()
            ctx.fill(CGRect(x: 10, y: 10, width: 100, height: 40))
        }

        let data = try RasterEncoder.prepareImageForPrinting(image, paperWidth: .mm80, density: .medium)
        XCTAssertGreaterThan(data.count, 12)
        XCTAssertEqual(Array(data.prefix(3)), [0x12, 0x23, 20])
        XCTAssertEqual(Array(data[3..<11]), [0x1D, 0x76, 0x30, 0x00, 72, 0x00, 32, 0x01])
    }

    func testGSV0HeaderEncoding() {
        let header = RasterEncoder.gsV0Header(widthBytes: 48, height: 200)
        XCTAssertEqual(header, Data([0x1D, 0x76, 0x30, 0x00, 0x30, 0x00, 0xC8, 0x00]))
    }
}
