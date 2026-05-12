import CoreGraphics
import Foundation
import UIKit

enum RasterEncoder {
    static func gsV0Header(widthBytes: Int, height: Int) -> Data {
        let xL = UInt8(widthBytes & 0xFF)
        let xH = UInt8((widthBytes >> 8) & 0xFF)
        let yL = UInt8(height & 0xFF)
        let yH = UInt8((height >> 8) & 0xFF)
        return Data([0x1D, 0x76, 0x30, 0x00, xL, xH, yL, yH])
    }

    static func rasterData(from image: UIImage, targetWidthDots: Int) throws -> Data {
        let width = max(8, targetWidthDots - (targetWidthDots % 8))
        let packed = try prepareMonochromeBody(from: image, targetWidthDots: width, density: .medium)
        let widthBytes = packed.width / 8
        var data = Data()
        appendMonolithicGSv0Raster(to: &data, widthBytes: widthBytes, fullBody: packed.body, totalHeight: packed.height)
        return data
    }

    static func prepareImageForPrinting(_ image: UIImage, paperWidth: PaperWidth, density: PrintDensity) throws -> Data {
        try prepareImageForPrintingDetailed(image, paperWidth: paperWidth, density: density).escData
    }

    /// ESC/POS raster: density + one monolithic `GS v 0` block (full bitmap height).
    static func prepareImageForPrintingDetailed(_ image: UIImage, paperWidth: PaperWidth, density: PrintDensity) throws -> PreparedRasterEscPos {
        let targetWidth = paperWidth.printableDots
        let packed = try prepareMonochromeBody(from: image, targetWidthDots: targetWidth, density: density)
        let widthBytes = packed.width / 8
        var payload = Data()
        payload += EscPosEncoder.printDensity(density)
        appendMonolithicGSv0Raster(to: &payload, widthBytes: widthBytes, fullBody: packed.body, totalHeight: packed.height)
        return PreparedRasterEscPos(
            escData: payload,
            bitmapBodyByteOffset: 3 + 8,
            bytesPerRow: widthBytes,
            bitmapBodyLength: packed.body.count
        )
    }

    /// Appends a single `GS v 0` raster for the full bitmap (one transfer, no band seams in firmware).
    private static func appendMonolithicGSv0Raster(to payload: inout Data, widthBytes: Int, fullBody: Data, totalHeight: Int) {
        let rowBytes = widthBytes
        guard totalHeight > 0, rowBytes > 0, fullBody.count == totalHeight * rowBytes else { return }
        payload += gsV0Header(widthBytes: widthBytes, height: totalHeight)
        payload += fullBody
    }

    struct PreparedRasterEscPos: Sendable {
        /// Density + GS v0 header + packed bitmap.
        let escData: Data
        /// Index in `escData` of first packed raster byte (after `DC2 #` + `GS v 0` header).
        let bitmapBodyByteOffset: Int
        let bytesPerRow: Int
        let bitmapBodyLength: Int
    }

