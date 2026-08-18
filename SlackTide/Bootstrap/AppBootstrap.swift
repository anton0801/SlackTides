import Foundation
import SwiftUI

@MainActor
final class AppBootstrap: ObservableObject {
    struct Result: Equatable {
        var authorized = false
        var analyticsURL: String?
    }

    @Published private(set) var finished = false
    @Published private(set) var result = Result()

    private var running = false
    private var pipelineDone = false
    private let startedAt = Date()

    func run(networkGate: NetworkGate) async {
        guard !running else { return }
        running = true

        Task { await self.pipeline(networkGate: networkGate) }

        let deadline = Date().addingTimeInterval(RigConfig.hardTimeout)
        while !pipelineDone && Date() < deadline {
            try? await Task.sleep(nanoseconds: 150_000_000)
        }
        finished = true
    }

    private func pipeline(networkGate: NetworkGate) async {
        await networkGate.waitUntilOnline(timeout: RigConfig.hardTimeout)
        await DeviceReporter.collect()
        let conversion = await AttributionRelay.shared.waitForConversion(timeout: RigConfig.conversionWait)
        let gate = await DeviceReporter.finalize(conversion: conversion)
        result = Result(authorized: gate.ok, analyticsURL: gate.url)
        if let u = gate.url {
            UserDefaults.standard.set(u, forKey: TideKeys.routeURL)
        }
        pipelineDone = true
    }

    var minSplashElapsed: Bool {
        Date().timeIntervalSince(startedAt) >= RigConfig.minSplash
    }
}
