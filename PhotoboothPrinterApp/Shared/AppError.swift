import Foundation

enum AppError: LocalizedError, Equatable {
    case bluetoothUnavailable(String)
    case noPeripheralsFound
    case noWritableCharacteristic
    case invalidPayload
    case writeFailed(String)
    case disconnected
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .bluetoothUnavailable(let details):
            return "Bluetooth unavailable: \(details)"
        case .noPeripheralsFound:
            return "No peripherals found."
        case .noWritableCharacteristic:
            return "Connected, but no writable characteristic is available."
        case .invalidPayload:
            return "The print payload is invalid."
        case .writeFailed(let details):
            return "Write failed: \(details)"
        case .disconnected:
            return "Printer disconnected."
        case .unknown(let details):
            return "Unknown error: \(details)"
        }
    }
}
