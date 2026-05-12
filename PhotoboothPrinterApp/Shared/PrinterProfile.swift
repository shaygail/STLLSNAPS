import Foundation

enum PrinterProfile: String, CaseIterable, Codable, Identifiable {
    case pos8360L = "POS-8360-L"
    case genericEscPos = "Generic ESC/POS"

    var id: String { rawValue }

    var supportsAutoCut: Bool {
        true
    }
}

enum PaperWidth: Int, CaseIterable, Codable, Identifiable {
    case mm56 = 56
    case mm80 = 80

    var id: Int { rawValue }

    var printableDots: Int {
        switch self {
        case .mm56:
            return 384
        case .mm80:
            return 576
        }
    }
}

enum PrintTransport: String, CaseIterable, Codable, Identifiable {
    case bluetooth
    case usb

    var id: String { rawValue }

    var menuLabel: String {
        switch self {
        case .bluetooth: return "Bluetooth"
        case .usb: return "USB"
        }
    }
}

enum PrintDensity: String, CaseIterable, Codable, Identifiable {
    case ultraLight
    case light
    case medium
    case dark

    var id: String { rawValue }

    // Many ESC/POS-compatible thermal printers support DC2 # n.
    // 0 = lightest, 255 = darkest (vendor-dependent interpretation).
    var escPosLevel: UInt8 {
        switch self {
        case .ultraLight:
            return 0
        case .light:
            return 8
        case .medium:
            return 20
        case .dark:
            return 70
        }
    }

    var gamma: Float {
        switch self {
        case .ultraLight:
            // < 1.0 lifts midtones before 1-bit dither (thermal reads dark otherwise).
            return 0.52
        case .light:
            return 0.80
        case .medium:
            return 0.88
        case .dark:
            return 0.94
        }
    }

    var contrastScale: Float {
        switch self {
        case .ultraLight:
            return 0.72
        case .light:
            return 0.78
        case .medium:
            return 0.80
        case .dark:
            return 1.1
        }
    }

    /// Bisect threshold for Floyd–Steinberg (`value < threshold` → black dot). Higher → denser print.
    var floydQuantizeThreshold: Float {
        switch self {
        case .ultraLight:
            return 0.52
        case .light:
            return 0.56
        case .medium:
            return 0.58
        case .dark:
            return 0.50
        }
    }

    var exposureLift: Float {
        switch self {
        case .ultraLight:
            return 0.06
        case .light:
            return 0.04
        case .medium:
            return 0.03
        case .dark:
            return 0.0
        }
    }

    /// Sharpening before 1-bit thermal tends to emphasize horizontal micro-contrast; keep at 0 for photo strips.
    var sharpenAmount: Float {
        0
    }

    /// Vertical smoothing before dither (paper feed direction); pairs with a second lighter pass in `RasterEncoder`.
    var antiBandingStrength: Float {
        switch self {
        case .ultraLight:
            return 0.72
        case .light:
            return 0.78
        case .medium:
            return 0.70
        case .dark:
            return 0.62
        }
    }

    /// Optional extra lift in deep shadows so 1-bit dither keeps clothing / hair detail.
    var shadowToeLift: Float? {
        switch self {
        case .light:
            return 0.14
        case .ultraLight, .medium, .dark:
            return nil
        }
    }

    var menuLabel: String {
        switch self {
        case .ultraLight: return "Ultra Light"
        case .light: return "Light"
        case .medium: return "Medium"
        case .dark: return "Dark"
        }
    }
}
