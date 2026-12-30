// PairDeck • 并舟 — first-party SwiftUI panel for iPad.
// SPDX-License-Identifier: AGPL-3.0-only
import SwiftUI
import Network

@available(iOS 16.0, *)
private enum PDInk {
    static let teal = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(red: 0.33, green: 0.87, blue: 0.78, alpha: 1)
                                           : UIColor(red: 0.01, green: 0.39, blue: 0.36, alpha: 1)
    })
    static let canvas = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let sea = Color(red: 0.035, green: 0.19, blue: 0.21)
    static let mint = Color(red: 0.56, green: 0.94, blue: 0.82)
}

@available(iOS 16.0, *)
private extension View {
    func pdCard() -> some View {
        padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(PDInk.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

@available(iOS 16.0, *)
struct PDBoard: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var model: SharedModel
    @State private var connection: Bool
    @State private var picks: [PDSlot]
    @State private var pin = false
    @State private var filter = ""
    @State private var hasFavorite: Bool
    @AppStorage("LCMultitaskMode", store: LCUtils.appGroupUserDefault) private var mode = 0
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var darkIcon = false
    private let launch: ([PDSlot], Bool) -> Void
    private let openStore: () -> Void

    @MainActor init(model: SharedModel, connection: Bool, launch: @escaping ([PDSlot], Bool) -> Void,
                    openStore: @escaping () -> Void) {
        self.model = model
        self.launch = launch
        self.openStore = openStore
        _connection = State(initialValue: connection)
        let preferred = PDChoice.favorite(in: PDChoice.visible(model))
        _picks = State(initialValue: preferred)
        _hasFavorite = State(initialValue: !preferred.isEmpty)
    }

    private var choices: [PDChoice] { PDChoice.visible(model) }
    private var selection: [PDChoice] {
        let list = choices
        return picks.compactMap { key in list.first(where: { $0.id == key }) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("工作区", selection: $connection) {
                    Text("并排打开").tag(false)
                    Text("连接与刷新").tag(true)
                }
                .pickerStyle(.segmented).padding(.horizontal, 20).padding(.bottom, 12)
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if connection {
                            PDHealth(openStore: openStore)
                        } else {
                            pairHeader
                            if !PDLaunch.hasExtension {
                                Button { connection = true } label: {
                                    Label("未检测到 LiveProcess，查看原因", systemImage: "exclamationmark.triangle")
                                        .font(.subheadline.bold()).pdCard()
                                }
                            }
                            appList
                            windowOptions
                        }
                    }
                    .padding(.horizontal, 20).padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
                if !connection { launchBar }
            }
            .background(PDInk.canvas.ignoresSafeArea())
            .navigationTitle("并舟  /  PairDeck")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }.tint(PDInk.teal)
    }

