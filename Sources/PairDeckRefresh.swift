// PairDeck • SideStoreSupport target. No account, VPN or pairing mutation.
// SPDX-License-Identifier: AGPL-3.0-only
import Foundation

@available(iOS 17.0, *)
@objc(PairDeckRefreshService)
final class PairDeckRefreshService: NSObject {
    private static let gate = PDGate()

    // Called only after the host obtains explicit confirmation.
    @objc static func performManualRefresh() -> Bool {
        guard !UserDefaults.isSideStore(), let token = gate.enter() else { return false }
        PDReceipt(.running).save()
        Task {
            try? await run(token: token, identifier: "RefreshAllIntent",
                           typeName: "9SideStore20RefreshAllAppsIntentV",
                           progress: Progress(totalUnitCount: 100))
        }
        return true
    }

    static func fromIntent(identifier: String, typeName: String, progress: Progress) async throws {
        guard let token = gate.enter() else {
            throw PDOnce.failure(PDProblem.busy.help)
        }
        PDReceipt(.running).save()
        try await run(token: token, identifier: identifier, typeName: typeName, progress: progress)
    }

    private static func run(token: UUID, identifier: String, typeName: String, progress: Progress) async throws {
        // Do not reuse a process or listener whose old callback is still in flight.
        defer { gate.leave(token, cooldown: 6) }
        do {
            let handler = RefreshHandler()
            handler.progress = progress
            try await handler.startRefresh(identifier: identifier, mangledName: typeName)
            // The aggregate callback is NOT proof that each expiry date advanced.
            PDReceipt(.returned).save()
        } catch {
            let reason = error is CancellationError ? PDProblem.interrupted : PDProblem.classify(error.localizedDescription)
            let uncertain = reason == .timeout || reason == .interrupted
            PDReceipt(uncertain ? .uncertain : .failed, reason).save()
            // Keep technical details in SideStore; don't put them into banner notifications.
            throw PDOnce.failure(reason.title + " · " + reason.help)
        }
    }
}
