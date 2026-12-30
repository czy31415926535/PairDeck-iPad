// PairDeck • 并舟 — window coordinator for LiveContainerSwiftUI.
// SPDX-License-Identifier: AGPL-3.0-only
import SwiftUI
import UIKit

enum PDLaunch {
    static let gate = PDGate()
    static let savedKey = "PairDeck.favorite.v1"
    static var hasExtension: Bool {
        guard let url = Bundle.main.builtInPlugInsURL?.appendingPathComponent("LiveProcess.appex"),
              let ext = Bundle(url: url), ext.bundleIdentifier != nil,
              let exe = ext.executableURL else { return false }
        return FileManager.default.fileExists(atPath: exe.path)
    }
    static var native: Bool {
        LCUtils.appGroupUserDefault.integer(forKey: "LCMultitaskMode") == 1
    }
}

@available(iOS 16.0, *)
struct PDChoice: Identifiable {
    let id: PDSlot
    let app: LCAppModel
    let detail: String

    var running: Bool { id.folder.map { MultitaskManager.isUsing(container: $0) } ?? false }

    @MainActor static func visible(_ model: SharedModel) -> [PDChoice] {
        var values: [PDChoice] = []
        for app in model.apps where !app.appInfo.isHidden && !app.appInfo.isLocked {
            let key = app.gridIdentifier
            if app.uiContainers.isEmpty {
                values.append(Self(id: PDSlot(app: key, folder: nil), app: app, detail: "首次打开"))
            } else {
                for (i, container) in app.uiContainers.enumerated() {
                    let name = container.name == container.folderName ? "容器 \(i + 1)" : container.name
                    values.append(Self(id: PDSlot(app: key, folder: container.folderName),
                                       app: app, detail: app.uiContainers.count == 1 ? "默认容器" : name))
                }
            }
        }
        return values
    }

    static func favorite(in values: [PDChoice]) -> [PDSlot] {
        guard let data = UserDefaults.standard.data(forKey: PDLaunch.savedKey),
              let stored = try? JSONDecoder().decode([PDSlot].self, from: data),
              PDSlot.valid(stored),
              stored.allSatisfy({ slot in values.contains { $0.id == slot } }) else { return [] }
        return stored
    }
}

@available(iOS 16.0, *)
@MainActor
extension LCAppListViewController {
    func pdButton() -> UIBarButtonItem {
        let primary = UIAction(title: "并排") { [weak self] _ in self?.pdShow(connection: false) }
        var config = UIButton.Configuration.tinted()
        config.title = "并排"
        config.image = UIImage(systemName: "rectangle.split.2x1")
        config.imagePadding = 5
        config.cornerStyle = .capsule
        config.buttonSize = .medium
        let button = UIButton(configuration: config, primaryAction: primary)
        button.configuration = config
        button.tintColor = UIColor(red: 0.02, green: 0.52, blue: 0.49, alpha: 1)
        button.accessibilityLabel = "并排打开两个应用"
        button.accessibilityHint = "轻点选择，长按打开常用组合"
        button.menu = UIMenu(children: [UIAction(title: "打开常用组合", image: UIImage(systemName: "pin")) { [weak self] _ in
            guard let self else { return }
            let favorite = PDChoice.favorite(in: PDChoice.visible(self.sharedModel))
            if favorite.isEmpty { self.pdShow(connection: false) }
            else { self.pdStart(favorite, pin: false) }
        }, UIAction(title: "连接诊断", image: UIImage(systemName: "stethoscope")) { [weak self] _ in
            self?.pdShow(connection: true)
        }])
        return UIBarButtonItem(customView: button)
    }

    func pdShow(connection: Bool) {
        guard !installing, !isEditing else { return }
        navigationItem.searchController?.isActive = false
        let model = sharedModel
        let board = PDBoard(model: model, connection: connection) { [weak self] slots, pin in
            guard let self else { return }
            self.dismiss(animated: true) { [weak self] in self?.pdStart(slots, pin: pin) }
        } openStore: { [weak self] in
            guard let self else { return }
            self.dismiss(animated: true) { [weak self] in
                guard let self, !MultitaskManager.isMultitasking() else { return }
                LCUtils.openSideStore(delegate: self)
            }
        }
        let host = UIHostingController(rootView: board)
        host.modalPresentationStyle = .formSheet
        host.preferredContentSize = CGSize(width: 680, height: 772)
        if let sheet = host.sheetPresentationController { sheet.prefersGrabberVisible = true }
        promptPresenter.present(host, animated: true)
    }

