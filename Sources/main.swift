import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var ticker: Timer?
    let model = AppModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 单实例：开机自启或手动重复打开时，launchd 可能再拉一份，这里让后来的直接退出
        if let bundleID = Bundle.main.bundleIdentifier {
            let me = ProcessInfo.processInfo.processIdentifier
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .filter { $0.processIdentifier != me }
            if let other = others.first {
                other.activate(options: [])
                NSApp.terminate(nil)
                return
            }
        }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(handleClick)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageLeading
        }
        popover.behavior = .transient
        popover.animates = true

        model.onStateChange = { [weak self] in self?.refreshMenuBar() }
        refreshMenuBar()

        // 每 30 秒校时一次，跨节自动换名
        let t = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.model.now = Date(); self?.refreshMenuBar() }
        }
        RunLoop.main.add(t, forMode: .common)
        ticker = t

        if CommandLine.arguments.contains("--demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.togglePopover()
            }
        }
    }

    private func refreshMenuBar() {
        guard let button = statusItem.button else { return }
        model.now = Date()
        let snap = model.snapshot
        let symbol = NSImage.SymbolConfiguration(pointSize: model.menuBarIconSize, weight: .regular)
        button.image = NSImage(systemSymbolName: snap?.current.info.season.symbol ?? "circle.dashed",
                               accessibilityDescription: "节气")?
            .withSymbolConfiguration(symbol)
        button.image?.isTemplate = true
        button.title = model.menuBarTitle()
        button.font = .systemFont(ofSize: model.menuBarFontSize, weight: .regular)
    }

    @objc private func handleClick() {
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            showContextMenu()
            return
        }
        togglePopover()
    }

    private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = statusItem.button else { return }
        let host = NSHostingController(rootView: PanelView(model: model))
        if #available(macOS 13.0, *) { host.sizingOptions = [.preferredContentSize] }
        popover.contentViewController = host
        model.now = Date()
        model.selectedIndex = nil
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func showContextMenu() {
        let menu = buildContextMenu()
        // 临时挂载菜单再触发，避免 statusItem 长按菜单行为残留
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    /// 右键菜单的完整结构（拆出来便于 --dump-menu 自检）
    func buildContextMenu() -> NSMenu {
        let menu = NSMenu()
        let nameItem = NSMenuItem(title: "少年先生的节气", action: nil, keyEquivalent: "")
        nameItem.isEnabled = false
        menu.addItem(nameItem)
        menu.addItem(.separator())
        // 显示样式
        let styleItem = NSMenuItem(title: "显示样式", action: nil, keyEquivalent: "")
        let styleMenu = NSMenu()
        for option in MenuBarStyle.allCases {
            let item = NSMenuItem(title: option.label, action: #selector(setStyle(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = option.rawValue
            item.state = model.style == option ? .on : .off
            styleMenu.addItem(item)
        }
        styleItem.submenu = styleMenu
        menu.addItem(styleItem)

        // 菜单栏大小
        let sizeItem = NSMenuItem(title: "菜单栏大小", action: nil, keyEquivalent: "")
        let sizeMenu = NSMenu()
        let fontLabel = NSMenuItem(title: String(format: "字号 %.1f", model.menuBarFontSize), action: nil, keyEquivalent: "")
        fontLabel.isEnabled = false
        sizeMenu.addItem(fontLabel)
        sizeMenu.addItem(stepItem("增大字号", #selector(biggerFont),
                                  model.menuBarFontSize < AppModel.fontRange.upperBound - 0.001))
        sizeMenu.addItem(stepItem("减小字号", #selector(smallerFont),
                                  model.menuBarFontSize > AppModel.fontRange.lowerBound + 0.001))
        sizeMenu.addItem(.separator())
        let iconLabel = NSMenuItem(title: String(format: "图标 %.0f", model.menuBarIconSize), action: nil, keyEquivalent: "")
        iconLabel.isEnabled = false
        sizeMenu.addItem(iconLabel)
        sizeMenu.addItem(stepItem("放大图标", #selector(biggerIcon),
                                  model.menuBarIconSize < AppModel.iconRange.upperBound - 0.001))
        sizeMenu.addItem(stepItem("缩小图标", #selector(smallerIcon),
                                  model.menuBarIconSize > AppModel.iconRange.lowerBound + 0.001))
        sizeItem.submenu = sizeMenu
        menu.addItem(sizeItem)
        menu.addItem(.separator())

        let login = NSMenuItem(title: "开机自启", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        login.state = model.launchAtLogin ? .on : .off
        menu.addItem(login)
        let glassItem = NSMenuItem(title: "液态玻璃", action: nil, keyEquivalent: "")
        let glassMenu = NSMenu()
        for level in GlassLevel.allCases {
            let item = NSMenuItem(title: level.label, action: #selector(setGlass(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = level.rawValue
            item.state = model.glass == level ? .on : .off
            glassMenu.addItem(item)
        }
        glassItem.submenu = glassMenu
        menu.addItem(glassItem)

        let check = NSMenuItem(title: "检查更新", action: #selector(checkUpdates), keyEquivalent: "")
        check.target = self
        menu.addItem(check)

        // 版本号：只读一行，紧贴「退出」上方
        let version = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.13"
        let versionItem = NSMenuItem(title: "版本 \(version)", action: nil, keyEquivalent: "")
        versionItem.isEnabled = false
        menu.addItem(versionItem)

        let quit = NSMenuItem(title: "退出", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        return menu
    }

    /// 自检：把右键菜单的标题按层级打印出来
    func dumpContextMenu() {
        func walk(_ menu: NSMenu, indent: String) {
            for item in menu.items {
                print(indent + (item.isSeparatorItem ? "----" : item.title + (item.isEnabled ? "" : "（只读）")))
                if let sub = item.submenu { walk(sub, indent: indent + "    ") }
            }
        }
        walk(buildContextMenu(), indent: "")
    }

    private func stepItem(_ title: String, _ action: Selector, _ enabled: Bool) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.isEnabled = enabled
        return item
    }

    @objc private func setStyle(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let style = MenuBarStyle(rawValue: raw) else { return }
        model.style = style
    }

    @objc private func biggerFont() {
        model.menuBarFontSize = min(AppModel.fontRange.upperBound, model.menuBarFontSize + 0.5)
    }

    @objc private func smallerFont() {
        model.menuBarFontSize = max(AppModel.fontRange.lowerBound, model.menuBarFontSize - 0.5)
    }

    @objc private func biggerIcon() {
        model.menuBarIconSize = min(AppModel.iconRange.upperBound, model.menuBarIconSize + 1)
    }

    @objc private func smallerIcon() {
        model.menuBarIconSize = max(AppModel.iconRange.lowerBound, model.menuBarIconSize - 1)
    }

    @objc private func checkUpdates() {
        model.checkForUpdates { [weak self] status, download in
            guard let self else { return }
            switch status {
            case .newer(let version):
                if let download {
                    NSWorkspace.shared.open(download)
                    self.inform("发现新版 \(version)，已开始下载安装包，下载完成后打开 DMG 把 App 拖进「应用程序」即可。")
                } else {
                    NSWorkspace.shared.open(AppModel.repoURL)
                    self.inform("发现新版 \(version)，该版本还没有安装包附件，已在浏览器打开仓库页面。")
                }
            case .upToDate:
                self.inform("当前 \(self.model.currentVersion) 已是最新版本。")
            case .failed:
                self.inform("检查失败，请确认网络后重试。")
            default:
                break
            }
        }
    }

    @objc private func toggleLaunchAtLogin() {
        model.launchAtLogin.toggle()
    }

    @objc private func setGlass(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let level = GlassLevel(rawValue: raw) else { return }
        model.glass = level
    }

    private func inform(_ text: String) {
        let alert = NSAlert()
        alert.messageText = "少年先生的节气"
        alert.informativeText = text
        alert.addButton(withTitle: "好")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

// MARK: - 预览渲染（开发自检用）

@MainActor
func renderPreview(to path: String) {
    for (index, appearanceName) in [NSAppearance.Name.aqua, .darkAqua].enumerated() {
        NSApp.appearance = NSAppearance(named: appearanceName)
        let model = AppModel()
        if let raw = ProcessInfo.processInfo.environment["JIEQI_SELECT"], let idx = Int(raw) {
            model.selectedIndex = idx
        }
        let panel = PanelView(model: model)
        let probe = NSHostingView(rootView: panel)
        let measured = probe.fittingSize
        let content = ZStack {
            LinearGradient(colors: appearanceName == .aqua
                           ? [Color(white: 0.97), Color(white: 0.93)]
                           : [Color(white: 0.20), Color(white: 0.15)],
                           startPoint: .top, endPoint: .bottom)
            panel
        }
        .frame(width: max(measured.width, 372), height: max(measured.height, 200))

        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        guard let image = renderer.cgImage else { continue }
        let url = URL(fileURLWithPath: index == 0 ? path : path.replacingOccurrences(of: ".png", with: "-dark.png"))
        let rep = NSBitmapImageRep(cgImage: image)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: url)
            print("rendered", url.path)
        }
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)

    if CommandLine.arguments.contains("--dump-menu") {
        delegate.dumpContextMenu()
        exit(0)
    }

    if let index = CommandLine.arguments.firstIndex(of: "--render"), index + 1 < CommandLine.arguments.count {
        renderPreview(to: CommandLine.arguments[index + 1])
        exit(0)
    }

    app.run()
}