    private var pairHeader: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(mode == 1 ? "系统窗口" : "自动排列", systemImage: "rectangle.split.2x1")
                    .font(.subheadline.bold())
                Spacer()
                Text("\(selection.count) / 2").font(.subheadline.monospacedDigit())
            }.foregroundStyle(PDInk.mint)
            HStack(spacing: 10) {
                chosenSlot(0)
                Button { picks.reverse() } label: {
                    Image(systemName: "arrow.left.arrow.right").frame(width: 40, height: 44)
                }.disabled(selection.count != 2).accessibilityLabel("交换窗口位置")
                chosenSlot(1)
            }
            Text(mode == 1 ? "依次打开系统窗口，位置由 iPadOS 安排。" : "宽屏左右并排，窄屏上下排列。点已选应用可取消。")
                .font(.footnote).foregroundStyle(.white.opacity(0.82))
        }
        .padding(18).foregroundStyle(.white).tint(.white)
        .background(PDInk.sea, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func chosenSlot(_ index: Int) -> some View {
        let selected = selection
        let item = selected.indices.contains(index) ? selected[index] : nil
        return Button {
            if let item { picks.removeAll { $0 == item.id } }
        } label: {
            VStack(spacing: 7) {
                if let item {
                    icon(item, side: 40)
                    Text(item.app.displayName).font(.subheadline.bold()).lineLimit(1)
                    Text(item.detail).font(.caption).lineLimit(1)
                } else {
                    Image(systemName: "plus").font(.title3).frame(height: 40)
                    Text(index == 0 ? "第一个窗口" : "第二个窗口").font(.subheadline).lineLimit(2)
                }
            }
            .padding(6).frame(maxWidth: .infinity, minHeight: 108)
            .background(.white.opacity(item == nil ? 0.055 : 0.14), in: RoundedRectangle(cornerRadius: 15))
            .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(.white.opacity(0.32),
                       style: StrokeStyle(lineWidth: 1, dash: item == nil ? [5, 5] : [])))
        }
        .buttonStyle(.plain).disabled(item == nil)
    }

    private var appList: some View {
        let all = choices
        let shown = all.filter { filter.isEmpty || $0.app.displayName.localizedCaseInsensitiveContains(filter) ||
            $0.detail.localizedCaseInsensitiveContains(filter) }
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("选择应用与容器").font(.headline)
                Spacer()
                if !picks.isEmpty { Button("重选") { picks = [] }.font(.subheadline) }
            }
            if all.count > 6 || !filter.isEmpty {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("搜索应用或容器", text: $filter).autocorrectionDisabled()
                    if !filter.isEmpty {
                        Button { filter = "" } label: { Image(systemName: "xmark.circle.fill") }.accessibilityLabel("清空搜索")
                    }
                }.padding(12).background(PDInk.card, in: RoundedRectangle(cornerRadius: 14))
            }
            if shown.isEmpty {
                Label(filter.isEmpty ? "请先在应用页导入应用。已锁定或隐藏的应用不会出现在这里。" : "没有匹配项，请试试其他名称。",
                      systemImage: "square.stack.3d.up").font(.subheadline).pdCard()
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 206), spacing: 10)], spacing: 10) {
                    ForEach(shown) { item in choiceButton(item) }
                }
            }
            Text("同一应用双开需分别选择两个已有容器。已锁定或隐藏的应用不参与组合。")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func icon(_ item: PDChoice, side: CGFloat) -> some View {
        Group {
            if let image = item.app.appInfo.iconIsDarkIcon(darkIcon) {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Image(systemName: "app.fill").resizable().foregroundStyle(.secondary)
            }
        }.frame(width: side, height: side).clipShape(RoundedRectangle(cornerRadius: side * 0.23))
    }

    private func choiceButton(_ item: PDChoice) -> some View {
        let rank = picks.firstIndex(of: item.id)
        let classic = item.app.appInfo.defaultClassicMode != 0
        return Button {
            picks = PDSlot.toggle(item.id, in: selection.map(\.id))
        } label: {
            HStack(spacing: 11) {
                icon(item, side: 40)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.app.displayName).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(classic ? "仅经典模式" : (item.running ? "运行中 · " : "") + item.detail)
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 2)
                if let rank {
                    Text("\(rank + 1)").font(.caption.bold()).foregroundStyle(.white)
                        .frame(width: 23, height: 23).background(PDInk.sea, in: Circle())
                } else {
                    Image(systemName: classic ? "minus.circle" : "circle").foregroundStyle(.secondary)
                }
            }.padding(12).frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            .background(PDInk.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(rank == nil ? Color.clear : PDInk.teal, lineWidth: 2))
        }.buttonStyle(.plain).disabled(classic && rank == nil)
        .accessibilityValue(rank.map { "第 \($0 + 1) 个窗口" } ?? "未选")
    }

    private var windowOptions: some View {
        VStack(alignment: .leading, spacing: 10) {
            if #available(iOS 16.1, *), UIApplication.shared.supportsMultipleScenes {
                Picker("窗口模式", selection: $mode) {
                    Text("虚拟窗口").tag(0)
                    Text("系统窗口").tag(1)
                }.disabled(MultitaskManager.isMultitasking())
                if MultitaskManager.isMultitasking() {
                    Text("已有运行窗口，暂不切换模式。").font(.footnote).foregroundStyle(.secondary)
                }
                Divider()
            }
            Toggle("成功后固定为常用组合", isOn: $pin)
            Text("仅在本机记住这两个容器。下次打开时预选；长按「并排」可直接启动。")
                .font(.footnote).foregroundStyle(.secondary)
            if hasFavorite {
                Button("取消固定") {
                    UserDefaults.standard.removeObject(forKey: PDLaunch.savedKey)
                    hasFavorite = false
                    pin = false
                }
            }
        }.font(.subheadline).pdCard()
    }

    private var launchBar: some View {
        let slots = selection.map(\.id)
        let ready = PDSlot.valid(slots) && PDLaunch.hasExtension
        return VStack(spacing: 0) {
            Divider()
            Button {
                launch(slots, pin)
            } label: {
                Label(ready ? (mode == 1 ? "打开两个系统窗口" : "并排打开") :
                      (!PDLaunch.hasExtension ? "需要 LiveProcess 扩展" : slots.count == 2 ? "请选不同容器" : "还需选择 \(max(0,2 - slots.count)) 个窗口"),
                      systemImage: "rectangle.split.2x1.fill")
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 37)
            }.buttonStyle(.borderedProminent).tint(PDInk.sea).disabled(!ready).padding(.horizontal, 20).padding(.vertical, 10)
        }.background(.regularMaterial)
    }
}

