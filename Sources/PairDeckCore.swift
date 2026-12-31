// PairDeck • 并舟 — shared by the host, SideStoreSupport and macOS tests.
// SPDX-License-Identifier: AGPL-3.0-only
import Foundation
import CoreGraphics

enum PDProblem: String, CaseIterable {
    case extensionMissing, network, pairing, link, login, server, appGroup, signing
    case interrupted, busy, timeout, unknown

    static func classify(_ message: String) -> Self {
        if message.hasPrefix("PD:category:"), let category = Self(rawValue: String(message.dropFirst("PD:category:".count))) {
            return category
        }
        let m = message.lowercased()
        let codes = Set(m.split(whereSeparator: { !$0.isNumber }).map(String.init))
        func has(_ phrases: String...) -> Bool { phrases.contains { m.contains($0) } }
        if has("liveprocess extension not found", "locate liveprocess", "start extension", "pd:no-extension") { return .extensionMissing }
        if has("pd:busy", "another refresh", "already in progress") { return .busy }
        if has("pd:timeout", "timed out", "reasonable time", "超时") { return .timeout }
        if has("pd:interrupted", "quit unexpectedly", "unexpectedly crashed") { return .interrupted }
        if codes.contains("1012") || has("shared app group", "pd:store-folder") { return .appGroup }
        if codes.contains("1004") || codes.contains("3002") || has("not signed in", "未登录") { return .login }
        if codes.contains("1412") || codes.contains("503") || has("anisette", "service unavailable") { return .server }
        if codes.contains("1414") || has("no wi-fi", "no wifi", "wi-fi or vpn", "not connected to wi-fi") { return .network }
        if codes.contains("1006") || has("pairing file", "pairing record", "invalidhostid", "invalid host id", "配对文件") { return .pairing }
        if has("certificate", "provisioning profile", "证书", "描述文件") { return .signing }
        if has("minimuxer", "afc", "device not found", "device is not reachable", "could not connect", "无法连接") || m == "27" { return .link }
        return .unknown
    }

    var title: String {
        switch self {
        case .extensionMissing: return "检查 LiveProcess 扩展"
        case .network: return "检查 Wi-Fi 与 LocalDevVPN"
        case .pairing: return "确认设备身份与配对"
        case .link: return "确认设备是否可达"
        case .login: return "检查 Apple 账户登录"
        case .server: return "认证服务未响应"
        case .appGroup: return "检查应用共享目录"
        case .signing: return "检查签名与开发团队"
        case .interrupted: return "刷新进程意外退出"
        case .busy: return "已有刷新任务"
        case .timeout: return "未收到完成回执"
        case .unknown: return "需要查看 SideStore 原始报错"
        }
    }

    var help: String {
        switch self {
        case .extensionMissing: return "检查签装时是否保留了扩展。先备份，再用同一团队及应用身份原位签装；在 SideStore 选择保留全部扩展（使用主描述文件）。"
        case .network: return "连上 Wi-Fi，并确认当前 VPN 是 LocalDevVPN，而不是 Tailscale。切换 VPN 会中断远控，请在 iPad 上自行操作。"
        case .pairing: return "先确认 Device Reachable，再看 Health Check 中的 Pairing。若明确无效，用可信电脑为这台 iPad 重新配对。不要先清空原配对。"
        case .link: return "先确认 Wi-Fi 与 LocalDevVPN，在 SideStore 的 Health Check 检查 Device Reachable。连接失败本身不能证明配对文件失效。"
        case .login: return "在 SideStore 的设置中检查登录状态。请本人输入账户与验证码，无需提供给其他人。"
        case .server: return "检查联网情况，稍后再试。若持续出现，检查 SideStore 的认证服务状态。不要因为 503 重置配对。"
        case .appGroup: return "确认 SideStore 能正常打开，并核对签装团队、扩展与 App Groups。先备份，不要卸载应用。"
        case .signing: return "在 Certificate Management 查看活动的本地证书和所属团队。描述文件和证书不是一回事，不要直接点 Revoke。"
        case .interrupted: return "先在 My Apps 核对到期时间，再检查扩展和可用内存。不要连续提交相同任务。"
        case .busy: return "等当前任务结束，再检查 My Apps 的到期时间。无需反复点刷新。"
        case .timeout: return "刷新结果未知。先到 My Apps 核对到期时间与错误日志，确认任务结束后再决定是否重试。"
        case .unknown: return "在 SideStore 设置里查看 View Error Log。只需记下错误域和错误码，不要分享配对文件、私钥或账号。"
        }
    }
}

// No app names, identifiers, credentials, raw errors or device metadata in this receipt.
struct PDReceipt: Codable, Equatable {
    static let key = "PairDeck.refresh.v1"
    enum Phase: String, Codable { case running, returned, failed, uncertain }
    let phase: Phase
    let problem: String?
    let at: Date

