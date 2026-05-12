import Foundation
import UIKit

enum ReceiptTemplate {
    @MainActor
    static func makeTextOnlyTest(settings: AppSettings) -> Data {
        var payload = Data()
        payload += EscPosEncoder.initialize()
        payload += EscPosEncoder.alignCenter()
        payload += EscPosEncoder.textLine("STLLSNAPS TEST RECEIPT")
        payload += EscPosEncoder.dashedRule(columns: settings.paperWidth == .mm80 ? 48 : 32)
        payload += EscPosEncoder.alignLeft()
        payload += EscPosEncoder.textLine("Profile: \(settings.printerProfile.rawValue)")
        payload += EscPosEncoder.textLine("Paper: \(settings.paperWidth.rawValue)mm")
        payload += EscPosEncoder.textLine("Date: \(Date().formatted(date: .abbreviated, time: .standard))")
        payload += EscPosEncoder.feedLines(1)
        payload += EscPosEncoder.textLine(settings.footerLine1)
        payload += EscPosEncoder.textLine(settings.footerLine2)
        payload += EscPosEncoder.appendAutoCutIfNeeded(profile: settings.printerProfile, enabled: settings.autoCut)
        return payload
    }

    @MainActor
    static func makeImageJob(image: UIImage, settings: AppSettings) throws -> ImagePrintPacket {
        let prep = try RasterEncoder.prepareImageForPrintingDetailed(
            image,
            paperWidth: settings.paperWidth,
            density: settings.printDensity
        )
        var payload = Data()
        payload += EscPosEncoder.initialize()
        payload += EscPosEncoder.alignCenter()
        let rasterInsert = payload.count
        payload += prep.escData
        let rowAlign = prep.rasterRowSendAlignment(rasterEscPayloadStart: rasterInsert)
        if settings.autoCut {
            payload += EscPosEncoder.appendAutoCutIfNeeded(profile: settings.printerProfile, enabled: true)
        } else {
            payload += EscPosEncoder.feedLines(2)
        }
        return ImagePrintPacket(data: payload, rasterRowAlignment: rowAlign)
    }

    @MainActor
    static func makeBoothStripJob(images: [UIImage], settings: AppSettings, qrPayload: String) throws -> ImagePrintPacket {
        let strip = BoothStripComposer.makeStripImage(
            layout: settings.selectedLayout,
            photos: images,
            paperWidth: settings.paperWidth,
            qrPayload: qrPayload,
            photoAlpha: CGFloat(settings.photoLightness)
        )
        return try makeImageJob(image: strip, settings: settings)
    }
}
