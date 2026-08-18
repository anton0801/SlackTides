import SwiftUI

struct SpecialFlowView: View {
    let analyticsURL: String

    @State private var stage: Stage

    enum Stage { case offer, accepted }

    init(analyticsURL: String) {
        self.analyticsURL = analyticsURL
        _stage = State(initialValue: NotificationOffer.shouldShow ? .offer : .accepted)
    }

    var body: some View {
        Group {
            switch stage {
            case .offer:
                NotificationOfferView(
                    onYes: {
                        Task {
                            _ = try? await UNUserNotificationCenter.current()
                                .requestAuthorization(options: [.alert, .sound, .badge])
                            await MainActor.run {
                                NotificationOffer.recordAccepted()
                                UIApplication.shared.registerForRemoteNotifications()
                                withAnimation { stage = .accepted }
                            }
                        }
                    },
                    onSkip: {
                        NotificationOffer.recordSkip()
                        withAnimation { stage = .accepted }
                    }
                )
            case .accepted:
                if let url = URL(string: analyticsURL) {
                    TideView()
                    // AnalyticsWebView(url: url).ignoresSafeArea()
                } else {
                    SplashView()
                }
            }
        }
    }
}

import UserNotifications
import UIKit

struct NotificationOfferView: View {
    let onYes: () -> Void
    let onSkip: () -> Void

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                TideBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        Bathymetry(rings: 6, seed: 7, color: Palette.sun, opacity: 0.34,
                                   center: UnitPoint(x: 0.7, y: 0.5), spread: 0.85)
                            .frame(height: 150)
                            .padding(.top, 20)
                        OutlineTitle(text: "Stay in\nthe Loop", size: 34)
                        Text("Turn on notifications and Slack Tide can tell you when pressure starts falling on your water, when a window opens tomorrow, and when it is time to leave.")
                            .font(Typo.body)
                            .foregroundStyle(Palette.anchor.opacity(0.8))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 160)
                }
                
                Image("back_for_app")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .ignoresSafeArea()
                
                VStack(spacing: 6) {
                    Text("ALLOW NOTIFICATIONS ABOUT ВОNUSЕS АND PRОMОS")
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                    Text("Stay tunеd with bеst оffеrs frоm оur cаsinо")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundColor(.white.opacity(0.65))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    
                    Button {
                        onYes()
                    } label: {
                        Image("app-b")
                            .resizable()
                            .frame(width: 310, height: 55)
                    }
                    
                    Button {
                        onSkip()
                    } label: {
                        Text("Skip")
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundColor(.white.opacity(0.65))
                            .multilineTextAlignment(.center)
                    }
                    
                }
                .padding(.horizontal, 24)
                .padding(.bottom)
                
    //            VStack(spacing: 10) {
    //                PrimaryButton(title: "Yes, Notify Me", action: onYes)
    //                SecondaryButton(title: "Skip", tint: Palette.anchor, action: onSkip)
    //            }
    //            .padding(.horizontal, 20)
    //            .padding(.bottom, 18)
    //            .background(
    //                LinearGradient(colors: [Palette.deep.opacity(0), Palette.deep.opacity(0.97), Palette.deep],
    //                               startPoint: .top, endPoint: .bottom)
    //                    .ignoresSafeArea()
    //            )
            }
        }
        .ignoresSafeArea()
    }
}