private final class PDWiFi: ObservableObject {
    @Published var available: Bool?
    private let monitor = NWPathMonitor(requiredInterfaceType: .wifi)

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let ok = path.status == .satisfied
            DispatchQueue.main.async { self?.available = ok }
        }
        monitor.start(queue: DispatchQueue(label: "PairDeck.WiFi"))
    }
    deinit { monitor.cancel() }
}

@available(iOS 16.0, *)
private struct PDHealth: View {
    let openStore: () -> Void
    @StateObject private var wifi = PDWiFi()
    @State private var asking = false
    @State private var notice = ""
    @State private var code = ""
    @State private var selected: PDProblem?
    @State private var acknowledged = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            TimelineView(.periodic(from: .now, by: 2)) { context in
                let receipt = PDReceipt.read()
                let running = receipt?.phase == .running
                let windows = MultitaskManager.isMultitasking()
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("刷新记录").font(.headline)
                        Spacer()
                        if running { ProgressView() }
                        if let receipt {
                            Text(receipt.at.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Text(status(receipt)).font(.subheadline)
                    if let key = receipt?.problem, let reason = PDProblem(rawValue: key) {
                        guidance(reason)
                    }
                    Divider()
                    row("LiveProcess 扩展", PDLaunch.hasExtension)
                    row("内置 SideStore", UserDefaults.sideStoreExist())
                    row("Wi-Fi 路径", wifi.available)
                    Text("仅检查本机条件，不代表 VPN 可用或配对已验证。此处只记录并舟面板和宿主快捷指令的返回状态。")
                        .font(.footnote).foregroundStyle(.secondary)
                    if !PDLaunch.hasExtension { guidance(.extensionMissing) }
                    if wifi.available == false { guidance(.network) }
                    if windows {
                        Text("窗口正在运行。为免打断工作，请先保存内容并自行关闭窗口，再刷新或打开 SideStore。")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if #available(iOS 17.0, *) {
                        Button { asking = true } label: {
                            Label(running ? "等待刷新回执" : "刷新所有应用…", systemImage: "arrow.triangle.2.circlepath")
                                .frame(maxWidth: .infinity, minHeight: 32)
                        }.buttonStyle(.borderedProminent).tint(PDInk.sea)
                            .disabled(!PDLaunch.hasExtension || !UserDefaults.sideStoreExist() || running || windows || wifi.available != true)
                    }
                    Button(action: openStore) {
                        Label("打开 SideStore", systemImage: "arrow.up.forward.app")
                            .frame(maxWidth: .infinity, minHeight: 32)
                    }.buttonStyle(.bordered).disabled(!UserDefaults.sideStoreExist() || windows || running)
                    if !notice.isEmpty { Text(notice).font(.footnote).foregroundStyle(.secondary) }
                }.pdCard()
            }
            VStack(alignment: .leading, spacing: 12) {
                Text("按顺序检查").font(.headline)
                Text("1   保持 Wi-Fi 连接，确认当前是 LocalDevVPN。\n2   打开 SideStore → 设置 → Health Check，先看 Device Reachable，再看 Pairing。\n3   刷新后到 My Apps 核对每个应用的到期时间。")
                    .font(.subheadline).lineSpacing(5)
                Text("配对未核实前，不清空文件、不吊销证书。")
                    .font(.footnote).foregroundStyle(.secondary)
            }.pdCard()
            VStack(alignment: .leading, spacing: 12) {
                Text("查错误码").font(.headline)
                HStack {
                    TextField("如 1414、1006、27、503", text: $code)
                        .keyboardType(.numberPad).textFieldStyle(.roundedBorder)
                        .onChange(of: code) { new in
                            let clean = String(new.filter { $0.isNumber }.prefix(4))
                            if clean != new { code = clean }
                            selected = clean.isEmpty ? nil : PDProblem.classify(clean)
                        }
                    Menu("按现象") {
                        ForEach(PDProblem.allCases, id: \.rawValue) { issue in
                            Button(issue.title) { selected = issue }
                        }
                    }
                }
                if let selected { guidance(selected) }
                Text("仅本地匹配，不上传日志。").font(.caption).foregroundStyle(.secondary)
            }.pdCard()
            Text("并舟 0.1.0   ·   LiveContainer + SideStore 非官方衍生版").font(.caption).foregroundStyle(.secondary)
        }
        .alert("确定在 SideStore 刷新全部应用？", isPresented: $asking) {
            Button("取消", role: .cancel) {}
            Button("开始刷新") {
                guard !MultitaskManager.isMultitasking(), wifi.available == true, PDReceipt.read()?.phase != .running else {
                    notice = "条件已变化，未提交。请重新检查。"; return
                }
                notice = LCUtils.pdRequestRefresh() ? "" : "服务尚未就绪或仍在收尾，请稍后再试。"
            }
        } message: {
            Text("请确保已连接 LocalDevVPN，并保存所有工作。将调用内置 SideStore 重新签装所管理的应用；可能中断当前应用。不会代你切换 VPN 或清空配对。")
        }
    }

    private func status(_ receipt: PDReceipt?) -> String {
        switch receipt?.phase {
        case .running: return "正在等待 SideStore 返回，请勿重复提交。"
        case .returned: return "刷新请求已返回。请在 My Apps 逐项确认到期时间。"
        case .failed: return "上次刷新未完成。"
        case .uncertain: return "结果未知，请先核对 My Apps。"
        case nil: return "暂时没有并舟的刷新回执。"
        }
    }

    private func row(_ text: String, _ ok: Bool?) -> some View {
        HStack {
            Text(text)
            Spacer()
            Label(ok == true ? "已检测到" : ok == false ? "未检测到" : "检查中",
                  systemImage: ok == true ? "checkmark.circle.fill" : ok == false ? "exclamationmark.circle" : "clock")
                .font(.footnote.weight(.medium)).foregroundStyle(ok == true ? PDInk.teal : Color.secondary)
        }.font(.subheadline)
    }

    private func guidance(_ issue: PDProblem) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(issue.title, systemImage: "info.circle").font(.subheadline.bold())
            Text(issue.help).font(.footnote).lineSpacing(3)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
            .background(PDInk.teal.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
    }
}
