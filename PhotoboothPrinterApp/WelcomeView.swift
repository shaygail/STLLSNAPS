import SwiftUI
import UIKit

struct WelcomeView: View {
    @ObservedObject var adminViewModel: AdminSettingsViewModel
    @ObservedObject var printViewModel: PrintViewModel
    @State private var showAdmin = false
    @State private var showChooseLayout = false

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topTrailing) {
                BoothTheme.background.ignoresSafeArea()

                VStack(spacing: 18) {
                    Spacer(minLength: 34)

                    VStack(spacing: 8) {
                        LogoHeader()
                        Text("RECEIPT PHOTOBOOTH")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .tracking(4.5)
                            .foregroundStyle(BoothTheme.secondaryText)
                    }

                    Button {
                        showChooseLayout = true
                    } label: {
                        welcomeCard(availableWidth: geometry.size.width)
                    }
                    .buttonStyle(.plain)

                    Text("CAMERA IS USED ONLY FOR YOUR PHOTO")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .tracking(3)
                        .foregroundStyle(Color.black.opacity(0.3))
                        .padding(.top, 2)

                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 26)

                Button("ADMIN") {
                    showAdmin = true
                }
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .tracking(1.8)
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(.white.opacity(0.6), in: Capsule())
                .overlay(Capsule().strokeBorder(.black.opacity(0.08), lineWidth: 1))
                .foregroundStyle(BoothTheme.secondaryText)
                .padding(.top, 16)
                .padding(.trailing, 22)
            }
        }
        .navigationBarBackButtonHidden(true)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $showAdmin) {
            AdminSettingsView(viewModel: adminViewModel)
        }
        .navigationDestination(isPresented: $showChooseLayout) {
            ChooseLayoutView(settings: printViewModel.settings, printViewModel: printViewModel)
        }
    }

    private func welcomeCard(availableWidth: CGFloat) -> some View {
        let cardWidth = min(availableWidth * 0.66, 620)
        let cardHeight = cardWidth * 1.38

        return ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(BoothTheme.softCard)
                .shadow(color: .black.opacity(0.06), radius: 12, y: 4)

            VStack(spacing: 12) {
                ZStack {
                    Rectangle()
                        .fill(Color.white.opacity(0.25))
                    Rectangle()
                        .stroke(.black.opacity(0.58), lineWidth: 1)
                    Text("TAP TO START")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .tracking(2)
                        .foregroundStyle(BoothTheme.primaryText)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)

                Divider()
                    .background(.black.opacity(0.2))
                    .padding(.horizontal, 20)

                HStack {
                    Text("STLL SNAPS")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(.black.opacity(0.75))
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(boothDateLine)
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .tracking(0.8)
                        Text(boothTimeLine)
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        Text("New Plymouth, NZ")
                            .font(.system(size: 11, weight: .regular, design: .rounded))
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

    private var boothDateLine: String {
        let date = Date.now
        let weekday = date.formatted(.dateTime.weekday(.wide)).uppercased()
        let day = date.formatted(.dateTime.day())
        let month = date.formatted(.dateTime.month(.wide)).uppercased()
        return "\(weekday), \(day) \(month)"
    }

    private var boothTimeLine: String {
        Date.now.formatted(.dateTime.hour(.defaultDigits(amPM: .abbreviated)).minute())
    }
}

private struct LogoHeader: View {
    var body: some View {
        Text("STLL SNAPS")
            .font(.system(size: 50, weight: .light, design: .rounded))
            .tracking(6)
            .foregroundStyle(Color.black.opacity(0.85))
    }
}
