import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

struct DoneQRView: View {
    let qrPayload: String
    let onStartOver: () -> Void
    @Environment(\.openURL) private var openURL
    @State private var showOpenError = false

    private var normalizedURL: URL? {
        let trimmed = qrPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return URL(string: trimmed)
    }

    var body: some View {
        ZStack {
            BoothTheme.background.ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer()
                Text("All done")
                    .font(.system(size: 38, weight: .bold, design: .rounded))
                    .foregroundStyle(BoothTheme.primaryText)
                Text("Scan to view your digital receipt keepsake.")
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(BoothTheme.secondaryText)

                if let url = normalizedURL, let image = qrImage(from: url.absoluteString) {
                    Button {
                        openLink()
                    } label: {
                        VStack(spacing: 10) {
                            Image(uiImage: image)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 220, height: 220)
                            Text("Tap QR to open link")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .tracking(1.2)
                                .foregroundStyle(BoothTheme.secondaryText)
                                .textCase(.uppercase)
                        }
                        .padding(16)
                        .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(.black.opacity(0.08), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                } else {
                    VStack(spacing: 8) {
                        Text("No digital link")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundStyle(BoothTheme.primaryText)
                        Text("Your strip printed, but the online link could not be created. Check upload endpoint and Wi-Fi.")
                            .font(.system(size: 13, weight: .regular, design: .rounded))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(BoothTheme.secondaryText)
                    }
                    .padding(16)
                    .frame(maxWidth: 320)
                    .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(.black.opacity(0.08), lineWidth: 1))
                }

                if let url = normalizedURL {
                    Button(url.absoluteString) {
                        openLink()
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .underline()
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 10)
                    .textSelection(.enabled)
                } else {
                    Text("Digital keepsake link unavailable this time.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Button("Open link") {
                    openLink()
                }
                .buttonStyle(BoothSecondaryButton())
                .frame(maxWidth: 260)
                .disabled(normalizedURL == nil)

                if let url = normalizedURL {
                    ShareLink(item: url) {
                        Text("Share link")
                    }
                    .buttonStyle(BoothSecondaryButton())
                    .frame(maxWidth: 260)
                }

                Button("Start over") {
                    onStartOver()
                    NotificationCenter.default.post(name: .resetToWelcome, object: nil)
                }
                .buttonStyle(BoothPrimaryButton())
                .frame(maxWidth: 260)

                Spacer()
            }
            .padding(24)
        }
        .navigationBarBackButtonHidden(true)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .alert("Open failed", isPresented: $showOpenError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Could not open the link.")
        }
    }

    private func openLink() {
        guard let url = normalizedURL else {
            showOpenError = true
            return
        }
        openURL(url) { accepted in
            if !accepted {
                showOpenError = true
            }
        }
    }

    private func qrImage(from text: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = context.createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
