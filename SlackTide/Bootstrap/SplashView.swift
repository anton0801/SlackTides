import SwiftUI

struct SplashView: View {
    @State private var rings = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()
                TideBackground()
                    .opacity(0.65)
                
                Image("main-app-bg-2")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .ignoresSafeArea()
                    .blur(radius: 2.5)
                    .opacity(0.25)
                VStack(spacing: 20) {
                    Bathymetry(rings: 6, seed: 3, color: Palette.teal, opacity: rings ? 0.42 : 0.16,
                               center: .center, spread: 0.8)
                    .frame(height: 200)
                    .animation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true), value: rings)
                    HStack {
                        OutlineTitle(text: "Slack Tides", size: 32)
                            .frame(maxWidth: 200)
                        ProgressView()
                            .tint(.black)
                    }
                }
                .padding(40)
            }
            .onAppear { rings = true }
        }
        .ignoresSafeArea()
    }
}

struct NoInternetView: View {
    var body: some View {
        GeometryReader { geo in
            ZStack {
                TideBackground()
                
                Image("main-app-bg-2")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .ignoresSafeArea()
                    .blur(radius: 2.5)
                    .opacity(0.25)
                
                VStack(spacing: 16) {
                    Bathymetry(rings: 5, seed: 9, color: Palette.coral, opacity: 0.3,
                               center: .center, spread: 0.8)
                        .frame(height: 150)
                    OutlineTitle(text: "No\nConnection", size: 34, color: Palette.coral)
                        .frame(maxWidth: 300)
                    Text("Please, check your internet connection and restart.")
                        .font(Typo.body)
                        .foregroundStyle(Palette.anchor.opacity(0.78))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        
                    ProgressView()
                        .tint(Palette.teal)
                        .padding(.top, 4)
                }
                .padding(40)
            }
        }
        .ignoresSafeArea()
    }
}

#Preview {
    NoInternetView()
}