    init(_ phase: Phase, _ problem: PDProblem? = nil, at: Date = Date()) {
        self.phase = phase
        self.problem = problem?.rawValue
        self.at = at
    }

    func checked(at now: Date) -> PDReceipt {
        if phase == .running && (now.timeIntervalSince(at) > 390 || at.timeIntervalSince(now) > 30) {
            return PDReceipt(.uncertain, .timeout, at: at)
        }
        return self
    }

    static func read(_ defaults: UserDefaults = .standard) -> PDReceipt? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return (try? JSONDecoder().decode(PDReceipt.self, from: data))?.checked(at: Date())
    }

    func save(_ defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}

struct PDLayout {
    let first: CGRect
    let second: CGRect
    let sideBySide: Bool

    static func make(in safe: CGRect, dock: CGFloat, onRight: Bool) -> Self? {
        guard !safe.isNull && !safe.isInfinite && safe.width.isFinite && safe.height.isFinite && dock.isFinite else { return nil }
        // Leave access to the host's toolbar and a collapsed or open dock.
        let rail = min(max(0, dock), 128)
        let gap: CGFloat = 12
        let width = floor(safe.width - gap * 2 - rail)
        let height = floor(safe.height - 64 - gap)
        guard width >= 290, height >= 232 else { return nil }
        let x = safe.minX + gap + (onRight ? 0 : rail)
        let y = safe.minY + 64
        if width >= 2 * 290 + gap && (width >= height || height < 2 * 232 + gap) {
            let w = floor((width - gap) / 2)
            let left = CGRect(x: x, y: y, width: w, height: height)
            return Self(first: left, second: left.offsetBy(dx: w + gap, dy: 0), sideBySide: true)
        }
        guard height >= 2 * 232 + gap else { return nil }
        let h = floor((height - gap) / 2)
        let top = CGRect(x: x, y: y, width: width, height: h)
        return Self(first: top, second: top.offsetBy(dx: 0, dy: h + gap), sideBySide: false)
    }
}

struct PDSlot: Hashable, Codable {
    let app: String
    let folder: String?
    static func valid(_ slots: [Self]) -> Bool {
        guard slots.count == 2, slots[0] != slots[1] else { return false }
        if let a = slots[0].folder, let b = slots[1].folder { return a != b }
        return slots[0].app != slots[1].app
    }
    static func toggle(_ item: Self, in list: [Self]) -> [Self] {
        if list.contains(item) { return list.filter { $0 != item } }
        return list.count < 2 ? list + [item] : [list[0], item]
    }
}

// Acknowledgements can arrive before await, twice, or concurrently with a timeout.
// A single waiter consumes a signal exactly once. Never resume with the lock held.
final class PDOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var result: Result<Void, Error>?
    private var continuation: CheckedContinuation<Void, Error>?
    private var waited = false

    @discardableResult
    func finish(_ error: Error? = nil) -> Bool {
        lock.lock()
        if result != nil { lock.unlock(); return false }
        let value: Result<Void, Error> = error.map { .failure($0) } ?? .success(())
        result = value
        let c = continuation
        continuation = nil
        lock.unlock()
        c?.resume(with: value)
        return true
    }

    func wait(seconds: Double) async throws {
        try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                lock.lock()
                if waited {
                    lock.unlock()
                    c.resume(throwing: Self.failure("PD:busy"))
                    return
                }
                waited = true
                if let value = result { lock.unlock(); c.resume(with: value); return }
                continuation = c
                lock.unlock()
                DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { [weak self] in
                    self?.finish(Self.failure("PD:timeout"))
                }
            }
        }, onCancel: { self.finish(CancellationError()) })
    }

    static func failure(_ reason: String) -> NSError {
        NSError(domain: "PairDeck", code: 1, userInfo: [NSLocalizedDescriptionKey: reason])
    }
}

// An ordinary launch and a pair both use upstream's shared launch selection.
// A pair owns the gate across BOTH awaits. An unrelated request cannot interleave.
final class PDGate: @unchecked Sendable {
    private let lock = NSLock()
    private var current: UUID?
    private var after: TimeInterval = 0

    func enter() -> UUID? {
        lock.lock(); defer { lock.unlock() }
        guard current == nil && ProcessInfo.processInfo.systemUptime >= after else { return nil }
        let token = UUID()
        current = token
        return token
    }
    func owns(_ token: UUID) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return current == token
    }
    func leave(_ token: UUID, cooldown: TimeInterval = 0) {
        lock.lock(); defer { lock.unlock() }
        if current == token {
            current = nil
            after = ProcessInfo.processInfo.systemUptime + cooldown
        }
    }
}
