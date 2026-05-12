import CoreBluetooth
import ExternalAccessory
import Foundation

/// Computes BLE chunk ranges so raster bitmap bytes are grouped in full rows (see `RasterRowSendAlignment`).
private enum RowAlignedImageChunking {
    static let maxPrefixChunk = 180

    static func bodyByteChunk(maxWrite: Int, rowBytes: Int) -> Int {
        max(1, maxWrite / rowBytes) * rowBytes
    }

    static func nextExclusiveEnd(
        offset: Int,
        dataCount: Int,
        bodyStart: Int,
        bodyEnd: Int,
        rowBytes: Int,
        bodyChunkBytes: Int,
        maxWrite: Int
    ) -> Int {
        let prefixMtu = min(maxWrite, maxPrefixChunk)
        if offset < bodyStart {
            return min(offset + prefixMtu, bodyStart)
        }
        if offset < bodyEnd {
            let remaining = bodyEnd - offset
            let mis = (offset - bodyStart) % rowBytes
            if mis != 0 {
                return min(offset + (rowBytes - mis), bodyEnd)
            }
            let take = min(remaining, bodyChunkBytes)
            let rows = take / rowBytes
            let aligned = max(rowBytes, rows * rowBytes)
            return min(offset + aligned, bodyEnd)
        }
        return min(offset + prefixMtu, dataCount)
    }
}

@MainActor
final class BluetoothPrinterManager: NSObject, ObservableObject {
    private let enableVerboseLogs = false
    @Published private(set) var bluetoothState: CBManagerState = .unknown
    @Published private(set) var isConnected = false
    @Published private(set) var isChannelReady = false
    @Published private(set) var connectedPeripheralName: String = "-"
    @Published private(set) var connectedPeripheralIdentifier: String = "-"
    @Published private(set) var selectedCharacteristicUUID: String = "-"
    @Published private(set) var discoveredPeripherals: [PeripheralSelection] = []
    @Published private(set) var discoveredWritableCharacteristicUUIDs: [String] = []
    @Published private(set) var isScanning = false
    @Published private(set) var usbConnectedAccessoryName: String = "-"
    @Published private(set) var isUSBSupportedAccessoryAvailable: Bool = false
    @Published private(set) var usbDebugSummary: String = "-"
    @Published var lastPrintError: String = "-"
    @Published var lastSuccessfulPrintTimestamp: Date?

    private var centralManager: CBCentralManager!
    private var connectedPeripheral: CBPeripheral?
    private var writableCharacteristic: CBCharacteristic?
    private var writableWriteType: CBCharacteristicWriteType = .withoutResponse
    private let settings: AppSettings

    private var writeContinuation: CheckedContinuation<Void, Error>?
    private var writeResponsePending = false
    private var withoutResponseWaiter: CheckedContinuation<Void, Never>?
    private var pendingScanRequest = false
    private var scanTimeoutTask: Task<Void, Never>?
    private var reconnectFallbackTask: Task<Void, Never>?
    private var pendingCharacteristicDiscoveryCount = 0
    private var allDiscoveredWritableCharacteristics: [CBCharacteristic] = []
    private var autoConnectAttemptedPeripheralIDs: Set<UUID> = []
    private var usbAccessory: EAAccessory?
    private var usbSession: EASession?
    private var usbOutputStream: OutputStream?

    private let fallbackWriteUUIDs: [CBUUID] = [
        CBUUID(string: "49535343-8841-43F4-A8D4-ECBE34729BB3"),
        CBUUID(string: "6E400003-B5A3-F393-E0A9-E50E24DCCA9E"),
        CBUUID(string: "0000FFE1-0000-1000-8000-00805F9B34FB"),
        CBUUID(string: "0000FF02-0000-1000-8000-00805F9B34FB")
    ]

