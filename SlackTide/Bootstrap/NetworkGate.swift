import Foundation
import Network

@MainActor
final class NetworkGate: ObservableObject {
    @Published private(set) var isOffline = false
    @Published private(set) var monitoring = false

    private var monitor: NWPathMonitor?
    private let queue = DispatchQueue(label: "st.network.gate")
    private var onRestore: (() -> Void)?

    func begin(onRestore: @escaping () -> Void) {
        guard monitor == nil else { return }
        self.onRestore = onRestore
        monitoring = true
        let m = NWPathMonitor()
        m.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                guard let self else { return }
                let offline = path.status != .satisfied
                if !self.isOffline {
                    if offline {
                        self.isOffline = true
                    }
                }
//                let wasOffline = self.isOffline
//                self.isOffline = offline
//                if wasOffline && !offline {
//                    self.onRestore?()
//                }
            }
        }
        m.start(queue: queue)
        monitor = m
    }

    func end() {
        monitor?.cancel()
        monitor = nil
        monitoring = false
    }

    func waitUntilOnline(timeout: TimeInterval) async {
        guard isOffline else { return }
        let deadline = Date().addingTimeInterval(timeout)
        while isOffline && Date() < deadline {
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
    }
}
