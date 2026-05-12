import Foundation
import UIKit

@MainActor
final class AdminSettingsViewModel: ObservableObject {
    @Published var statusMessage: String = ""
    /// Brief confirmation that a setting was written (presets, print density, etc.).
    @Published var settingsSaveFeedback: String?

    var settings: AppSettings
    var printerManager: BluetoothPrinterManager
    private let queue: PrintJobQueue
    private var settingsFeedbackClearTask: Task<Void, Never>?
    /// Skips duplicate “print density saved” when a preset button changes density in the same update.
    private var suppressPrintDensitySaveFeedback = false

    init(settings: AppSettings, printerManager: BluetoothPrinterManager, queue: PrintJobQueue) {
        self.settings = settings
        self.printerManager = printerManager
        self.queue = queue
    }

    /// Applies a photo preset and shows immediate “saved” feedback (UserDefaults updates via `AppSettings` didSet).
    func applyPhotoPreset(named name: String, apply: () -> Void) {
        suppressPrintDensitySaveFeedback = true
        apply()
        flashSettingsSaved("\(name) · Saved")
        DispatchQueue.main.async { [weak self] in
            self?.suppressPrintDensitySaveFeedback = false
        }
    }

    func onPrintDensityPicked(_ newValue: PrintDensity) {
        guard !suppressPrintDensitySaveFeedback else { return }
        flashSettingsSaved("Print density: \(newValue.menuLabel) · Saved")
    }

    func onPaperWidthPicked(_ newValue: PaperWidth) {
        flashSettingsSaved("Paper: \(newValue.rawValue)mm · Saved")
    }

