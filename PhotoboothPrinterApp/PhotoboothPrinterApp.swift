import SwiftUI

extension Notification.Name {
    static let resetToWelcome = Notification.Name("resetToWelcome")
}

@main
@MainActor
struct PhotoboothPrinterApp: App {
    @StateObject private var settings: AppSettings
    @StateObject private var manager: BluetoothPrinterManager
    @State private var navigationResetID = UUID()
    private let adminViewModel: AdminSettingsViewModel
    private let printViewModel: PrintViewModel

    init() {
        let queue = PrintJobQueue()
        let settings = AppSettings()
        let manager = BluetoothPrinterManager(settings: settings)
        _settings = StateObject(wrappedValue: settings)
        _manager = StateObject(wrappedValue: manager)
        self.adminViewModel = AdminSettingsViewModel(settings: settings, printerManager: manager, queue: queue)
        self.printViewModel = PrintViewModel(settings: settings, printerManager: manager, queue: queue)
    }

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                WelcomeView(
                    adminViewModel: adminViewModel,
                    printViewModel: printViewModel
                )
            }
            .id(navigationResetID)
            .onReceive(NotificationCenter.default.publisher(for: .resetToWelcome)) { _ in
                navigationResetID = UUID()
            }
            .modifier(AppForegroundUSBRefresh(printerManager: manager))
        }
    }
}

/// Re-opens the External Accessory session when returning from background so USB printing keeps working.
private struct AppForegroundUSBRefresh: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    let printerManager: BluetoothPrinterManager

    func body(content: Content) -> some View {
        content
            .onChange(of: scenePhase, initial: false) { _, phase in
                if phase == .active {
                    printerManager.refreshUSBConnection()
                }
            }
    }
}
