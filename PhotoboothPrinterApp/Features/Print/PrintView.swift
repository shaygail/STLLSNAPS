import CoreBluetooth
import SwiftUI

struct PrintView: View {
    @ObservedObject var viewModel: PrintViewModel

    var body: some View {
        ZStack {
            BoothTheme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    GroupBox("Print Actions") {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Connected means writable characteristic is ready.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            HStack {
                                Button("Print text-only test") {
                                    Task { await viewModel.printTextTest() }
                                }
                                .buttonStyle(.borderedProminent)
                                .disabled(!viewModel.printerManager.isChannelReady)

                                Button("Print image test") {
                                    Task { await viewModel.printImageTest() }
                                }
                                .buttonStyle(.bordered)
                                .disabled(!viewModel.printerManager.isChannelReady)
                            }
                            Button("Print booth layout") {
                            Task { _ = await viewModel.printCapturedStrip() }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(!viewModel.printerManager.isChannelReady || viewModel.capturedPhotos.isEmpty)
                            Text(viewModel.statusMessage)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }

                    diagnosticsCard
                }
                .padding()
            }
        }
        .navigationTitle("Print")
    }

    private var diagnosticsCard: some View {
        GroupBox("Connection Diagnostics") {
            VStack(alignment: .leading, spacing: 8) {
                diagnosticRow(title: "Bluetooth state", value: bluetoothStateText(viewModel.printerManager.bluetoothState))
                diagnosticRow(title: "Connection status", value: viewModel.printerManager.connectionStatusText)
                diagnosticRow(title: "Peripheral name", value: viewModel.printerManager.connectedPeripheralName)
                diagnosticRow(title: "Peripheral identifier", value: viewModel.printerManager.connectedPeripheralIdentifier)
                diagnosticRow(title: "Writable characteristic", value: viewModel.printerManager.selectedCharacteristicUUID)
                diagnosticRow(title: "Discovered peripherals", value: viewModel.printerManager.discoveredPeripherals.map(\.name).joined(separator: ", ").ifEmpty("-"))
                diagnosticRow(title: "Discovered writable UUIDs", value: viewModel.printerManager.discoveredWritableCharacteristicUUIDs.joined(separator: ", ").ifEmpty("-"))
                diagnosticRow(title: "Last print error", value: viewModel.printerManager.lastPrintError)
                diagnosticRow(title: "Last successful print", value: viewModel.printerManager.lastSuccessfulPrintTimestamp?.formatted(date: .abbreviated, time: .standard) ?? "-")
            }
        }
    }

    private func diagnosticRow(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).textSelection(.enabled)
        }
    }

    private func bluetoothStateText(_ state: CBManagerState) -> String {
        switch state {
        case .unknown: return "unknown"
        case .resetting: return "resetting"
        case .unsupported: return "unsupported"
        case .unauthorized: return "unauthorized"
        case .poweredOff: return "poweredOff"
        case .poweredOn: return "poweredOn"
        @unknown default: return "other"
        }
    }
}

private extension String {
    func ifEmpty(_ replacement: String) -> String {
        isEmpty ? replacement : self
    }
}