    func flashSettingsSaved(_ message: String) {
        settingsFeedbackClearTask?.cancel()
        settingsSaveFeedback = message
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.prepare()
        generator.impactOccurred()
        settingsFeedbackClearTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            guard let self, !Task.isCancelled else { return }
            self.settingsSaveFeedback = nil
        }
    }

    func startScan() {
        printerManager.startScan()
        statusMessage = "Scanning for BLE printers..."
    }

    func stopScan() {
        printerManager.stopScan()
        statusMessage = "Scan stopped."
    }

    func connect(to peripheral: PeripheralSelection) {
        printerManager.connect(to: peripheral)
        statusMessage = "Connecting to \(peripheral.name)..."
    }

    func disconnect() {
        printerManager.disconnect()
        statusMessage = "Disconnected."
    }

    var preferredDiscoveredPeripheral: PeripheralSelection? {
        let preferredName = settings.preferredPrinterName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !preferredName.isEmpty else { return nil }
        return printerManager.discoveredPeripherals.first { $0.name.lowercased() == preferredName }
    }

    func connectPreferredIfAvailable() {
        guard let preferred = preferredDiscoveredPeripheral else {
            statusMessage = "Preferred printer not found in current scan."
            return
        }
        connect(to: preferred)
    }

    func printTextOnlyTest() async {
        do {
            let payload = ReceiptTemplate.makeTextOnlyTest(settings: settings)
            try await queue.enqueue {
                try await self.printerManager.send(data: payload)
            }
            statusMessage = "Text test printed."
        } catch {
            printerManager.lastPrintError = error.localizedDescription
            statusMessage = "Print failed."
        }
    }

    func runPrintHealthCheck() async {
        if !printerManager.isChannelReady {
            if let preferred = preferredDiscoveredPeripheral {
                connect(to: preferred)
                statusMessage = "Connecting for health check..."
                for _ in 0..<40 {
                    if printerManager.isChannelReady { break }
                    try? await Task.sleep(nanoseconds: 200_000_000)
                }
            }
        }

        guard printerManager.isChannelReady else {
            statusMessage = "Health check failed: printer channel not ready."
            return
        }

        do {
            var payload = Data()
            payload += EscPosEncoder.initialize()
            payload += EscPosEncoder.alignLeft()
            payload += EscPosEncoder.textLine("HEALTH CHECK OK")
            payload += EscPosEncoder.textLine(Date().formatted(date: .abbreviated, time: .standard))
            payload += EscPosEncoder.feedLines(1)
            try await queue.enqueue {
                try await self.printerManager.send(data: payload)
            }
            statusMessage = "Health check print succeeded."
        } catch {
            printerManager.lastPrintError = error.localizedDescription
            statusMessage = "Health check print failed."
        }
    }

    func printDensityCalibrationTest() async {
        guard printerManager.isChannelReady else {
            statusMessage = "Connect printer before running density test."
            return
        }

        do {
            let sample = makeDensityCalibrationImage(width: settings.paperWidth.printableDots)
            var payload = Data()
            payload += EscPosEncoder.initialize()
            payload += EscPosEncoder.alignCenter()
            payload += EscPosEncoder.textLine("DENSITY CALIBRATION")
            payload += EscPosEncoder.textLine(Date().formatted(date: .abbreviated, time: .shortened))
            payload += EscPosEncoder.feedLines(1)

            for density in PrintDensity.allCases {
                payload += EscPosEncoder.alignLeft()
                payload += EscPosEncoder.textLine("Density: \(density.rawValue.capitalized)")
                payload += try RasterEncoder.prepareImageForPrinting(sample, paperWidth: settings.paperWidth, density: density)
                payload += EscPosEncoder.feedLines(1)
            }

            payload += EscPosEncoder.appendAutoCutIfNeeded(profile: settings.printerProfile, enabled: settings.autoCut)

            try await queue.enqueue {
                try await self.printerManager.send(data: payload)
            }
            statusMessage = "Density calibration printed (Light / Medium / Dark)."
        } catch {
            printerManager.lastPrintError = error.localizedDescription
            statusMessage = "Density calibration failed."
        }
    }

    func printBandingDiagnosticTest() async {
        guard printerManager.isChannelReady else {
            statusMessage = "Connect printer before running banding diagnostic."
            return
        }

        do {
            let sample = makeBandingDiagnosticImage(width: settings.paperWidth.printableDots)
            var payload = Data()
            payload += EscPosEncoder.initialize()
            payload += EscPosEncoder.alignCenter()
            payload += EscPosEncoder.textLine("BANDING DIAGNOSTIC")
            payload += EscPosEncoder.textLine(Date().formatted(date: .abbreviated, time: .shortened))
            payload += EscPosEncoder.feedLines(1)
            payload += EscPosEncoder.alignLeft()
            payload += EscPosEncoder.textLine("Density: \(settings.printDensity.menuLabel)")
            payload += try RasterEncoder.prepareImageForPrinting(sample, paperWidth: settings.paperWidth, density: settings.printDensity)
            payload += EscPosEncoder.feedLines(1)
            payload += EscPosEncoder.appendAutoCutIfNeeded(profile: settings.printerProfile, enabled: settings.autoCut)

            try await queue.enqueue {
                try await self.printerManager.send(data: payload)
            }
            statusMessage = "Banding diagnostic printed."
        } catch {
            printerManager.lastPrintError = error.localizedDescription
            statusMessage = "Banding diagnostic failed."
        }
    }

    private func makeDensityCalibrationImage(width: Int) -> UIImage {
        let imageSize = CGSize(width: width, height: 160)
        let renderer = UIGraphicsImageRenderer(size: imageSize)
        return renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: imageSize))

            // Gradient band to reveal dithering smoothness.
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceGray(),
                colors: [UIColor.black.cgColor, UIColor.white.cgColor] as CFArray,
                locations: [0, 1]
            ) {
                context.cgContext.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 24),
                    end: CGPoint(x: imageSize.width, y: 24),
                    options: []
                )
            }

            // Sharp edges + fine strokes to inspect edge crispness.
            UIColor.black.setStroke()
            context.cgContext.setLineWidth(1)
            context.cgContext.stroke(CGRect(x: 16, y: 52, width: imageSize.width - 32, height: 88))
            for i in 0..<8 {
                let x = 22 + (CGFloat(i) * ((imageSize.width - 44) / 8))
                context.cgContext.move(to: CGPoint(x: x, y: 58))
                context.cgContext.addLine(to: CGPoint(x: x, y: 132))
            }
            context.cgContext.strokePath()

            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 20, weight: .bold),
                .foregroundColor: UIColor.black
            ]
            "STLLSNAPS".draw(at: CGPoint(x: 18, y: 95), withAttributes: attrs)
        }
    }

    private func makeBandingDiagnosticImage(width: Int) -> UIImage {
        let imageSize = CGSize(width: width, height: 500)
        let renderer = UIGraphicsImageRenderer(size: imageSize)
        return renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: imageSize))

            let cg = context.cgContext

            // Full-width black block to expose missing/weak thermal lines clearly.
            UIColor.black.setFill()
            cg.fill(CGRect(x: 0, y: 12, width: imageSize.width, height: 150))

            // Midtone gray block to reveal head energy fluctuations.
            UIColor(white: 0.55, alpha: 1).setFill()
            cg.fill(CGRect(x: 0, y: 176, width: imageSize.width, height: 90))

            // Smooth gradient for tonal continuity checks.
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceGray(),
                colors: [UIColor.black.cgColor, UIColor.white.cgColor] as CFArray,
                locations: [0, 1]
            ) {
                cg.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 316),
                    end: CGPoint(x: imageSize.width, y: 316),
                    options: []
                )
            }

            // Thin horizontal guides: if these break, transport/feed is unstable.
            UIColor.black.setStroke()
            cg.setLineWidth(1)
            let guideTop: CGFloat = 352
            for i in 0..<10 {
                let y = guideTop + CGFloat(i * 10)
                cg.move(to: CGPoint(x: 0, y: y))
                cg.addLine(to: CGPoint(x: imageSize.width, y: y))
            }
            cg.strokePath()
        }
    }
}
