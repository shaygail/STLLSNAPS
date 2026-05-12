import Foundation

/// BLE image sends use this so each write spans whole raster rows inside the bitmap body.
struct RasterRowSendAlignment: Sendable {
    let bitmapBodyStart: Int
    let bitmapByteCount: Int
    let bytesPerRow: Int
}

struct ImagePrintPacket: Sendable {
    let data: Data
    let rasterRowAlignment: RasterRowSendAlignment?

    init(data: Data, rasterRowAlignment: RasterRowSendAlignment? = nil) {
        self.data = data
        self.rasterRowAlignment = rasterRowAlignment
    }
}
