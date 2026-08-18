import SwiftUI

/// Sign in or create an account. Sits between onboarding and the profile setup,
/// because every record from here on belongs to an account.
struct AuthView: View {
    @EnvironmentObject private var auth: AuthStore

    enum Mode: String, CaseIterable, Identifiable {
        case signIn, register
        var id: String { rawValue }
        var title: String { self == .signIn ? "Sign In" : "Create Account" }
    }

    @State private var mode: Mode = .signIn
    @State private var email = ""
    @State private var password = ""
    @State private var confirmation = ""
    @State private var displayName = ""
    @State private var showServerField = false
    @State private var serverURL = APIConfig.baseURL.absoluteString
    @FocusState private var focused: Field?

    private enum Field { case email, password, confirmation, name }

    private var emailLooksValid: Bool {
        let trimmed = email.trimmed
        return trimmed.count >= 5 && trimmed.contains("@") && trimmed.contains(".")
    }

    private var passwordLongEnough: Bool { password.count >= 10 }

    private var canSubmit: Bool {
        guard emailLooksValid, passwordLongEnough, !auth.isWorking else { return false }
        if mode == .register { return password == confirmation }
        return true
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            TideBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    Bathymetry(rings: 6, seed: 6, color: Palette.teal, opacity: 0.3,
                               center: UnitPoint(x: 0.7, y: 0.5), spread: 0.85)
                        .frame(height: 130)
                        .padding(.top, 10)

                    OutlineTitle(text: mode == .signIn ? "Sign In" : "Create\nAccount", size: 36)

                    Text(mode == .signIn
                         ? "Your spots, trips and catches live in your account, so they survive a lost phone and follow you to the next one."
                         : "One account holds your spots, your trips and every catch with the conditions it came in. Ten characters or more for the password — length beats symbols.")
                        .font(Typo.body)
                        .foregroundStyle(Palette.anchor.opacity(0.78))
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        ForEach(Mode.allCases) { option in
                            Chip(title: option.title, isActive: mode == option) {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    mode = option
                                    auth.lastError = nil
                                }
                            }
                        }
                    }

                    formCard
                    errorCard
                    serverCard
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 130)
            }

            VStack(spacing: 8) {
                PrimaryButton(title: auth.isWorking
                              ? "Working…"
                              : (mode == .signIn ? "Sign In" : "Create Account"),
                              enabled: canSubmit) {
                    Task { await submit() }
                }
                Text("Everything travels over HTTPS. Your password is never stored on this device.")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.anchor.opacity(0.55))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 18)
            .background(
                LinearGradient(colors: [Palette.deep.opacity(0), Palette.deep.opacity(0.97), Palette.deep],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
            )
        }
    }

    // MARK: Form

    private var formCard: some View {
        WaveCard {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    FieldLabel(text: "Email", required: !email.isEmpty && !emailLooksValid)
                    TextField("you@example.com", text: $email)
                        .font(Typo.body)
                        .foregroundStyle(Palette.anchor)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focused, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { focused = .password }
                        .padding(.horizontal, 12)
                        .frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.anchor.opacity(0.04)))
                        .overlay(RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(Palette.anchor.opacity(0.35), lineWidth: 1.5))
                }

                VStack(alignment: .leading, spacing: 6) {
                    FieldLabel(text: "Password")
                    SecureField(mode == .register ? "At least 10 characters" : "Your password",
                                text: $password)
                        .font(Typo.body)
                        .foregroundStyle(Palette.anchor)
                        .textContentType(mode == .register ? .newPassword : .password)
                        .focused($focused, equals: .password)
                        .submitLabel(mode == .register ? .next : .go)
                        .onSubmit {
                            if mode == .register { focused = .confirmation }
                            else { Task { await submit() } }
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.anchor.opacity(0.04)))
                        .overlay(RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(Palette.anchor.opacity(0.35), lineWidth: 1.5))

                    if mode == .register {
                        strengthMeter
                    }
                }

                if mode == .register {
                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: "Repeat password")
                        SecureField("The same again", text: $confirmation)
                            .font(Typo.body)
                            .foregroundStyle(Palette.anchor)
                            .textContentType(.newPassword)
                            .focused($focused, equals: .confirmation)
                            .padding(.horizontal, 12)
                            .frame(height: 46)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.anchor.opacity(0.04)))
                            .overlay(RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(confirmation.isEmpty || confirmation == password
                                              ? Palette.anchor.opacity(0.35) : Palette.coral,
                                              lineWidth: 1.5))
                        if !confirmation.isEmpty && confirmation != password {
                            Text("Those two do not match.")
                                .font(Typo.caption)
                                .foregroundStyle(Palette.coral)
                        }
                    }

                    TideTextField(title: "Your name", text: $displayName,
                                  placeholder: "What the app calls you")
                }
            }
        }
    }

    private var strengthMeter: some View {
        let score = min(1.0, Double(password.count) / 16.0)
        let colour: Color = password.count >= 14 ? Palette.teal
            : (password.count >= 10 ? Palette.sun : Palette.coral)
        return VStack(alignment: .leading, spacing: 4) {
            LevelMeter(value: score, color: colour, height: 6)
            Text(password.isEmpty ? "Ten characters minimum."
                 : (password.count < 10 ? "\(10 - password.count) more to go."
                    : "Long enough. A phrase you can remember beats a short scramble."))
                .font(Typo.caption)
                .foregroundStyle(Palette.anchor.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var errorCard: some View {
        if let error = auth.lastError {
            WaveCard(accent: Palette.coral) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(error.localizedDescription)
                        .font(Typo.body)
                        .foregroundStyle(Palette.anchor)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(error.fieldErrors.sorted(by: { $0.key < $1.key }), id: \.key) { field, message in
                        Text("\(field): \(message)")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.coral)
                    }
                }
            }
        }
    }

    /// Only useful when pointing the app at a different deployment. Hidden by default.
    @ViewBuilder
    private var serverCard: some View {
        if showServerField {
            WaveCard {
                VStack(alignment: .leading, spacing: 10) {
                    TideTextField(title: "Server", text: $serverURL,
                                  placeholder: "https://api.example.com",
                                  autocapitalisation: .never)
                    Text("Must start with https://. The app refuses to send credentials over a plain connection.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.anchor.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                    SecondaryButton(title: "Use This Server") {
                        APIConfig.setBaseURL(serverURL)
                        showServerField = false
                    }
                }
            }
        } else {
            TextLinkButton(title: "Change server") { showServerField = true }
        }
    }

    private func submit() async {
        guard canSubmit else { return }
        focused = nil
        if mode == .signIn {
            await auth.signIn(email: email, password: password)
        } else {
            await auth.register(email: email, password: password, displayName: displayName)
        }
        if auth.state.isSignedIn {
            password = ""
            confirmation = ""
        }
    }
}
