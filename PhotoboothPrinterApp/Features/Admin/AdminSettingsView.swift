import SwiftUI

struct AdminSettingsView: View {
    @ObservedObject var viewModel: AdminSettingsViewModel

    var body: some View {
        ZStack {
            BoothTheme.background.ignoresSafeArea()
            Form {
                Section("Print Configuration") {
                    SecureField("Admin PIN", text: $viewModel.settings.adminPIN)
                    Picker("Transport", selection: $viewModel.settings.printTransport) {
                        ForEach(PrintTransport.allCases) { transport in
                            Text(transport.menuLabel).tag(transport)
                        }
                    }
                    Text("USB is always available here. On iPad, only supported MFi USB printers show up after you plug in—choose USB, connect hardware, then use Refresh USB Accessory. Most receipt printers use Bluetooth instead.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Picker("Printer Profile", selection: $viewModel.settings.printerProfile) {
                        ForEach(PrinterProfile.allCases) { profile in
                            Text(profile.rawValue).tag(profile)
                        }
                    }
                    TextField("Service UUID (optional)", text: $viewModel.settings.serviceUUID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                    TextField("Write UUID (optional)", text: $viewModel.settings.writeUUID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                    TextField("USB Protocol (MFi)", text: $viewModel.settings.usbProtocol)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                    TextField("Preferred Printer Name", text: $viewModel.settings.preferredPrinterName)
                    Toggle("Auto Reconnect", isOn: $viewModel.settings.autoReconnect)
                    Toggle("Legacy Scan-Only Mode", isOn: $viewModel.settings.legacyScanOnlyMode)
                    Toggle("Auto Cut", isOn: $viewModel.settings.autoCut)
                    Picker("Paper Width", selection: $viewModel.settings.paperWidth) {
                        ForEach(PaperWidth.allCases) { width in
                            Text("\(width.rawValue)mm").tag(width)
                        }
                    }
                    .onChange(of: viewModel.settings.paperWidth, initial: false) { _, newValue in
                        viewModel.onPaperWidthPicked(newValue)
                    }
                    Picker("Print Density", selection: $viewModel.settings.printDensity) {
                        Text("Ultra Light").tag(PrintDensity.ultraLight)
                        Text("Light").tag(PrintDensity.light)
                        Text("Medium").tag(PrintDensity.medium)
                        Text("Dark").tag(PrintDensity.dark)
                    }
                    .onChange(of: viewModel.settings.printDensity, initial: false) { _, newValue in
                        viewModel.onPrintDensityPicked(newValue)
                    }
                    TextField("Digital Base URL", text: $viewModel.settings.qrBaseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                    SecureField("Booth API Key (optional)", text: $viewModel.settings.photoUploadBearerToken)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Photo strength")
                            Spacer()
                            Text(String(format: "%.2f", viewModel.settings.photoLightness))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $viewModel.settings.photoLightness, in: 0.45...1.0, step: 0.01)
                        Text("Lower only if prints are too heavy; ~1.0 looks most like a normal photo. The slider saves as you drag; presets confirm below.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Photo Tone Presets")
                            .font(.subheadline.weight(.semibold))
                        HStack(spacing: 8) {
                            Button("Production Stable") {
                                viewModel.applyPhotoPreset(named: "Production Stable") {
                                    viewModel.settings.printDensity = .light
                                    viewModel.settings.photoLightness = 0.95
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            Button("Photo") {
                                viewModel.applyPhotoPreset(named: "Photo") {
                                    viewModel.settings.printDensity = .light
                                    viewModel.settings.photoLightness = 0.92
                                }
                            }
                            .buttonStyle(.bordered)
                            Button("Soft") {
                                viewModel.applyPhotoPreset(named: "Soft") {
                                    viewModel.settings.printDensity = .ultraLight
                                    viewModel.settings.photoLightness = 0.60
                                }
                            }
                            .buttonStyle(.bordered)
                            Button("Balanced") {
                                viewModel.applyPhotoPreset(named: "Balanced") {
                                    viewModel.settings.printDensity = .light
                                    viewModel.settings.photoLightness = 0.78
                                }
                            }
                            .buttonStyle(.bordered)
                            Button("Bold") {
                                viewModel.applyPhotoPreset(named: "Bold") {
                                    viewModel.settings.printDensity = .medium
                                    viewModel.settings.photoLightness = 0.74
                                }
                            }
                            .buttonStyle(.bordered)
                            Button("Face-safe") {
                                viewModel.applyPhotoPreset(named: "Face-safe") {
                                    viewModel.settings.printDensity = .light
                                    viewModel.settings.photoLightness = 0.60
                                }
                            }
                            .buttonStyle(.bordered)
                            Button("Memory Box") {
                                viewModel.applyPhotoPreset(named: "Memory Box") {
                                    viewModel.settings.printDensity = .light
                                    viewModel.settings.photoLightness = 0.58
                                }
                            }
                            .buttonStyle(.bordered)
                        }
                        if let feedback = viewModel.settingsSaveFeedback {
                            Text(feedback)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.green)
                        }
                    }
                    TextField("Footer Line 1", text: $viewModel.settings.footerLine1)
                    TextField("Footer Line 2", text: $viewModel.settings.footerLine2)
                }

                Section("Connection") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Status: \(viewModel.printerManager.connectionStatusText)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(viewModel.printerManager.isChannelReady ? .green : .primary)
                        Text("Connected device: \(viewModel.printerManager.connectedPeripheralName)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        if viewModel.settings.printTransport == .usb {
                            Text("USB accessory: \(viewModel.printerManager.usbConnectedAccessoryName)")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Text("USB debug: \(viewModel.printerManager.usbDebugSummary)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button(viewModel.printerManager.isScanning ? "Stop Scan" : "Start Scan") {
                        if viewModel.printerManager.isScanning {
                            viewModel.stopScan()
                        } else {
                            viewModel.startScan()
                        }
                    }
                    Text(viewModel.printerManager.isScanning ? "Scanning..." : "Not scanning")
                        .font(.footnote)
                        .foregroundStyle(viewModel.printerManager.isScanning ? .green : .secondary)
                    Text("Devices found: \(viewModel.printerManager.discoveredPeripherals.count)")
                        .foregroundStyle(.secondary)
                    if let preferred = viewModel.preferredDiscoveredPeripheral {
                        Button("Connect Preferred: \(preferred.name)") {
                            viewModel.connectPreferredIfAvailable()
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Text("Preferred printer not yet discovered in this scan.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    if viewModel.printerManager.discoveredPeripherals.isEmpty {
                        Text("No peripherals found yet.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(viewModel.printerManager.discoveredPeripherals) { entry in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(entry.name)
                                    Text(entry.id.uuidString).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if viewModel.printerManager.connectedPeripheralIdentifier == entry.id.uuidString {
                                    Text(viewModel.printerManager.isChannelReady ? "Connected" : "Linked")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(viewModel.printerManager.isChannelReady ? .green : .orange)
                                }
                                Button("Connect") { viewModel.connect(to: entry) }
                            }
                        }
                    }
                    Button("Disconnect") { viewModel.disconnect() }
                        .foregroundStyle(.red)
                    if viewModel.settings.printTransport == .usb {
                        Button("Refresh USB Accessory") {
                            viewModel.printerManager.refreshUSBConnection()
                        }
                    }
                }

                Section("Admin Test") {
                    Button("Print text-only test") {
                        Task { await viewModel.printTextOnlyTest() }
                    }
                    .disabled(!viewModel.printerManager.isChannelReady)
                    Button("Print banding diagnostic") {
                        Task { await viewModel.printBandingDiagnosticTest() }
                    }
                    .disabled(!viewModel.printerManager.isChannelReady)
                    Button("Print density calibration (L/M/D)") {
                        Task { await viewModel.printDensityCalibrationTest() }
                    }
                    .disabled(!viewModel.printerManager.isChannelReady)
                    Button("Run print health check") {
                        Task { await viewModel.runPrintHealthCheck() }
                    }
                    Text(viewModel.statusMessage).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Admin / Print Settings")
        .onAppear {
            viewModel.printerManager.refreshUSBConnection()
        }
        .onChange(of: viewModel.settings.printTransport, initial: false) { _, _ in
            viewModel.printerManager.refreshUSBConnection()
        }
    }
}
