import SwiftUI

/// The account: who is signed in, what is still waiting to sync, where else you
/// are signed in, and the two ways out — sign out, or delete everything.
struct AccountView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var auth: AuthStore
    @EnvironmentObject private var sync: SyncEngine
    @Environment(\.dismiss) private var dismiss

    @State private var sessions: [RemoteSession] = []
    @State private var showPasswordChange = false
    @State private var currentPassword = ""
    @State private var newPassword = ""
    @State private var passwordMessage: String?
    @State private var confirmSignOut = false
    @State private var showDeleteFlow = false
    @State private var deletePassword = ""
    @State private var deleteConfirmation = ""
    @State private var deleteError: String?
    @State private var signedOutCount: Int?

    private var user: RemoteUser? { auth.state.user }

    var body: some View {
        DetailScaffold(title: "Account", subtitle: user?.email) {
            identityCard
            syncCard
            passwordCard
            sessionsCard
            signOutCard
            deleteCard
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { sessions = await auth.sessions() }
    }

    // MARK: Identity

    private var identityCard: some View {
        WaveCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader("Signed In As")
                Text(user?.email ?? "—")
                    .font(Typo.cardTitle)
                    .foregroundStyle(Palette.anchor)
                    .fixedSize(horizontal: false, vertical: true)
                if let name = user?.displayName, !name.isEmpty {
                    KeyValueRow(key: "Name", value: name)
                }
                if let created = user?.createdAt {
                    KeyValueRow(key: "Account created", value: Fmt.fullDate(created))
                }
                Text("Your records are stored under this account and on this device. Nothing is shared with anyone else.")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.anchor.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Sync

    private var syncCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Sync", trailing: syncTrailing)
            WaveCard(accent: syncAccent) {
                VStack(alignment: .leading, spacing: 12) {
                    switch sync.status {
                    case .idle:
                        Text("Nothing has been synced this session yet.")
                            .font(Typo.bodyBold)
                            .foregroundStyle(Palette.anchor)
                    case .syncing:
                        Text("Settling up with the server…")
                            .font(Typo.bodyBold)
                            .foregroundStyle(Palette.teal)
                    case .synced(let at):
                        Text("Everything is up to date as of \(Fmt.clock(at)).")
                            .font(Typo.bodyBold)
                            .foregroundStyle(Palette.teal)
                    case .failed(let message):
                        Text(message)
                            .font(Typo.bodyBold)
                            .foregroundStyle(Palette.coral)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    let pending = store.sync.pendingCount
                    KeyValueRow(key: "Waiting to go up",
                                value: pending == 0 ? "Nothing" : "\(pending) \(pending == 1 ? "change" : "changes")",
                                valueColor: pending == 0 ? Palette.teal : Palette.sun,
                                monospaced: true)
                    if let last = store.sync.lastPullAt {
                        KeyValueRow(key: "Last pulled", value: Fmt.relativeDay(last) + " " + Fmt.clock(last))
                    }

                    Text("The app works with no signal. Anything logged on the water is kept here and goes up the next time there is a connection.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.anchor.opacity(0.65))
                        .fixedSize(horizontal: false, vertical: true)

                    SecondaryButton(title: sync.status.isRunning ? "Syncing…" : "Sync Now") {
                        Task { await sync.sync(store: store, auth: auth) }
                    }
                }
            }
        }
    }

    private var syncTrailing: String {
        let pending = store.sync.pendingCount
        return pending == 0 ? "up to date" : "\(pending) pending"
    }

    private var syncAccent: Color? {
        if case .failed = sync.status { return Palette.coral }
        return store.sync.pendingCount == 0 ? nil : Palette.sun
    }

    // MARK: Password

    private var passwordCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Password")
            WaveCard {
                VStack(alignment: .leading, spacing: 14) {
                    if showPasswordChange {
                        VStack(alignment: .leading, spacing: 6) {
                            FieldLabel(text: "Current password")
                            SecureField("Current password", text: $currentPassword)
                                .textContentType(.password)
                                .padding(.horizontal, 12)
                                .frame(height: 46)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Palette.anchor.opacity(0.04)))
                                .overlay(RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(Palette.anchor.opacity(0.35), lineWidth: 1.5))
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            FieldLabel(text: "New password")
                            SecureField("At least 10 characters", text: $newPassword)
                                .textContentType(.newPassword)
                                .padding(.horizontal, 12)
                                .frame(height: 46)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Palette.anchor.opacity(0.04)))
                                .overlay(RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(Palette.anchor.opacity(0.35), lineWidth: 1.5))
                        }
                        Text("Changing it signs out every other device on this account.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.65))
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 10) {
                            SecondaryButton(title: "Cancel") {
                                showPasswordChange = false
                                currentPassword = ""
                                newPassword = ""
                                passwordMessage = nil
                            }
                            PrimaryButton(title: "Change",
                                          enabled: newPassword.count >= 10 && !currentPassword.isEmpty
                                                   && !auth.isWorking) {
                                Task {
                                    let ok = await auth.changePassword(current: currentPassword, new: newPassword)
                                    if ok {
                                        passwordMessage = "Changed. Other devices have been signed out."
                                        showPasswordChange = false
                                        currentPassword = ""
                                        newPassword = ""
                                        sessions = await auth.sessions()
                                    } else {
                                        passwordMessage = auth.lastError?.localizedDescription
                                    }
                                }
                            }
                        }
                    } else {
                        SecondaryButton(title: "Change Password") { showPasswordChange = true }
                    }

                    if let passwordMessage {
                        Text(passwordMessage)
                            .font(Typo.caption)
                            .foregroundStyle(passwordMessage.hasPrefix("Changed") ? Palette.teal : Palette.coral)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    // MARK: Sessions

    private var sessionsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Where You Are Signed In", trailing: "\(sessions.count)")
            WaveCard {
                VStack(alignment: .leading, spacing: 12) {
                    if sessions.isEmpty {
                        Text("Only this device, as far as the server knows.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.7))
                    } else {
                        ForEach(sessions) { session in
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(session.deviceName.isEmpty ? "Unnamed device" : session.deviceName)
                                        .font(Typo.bodyBold)
                                        .foregroundStyle(Palette.anchor)
                                    if let used = session.lastUsedAt {
                                        Text("Last used \(Fmt.relativeDay(used)) at \(Fmt.clock(used))")
                                            .font(Typo.caption)
                                            .foregroundStyle(Palette.anchor.opacity(0.6))
                                    }
                                }
                                Spacer()
                                if session.current {
                                    TagPill(text: "This device", color: Palette.teal)
                                }
                            }
                        }
                    }

                    SecondaryButton(title: "Sign Out Other Devices") {
                        Task {
                            signedOutCount = await auth.signOutEverywhere()
                            sessions = await auth.sessions()
                        }
                    }
                    if let signedOutCount {
                        Text(signedOutCount == 0
                             ? "There was nothing else signed in."
                             : "Signed out \(signedOutCount) other \(signedOutCount == 1 ? "device" : "devices").")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.teal)
                    }
                }
            }
        }
    }

    // MARK: Sign out

    private var signOutCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Sign Out")
            WaveCard {
                VStack(alignment: .leading, spacing: 12) {
                    let pending = store.sync.pendingCount
                    if pending > 0 {
                        Text("\(pending) \(pending == 1 ? "change has" : "changes have") not reached the server yet. Sync first, or they stay on this device only.")
                            .font(Typo.body)
                            .foregroundStyle(Palette.coral)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("Everything is on the server. Signing out clears the copy on this device and revokes this session.")
                            .font(Typo.body)
                            .foregroundStyle(Palette.anchor.opacity(0.8))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    SecondaryButton(title: "Sign Out", tint: Palette.coral) { confirmSignOut = true }
                }
            }
        }
        .alert("Sign out?", isPresented: $confirmSignOut) {
            Button("Cancel", role: .cancel) { }
            Button("Sign out", role: .destructive) {
                Task {
                    if store.sync.hasWork {
                        await sync.sync(store: store, auth: auth)
                    }
                    await auth.signOut()
                    store.wipeLocalOnly(keepOnboarding: true)
                    dismiss()
                }
            }
        } message: {
            Text("This session is revoked on the server and the records on this device are cleared. They stay in your account and come back when you sign in again.")
        }
    }

    // MARK: Delete

    private var deleteCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Delete Account")
            WaveCard(accent: Palette.coral) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("This removes the account and every record in it — spots, trips, catches, gear, companions and rules — from the server and from this device. It cannot be undone.")
                        .font(Typo.body)
                        .foregroundStyle(Palette.anchor.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)

                    if showDeleteFlow {
                        VStack(alignment: .leading, spacing: 6) {
                            FieldLabel(text: "Your password", required: true)
                            SecureField("Password", text: $deletePassword)
                                .textContentType(.password)
                                .padding(.horizontal, 12)
                                .frame(height: 46)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Palette.anchor.opacity(0.04)))
                                .overlay(RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(Palette.anchor.opacity(0.35), lineWidth: 1.5))
                        }
                        TideTextField(title: "Type DELETE to confirm", text: $deleteConfirmation,
                                      placeholder: "DELETE", autocapitalisation: .characters)

                        if let deleteError {
                            Text(deleteError)
                                .font(Typo.caption)
                                .foregroundStyle(Palette.coral)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        HStack(spacing: 10) {
                            SecondaryButton(title: "Keep My Account") {
                                showDeleteFlow = false
                                deletePassword = ""
                                deleteConfirmation = ""
                                deleteError = nil
                            }
                            PrimaryButton(title: "Delete Everything",
                                          enabled: !deletePassword.isEmpty
                                                   && deleteConfirmation.trimmed == "DELETE"
                                                   && !auth.isWorking) {
                                Task {
                                    let ok = await auth.deleteAccount(password: deletePassword)
                                    if ok {
                                        store.wipeLocalOnly(keepOnboarding: false)
                                        dismiss()
                                    } else {
                                        deleteError = auth.lastError?.localizedDescription
                                            ?? "That did not work."
                                    }
                                }
                            }
                        }
                    } else {
                        SecondaryButton(title: "Delete My Account", tint: Palette.coral) {
                            showDeleteFlow = true
                        }
                    }
                }
            }
        }
    }
}
