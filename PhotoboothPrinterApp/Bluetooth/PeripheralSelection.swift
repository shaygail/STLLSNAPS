import CoreBluetooth
import Foundation

struct PeripheralSelection: Identifiable, Hashable {
    let id: UUID
    let name: String
    let peripheral: CBPeripheral
    let rssi: NSNumber

    init(peripheral: CBPeripheral, rssi: NSNumber) {
        self.id = peripheral.identifier
        self.name = peripheral.name ?? "Unnamed Peripheral"
        self.peripheral = peripheral
        self.rssi = rssi
    }

    static func == (lhs: PeripheralSelection, rhs: PeripheralSelection) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
