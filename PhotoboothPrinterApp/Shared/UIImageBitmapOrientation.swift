import UIKit

extension UIImage {
    /// Applies `imageOrientation` so pixel data matches `size` (required for `CGContext.draw(cgImage:)` and thermal sampling).
    func normalizedBitmapUIImage() -> UIImage {
        guard imageOrientation != .up else { return self }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
