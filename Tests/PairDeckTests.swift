// SPDX-License-Identifier: AGPL-3.0-only
import Foundation
import CoreGraphics

@main
struct PairDeckTests {
    static func main() async throws {
        var count = 0
        func check(_ value: Bool, _ label: String) {
            precondition(value, "failed: \(label)")
            count += 1
        }
        for (w, h) in [(1366,1024), (1024,1366), (1194,834), (834,1194), (768,1024), (680,630),
                       (810,740), (640,842), (1040,440), (960,680), (430,840), (1180,820)] {
            for right in [false, true] {
                let safe = CGRect(x: 13, y: 31, width: w, height: h)
                guard let layout = PDLayout.make(in: safe, dock: 80, onRight: right) else {
                    preconditionFailure("expected layout \(safe)")
                }
                let a = layout.first, b = layout.second
                check(safe.contains(a) && safe.contains(b), "safe insets")
                check(!a.intersects(b) && a.size == b.size, "two independent equal windows")
                check(a.minY >= safe.minY + 64 && b.minY >= safe.minY + 64, "toolbar")
                check(a.width >= 290 && a.height >= 232, "minimum size")
                check(right ? b.maxX <= safe.maxX - 80 : a.minX >= safe.minX + 80, "dock reservation")
                check(layout.sideBySide ? b.minX - a.maxX == 12 : b.minY - a.maxY == 12, "gap")
            }
        }
        check(PDLayout.make(in: CGRect(x: 0,y: 0,width: 320,height: 340), dock: 0, onRight: false) == nil, "no room")
        check(PDLayout.make(in: .zero, dock: 80, onRight: true) == nil, "zero area")
        check(PDLayout.make(in: .null, dock: 80, onRight: true) == nil, "no overlap")
        check(PDLayout.make(in: CGRect(x: 0,y: 0,width: 1200,height: 800), dock: 0, onRight: true)?.sideBySide == true, "landscape")
        check(PDLayout.make(in: CGRect(x: 0,y: 0,width: 800,height: 1200), dock: 0, onRight: true)?.sideBySide == false, "portrait")

        let x = PDSlot(app: "a", folder: "1"), y = PDSlot(app: "b", folder: "2")
        let z = PDSlot(app: "a", folder: "3"), aliased = PDSlot(app: "b", folder: "1")
        check(PDSlot.valid([x,y]), "A + B")
        check(PDSlot.valid([x,z]), "two containers of A")
        check(!PDSlot.valid([x,x]) && !PDSlot.valid([x,aliased]), "never duplicate storage")
        check(!PDSlot.valid([x]) && !PDSlot.valid([x,y,z]), "count")
        check(PDSlot.valid([PDSlot(app:"a",folder:nil),PDSlot(app:"b",folder:nil)]), "first runs")
        check(!PDSlot.valid([PDSlot(app:"a",folder:nil),x]), "ambiguous container")
        check(PDSlot.toggle(y, in: [x,y]) == [x], "deselect")
        check(PDSlot.toggle(z, in: [x,y]) == [x,z], "change second")
        let favorite = try JSONDecoder().decode([PDSlot].self, from: JSONEncoder().encode([x,z]))
        check(favorite == [x,z], "local favorite")
        let cases: [(String, PDProblem)] = [
            ("SideStore.OperationError 1414",.network), ("1006",.pairing),
            ("invalid host ID",.pairing), ("配对文件无效",.pairing), ("1412",.server),
            ("HTTP 503",.server), ("Anisette",.server), ("SideStore.OperationError 1012",.appGroup),
            ("1004",.login), ("3002",.login), ("27",.link), ("minimuxer.MinimuxerError 27",.link),
            ("LiveProcess extension not found",.extensionMissing), ("PD:no-extension",.extensionMissing),
            ("PD:busy",.busy), ("PD:timeout",.timeout), ("PD:interrupted",.interrupted),
            ("PD:store-folder",.appGroup), ("Provisioning profile",.signing), ("另一个问题",.unknown),
            ("14140",.unknown), ("version 27.2",.unknown)
        ]
        for (message, expected) in cases {
            let d = PDProblem.classify(message)
            check(d == expected && !d.title.isEmpty && !d.help.isEmpty, "diagnostic \(message)")
        }
        for category in PDProblem.allCases {
            check(PDProblem.classify("PD:category:" + category.rawValue) == category, "private relay")
        }
        let now = Date(timeIntervalSince1970: 1000)
        let receipt = PDReceipt(.running, at: now)
        check(receipt.checked(at: now.addingTimeInterval(10)).phase == .running, "still running")
        check(receipt.checked(at: now.addingTimeInterval(391)).phase == .uncertain, "stale")
        check(receipt.checked(at: now.addingTimeInterval(-60)).phase == .uncertain, "bad clock")
        let privateSample = "account-not-to-be-stored: 1414"
        let encoded = try JSONEncoder().encode(PDReceipt(.failed, PDProblem.classify(privateSample)))
        let object = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
        check(Set(object.keys) == ["at", "phase", "problem"], "only three receipt fields")
        check(!String(decoding:encoded,as:UTF8.self).contains("account-not-to-be-stored"), "privacy")
        let gate = PDGate()
        let token = gate.enter()!
        check(gate.owns(token) && gate.enter() == nil, "busy")
        gate.leave(UUID())
        check(gate.owns(token), "wrong owner")
        gate.leave(token)
        check(gate.enter() != nil && !gate.owns(token), "new owner")
        let cooled = PDGate()
        cooled.leave(cooled.enter()!, cooldown: 2)
        check(cooled.enter() == nil, "delayed shutdown")
        let early = PDOnce()
        check(early.finish(), "early result")
        check(!early.finish(PDOnce.failure("late")), "never overwrite")
        try await early.wait(seconds: 1)
        do { try await early.wait(seconds: 0.01); preconditionFailure("accepted second waiter") }
        catch { check(PDProblem.classify(error.localizedDescription) == .busy, "second waiter denied") }
        let late = PDOnce()
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.03) { late.finish() }
        try await late.wait(seconds: 1)
        check(!late.finish(), "normal callback")
        let timeout = PDOnce()
        do { try await timeout.wait(seconds: 0.03); preconditionFailure("unexpected success") }
        catch { check(PDProblem.classify(error.localizedDescription) == .timeout, "bounded wait") }
        check(!timeout.finish(), "late callback ignored")
        let cancelled = PDOnce()
        let task = Task { try await cancelled.wait(seconds: 2) }
        task.cancel()
        do { try await task.value; preconditionFailure("ignored cancellation") }
        catch { check(error is CancellationError, "cancellation") }
        for _ in 0..<48 {
            let signal = PDOnce()
            await withTaskGroup(of: Bool.self) { group in
                for _ in 0..<8 { group.addTask { signal.finish() } }
                var winners = 0
                for await won in group { if won { winners += 1 } }
                check(winners == 1, "one reply wins")
            }
            try await signal.wait(seconds: 1)
        }
        print("PASS: \(count) assertions — pair layout, identity, privacy, failure mapping, once-only completion, cancellation and concurrency")
    }
}
