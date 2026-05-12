import AVFoundation
import SwiftUI
import UIKit

struct CameraCaptureView: View {
    @ObservedObject var printViewModel: PrintViewModel
    @StateObject private var viewModel: CameraCaptureViewModel
    @State private var showPreview = false
    @State private var flashOpacity: Double = 0
    @State private var showCaptureBadge = false

    init(settings: AppSettings, printViewModel: PrintViewModel) {
        self.printViewModel = printViewModel
        _viewModel = StateObject(wrappedValue: CameraCaptureViewModel(settings: settings))
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                BoothTheme.background.ignoresSafeArea()

                VStack(spacing: 14) {
                    Spacer(minLength: 32)

                    VStack(spacing: 6) {
                        Text("CAMERA CAPTURE")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .tracking(3)
                            .foregroundStyle(.black.opacity(0.35))
                        Text("Get ready for your photo")
                            .font(.system(size: 40, weight: .regular, design: .rounded))
                            .foregroundStyle(BoothTheme.primaryText)
                    }

                    cameraBoothCard(availableWidth: geometry.size.width)

                    bottomControls

                    Spacer()
                }
                .padding(.horizontal, 24)
            }
        }
        .navigationBarBackButtonHidden(true)
        .navigationTitle("Camera Capture")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await viewModel.prepareCamera()
        }
        .onChange(of: viewModel.captureFeedbackTick) { _, _ in
            showCaptureFeedback()
        }
        .onDisappear {
            viewModel.stopCamera()
        }
        .navigationDestination(isPresented: $showPreview) {
            ReceiptPreviewView(
                settings: viewModel.settings,
                printViewModel: printViewModel,
                capturedImages: viewModel.capturedImages,
                onRetake: {
                    viewModel.resetForRetake()
                    showPreview = false
                }
            )
        }
        .alert("Camera Error", isPresented: Binding(
            get: { viewModel.errorMessage != nil },
            set: { _ in viewModel.errorMessage = nil }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    private func cameraBoothCard(availableWidth: CGFloat) -> some View {
        let cardWidth = min(availableWidth * 0.66, 620)
        let cardHeight = cardWidth * 1.38

        return ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(BoothTheme.softCard)
                .shadow(color: .black.opacity(0.06), radius: 12, y: 4)

            VStack(spacing: 12) {
                ZStack {
                    CameraPreviewView(session: viewModel.camera.session)
                        .clipShape(Rectangle())
                    Rectangle()
                        .fill(.white)
                        .opacity(flashOpacity)
                        .allowsHitTesting(false)
                    Rectangle()
                        .stroke(.black.opacity(0.58), lineWidth: 1)
                    if viewModel.isRunningSequence {
                        Text("\(viewModel.countdown)")
                            .font(.system(size: 92, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.6), radius: 10, y: 3)
                    }
                    if showCaptureBadge {
                        Text("Captured")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(.black.opacity(0.72), in: Capsule())
                            .foregroundStyle(.white)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)

                Divider()
                    .background(.black.opacity(0.2))
                    .padding(.horizontal, 20)

                HStack {
                    Image(systemName: "camera.aperture")
                        .font(.system(size: 20))
                        .foregroundStyle(.black.opacity(0.75))
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Layout: \(viewModel.settings.selectedLayout.rawValue)")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                        Text("Shot \(min(viewModel.completedShots + 1, viewModel.totalShots)) of \(viewModel.totalShots)")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                        Text(viewModel.cameraReady ? "Camera ready" : "Preparing camera...")
                            .font(.system(size: 10.5, weight: .regular, design: .rounded))
                            .foregroundStyle(.black.opacity(0.55))
                    }
                    .foregroundStyle(.black.opacity(0.85))
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 20)
            }
            .background(
                RoundedRectangle(cornerRadius: 25, style: .continuous)
                    .fill(.white.opacity(0.45))
                    .padding(10)
            )
        }
        .frame(width: cardWidth, height: cardHeight)
    }

    private var bottomControls: some View {
        VStack(spacing: 9) {
            Button(viewModel.isRunningSequence ? "Capturing..." : "Start Capture Sequence") {
                Task {
                    let completed = await viewModel.startCaptureSequence()
                    if completed {
                        showPreview = true
                    }
                }
            }
            .buttonStyle(BoothPrimaryButton())
            .frame(maxWidth: 420)
            .disabled(viewModel.isRunningSequence || !viewModel.cameraReady)
            Text("Minimum 5 second timer before each shot.")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .tracking(1.3)
                .foregroundStyle(.black.opacity(0.42))
        }
        .padding(12)
        .frame(maxWidth: .infinity)
    }

    private func showCaptureFeedback() {
        withAnimation(.easeOut(duration: 0.08)) {
            flashOpacity = 0.92
            showCaptureBadge = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            withAnimation(.easeOut(duration: 0.18)) {
                flashOpacity = 0
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.52) {
            withAnimation(.easeOut(duration: 0.2)) {
                showCaptureBadge = false
            }
        }
    }
}

@MainActor
final class CameraCaptureViewModel: ObservableObject {
    @Published var countdown: Int = 5
    @Published var isRunningSequence = false
    @Published var completedShots = 0
    @Published var errorMessage: String?
    @Published var cameraReady = false
    @Published var capturedImages: [UIImage] = []
    @Published var captureFeedbackTick = 0

    let settings: AppSettings
    let camera = CameraSessionManager()

    var totalShots: Int { settings.selectedLayout.requiredShotCount }

    init(settings: AppSettings) {
        self.settings = settings
    }

    func prepareCamera() async {
        do {
            try await camera.prepare()
            camera.start()
            cameraReady = true
        } catch {
            errorMessage = error.localizedDescription
            cameraReady = false
        }
    }

    func stopCamera() {
        camera.stop()
    }

    func startCaptureSequence() async -> Bool {
        guard !isRunningSequence else { return false }
        isRunningSequence = true
        defer { isRunningSequence = false }
        completedShots = 0
        capturedImages = []

        for shotIndex in 0..<totalShots {
            for second in stride(from: 5, through: 1, by: -1) {
                countdown = second
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
            do {
                let image = try await camera.capturePhoto()
                capturedImages.append(image)
                completedShots = shotIndex + 1
                captureFeedbackTick += 1
            } catch {
                errorMessage = "Capture failed: \(error.localizedDescription)"
                return false
            }
        }
        return true
    }

    func resetForRetake() {
        completedShots = 0
        capturedImages = []
        countdown = 5
    }
}

enum CameraSessionError: LocalizedError {
    case unauthorized
    case unavailableInput
    case unavailableOutput
    case captureFailed

    var errorDescription: String? {
        switch self {
        case .unauthorized: return "Camera access denied."
        case .unavailableInput: return "Unable to create camera input."
        case .unavailableOutput: return "Unable to create camera output."
        case .captureFailed: return "Failed to capture photo."
        }
    }
}

@MainActor
final class CameraSessionManager: NSObject, ObservableObject {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private var continuation: CheckedContinuation<UIImage, Error>?

    func prepare() async throws {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        if status == .notDetermined {
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            guard granted else { throw CameraSessionError.unauthorized }
        } else if status != .authorized {
            throw CameraSessionError.unauthorized
        }

        session.beginConfiguration()
        defer { session.commitConfiguration() }

        if let existingInputs = session.inputs as? [AVCaptureDeviceInput] {
            for input in existingInputs {
                session.removeInput(input)
            }
        }
        if session.outputs.contains(output) {
            session.removeOutput(output)
        }

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            throw CameraSessionError.unavailableInput
        }
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw CameraSessionError.unavailableInput }
        session.addInput(input)

        guard session.canAddOutput(output) else { throw CameraSessionError.unavailableOutput }
        session.addOutput(output)
        output.isHighResolutionCaptureEnabled = true
        if #available(iOS 16.0, *) {
            output.maxPhotoQualityPrioritization = .quality
        }
    }

    func start() {
        if !session.isRunning {
            session.startRunning()
        }
    }

    func stop() {
        if session.isRunning {
            session.stopRunning()
        }
    }

    func capturePhoto() async throws -> UIImage {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            let settings = AVCapturePhotoSettings()
            if #available(iOS 16.0, *) {
                settings.maxPhotoDimensions = output.maxPhotoDimensions
            } else {
                settings.isHighResolutionPhotoEnabled = output.isHighResolutionCaptureEnabled
            }
            output.capturePhoto(with: settings, delegate: self)
        }
    }
}

extension CameraSessionManager: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        Task { @MainActor in
            if let error {
                continuation?.resume(throwing: error)
                continuation = nil
                return
            }
            guard let data = photo.fileDataRepresentation(), let image = UIImage(data: data) else {
                continuation?.resume(throwing: CameraSessionError.captureFailed)
                continuation = nil
                return
            }
            continuation?.resume(returning: image)
            continuation = nil
        }
    }
}

struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> CameraPreviewUIView {
        let view = CameraPreviewUIView()
        view.videoPreviewLayer.session = session
        view.videoPreviewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: CameraPreviewUIView, context: Context) {
        uiView.videoPreviewLayer.session = session
    }
}

final class CameraPreviewUIView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var videoPreviewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}
