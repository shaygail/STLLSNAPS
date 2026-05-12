import Foundation

@MainActor
final class AppSettings: ObservableObject {
    @Published var adminPIN: String { didSet { save(adminPIN, key: Keys.adminPIN) } }
    @Published var printerProfile: PrinterProfile { didSet { save(printerProfile.rawValue, key: Keys.printerProfile) } }
    @Published var serviceUUID: String { didSet { save(serviceUUID, key: Keys.serviceUUID) } }
    @Published var writeUUID: String { didSet { save(writeUUID, key: Keys.writeUUID) } }
    @Published var printTransport: PrintTransport { didSet { save(printTransport.rawValue, key: Keys.printTransport) } }
    @Published var usbProtocol: String { didSet { save(usbProtocol, key: Keys.usbProtocol) } }
    @Published var preferredPrinterName: String { didSet { save(preferredPrinterName, key: Keys.preferredPrinterName) } }
    @Published var lastConnectedPeripheralIdentifier: String { didSet { save(lastConnectedPeripheralIdentifier, key: Keys.lastConnectedPeripheralIdentifier) } }
    @Published var legacyScanOnlyMode: Bool { didSet { save(legacyScanOnlyMode, key: Keys.legacyScanOnlyMode) } }
    @Published var selectedLayout: BoothLayout { didSet { save(selectedLayout.rawValue, key: Keys.selectedLayout) } }
    @Published var autoReconnect: Bool { didSet { save(autoReconnect, key: Keys.autoReconnect) } }
    @Published var autoCut: Bool { didSet { save(autoCut, key: Keys.autoCut) } }
    @Published var paperWidth: PaperWidth { didSet { save(paperWidth.rawValue, key: Keys.paperWidth) } }
    @Published var printDensity: PrintDensity { didSet { save(printDensity.rawValue, key: Keys.printDensity) } }
    @Published var qrBaseURL: String { didSet { save(qrBaseURL, key: Keys.qrBaseURL) } }
    @Published var photoUploadEndpoint: String { didSet { save(photoUploadEndpoint, key: Keys.photoUploadEndpoint) } }
    @Published var photoUploadBearerToken: String { didSet { save(photoUploadBearerToken, key: Keys.photoUploadBearerToken) } }
    @Published var photoLightness: Double { didSet { save(photoLightness, key: Keys.photoLightness) } }
    @Published var footerLine1: String { didSet { save(footerLine1, key: Keys.footerLine1) } }
    @Published var footerLine2: String { didSet { save(footerLine2, key: Keys.footerLine2) } }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.adminPIN = defaults.string(forKey: Keys.adminPIN) ?? "1234"
        let profileRaw = defaults.string(forKey: Keys.printerProfile) ?? PrinterProfile.pos8360L.rawValue
        self.printerProfile = PrinterProfile(rawValue: profileRaw) ?? .pos8360L
        self.serviceUUID = defaults.string(forKey: Keys.serviceUUID) ?? "49535343-FE7D-4AE5-8FA9-9FAFD205E455"
        self.writeUUID = defaults.string(forKey: Keys.writeUUID) ?? "49535343-8841-43F4-A8D4-ECBE34729BB3"
        let transportRaw = defaults.string(forKey: Keys.printTransport) ?? PrintTransport.bluetooth.rawValue
        self.printTransport = PrintTransport(rawValue: transportRaw) ?? .bluetooth
        self.usbProtocol = defaults.string(forKey: Keys.usbProtocol) ?? ""
        self.preferredPrinterName = defaults.string(forKey: Keys.preferredPrinterName) ?? "BlueTooth Printer"
        self.lastConnectedPeripheralIdentifier = defaults.string(forKey: Keys.lastConnectedPeripheralIdentifier) ?? ""
        self.legacyScanOnlyMode = defaults.object(forKey: Keys.legacyScanOnlyMode) as? Bool ?? false
        let layoutRaw = defaults.string(forKey: Keys.selectedLayout) ?? BoothLayout.classic1.rawValue
        self.selectedLayout = BoothLayout(rawValue: layoutRaw) ?? .classic1
        self.autoReconnect = defaults.object(forKey: Keys.autoReconnect) as? Bool ?? true
        self.autoCut = defaults.object(forKey: Keys.autoCut) as? Bool ?? true
        self.paperWidth = PaperWidth(rawValue: defaults.integer(forKey: Keys.paperWidth)) ?? .mm80
        let densityRaw = defaults.string(forKey: Keys.printDensity) ?? PrintDensity.light.rawValue
        self.printDensity = PrintDensity(rawValue: densityRaw) ?? .light
        self.qrBaseURL = defaults.string(forKey: Keys.qrBaseURL) ?? "https://stllhaus-photobooth.vercel.app"
        self.photoUploadEndpoint = defaults.string(forKey: Keys.photoUploadEndpoint) ?? "https://stllhaus-photobooth.vercel.app/api/upload"
        self.photoUploadBearerToken = defaults.string(forKey: Keys.photoUploadBearerToken) ?? ""
        let savedPhotoLightness = defaults.object(forKey: Keys.photoLightness) as? Double
        // Alpha when drawing shots on white cards: higher ≈ full photo; lower washes toward white for very hot printers.
        self.photoLightness = min(1.0, max(0.45, savedPhotoLightness ?? 0.95))
        self.footerLine1 = defaults.string(forKey: Keys.footerLine1) ?? "Thank you for visiting"
        self.footerLine2 = defaults.string(forKey: Keys.footerLine2) ?? "Scan QR for photos"
    }

    private func save<T>(_ value: T, key: String) {
        defaults.set(value, forKey: key)
    }
}

private enum Keys {
    static let adminPIN = "adminPIN"
    static let printerProfile = "printerProfile"
    static let serviceUUID = "serviceUUID"
    static let writeUUID = "writeUUID"
    static let printTransport = "printTransport"
    static let usbProtocol = "usbProtocol"
    static let preferredPrinterName = "preferredPrinterName"
    static let lastConnectedPeripheralIdentifier = "lastConnectedPeripheralIdentifier"
    static let legacyScanOnlyMode = "legacyScanOnlyMode"
    static let selectedLayout = "selectedLayout"
    static let autoReconnect = "autoReconnect"
    static let autoCut = "autoCut"
    static let paperWidth = "paperWidth"
    static let printDensity = "printDensity"
    static let qrBaseURL = "qrBaseURL"
    static let photoUploadEndpoint = "photoUploadEndpoint"
    static let photoUploadBearerToken = "photoUploadBearerToken"
    static let photoLightness = "photoLightness"
    static let footerLine1 = "footerLine1"
    static let footerLine2 = "footerLine2"
}
