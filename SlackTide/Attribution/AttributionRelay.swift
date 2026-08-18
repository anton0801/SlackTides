import Foundation

actor AttributionRelay {
    static let shared = AttributionRelay()

    private var value: [String: Any]?
    private var waiters: [CheckedContinuation<[String: Any]?, Never>] = []

    func deliver(_ conversion: [String: Any]) {
        value = conversion
        let pending = waiters
        waiters = []
        for waiter in pending { waiter.resume(returning: conversion) }
    }

    func current() -> [String: Any]? { value }

    func waitForConversion(timeout: TimeInterval) async -> [String: Any]? {
        if let value { return value }
        return await withTaskGroup(of: [String: Any]?.self) { group in
            group.addTask { await self.awaitDelivery() }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    private func awaitDelivery() async -> [String: Any]? {
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }
}

final class AttributionCenter: @unchecked Sendable {
    static let shared = AttributionCenter()

    private let lock = NSLock()
    private var _resolvedUnit: String?
    private var _idfa: String?
    private var _senderID: String?

    var deviceUnit: String {
        lock.lock(); defer { lock.unlock() }
        if let unit = _resolvedUnit, !unit.isEmpty { return unit }
        return InstallState.fallbackUnit
    }

    func setResolvedUnit(_ unit: String?) {
        lock.lock(); _resolvedUnit = unit; lock.unlock()
    }

    var idfa: String? {
        get { lock.lock(); defer { lock.unlock() }; return _idfa }
        set { lock.lock(); _idfa = newValue; lock.unlock() }
    }

    var senderID: String? {
        get { lock.lock(); defer { lock.unlock() }; return _senderID }
        set { lock.lock(); _senderID = newValue; lock.unlock() }
    }
}