    init(settings: AppSettings) {
        self.settings = settings
        super.init()
        self.centralManager = CBCentralManager(delegate: self, queue: nil)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(accessoryDidConnect),
            name: .EAAccessoryDidConnect,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(accessoryDidDisconnect),
            name: .EAAccessoryDidDisconnect,
            object: nil
        )
        EAAccessoryManager.shared().registerForLocalNotifications()
        refreshUSBConnection()
    }

    var connectionStatusText: String {
        if settings.printTransport == .usb {
            return usbSession != nil ? "Connected (USB)" : "Disconnected (USB)"
        }
        if isChannelReady { return "Connected" }
        if isConnected { return "Connected (no writable channel)" }
        return "Disconnected"
    }

    func startScan() {
        if settings.printTransport == .usb {
            refreshUSBConnection()
            statusFromUSBScan()
            return
        }
        if isScanning {
            stopScanInternal(reason: "restart requested")
        }
        reconnectFallbackTask?.cancel()
        guard centralManager.state == .poweredOn else {
            pendingScanRequest = true
            lastPrintError = AppError.bluetoothUnavailable("\(centralManager.state)").localizedDescription
            logError("Cannot start scan; state is \(centralManager.state.rawValue)")
            return
        }
        if #available(iOS 13.0, macOS 10.15, *), CBCentralManager.authorization == .denied {
            lastPrintError = AppError.bluetoothUnavailable("Permission denied").localizedDescription
            logError("Cannot start scan; Bluetooth permission denied")
            return
        }
        pendingScanRequest = false

        if !settings.legacyScanOnlyMode, settings.autoReconnect, tryReconnectLastKnownPeripheral() {
            scheduleReconnectFallbackScan()
            return
        }

        beginActiveScan()
    }

    private func beginActiveScan() {
        isScanning = true
        discoveredPeripherals.removeAll()
        autoConnectAttemptedPeripheralIDs.removeAll()
        lastPrintError = "-"
        scanTimeoutTask?.cancel()
        scanTimeoutTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard !Task.isCancelled else { return }
            if isScanning && discoveredPeripherals.isEmpty {
                lastPrintError = AppError.noPeripheralsFound.localizedDescription
                logError("Scan timeout reached with no peripherals found.")
            }
        }
        logInfo("Starting BLE scan...")
        centralManager.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    func stopScan() {
        if settings.printTransport == .usb {
            isScanning = false
            statusFromUSBScan()
            return
        }
        stopScanInternal(reason: "manual stop")
    }

    private func stopScanInternal(reason: String) {
        pendingScanRequest = false
        reconnectFallbackTask?.cancel()
        let wasScanning = isScanning
        isScanning = false
        scanTimeoutTask?.cancel()
        centralManager.stopScan()
        logInfo("Scan stopped (\(reason)). wasScanning=\(wasScanning)")
    }

    func connect(to selection: PeripheralSelection) {
        guard settings.printTransport == .bluetooth else {
            refreshUSBConnection()
            statusFromUSBScan()
            return
        }
        lastPrintError = "-"
        resetConnectionState()
        connectedPeripheral = selection.peripheral
        connectedPeripheral?.delegate = self
        logInfo("Connecting to \(selection.name) (\(selection.id.uuidString))")
        centralManager.connect(selection.peripheral, options: nil)
    }

    func disconnect() {
        if settings.printTransport == .usb {
            closeUSBSession()
            return
        }
        if let peripheral = connectedPeripheral {
            centralManager.cancelPeripheralConnection(peripheral)
        }
        resetConnectionState()
    }

    /// Sends a raster-heavy ESC/POS job over BLE with row-aligned chunks when metadata is available.
    func send(packet: ImagePrintPacket, paceNanoseconds: UInt64? = nil) async throws {
        guard !packet.data.isEmpty else { throw AppError.invalidPayload }
        if settings.printTransport == .usb {
            try sendViaUSB(packet.data)
            lastSuccessfulPrintTimestamp = Date()
            lastPrintError = "-"
            return
        }
        guard isChannelReady, let peripheral = connectedPeripheral, let characteristic = writableCharacteristic else {
            throw AppError.noWritableCharacteristic
        }

        if characteristic.properties.contains(.write) {
            let maxWrite = max(20, peripheral.maximumWriteValueLength(for: .withResponse))
            let rowAlign = rowAlignmentForImageSend(packet.rasterRowAlignment, maxWrite: maxWrite, data: packet.data)
            try await sendImageContiguousWithResponse(
                packet.data,
                peripheral: peripheral,
                characteristic: characteristic,
                maxWrite: maxWrite,
                rowAlign: rowAlign
            )
        } else {
            let pace = paceNanoseconds ?? Self.recommendedBLEPaceNanosecondsStrictWW(forRasterPayload: packet.data.count)
            let interChunkNanos = interChunkDelayNanosStrict(totalBytes: packet.data.count, requestedPace: pace)
            let mtu = peripheral.maximumWriteValueLength(for: .withoutResponse)
            let maxWrite = max(20, mtu)
            try await sendImageWithoutResponse(
                packet.data,
                peripheral: peripheral,
                characteristic: characteristic,
                maxWrite: maxWrite,
                interChunkNanos: interChunkNanos,
                rowAlign: rowAlignmentForImageSend(packet.rasterRowAlignment, maxWrite: maxWrite, data: packet.data)
            )
        }

        lastSuccessfulPrintTimestamp = Date()
        lastPrintError = "-"
    }

    private func rowAlignmentForImageSend(_ align: RasterRowSendAlignment?, maxWrite: Int, data: Data) -> RasterRowSendAlignment? {
        guard let align else { return nil }
        let n = data.count
        guard maxWrite >= align.bytesPerRow,
              align.bytesPerRow > 0,
              align.bitmapBodyStart >= 0,
              align.bitmapByteCount > 0,
              align.bitmapByteCount % align.bytesPerRow == 0,
              align.bitmapBodyStart + align.bitmapByteCount <= n
        else { return nil }
        return align
    }

    private func sendImageContiguousWithResponse(
        _ data: Data,
        peripheral: CBPeripheral,
        characteristic: CBCharacteristic,
        maxWrite: Int,
        rowAlign: RasterRowSendAlignment?
    ) async throws {
        guard let align = rowAlign else {
            try await sendContiguousWithResponseFixedMTU(
                data,
                peripheral: peripheral,
                characteristic: characteristic,
                mtu: min(maxWrite, RowAlignedImageChunking.maxPrefixChunk)
            )
            return
        }
        let rb = align.bytesPerRow
        let bodyStart = align.bitmapBodyStart
        let bodyEnd = bodyStart + align.bitmapByteCount
        let bodyChunk = RowAlignedImageChunking.bodyByteChunk(maxWrite: maxWrite, rowBytes: rb)
        var offset = 0
        let n = data.count
        while offset < n {
            let end = RowAlignedImageChunking.nextExclusiveEnd(
                offset: offset,
                dataCount: n,
                bodyStart: bodyStart,
                bodyEnd: bodyEnd,
                rowBytes: rb,
                bodyChunkBytes: bodyChunk,
                maxWrite: maxWrite
            )
            try await writeChunkWithResponse(data.subdata(in: offset..<end), peripheral: peripheral, characteristic: characteristic)
            offset = end
        }
    }

    private func sendImageWithoutResponse(
        _ data: Data,
        peripheral: CBPeripheral,
        characteristic: CBCharacteristic,
        maxWrite: Int,
        interChunkNanos: UInt64,
        rowAlign: RasterRowSendAlignment?
    ) async throws {
        if let align = rowAlign {
            let rb = align.bytesPerRow
            let bodyStart = align.bitmapBodyStart
            let bodyEnd = bodyStart + align.bitmapByteCount
            let bodyChunk = RowAlignedImageChunking.bodyByteChunk(maxWrite: maxWrite, rowBytes: rb)
            var offset = 0
            var chunkIndex = 0
            let n = data.count
            while offset < n {
                let end = RowAlignedImageChunking.nextExclusiveEnd(
                    offset: offset,
                    dataCount: n,
                    bodyStart: bodyStart,
                    bodyEnd: bodyEnd,
                    rowBytes: rb,
                    bodyChunkBytes: bodyChunk,
                    maxWrite: maxWrite
                )
                let chunk = data.subdata(in: offset..<end)
                await waitUntilCanSendWithoutResponse(peripheral)
                peripheral.writeValue(chunk, for: characteristic, type: .withoutResponse)
                try await Task.sleep(nanoseconds: interChunkNanos)
                chunkIndex += 1
                if n >= 18_000, chunkIndex % 8 == 0 {
                    try await Task.sleep(nanoseconds: 10_000_000)
                }
                offset = end
            }
        } else {
            let chunkSize = max(20, min(maxWrite, 52))
            try await sendUniformChunks(
                data,
                peripheral: peripheral,
                characteristic: characteristic,
                type: .withoutResponse,
                chunkSize: chunkSize,
                interChunkNanos: interChunkNanos
            )
        }
    }

    private func sendContiguousWithResponseFixedMTU(
        _ data: Data,
        peripheral: CBPeripheral,
        characteristic: CBCharacteristic,
        mtu: Int
    ) async throws {
        var offset = 0
        let paceLargePayload = data.count >= 4_000
        let n = data.count
        while offset < n {
            let end = min(offset + mtu, n)
            try await writeChunkWithResponse(data.subdata(in: offset..<end), peripheral: peripheral, characteristic: characteristic)
            if paceLargePayload, end < n {
                try await Task.sleep(nanoseconds: 1_000_000)
            }
            offset = end
        }
    }

    private static func recommendedBLEPaceNanosecondsStrictWW(forRasterPayload byteCount: Int) -> UInt64 {
        switch byteCount {
        case ..<12_000:
            return 10_500_000
        case ..<48_000:
            return 14_000_000
        case ..<96_000:
            return 17_500_000
        default:
            return 21_500_000
        }
    }

    private func interChunkDelayNanosStrict(totalBytes: Int, requestedPace: UInt64) -> UInt64 {
        let base = max(2_600_000, requestedPace)
        let sizeBonus = UInt64(min(10_000_000, (totalBytes / 1_800) * 340_000))
        return base + sizeBonus
    }

    func send(data: Data, paceNanoseconds: UInt64 = 4_500_000) async throws {
        guard !data.isEmpty else { throw AppError.invalidPayload }
        if settings.printTransport == .usb {
            try sendViaUSB(data)
            lastSuccessfulPrintTimestamp = Date()
            lastPrintError = "-"
            return
        }
        guard isChannelReady, let peripheral = connectedPeripheral, let characteristic = writableCharacteristic else {
            throw AppError.noWritableCharacteristic
        }

        let type = writableWriteType
        let interChunkNanos = interChunkDelayNanos(totalBytes: data.count, requestedPace: paceNanoseconds, writeType: type)
        let chunkSize = writeChunkSize(for: characteristic)
        try await sendUniformChunks(
            data,
            peripheral: peripheral,
            characteristic: characteristic,
            type: type,
            chunkSize: chunkSize,
            interChunkNanos: interChunkNanos
        )

        lastSuccessfulPrintTimestamp = Date()
        lastPrintError = "-"
    }

    /// Extra time after each `writeWithoutResponse` so the printer radio buffer can drain (reduces white banding).
    private func interChunkDelayNanos(totalBytes: Int, requestedPace: UInt64, writeType: CBCharacteristicWriteType) -> UInt64 {
        guard writeType == .withoutResponse else { return 0 }
        let base = max(1_950_000, requestedPace)
        let sizeBonus = UInt64(min(7_200_000, (totalBytes / 2_800) * 260_000))
        return base + sizeBonus
    }

    private func sendUniformChunks(
        _ data: Data,
        peripheral: CBPeripheral,
        characteristic: CBCharacteristic,
        type: CBCharacteristicWriteType,
        chunkSize: Int,
        interChunkNanos: UInt64
    ) async throws {
        let totalBytes = data.count
        var offset = 0
        var withoutResponseIndex = 0
        while offset < data.count {
            let end = min(offset + chunkSize, data.count)
            let chunk = data.subdata(in: offset..<end)
            if type == .withResponse {
                try await writeChunkWithResponse(chunk, peripheral: peripheral, characteristic: characteristic)
            } else {
                await waitUntilCanSendWithoutResponse(peripheral)
                peripheral.writeValue(chunk, for: characteristic, type: type)
                try await Task.sleep(nanoseconds: interChunkNanos)
                withoutResponseIndex += 1
                if totalBytes >= 18_000, withoutResponseIndex % 8 == 0 {
                    try await Task.sleep(nanoseconds: 10_000_000)
                }
            }
            offset = end
        }
    }

    private func writeChunkWithResponse(_ chunk: Data, peripheral: CBPeripheral, characteristic: CBCharacteristic) async throws {
        try await withCheckedThrowingContinuation { continuation in
            writeContinuation = continuation
            writeResponsePending = true
            peripheral.writeValue(chunk, for: characteristic, type: .withResponse)
        }
    }

    private func writeChunkSize(for characteristic: CBCharacteristic) -> Int {
        let type = writableWriteType
        let mtu = connectedPeripheral?.maximumWriteValueLength(for: type) ?? 182
        if type == .withoutResponse {
            return max(20, min(mtu, 52))
        }
        return max(20, min(mtu, 180))
    }

    private func discoverPreferredServices(on peripheral: CBPeripheral) {
        if !settings.serviceUUID.isEmpty, let configuredService = UUID(uuidString: settings.serviceUUID) {
            peripheral.discoverServices([CBUUID(nsuuid: configuredService)])
        } else {
            peripheral.discoverServices(nil)
        }
    }

    private func resetConnectionState() {
        if let waiter = withoutResponseWaiter {
            withoutResponseWaiter = nil
            waiter.resume()
        }
        isConnected = false
        isChannelReady = false
        connectedPeripheral = nil
        connectedPeripheralName = "-"
        connectedPeripheralIdentifier = "-"
        selectedCharacteristicUUID = "-"
        discoveredWritableCharacteristicUUIDs.removeAll()
        allDiscoveredWritableCharacteristics.removeAll()
        pendingCharacteristicDiscoveryCount = 0
        writableWriteType = .withoutResponse
        writableCharacteristic = nil
        if settings.printTransport == .usb {
            isChannelReady = usbSession != nil
        }
    }

    @objc
    private func accessoryDidConnect(_ notification: Notification) {
        refreshUSBConnection()
    }

    @objc
    private func accessoryDidDisconnect(_ notification: Notification) {
        refreshUSBConnection()
    }

    private func statusFromUSBScan() {
        statusMessageForUSBConnection()
    }

    private func statusMessageForUSBConnection() {
        if usbSession != nil {
            lastPrintError = "-"
            return
        }
        guard settings.printTransport == .usb else { return }
        // `refreshUSBConnection` sets a specific message for protocol mismatches; do not clobber it.
        if lastPrintError.contains("no matching protocol") { return }
        lastPrintError = AppError.writeFailed("No supported USB accessory session. Check protocol string.").localizedDescription
    }

    /// Refreshes MFi USB accessory state. Enumeration runs for every transport so Admin can offer USB
    /// when a supported accessory is plugged in while Bluetooth is still selected.
    func refreshUSBConnection() {
        let connected = EAAccessoryManager.shared().connectedAccessories
        guard !connected.isEmpty else {
            closeUSBSession()
            usbConnectedAccessoryName = "-"
            isUSBSupportedAccessoryAvailable = false
            usbDebugSummary = "No MFi USB accessories discovered by iOS."
            if settings.printTransport == .usb {
                connectedPeripheralName = "-"
                connectedPeripheralIdentifier = "-"
                isChannelReady = false
            }
            return
        }

        usbDebugSummary = connected
            .map { accessory in
                let protocols = accessory.protocolStrings.joined(separator: ", ")
                return "\(accessory.name) [\(protocols.isEmpty ? "no protocols" : protocols)]"
            }
            .joined(separator: " | ")

        // iOS only surfaces accessories that expose at least one protocol from `UISupportedExternalAccessoryProtocols`.
        isUSBSupportedAccessoryAvailable = true

        guard settings.printTransport == .usb else {
            closeUSBSession()
            return
        }

        let preferredProtocol = settings.usbProtocol.trimmingCharacters(in: .whitespacesAndNewlines)
        for accessory in connected {
            let protocolString = preferredProtocol.isEmpty ? accessory.protocolStrings.first : preferredProtocol
            guard let protocolString, accessory.protocolStrings.contains(protocolString) else { continue }
            if let session = EASession(accessory: accessory, forProtocol: protocolString) {
                closeUSBSession()
                usbAccessory = accessory
                usbSession = session
                usbOutputStream = session.outputStream
                usbConnectedAccessoryName = accessory.name
                connectedPeripheralName = accessory.name
                connectedPeripheralIdentifier = accessory.serialNumber
                session.outputStream?.schedule(in: .main, forMode: .default)
                session.outputStream?.open()
                isChannelReady = true
                lastPrintError = "-"
                return
            }
        }

        closeUSBSession()
        usbConnectedAccessoryName = connected.first?.name ?? "-"
        connectedPeripheralName = usbConnectedAccessoryName
        isChannelReady = false
        lastPrintError = AppError.writeFailed("USB accessory found but no matching protocol/session.").localizedDescription
    }

    private func closeUSBSession() {
        usbOutputStream?.close()
        usbOutputStream?.remove(from: .main, forMode: .default)
        usbOutputStream = nil
        usbSession = nil
        usbAccessory = nil
        if settings.printTransport == .usb {
            connectedPeripheralName = "-"
            connectedPeripheralIdentifier = "-"
        }
        if settings.printTransport == .usb {
            isChannelReady = false
        }
    }

    private func sendViaUSB(_ data: Data) throws {
        if usbSession == nil || usbOutputStream == nil {
            refreshUSBConnection()
        }
        guard let stream = usbOutputStream else {
            throw AppError.writeFailed("USB output stream unavailable.")
        }
        var sent = 0
        let chunk = 512
        while sent < data.count {
            if !stream.hasSpaceAvailable {
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
                continue
            }
            let end = min(sent + chunk, data.count)
            let count = data.withUnsafeBytes { ptr -> Int in
                guard let base = ptr.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return -1 }
                return stream.write(base.advanced(by: sent), maxLength: end - sent)
            }
            if count <= 0 {
                let details = stream.streamError?.localizedDescription ?? "Unknown USB write error"
                throw AppError.writeFailed(details)
            }
            sent += count
        }
    }

    private func scheduleReconnectFallbackScan() {
        reconnectFallbackTask?.cancel()
        reconnectFallbackTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled else { return }
            guard !isConnected else { return }
            if let peripheral = connectedPeripheral {
                centralManager.cancelPeripheralConnection(peripheral)
            }
            resetConnectionState()
            logInfo("Reconnect attempt timed out; falling back to active scan.")
            beginActiveScan()
        }
    }

    private func pickWritableCharacteristic(from characteristics: [CBCharacteristic]) -> CBCharacteristic? {
        let writable = characteristics.filter { supportsWrite($0) }
        guard !writable.isEmpty else { return nil }

        // Prefer characteristics that support acknowledged writes—critical for full raster jobs over BLE.
        let ranked = writable.sorted { lhs, rhs in
            let lhsAck = lhs.properties.contains(.write)
            let rhsAck = rhs.properties.contains(.write)
            if lhsAck != rhsAck { return lhsAck && !rhsAck }
            return lhs.uuid.uuidString < rhs.uuid.uuidString
        }

        if let configured = UUID(uuidString: settings.writeUUID) {
            let configuredCB = CBUUID(nsuuid: configured)
            if let match = ranked.first(where: { $0.uuid == configuredCB }) { return match }
        }
        if let fallback = ranked.first(where: { fallbackWriteUUIDs.contains($0.uuid) }) { return fallback }
        return ranked.first
    }

    private func supportsWrite(_ characteristic: CBCharacteristic) -> Bool {
        characteristic.properties.contains(.write) || characteristic.properties.contains(.writeWithoutResponse)
    }

    private func chooseWriteType(for characteristic: CBCharacteristic) -> CBCharacteristicWriteType? {
        // Prefer withResponse when supported to minimize dropped rows on noisy BLE links.
        if characteristic.properties.contains(.write) { return .withResponse }
        if characteristic.properties.contains(.writeWithoutResponse) { return .withoutResponse }
        return nil
    }

    private func finalizeChannelSelectionIfReady() {
        guard pendingCharacteristicDiscoveryCount == 0 else { return }

        discoveredWritableCharacteristicUUIDs = allDiscoveredWritableCharacteristics.map(\.uuid.uuidString)

        guard let selected = pickWritableCharacteristic(from: allDiscoveredWritableCharacteristics),
              let writeType = chooseWriteType(for: selected) else {
            isChannelReady = false
            selectedCharacteristicUUID = "-"
            lastPrintError = AppError.noWritableCharacteristic.localizedDescription
            logError("No writable characteristic discovered across all services.")
            return
        }

        writableCharacteristic = selected
        writableWriteType = writeType
        selectedCharacteristicUUID = selected.uuid.uuidString
        isChannelReady = true
        lastPrintError = "-"
        logInfo("Selected writable characteristic: \(selected.uuid.uuidString), type: \(writeType == .withResponse ? "withResponse" : "withoutResponse")")
    }

    private func waitUntilCanSendWithoutResponse(_ peripheral: CBPeripheral) async {
        guard #available(iOS 11.0, macOS 10.13, *) else { return }
        while !peripheral.canSendWriteWithoutResponse {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                withoutResponseWaiter = continuation
                if peripheral.canSendWriteWithoutResponse {
                    withoutResponseWaiter = nil
                    continuation.resume()
                    return
                }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 30_000_000)
                    guard let waiter = self.withoutResponseWaiter else { return }
                    self.withoutResponseWaiter = nil
                    waiter.resume()
                }
            }
        }
    }

    private func finishWrite(with error: Error?) {
        guard writeResponsePending else { return }
        writeResponsePending = false
        if let error {
            writeContinuation?.resume(throwing: AppError.writeFailed(error.localizedDescription))
        } else {
            writeContinuation?.resume(returning: ())
        }
        writeContinuation = nil
    }

    private func sortDiscoveredPeripherals() {
        let preferredName = settings.preferredPrinterName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        discoveredPeripherals.sort { lhs, rhs in
            let lhsPreferred = !preferredName.isEmpty && lhs.name.lowercased() == preferredName
            let rhsPreferred = !preferredName.isEmpty && rhs.name.lowercased() == preferredName
            if lhsPreferred != rhsPreferred {
                return lhsPreferred
            }
            return lhs.rssi.intValue > rhs.rssi.intValue
        }
    }

    private func shouldAutoConnect(to entry: PeripheralSelection) -> Bool {
        if settings.legacyScanOnlyMode { return false }
        let preferredName = settings.preferredPrinterName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !preferredName.isEmpty else { return false }
        guard entry.name.lowercased() == preferredName else { return false }
        guard !isConnected, connectedPeripheral == nil else { return false }
        guard !autoConnectAttemptedPeripheralIDs.contains(entry.id) else { return false }
        return true
    }

    private func tryReconnectLastKnownPeripheral() -> Bool {
        guard let lastID = UUID(uuidString: settings.lastConnectedPeripheralIdentifier) else { return false }
        let peripherals = centralManager.retrievePeripherals(withIdentifiers: [lastID])
        guard let peripheral = peripherals.first else { return false }

        pendingScanRequest = false
        isScanning = false
        scanTimeoutTask?.cancel()
        logInfo("Attempting reconnect to last peripheral id=\(lastID.uuidString)")

        connectedPeripheral = peripheral
        peripheral.delegate = self
        centralManager.connect(peripheral, options: nil)
        return true
    }

    private func logInfo(_ message: String) {
        guard enableVerboseLogs else { return }
        #if DEBUG
        print("[BluetoothPrinterManager] \(message)")
        #endif
    }

    private func logError(_ message: String) {
        #if DEBUG
        print("[BluetoothPrinterManager][ERROR] \(message)")
        #endif
    }
}

