import CoreImage.CIFilterBuiltins
import Foundation
import UIKit

enum BoothStripComposer {
    static func makeStripImage(
        layout: BoothLayout,
        photos: [UIImage],
        paperWidth: PaperWidth,
        qrPayload: String = "@STLLHAUSCO",
        photoAlpha: CGFloat = 0.92,
        date: Date = .now
    ) -> UIImage {
        let width = paperWidth.printableDots
        let margin: CGFloat = 18
        let contentWidth = CGFloat(width) - (margin * 2)
        let headerHeight: CGFloat = 102
        let footerHeight: CGFloat = 186
        let photoHeight: CGFloat = contentWidth * 0.93
        let verticalGap: CGFloat = 10
        let gridGap: CGFloat = 6
        let gridSquareSide: CGFloat = (contentWidth - gridGap) / 2

        let photoBlockHeight: CGFloat
        switch layout {
        case .classic1: photoBlockHeight = photoHeight
        case .quietTwo: photoBlockHeight = (photoHeight * 2) + verticalGap
        case .quietThree: photoBlockHeight = (photoHeight * 3) + (verticalGap * 2)
        case .quietGrid: photoBlockHeight = (gridSquareSide * 2) + gridGap
        }

        let totalHeight = Int(headerHeight + photoBlockHeight + footerHeight + (margin * 2))
        let size = CGSize(width: width, height: totalHeight)

        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = true
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        return renderer.image { ctx in
            let g = ctx.cgContext
            g.interpolationQuality = .high
            g.setShouldAntialias(true)
            g.setAllowsAntialiasing(true)

            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))

            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 28, weight: .bold),
                .foregroundColor: UIColor.black,
                .paragraphStyle: paragraph
            ]
            let subtitleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 15, weight: .medium),
                .foregroundColor: UIColor.darkGray,
                .paragraphStyle: paragraph
            ]

            NSString(string: "S T L L   S N A P S").draw(in: CGRect(x: margin, y: margin + 4, width: contentWidth, height: 32), withAttributes: titleAttrs)
            NSString(string: "capture the moment, keep the").draw(in: CGRect(x: margin, y: margin + 36, width: contentWidth, height: 18), withAttributes: subtitleAttrs)
            NSString(string: "memory.").draw(in: CGRect(x: margin, y: margin + 54, width: contentWidth, height: 18), withAttributes: subtitleAttrs)

            let photoOriginY = margin + headerHeight
            drawPhotos(
                layout: layout,
                photos: photos,
                photoAlpha: photoAlpha,
                in: CGRect(x: margin, y: photoOriginY, width: contentWidth, height: photoBlockHeight),
                context: g
            )

            let footerY = photoOriginY + photoBlockHeight + 12

            ctx.cgContext.setStrokeColor(UIColor.black.withAlphaComponent(0.55).cgColor)
            ctx.cgContext.stroke(CGRect(x: margin - 2, y: footerY, width: contentWidth + 4, height: 0.7))

            if let qr = qrImage(from: qrPayload) {
                qr.draw(in: CGRect(x: margin + 2, y: footerY + 17, width: 46, height: 46))
            }

            let rightAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 18, weight: .semibold),
                .foregroundColor: UIColor.black
            ]
            let smallRightAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 14.5, weight: .regular),
                .foregroundColor: UIColor.darkGray.withAlphaComponent(0.78)
            ]

            let dateText = date.formatted(.dateTime.weekday(.wide)).uppercased() + ", " +
                date.formatted(.dateTime.day()) + " " +
                date.formatted(.dateTime.month(.wide)).uppercased() + " " +
                date.formatted(.dateTime.year())
            let timeText = date.formatted(.dateTime.hour(.defaultDigits(amPM: .abbreviated)).minute()).lowercased()
            let rightX = CGFloat(width) - margin - 210
            let rightParagraph = NSMutableParagraphStyle()
            rightParagraph.alignment = .right
            let rightAlignedAttrs = rightAttrs.merging([.paragraphStyle: rightParagraph]) { _, new in new }
            let rightAlignedSmallAttrs = smallRightAttrs.merging([.paragraphStyle: rightParagraph]) { _, new in new }

            NSString(string: dateText).draw(in: CGRect(x: rightX, y: footerY + 8, width: 204, height: 22), withAttributes: rightAlignedAttrs)
            NSString(string: timeText).draw(in: CGRect(x: rightX, y: footerY + 30, width: 204, height: 20), withAttributes: rightAlignedAttrs)
            NSString(string: "New Plymouth, NZ").draw(in: CGRect(x: rightX, y: footerY + 51, width: 204, height: 17), withAttributes: rightAlignedSmallAttrs)
            NSString(string: "STLL HAUS MARKET MOMENT").draw(in: CGRect(x: rightX, y: footerY + 68, width: 204, height: 17), withAttributes: rightAlignedSmallAttrs)

            let secondRuleY = footerY + 98
            ctx.cgContext.stroke(CGRect(x: margin - 2, y: secondRuleY, width: contentWidth + 4, height: 0.7))

            let footerCenter = NSMutableParagraphStyle()
            footerCenter.alignment = .center
            let footerAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 17, weight: .medium),
                .foregroundColor: UIColor.black,
                .paragraphStyle: footerCenter
            ]
            NSString(string: "quiet sips, slow moments").draw(in: CGRect(x: margin, y: secondRuleY + 16, width: contentWidth, height: 18), withAttributes: footerAttrs)
            NSString(string: "@STLLHAUSCO").draw(in: CGRect(x: margin, y: secondRuleY + 40, width: contentWidth, height: 18), withAttributes: footerAttrs)
            ctx.cgContext.stroke(CGRect(x: (CGFloat(width) / 2) - 24, y: secondRuleY + 70, width: 48, height: 0.7))
        }
    }

    private static func drawPhotos(layout: BoothLayout, photos: [UIImage], photoAlpha: CGFloat, in rect: CGRect, context: CGContext) {
        func drawImage(_ img: UIImage?, in frame: CGRect) {
            let image = img ?? placeholder(frame.size)
            let cardRect = frame.insetBy(dx: 1.5, dy: 1.5)
            context.setFillColor(UIColor.white.cgColor)
            context.fill(cardRect)
            context.setStrokeColor(UIColor.black.withAlphaComponent(0.08).cgColor)
            context.setLineWidth(1)
            context.stroke(cardRect)

            let imageRect = cardRect.insetBy(dx: 6, dy: 6)
            context.saveGState()
            context.addRect(imageRect)
            context.clip()
            context.interpolationQuality = .high
            context.setAlpha(photoAlpha)
            drawPhotoBitmap(image, in: imageRect, context: context)
            context.restoreGState()
        }

        let defaultGap: CGFloat = 10
        let gridGap: CGFloat = 6
        switch layout {
        case .classic1:
            drawImage(photos[safe: 0], in: rect)
        case .quietTwo:
            let h = (rect.height - defaultGap) / 2
            drawImage(photos[safe: 0], in: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: h))
            drawImage(photos[safe: 1], in: CGRect(x: rect.minX, y: rect.minY + h + defaultGap, width: rect.width, height: h))
        case .quietThree:
            let h = (rect.height - (defaultGap * 2)) / 3
            for i in 0..<3 {
                drawImage(photos[safe: i], in: CGRect(x: rect.minX, y: rect.minY + CGFloat(i) * (h + defaultGap), width: rect.width, height: h))
            }
        case .quietGrid:
            let w = (rect.width - gridGap) / 2
            let h = (rect.height - gridGap) / 2
            drawImage(photos[safe: 0], in: CGRect(x: rect.minX, y: rect.minY, width: w, height: h))
            drawImage(photos[safe: 1], in: CGRect(x: rect.minX + w + gridGap, y: rect.minY, width: w, height: h))
            drawImage(photos[safe: 2], in: CGRect(x: rect.minX, y: rect.minY + h + gridGap, width: w, height: h))
            drawImage(photos[safe: 3], in: CGRect(x: rect.minX + w + gridGap, y: rect.minY + h + gridGap, width: w, height: h))
        }
    }

    /// Aspect-fill without stretch; normalizes camera orientation then uses `UIImage.draw` so preview and print match.
    private static func drawPhotoBitmap(_ image: UIImage, in clipRect: CGRect, context: CGContext) {
        let clip = clipRect.integral
        guard clip.width >= 2, clip.height >= 2 else { return }
        let oriented = image.normalizedBitmapUIImage()
        let drawRect = integralAspectFill(imageSize: oriented.size, in: clip)
        context.interpolationQuality = .high
        UIGraphicsPushContext(context)
        oriented.draw(in: drawRect)
        UIGraphicsPopContext()
    }

    private static func integralAspectFill(imageSize: CGSize, in bounds: CGRect) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return bounds.integral }
        let scale = max(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let width = (imageSize.width * scale).rounded()
        let height = (imageSize.height * scale).rounded()
        let x = (bounds.midX - width / 2).rounded()
        let y = (bounds.midY - height / 2).rounded()
        return CGRect(x: x, y: y, width: max(1, width), height: max(1, height))
    }

    private static func placeholder(_ size: CGSize) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            UIColor(white: 0.93, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
        }
    }

    private static func qrImage(from text: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 6, y: 6)),
              let cg = context.createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