    private func pdStart(_ slots: [PDSlot], pin: Bool) {
        guard !installing, PDSlot.valid(slots), !isEditing else { return }
        guard let token = PDLaunch.gate.enter() else { showError("有应用正在启动，请稍等再试。"); return }
        Task { @MainActor in
            defer { PDLaunch.gate.leave(token); navigationItem.prompt = nil }
            var opened: [String] = []
            var resolved: [PDSlot] = []
            do {
                guard PDLaunch.hasExtension else { throw PDProblem.extensionMissing.help }
                guard PDReceipt.read()?.phase != .running else { throw "正在刷新，请等刷新返回后再开新窗口。" }
                let native = PDLaunch.native
                if native {
                    guard #available(iOS 16.1, *), UIApplication.shared.supportsMultipleScenes else {
                        throw "当前设备不支持系统多窗口。请改用虚拟窗口。"
                    }
                } else if let window = view.window {
                    let bounds = window.bounds.inset(by: window.safeAreaInsets)
                    guard PDLayout.make(in: bounds, dock: MultitaskDockManager.shared.dockWidth, onRight: true) != nil else {
                        throw "当前空间不足。请把并舟窗口拉大或将 iPad 横放，再试一次。"
                    }
                }
                // Check BOTH targets before touching the first. Check each again after awaits.
                for slot in slots { _ = try pdResolve(slot) }
                for slot in slots {
                    let item = try pdResolve(slot)
                    guard native == PDLaunch.native else { throw "窗口模式已改变，请重新选择。" }
                    navigationItem.prompt = "正在打开 \(opened.count + 1)/2  ·  \(item.app.displayName)"
                    item.app.delegate = self
                    try await item.app.runApp(multitask: true, containerFolderName: slot.folder, deckToken: token)
                    guard let id = slot.folder ?? item.app.uiSelectedContainer?.folderName,
                          !opened.contains(id) else { throw "未取得独立的数据容器。请分别选择两个容器。" }
                    // Model cleanup can complete a main-queue turn after a launch.
                    for _ in 0..<25 {
                        if !item.app.isAppRunning && MultitaskManager.isUsing(container: id) { break }
                        try await Task.sleep(nanoseconds: 40_000_000)
                    }
                    guard MultitaskManager.isUsing(container: id) else {
                        throw "这个容器没有返回运行状态。若窗口显示已终止，请手动关闭该窗口再试。"
                    }
                    opened.append(id)
                    resolved.append(PDSlot(app: slot.app, folder: id))
                }
                guard opened.allSatisfy({ MultitaskManager.isUsing(container: $0) }) else {
                    throw "有窗口在另一个启动时退出了。请检查单独启动是否正常，再检查可用内存。"
                }
                if !native {
                    // Wait for Dock registration, attachment and a stable, live scene.
                    try await pdArrange(opened)
                }
                if pin, let data = try? JSONEncoder().encode(resolved) {
                    UserDefaults.standard.set(data, forKey: PDLaunch.savedKey)
                }
                UIAccessibility.post(notification: .announcement, argument: native ? "已请求两个系统窗口" : "双窗已就位")
            } catch {
                let prefix = opened.count == 1 ? "第二个窗口未完成。不会主动关闭第一个。\n\n" : ""
                let reason = error.localizedDescription
                let extra = PDProblem.classify(reason)
                let hint = extra == .unknown || extra == .interrupted || reason == extra.help ? "" : "\n\n" + extra.help
                showError(prefix + reason + hint)
            }
        }
    }

    private func pdResolve(_ slot: PDSlot) throws -> PDChoice {
        let choices = PDChoice.visible(sharedModel)
        guard let item = choices.first(where: { $0.id == slot }) else {
            throw "所选应用或容器已变化、隐藏或锁定。请返回列表重新选择。"
        }
        guard !item.app.isSigningInProgress, !item.app.isAppRunning else {
            throw "有应用正在签名或启动，请稍等。"
        }
        guard item.app.appInfo.defaultClassicMode == 0 else {
            throw "\(item.app.displayName) 需要经典模式，不能并排。请改选另一个应用。"
        }
        if #unavailable(iOS 17.4) {
            guard !item.app.uiIsJITNeeded && !item.app.uiIs32bit else {
                throw "此系统版本不支持这个应用所需的多任务启动方式。"
            }
        }
        if let folder = slot.folder, !item.running,
           LCSharedUtils.getContainerUsingLCScheme(withFolderName: folder) != nil {
            throw "该容器正由另一个实例使用，请先返回原窗口。"
        }
        return item
    }

    private func pdArrange(_ folders: [String]) async throws {
        guard folders.count == 2 else { return }
        let dock = MultitaskDockManager.shared
        // Let any in-flight unminimize animation settle before setting final frames.
        try await Task.sleep(nanoseconds: 380_000_000)
        for _ in 0..<32 {
            let controllers: [DecoratedAppSceneViewController] = folders.compactMap { folder in
                let item = dock.apps.first { $0.appUUID == folder }
                return item?.view?._viewDelegate() as? DecoratedAppSceneViewController
            }
            if controllers.count == 2,
               let host = controllers[0].view.superview, let window = host.window,
               controllers[1].view.superview === host,
               controllers.allSatisfy({ $0.appSceneVC?.isAppRunning == true && $0.appSceneVC?.contentView != nil }) {
                guard controllers.allSatisfy({ $0.appSceneVC?.shouldIgnoreSceneUpdates != true }) else {
                    throw "有窗口正在画中画。请先从画中画返回，再打开组合。"
                }
                let safe = host.convert(window.bounds.inset(by: window.safeAreaInsets), from: window).intersection(host.bounds)
                let dockRight = (dock.hostingController?.view.center.x ?? window.bounds.maxX) > window.bounds.midX
                guard let split = PDLayout.make(in: safe, dock: dock.isDockHidden ? 0 : dock.dockWidth, onRight: dockRight) else {
                    throw "窗口已启动，但可用空间不足。请拉大并舟后再点同一组合重新排列。"
                }
                controllers[0].pdPlace(in: split.first)
                controllers[1].pdPlace(in: split.second)
                return
            }
            try await Task.sleep(nanoseconds: 80_000_000)
        }
        throw "未能同时定位两个可排列窗口。请检查窗口是否仍在运行，或是否在系统窗口中打开。没有关闭任何应用。"
    }
}
