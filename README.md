# STLLSNAPS iPad Photobooth Printer App (Milestone 1)

SwiftUI iPad app focused on BLE ESC/POS thermal printing reliability for POS-8360-L style printers.

## Implemented Milestone Screens

- Welcome
- Print Settings / Admin
- Print (text test + raster image test)
- Connection Diagnostics

## Source Layout

- `PhotoboothPrinterApp/Bluetooth/`
  - `BluetoothPrinterManager.swift`
  - `PeripheralSelection.swift`
- `PhotoboothPrinterApp/Printing/`
  - `EscPosEncoder.swift`
  - `ReceiptTemplate.swift`
  - `RasterEncoder.swift`
  - `PrintJobQueue.swift`
- `PhotoboothPrinterApp/Features/Admin/`
  - `AdminSettingsView.swift`
  - `AdminSettingsViewModel.swift`
- `PhotoboothPrinterApp/Features/Print/`
  - `PrintView.swift`
  - `PrintViewModel.swift`
- `PhotoboothPrinterApp/Shared/`
  - `AppSettings.swift`
  - `PrinterProfile.swift`
  - `AppError.swift`

## Build / Run

1. In Xcode, create a new **iOS App** project named `PhotoboothPrinterApp` (SwiftUI, Swift, iPad deployment target latest stable).
2. Drag the `PhotoboothPrinterApp/` folder files into the app target (copy if needed).
3. Drag `PhotoboothPrinterAppTests/` files into the test target.
4. In the app target `Info.plist`, add:
   - `NSBluetoothAlwaysUsageDescription`: `Bluetooth is required to connect to the thermal printer.`
   - `NSBluetoothPeripheralUsageDescription`: `Bluetooth is required to connect to the thermal printer.`
5. Run on a real iPad (BLE thermal printing cannot be validated on simulator).

## Verify Printer Connection + Print Channel

1. Open **Print Settings / Admin**.
2. Tap **Start Scan** and confirm peripherals appear.
3. Tap **Connect** on your printer.
4. Open **Print + Diagnostics** and verify:
   - Bluetooth state is `poweredOn`
   - Connection status is `Connected` (not just connected link)
   - Writable characteristic UUID is present
5. Tap **Print text-only test**.
6. Confirm `Last successful print` updates and `Last print error` remains `-`.
7. Tap **Print image test** and verify raster print output.

## Troubleshooting

### Connected but not printing

- Check diagnostics: `Writable characteristic` must not be `-`.
- Set explicit `service UUID` and `write UUID` in Admin if auto discovery picked wrong characteristic.
- Ensure printer is in BLE mode (not classic Bluetooth serial mode).
- Confirm payload size/chunking by retrying text-only test before image job.

### Slow connection

- Keep iPad close to printer during service/characteristic discovery.
- Disable noisy BLE devices nearby during pairing tests.
- Set explicit service and write UUIDs to skip broad discovery.
- Keep `Auto Reconnect` on for booth scenarios.

### Cut not working

- Ensure profile is `POS-8360-L` and `Auto Cut` toggle is enabled.
- Some models require partial/fallback cut variants; adjust encoder to use `cutPartial`, `cutFallbackA`, or `cutFallbackB`.
- Add extra feeds (`feedLines` or `dotFeed`) before cut if blade only triggers after paper advance.
