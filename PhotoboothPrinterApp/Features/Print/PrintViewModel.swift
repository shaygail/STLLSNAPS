import Foundation
import UIKit

@MainActor
final class PrintViewModel: ObservableObject {
    @Published var statusMessage: String = ""
    @Published var capturedPhotos: [UIImage] = []

    var settings: AppSettings
    var printerManager: BluetoothPrinterManager
    private let queue: PrintJobQueue

    init(settings: AppSettings, printerManager: BluetoothPrinterManager, queue: PrintJobQueue) {
        self.settings = settings
        self.printerManager = printerManager
        self.queue = queue
    }

    func printTextTest() async {
        do {
            let payload = ReceiptTemplate.makeTextOnlyTest(settings: settings)
            try await queue.enqueue {
                try await self.printerManager.send(data: payload)
            }
            statusMessage = "Text test sent."
        } catch {
            printerManager.lastPrintError = error.localizedDescription
            statusMessage = error.localizedDescription
        }
    }

    func printImageTest() async {
        do {
            let image = makeSampleImage()
            let packet = try ReceiptTemplate.makeImageJob(image: image, settings: settings)
            try await queue.enqueue {
                try await self.printerManager.send(packet: packet)
            }
            statusMessage = "Image test sent."
        } catch {
            printerManager.lastPrintError = error.localizedDescription
            statusMessage = error.localizedDescription
        }
    }

    func setCapturedPhotos(_ photos: [UIImage]) {
        capturedPhotos = photos
    }

    func printCapturedStrip(qrPayload: String? = nil) async -> Bool {
        guard !capturedPhotos.isEmpty else {
            statusMessage = "No captured photos available."
            return false
        }
        do {
            let packet = try ReceiptTemplate.makeBoothStripJob(
                images: capturedPhotos,
                settings: settings,
                qrPayload: qrPayload ?? settings.qrBaseURL
            )
            try await queue.enqueue {
                try await self.printerManager.send(packet: packet)
            }
            statusMessage = "Booth strip sent to printer."
            return true
        } catch {
            printerManager.lastPrintError = error.localizedDescription
            statusMessage = error.localizedDescription
            return false
        }
    }

    private func makeSampleImage() -> UIImage {
        let size = CGSize(width: settings.paperWidth.printableDots, height: 220)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))

            UIColor.black.setFill()
            let rectWidth = size.width / 8
            for i in 0..<8 where i % 2 == 0 {
                context.fill(CGRect(x: CGFloat(i) * rectWidth, y: 40, width: rectWidth, height: 120))
            }

            let text = "STLLSNAPS IMAGE TEST"
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 28),
                .foregroundColor: UIColor.black
            ]
            text.draw(at: CGPoint(x: 12, y: 8), withAttributes: attrs)
        }
    }
}