    private static func prepareMonochromeBody(from image: UIImage, targetWidthDots: Int, density: PrintDensity) throws -> (width: Int, height: Int, body: Data) {
        let oriented = image.normalizedBitmapUIImage()
        guard let cgImage = oriented.cgImage else { throw AppError.invalidPayload }
        let width = max(8, targetWidthDots - (targetWidthDots % 8))
        let scale = CGFloat(width) / CGFloat(cgImage.width)
        let height = max(1, Int(CGFloat(cgImage.height) * scale))
        let widthBytes = width / 8

        enum SupersampleMode {
            case none
            case vertical2x
            case grid2x2
        }
        // 2×2 downsampling kills scaler banding best; fall back to 2× vertical, then 1:1.
        let maxBytesBudget = 7_500_000
        let mode: SupersampleMode
        if height >= 2, width * height * 4 <= maxBytesBudget {
            mode = .grid2x2
        } else if height >= 4, height * 2 <= 6400 {
            mode = .vertical2x
        } else {
            mode = .none
        }

        let renderW: Int
        let renderH: Int
        switch mode {
        case .none:
            renderW = width
            renderH = height
        case .vertical2x:
            renderW = width
            renderH = height * 2
        case .grid2x2:
            renderW = width * 2
            renderH = height * 2
        }

        let bytesPerRow = max(renderW, ((renderW + 15) / 16) * 16)

        guard let context = CGContext(
            data: nil,
            width: renderW,
            height: renderH,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else {
            throw AppError.invalidPayload
        }

        context.interpolationQuality = .high
        // Core Graphics default origin is bottom-left; flip so row 0 matches top-of-image / paper feed on most drivers.
        context.translateBy(x: 0, y: CGFloat(renderH))
        context.scaleBy(x: 1, y: -1)
        context.draw(
            cgImage,
            in: CGRect(x: 0, y: 0, width: CGFloat(renderW), height: CGFloat(renderH))
        )

        guard let pixelBuffer = context.data else { throw AppError.invalidPayload }
        let rowStride = context.bytesPerRow
        guard rowStride >= renderW else { throw AppError.invalidPayload }
        let source = pixelBuffer.bindMemory(to: UInt8.self, capacity: rowStride * renderH)

        var working = [Float](repeating: 0, count: width * height)
        switch mode {
        case .none:
            for y in 0..<height {
                let row = y * rowStride
                for x in 0..<width {
                    working[y * width + x] = Float(source[row + x]) / 255.0
                }
            }
        case .vertical2x:
            for y in 0..<height {
                let r0 = (y * 2) * rowStride
                let r1 = (y * 2 + 1) * rowStride
                for x in 0..<width {
                    let sum = Int(source[r0 + x]) + Int(source[r1 + x])
                    working[y * width + x] = Float(sum) / (2.0 * 255.0)
                }
            }
        case .grid2x2:
            for y in 0..<height {
                let y0 = y * 2
                let rTop = y0 * rowStride
                let rBot = (y0 + 1) * rowStride
                for x in 0..<width {
                    let x0 = x * 2
                    let sum = Int(source[rTop + x0]) + Int(source[rTop + x0 + 1]) +
                        Int(source[rBot + x0]) + Int(source[rBot + x0 + 1])
                    working[y * width + x] = Float(sum) / (4.0 * 255.0)
                }
            }
        }

        applyLightCrossSmooth(&working, width: width, height: height, mix: 0.22)
        applyContrastCurve(&working, density: density)
        applyUnsharpMask(&working, width: width, height: height, amount: density.sharpenAmount)
        let band = density.antiBandingStrength
        applyVerticalAntiBanding(&working, width: width, height: height, strength: band)
        applyVerticalAntiBanding(&working, width: width, height: height, strength: min(0.42, band * 0.52))

        let body = packedBody(
            from: working,
            width: width,
            height: height,
            widthBytes: widthBytes,
            density: density
        )
        return (width, height, body)
    }

    private static func packedBody(
        from grayscale: [Float],
        width: Int,
        height: Int,
        widthBytes: Int,
        density: PrintDensity
    ) -> Data {
        floydSteinbergPackedBody(
            from: grayscale,
            width: width,
            height: height,
            widthBytes: widthBytes,
            threshold: density.floydQuantizeThreshold
        )
    }

    /// Mild horizontal+vertical cross average before tone curve; breaks row-locked scaler streaks into dither.
    private static func applyLightCrossSmooth(_ pixels: inout [Float], width: Int, height: Int, mix: Float) {
        guard width > 2, height > 2 else { return }
        let m = min(0.38, max(0, mix))
        var out = pixels
        func sx(_ x: Int, _ y: Int, _ dx: Int) -> Float {
            let xx = min(width - 1, max(0, x + dx))
            return pixels[y * width + xx]
        }
        func sy(_ x: Int, _ y: Int, _ dy: Int) -> Float {
            let yy = min(height - 1, max(0, y + dy))
            return pixels[yy * width + x]
        }
        for y in 0..<height {
            for x in 0..<width {
                let c = pixels[y * width + x]
                let horiz = (sx(x, y, -1) + c + sx(x, y, 1)) / 3
                let vert = (sy(x, y, -1) + c + sy(x, y, 1)) / 3
                let crossed = (horiz + vert) * 0.5
                out[y * width + x] = (c * (1 - m)) + (crossed * m)
            }
        }
        pixels = out
    }

    private static func applyContrastCurve(_ pixels: inout [Float], density: PrintDensity) {
        for i in pixels.indices {
            let x = min(1, max(0, pixels[i]))
            let gammaAdjusted = pow(x, density.gamma)
            // Gentle S-curve to deepen blacks and protect highlights.
            let sCurve = gammaAdjusted * gammaAdjusted * (3 - 2 * gammaAdjusted)
            let contrast = ((sCurve - 0.5) * density.contrastScale) + 0.5
            var lifted = contrast + density.exposureLift
            if let toe = density.shadowToeLift, lifted < 0.55 {
                // Keeps hair and clothing off solid black on 1-bit thermal.
                lifted += toe * (0.55 - lifted)
            }
            pixels[i] = min(1, max(0, lifted))
        }
    }

    private static func applyUnsharpMask(_ pixels: inout [Float], width: Int, height: Int, amount: Float) {
        guard amount > 0.001, width > 2, height > 2 else { return }
        var blurred = pixels
        let kernel: [Float] = [
            1, 2, 1,
            2, 4, 2,
            1, 2, 1
        ]
        let divisor: Float = 16

        for y in 1..<(height - 1) {
            for x in 1..<(width - 1) {
                var sum: Float = 0
                var k = 0
                for ky in -1...1 {
                    for kx in -1...1 {
                        let idx = (y + ky) * width + (x + kx)
                        sum += pixels[idx] * kernel[k]
                        k += 1
                    }
                }
                blurred[y * width + x] = sum / divisor
            }
        }

        for i in pixels.indices {
            let sharpened = pixels[i] + amount * (pixels[i] - blurred[i])
            pixels[i] = min(1, max(0, sharpened))
        }
    }

    /// Edge-clamped 5-tap vertical blur (paper feed direction) to soften horizontal banding from dither + print head.
    private static func applyVerticalAntiBanding(_ pixels: inout [Float], width: Int, height: Int, strength: Float) {
        guard width > 0, height > 1, strength > 0 else { return }
        let mix = min(1, max(0, strength))
        var out = pixels
        func sample(_ x: Int, _ y: Int) -> Float {
            let yy = min(height - 1, max(0, y))
            return pixels[yy * width + x]
        }
        let w0: Float = 0.06
        let w1: Float = 0.19
        let wc: Float = 0.50
        for y in 0..<height {
            for x in 0..<width {
                let idx = y * width + x
                let curr = pixels[idx]
                let smoothed =
                    w0 * sample(x, y - 2) +
                    w1 * sample(x, y - 1) +
                    wc * curr +
                    w1 * sample(x, y + 1) +
                    w0 * sample(x, y + 2)
                out[idx] = (curr * (1 - mix)) + (smoothed * mix)
            }
        }
        pixels = out
    }

    private static func floydSteinbergPackedBody(
        from grayscale: [Float],
        width: Int,
        height: Int,
        widthBytes: Int,
        threshold: Float
    ) -> Data {
        var errorBuffer = grayscale
        var body = Data(capacity: widthBytes * height)

        for y in 0..<height {
            var rowPacked = [UInt8](repeating: 0, count: widthBytes)
            let scanLeftToRight = y % 2 == 0
            let xRange = scanLeftToRight ? Array(0..<width) : Array((0..<width).reversed())
            for x in xRange {
                let idx = y * width + x
                let oldValue = errorBuffer[idx]
                let newValue: Float = oldValue < threshold ? 0 : 1
                let quantError = oldValue - newValue

                if newValue == 0 {
                    let bit = x % 8
                    rowPacked[x / 8] |= (0x80 >> bit)
                }

                guard y + 1 < height else { continue }
                let below = idx + width
                let e = quantError
                if scanLeftToRight {
                    if x + 1 < width {
                        errorBuffer[idx + 1] = clamp(errorBuffer[idx + 1] + e * (7.0 / 16.0))
                    }
                    if x > 0 {
                        errorBuffer[below - 1] = clamp(errorBuffer[below - 1] + e * (3.0 / 16.0))
                    }
                    errorBuffer[below] = clamp(errorBuffer[below] + e * (5.0 / 16.0))
                    if x + 1 < width {
                        errorBuffer[below + 1] = clamp(errorBuffer[below + 1] + e * (1.0 / 16.0))
                    }
                } else {
                    if x > 0 {
                        errorBuffer[idx - 1] = clamp(errorBuffer[idx - 1] + e * (7.0 / 16.0))
                    }
                    if x + 1 < width {
                        errorBuffer[below + 1] = clamp(errorBuffer[below + 1] + e * (3.0 / 16.0))
                    }
                    errorBuffer[below] = clamp(errorBuffer[below] + e * (5.0 / 16.0))
                    if x > 0 {
                        errorBuffer[below - 1] = clamp(errorBuffer[below - 1] + e * (1.0 / 16.0))
                    }
                }
            }
            body.append(contentsOf: rowPacked)
        }

        return body
    }

    private static func clamp(_ value: Float) -> Float {
        min(1, max(0, value))
    }
}

extension RasterEncoder.PreparedRasterEscPos {
    /// `rasterEscPayloadStart` is the index in the full print job where `escData` was appended.
    func rasterRowSendAlignment(rasterEscPayloadStart: Int) -> RasterRowSendAlignment {
        RasterRowSendAlignment(
            bitmapBodyStart: rasterEscPayloadStart + bitmapBodyByteOffset,
            bitmapByteCount: bitmapBodyLength,
            bytesPerRow: bytesPerRow
        )
    }
}