extension BluetoothPrinterManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Task { @MainActor in
            bluetoothState = central.state
            logInfo("Central state changed: \(central.state.rawValue)")
            if central.state == .poweredOn, pendingScanRequest {
                startScan()
                return
            }
            if central.state != .poweredOn {
                resetConnectionState()
                isScanning = false
                scanTimeoutTask?.cancel()
                lastPrintError = AppError.bluetoothUnavailable("\(central.state)").localizedDescription
                logError("Scan interrupted: bluetooth state is \(central.state.rawValue)")
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String : Any], rssi RSSI: NSNumber) {
        Task { @MainActor in
            let entry = PeripheralSelection(peripheral: peripheral, rssi: RSSI)
            if let existingIndex = discoveredPeripherals.firstIndex(of: entry) {
                discoveredPeripherals[existingIndex] = entry
            } else {
                discoveredPeripherals.append(entry)
            }
            sortDiscoveredPeripherals()
            if !discoveredPeripherals.isEmpty {
                scanTimeoutTask?.cancel()
            }
            logInfo("Discovered peripheral: \(entry.name) id=\(entry.id.uuidString) rssi=\(RSSI)")
            if shouldAutoConnect(to: entry) {
                autoConnectAttemptedPeripheralIDs.insert(entry.id)
                logInfo("Auto-connecting to preferred printer: \(entry.name)")
                connect(to: entry)
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        Task { @MainActor in
            reconnectFallbackTask?.cancel()
            isConnected = true
            isScanning = false
            scanTimeoutTask?.cancel()
            central.stopScan()
            logInfo("Scan stopped (connected to peripheral).")
            connectedPeripheralName = peripheral.name ?? "Unnamed Peripheral"
            connectedPeripheralIdentifier = peripheral.identifier.uuidString
            settings.lastConnectedPeripheralIdentifier = peripheral.identifier.uuidString
            logInfo("Connected to peripheral: \(connectedPeripheralName) id=\(connectedPeripheralIdentifier)")
            discoverPreferredServices(on: peripheral)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        Task { @MainActor in
            reconnectFallbackTask?.cancel()
            resetConnectionState()
            if let error {
                lastPrintError = AppError.writeFailed(error.localizedDescription).localizedDescription
                logError("Disconnected with error: \(error.localizedDescription)")
            } else if settings.autoReconnect {
                logInfo("Disconnected. Auto reconnect enabled; reconnecting...")
                central.connect(peripheral, options: nil)
            } else {
                settings.lastConnectedPeripheralIdentifier = ""
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        Task { @MainActor in
            reconnectFallbackTask?.cancel()
            resetConnectionState()
            lastPrintError = AppError.writeFailed(error?.localizedDescription ?? "Failed to connect").localizedDescription
            logError("Failed to connect: \(error?.localizedDescription ?? "unknown")")
            if !settings.legacyScanOnlyMode, settings.autoReconnect {
                beginActiveScan()
            }
        }
    }
}

extension BluetoothPrinterManager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        Task { @MainActor in
            if let error {
                lastPrintError = AppError.writeFailed(error.localizedDescription).localizedDescription
                logError("Service discovery failed: \(error.localizedDescription)")
                return
            }
            guard let services = peripheral.services, !services.isEmpty else {
                lastPrintError = AppError.noWritableCharacteristic.localizedDescription
                logError("No services discovered on peripheral.")
                return
            }
            pendingCharacteristicDiscoveryCount = services.count
            allDiscoveredWritableCharacteristics.removeAll()
            logInfo("Discovered \(services.count) services.")
            for service in services {
                logInfo("Service UUID: \(service.uuid.uuidString)")
                peripheral.discoverCharacteristics(nil, for: service)
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        Task { @MainActor in
            defer {
                pendingCharacteristicDiscoveryCount = max(0, pendingCharacteristicDiscoveryCount - 1)
                finalizeChannelSelectionIfReady()
            }
            if let error {
                lastPrintError = AppError.writeFailed(error.localizedDescription).localizedDescription
                logError("Characteristic discovery failed for service \(service.uuid.uuidString): \(error.localizedDescription)")
                return
            }
            guard let characteristics = service.characteristics else { return }
            for characteristic in characteristics {
                let properties = characteristic.properties
                logInfo("Characteristic UUID: \(characteristic.uuid.uuidString) properties=\(properties)")
                if supportsWrite(characteristic) {
                    allDiscoveredWritableCharacteristics.append(characteristic)
                }
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        Task { @MainActor in
            finishWrite(with: error)
        }
    }

    nonisolated func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        Task { @MainActor in
            guard let waiter = withoutResponseWaiter else { return }
            withoutResponseWaiter = nil
            waiter.resume()
        }
    }
}
