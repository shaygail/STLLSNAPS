import SwiftUI
import UIKit

struct ReceiptPreviewView: View {
    let settings: AppSettings
    @ObservedObject var printViewModel: PrintViewModel
    let capturedImages: [UIImage]
    let onRetake: () -> Void
    @State private var showDone = false
    @State private var isPrinting = false
    @State private var isUploading = false
    @State private var sessionQRPayload: String = ""
    @State private var errorMessage: String?
    @State private var uploadWarningMessage: String?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                BoothTheme.background.ignoresSafeArea()

                VStack(spacing: 14) {
                    Spacer(minLength: 42)
                    VStack(spacing: 6) {
                        Text("PREVIEW")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .tracking(3)
                            .foregroundStyle(.black.opacity(0.35))
                        Text("Are you satisfied with this strip?")
                            .font(.system(size: 32, weight: .regular, design: .rounded))
                            .foregroundStyle(BoothTheme.primaryText)
                    }

                    previewCard(availableWidth: geometry.size.width)

                    HStack(spacing: 10) {
                        Button("Retake") {
                            onRetake()
                        }
                        .buttonStyle(BoothSecondaryButton())
                        .frame(maxWidth: 160)

                        Button("Looks Good - Continue") {
                            Task {
                                guard printViewModel.printerManager.isChannelReady else {
                                    errorMessage = "Printer is not connected. Please reconnect in Admin, then try again."
                                    return
                                }
                                let baseURL = settings.qrBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !baseURL.isEmpty else {
                                    errorMessage = "Digital base URL is missing. Set it in Admin settings."
                                    return
                                }

                                let sessionID = datedSessionCode()
                                let uploadImage = BoothStripComposer.makeStripImage(
                                    layout: settings.selectedLayout,
                                    photos: capturedImages,
                                    paperWidth: settings.paperWidth,
                                    photoAlpha: CGFloat(settings.photoLightness)
                                )

                                isUploading = true
                                let payload: String
                                let fallbackPayload = fallbackSessionURL(sessionID: sessionID)
                                do {
                                    let uploadedURL = try await PhotoUploadService.createDigitalSlip(
                                        uploadImage,
                                        baseURL: baseURL,
                                        apiKey: settings.photoUploadBearerToken
                                    )
                                    payload = uploadedURL.absoluteString
                                } catch {
                                    payload = fallbackPayload
                                    uploadWarningMessage = "Photo upload failed. Printed with fallback QR. \(error.localizedDescription)"
                                }

                                isUploading = false
                                isPrinting = true
                                sessionQRPayload = payload
                                printViewModel.setCapturedPhotos(capturedImages)
                                let success = await printViewModel.printCapturedStrip(qrPayload: payload)
                                isPrinting = false
                                if success {
                                    showDone = true
                                    if uploadWarningMessage != nil {
                                        errorMessage = uploadWarningMessage
                                        uploadWarningMessage = nil
                                    }
                                } else {
                                    errorMessage = printViewModel.statusMessage
                                }
                            }
                        }
                        .buttonStyle(BoothPrimaryButton())
                        .frame(maxWidth: 240)
                        .disabled(isPrinting || isUploading)
                    }

                    Button("Preview QR (No Print)") {
                        Task {
                            await previewQRWithoutPrinting()
                        }
                    }
                    .buttonStyle(BoothSecondaryButton())
                    .frame(maxWidth: 300)
                    .disabled(isPrinting || isUploading)

                    if isUploading {
                        ProgressView("Uploading photo...")
                            .font(.footnote)
                    } else if isPrinting {
                        ProgressView("Printing...")
                            .font(.footnote)
                    }

                    Text(printViewModel.printerManager.isChannelReady ? "Printer status: Connected" : "Printer status: Not connected")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(printViewModel.printerManager.isChannelReady ? Color.green.opacity(0.8) : Color.red.opacity(0.8))

                    Spacer()
                }
                .padding(.horizontal, 28)
            }
        }
        .navigationBarBackButtonHidden(true)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            printViewModel.printerManager.refreshUSBConnection()
        }
        .navigationDestination(isPresented: $showDone) {
            DoneQRView(qrPayload: sessionQRPayload) {
                onRetake()
            }
        }
        .alert("Unable to Continue", isPresented: Binding(
            get: { errorMessage != nil },
            set: { newValue in
                if !newValue { errorMessage = nil }
            }
        )) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "Unknown error")
        }
    }

    private func datedSessionCode() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyMMdd"
        return "\(formatter.string(from: .now))-\(shortSessionCode())"
    }

    private func shortSessionCode(length: Int = 8) -> String {
        let alphabet = Array("23456789ABCDEFGHJKLMNPQRSTUVWXYZ")
        var code = ""
        code.reserveCapacity(length)
        for _ in 0..<length {
            if let random = alphabet.randomElement() {
                code.append(random)
            }
        }
        return code
    }

    private func fallbackSessionURL(sessionID: String) -> String {
        let base = settings.qrBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "https://stllhaus-photobooth.vercel.app"
            : settings.qrBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let separator = base.contains("?") ? "&" : "?"
        return "\(base)\(separator)session=\(sessionID)"
    }

    @MainActor
    private func previewQRWithoutPrinting() async {
        let baseURL = settings.qrBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !baseURL.isEmpty else {
            errorMessage = "Digital base URL is missing. Set it in Admin settings."
            return
        }

        let sessionID = datedSessionCode()
        let uploadImage = BoothStripComposer.makeStripImage(
            layout: settings.selectedLayout,
            photos: capturedImages,
            paperWidth: settings.paperWidth,
            photoAlpha: CGFloat(settings.photoLightness)
        )

        isUploading = true
        defer { isUploading = false }

        do {
            let uploadedURL = try await PhotoUploadService.createDigitalSlip(
                uploadImage,
                baseURL: baseURL,
                apiKey: settings.photoUploadBearerToken
            )
            sessionQRPayload = uploadedURL.absoluteString
            showDone = true
        } catch {
            sessionQRPayload = fallbackSessionURL(sessionID: sessionID)
            showDone = true
            errorMessage = "QR preview used fallback link because upload failed. \(error.localizedDescription)"
        }
    }

    private func previewCard(availableWidth: CGFloat) -> some View {
        let cardWidth = min(availableWidth * 0.58, 510)
        let cardHeight = cardWidth * 1.38
        let preview = BoothStripComposer.makeStripImage(
            layout: settings.selectedLayout,
            photos: capturedImages,
            paperWidth: settings.paperWidth,
            photoAlpha: CGFloat(settings.photoLightness)
        )

        return ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(BoothTheme.softCard)
                .shadow(color: .black.opacity(0.06), radius: 12, y: 4)

            VStack(spacing: 12) {
                Image(uiImage: preview)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .padding(.horizontal, 20)
                    .padding(.top, 20)

                Divider()
                    .background(.black.opacity(0.2))
                    .padding(.horizontal, 20)

                Text("Layout: \(settings.selectedLayout.rawValue)")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.black.opacity(0.65))
                    .padding(.bottom, 16)
            }
            .background(
                RoundedRectangle(cornerRadius: 25, style: .continuous)
                    .fill(.white.opacity(0.45))
                    .padding(10)
            )
        }
        .frame(width: cardWidth, height: cardHeight)
    }
}
