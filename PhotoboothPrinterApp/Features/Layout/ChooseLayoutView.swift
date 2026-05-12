import SwiftUI

struct ChooseLayoutView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var printViewModel: PrintViewModel
    @State private var selectedLayout: LayoutOption = .classicOne
    @State private var showCamera = false
    private let grid = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ZStack {
            BoothTheme.background.ignoresSafeArea()

            VStack(spacing: 14) {
                VStack(spacing: 4) {
                    Text("BEFORE YOUR PHOTO")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .tracking(3)
                        .foregroundStyle(.black.opacity(0.3))
                    Text("Choose photo layout")
                        .font(.system(size: 42, weight: .regular, design: .rounded))
                        .foregroundStyle(BoothTheme.primaryText)
                }

                LazyVGrid(columns: grid, spacing: 12) {
                    ForEach(LayoutOption.allCases) { option in
                        Button {
                            selectedLayout = option
                        } label: {
                            layoutCard(for: option, selected: selectedLayout == option)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: 760)

                Button {
                    settings.selectedLayout = selectedLayout.boothLayout
                    showCamera = true
                } label: {
                    Text("Continue")
                }
                .buttonStyle(BoothPrimaryButton())
                .frame(maxWidth: 320)
                .padding(.top, 8)

                Spacer()
            }
            .padding(.top, 34)
            .padding(.horizontal, 16)
        }
        .navigationBarBackButtonHidden(true)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            selectedLayout = LayoutOption(boothLayout: settings.selectedLayout)
            printViewModel.printerManager.refreshUSBConnection()
        }
        .navigationDestination(isPresented: $showCamera) {
            CameraCaptureView(settings: settings, printViewModel: printViewModel)
        }
    }

    private func layoutCard(for option: LayoutOption, selected: Bool) -> some View {
        VStack(spacing: 14) {
            layoutPreviewStrip(for: option)
                .frame(height: 290)

            Text(option.title)
                .font(.system(size: 24, weight: .semibold, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(.black.opacity(0.8))
                .padding(.bottom, 6)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, minHeight: 430)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(BoothTheme.softCard)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(selected ? .black.opacity(0.7) : .black.opacity(0.08), lineWidth: selected ? 2 : 1)
        )
    }

    private func layoutPreviewStrip(for option: LayoutOption) -> some View {
        VStack(spacing: 4) {
            Text("STLL SNAPS")
                .font(.system(size: 8, weight: .bold, design: .rounded))
                .tracking(1.2)
                .padding(.top, 6)

            Text("RECEIPT PHOTOBOOTH, LOVE THE MEMORY")
                .font(.system(size: 5.5, weight: .medium, design: .rounded))
                .tracking(0.6)
                .foregroundStyle(.black.opacity(0.45))

            VStack(spacing: 4) {
                switch option {
                case .classicOne:
                    stripBlock(.dark)
                case .quietTwo:
                    stripBlock(.dark)
                    stripBlock(.light)
                case .quietThree:
                    stripBlock(.dark)
                    stripBlock(.light)
                    stripBlock(.dark)
                case .quietGrid:
                    HStack(spacing: 3) {
                        stripSquareBlock(.dark)
                        stripSquareBlock(.light)
                    }
                    HStack(spacing: 3) {
                        stripSquareBlock(.mid)
                        stripSquareBlock(.dark)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 4)

            Spacer(minLength: 4)

            VStack(spacing: 2) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(.black.opacity(0.5))
                    .frame(width: 55, height: 3)
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(.black.opacity(0.35))
                    .frame(width: 40, height: 3)
            }
            .padding(.bottom, 8)
        }
        .frame(width: 108)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.white)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.black.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
    }

    private func stripBlock(_ tone: BlockTone, height: CGFloat = 46) -> some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(tone.color)
            .frame(height: height)
    }

    private func stripSquareBlock(_ tone: BlockTone, size: CGFloat = 46) -> some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(tone.color)
            .frame(width: size, height: size)
    }
}

private enum LayoutOption: String, CaseIterable, Identifiable {
    case classicOne = "CLASSIC 1"
    case quietTwo = "QUIET TWO"
    case quietThree = "QUIET THREE"
    case quietGrid = "QUIET GRID"

    var id: String { rawValue }
    var title: String { rawValue }

    var boothLayout: BoothLayout {
        switch self {
        case .classicOne: return .classic1
        case .quietTwo: return .quietTwo
        case .quietThree: return .quietThree
        case .quietGrid: return .quietGrid
        }
    }

    init(boothLayout: BoothLayout) {
        switch boothLayout {
        case .classic1: self = .classicOne
        case .quietTwo: self = .quietTwo
        case .quietThree: self = .quietThree
        case .quietGrid: self = .quietGrid
        }
    }
}

private enum BlockTone {
    case dark
    case mid
    case light

    var color: Color {
        switch self {
        case .dark: return Color.black.opacity(0.32)
        case .mid: return Color.black.opacity(0.24)
        case .light: return Color.black.opacity(0.15)
        }
    }
}
