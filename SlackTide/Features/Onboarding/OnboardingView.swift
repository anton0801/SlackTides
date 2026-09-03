import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var store: AppStore
    @State private var page = 0

    private let pages: [OnboardingPage] = [
        OnboardingPage(
            title: "Fish Do Not\nRead Calendars",
            body: "A national bite calendar gives the same answer to everyone. But the lake twenty minutes away and the river an hour away are not obeying the same things on the same morning.\n\nSlack Tide works out a window for one spot, on one day, from what is happening at that spot.",
            accent: Palette.teal,
            seed: 2,
            artwork: "onboarding-zeus"
        ),
        OnboardingPage(
            title: "Pressure Falling\nIs the Signal",
            body: "It is not the number on the barometer that matters. It is which way it has been going for the last day.\n\nA steady 1004 hPa and a 1004 hPa that has dropped nine points since last night are two different days. The app reads the trend, not the reading, and tells you which one you have.",
            accent: Palette.coral,
            seed: 5,
            artwork: "onboarding-storm"
        ),
        OnboardingPage(
            title: "Your Spot Knows\nBetter Than a Table",
            body: "Every catch you log keeps the conditions it happened in. So does every blank.\n\nAfter a handful of trips the app stops quoting the general model at you and starts telling you what has actually worked on your water — including the winds that have never produced a thing.",
            accent: Palette.sun,
            seed: 8,
            artwork: "onboarding-oracle"
        ),
        OnboardingPage(
            title: "Add Your\nFirst Spot",
            body: "A spot is where everything hangs off: the window, the trip, the gear check, the catches, the record.\n\nNo account, no sign-up. Set your profile, drop one pin, and the app starts working.",
            accent: Palette.catchMark,
            seed: 11,
            artwork: "onboarding-harbor"
        )
    ]

    var body: some View {
        ZStack {
            TideBackground()

            VStack(spacing: 0) {
                TabView(selection: $page) {
                    ForEach(pages.indices, id: \.self) { index in
                        OnboardingPageView(page: pages[index])
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                VStack(spacing: 14) {
                    PageIndicator(count: pages.count, current: page)

                    PrimaryButton(title: page == pages.count - 1 ? "Set Up and Add a Spot" : "Next",
                                  fill: pages[page].accent) {
                        if page == pages.count - 1 {
                            store.completeOnboarding()
                        } else {
                            withAnimation(.easeOut(duration: 0.3)) { page += 1 }
                        }
                    }

                    Button {
                        store.completeOnboarding()
                    } label: {
                        Text(page == pages.count - 1 ? " " : "Skip")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.5))
                    }
                    .disabled(page == pages.count - 1)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }
        }
    }
}

private struct OnboardingPage {
    let title: String
    let body: String
    let accent: Color
    let seed: Int
    let artwork: String
}

private struct OnboardingPageView: View {
    let page: OnboardingPage

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 10)

            ZStack {
                Image(page.artwork)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 224)
                    .clipped()
                    .mask(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(page.accent.opacity(0.7), lineWidth: 2))
                Bathymetry(rings: 7, seed: page.seed, color: page.accent, opacity: 0.35,
                           center: UnitPoint(x: 0.62, y: 0.5), spread: 0.9)
                    .frame(height: 224)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            }
            .frame(maxWidth: .infinity)

            OutlineTitle(text: page.title, size: 34, lineWidth: 2.5)
                .padding(.top, 18)

            Text(page.body)
                .font(Typo.body)
                .foregroundStyle(Palette.anchor.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 18)

            Spacer(minLength: 10)
        }
        .padding(.horizontal, 24)
    }
}

private struct PageIndicator: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { index in
                RisingWaveFill(progress: index <= current ? 1 : 0, amplitude: 2, period: 20)
                    .fill(Palette.teal)
                    .frame(width: index == current ? 34 : 18, height: 8)
                    .background(Capsule().fill(Palette.anchor.opacity(0.12)))
                    .clipShape(Capsule())
                    .animation(.easeOut(duration: 0.3), value: current)
            }
        }
    }
}
