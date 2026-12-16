import AppKit
import SwiftUI

enum MenuBarStyle: String, CaseIterable, Identifiable {
    case name
    case countdown
    case icon

    var id: String { rawValue }

    var label: String {
        switch self {
        case .name: return "节气"
        case .countdown: return "倒计时"
        case .icon: return "图标"
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var now: Date = Date()
    @Published var selectedIndex: Int?
    @Published var style: MenuBarStyle {
        didSet {
            UserDefaults.standard.set(style.rawValue, forKey: "menuBarStyle")
            onStateChange?()
        }
    }
    @Published var launchAtLogin: Bool {
        didSet { LaunchAtLogin.set(launchAtLogin) }
    }
    /// 菜单栏文字字号
    @Published var menuBarFontSize: Double {
        didSet {
            UserDefaults.standard.set(menuBarFontSize, forKey: "menuBarFontSize")
            onStateChange?()
        }
    }
    /// 菜单栏图标字号
    @Published var menuBarIconSize: Double {
        didSet {
            UserDefaults.standard.set(menuBarIconSize, forKey: "menuBarIconSize")
            onStateChange?()
        }
    }

    static let fontRange: ClosedRange<Double> = 10...17
    static let iconRange: ClosedRange<Double> = 10...20

    var onStateChange: (() -> Void)?

    private var ticker: Timer?

    init() {
        let saved = UserDefaults.standard.string(forKey: "menuBarStyle") ?? MenuBarStyle.name.rawValue
        style = MenuBarStyle(rawValue: saved) ?? .name
        launchAtLogin = LaunchAtLogin.isEnabled
        let fs = UserDefaults.standard.double(forKey: "menuBarFontSize")
        menuBarFontSize = fs > 0 ? min(max(fs, Self.fontRange.lowerBound), Self.fontRange.upperBound) : 12.5
        let isz = UserDefaults.standard.double(forKey: "menuBarIconSize")
        menuBarIconSize = isz > 0 ? min(max(isz, Self.iconRange.lowerBound), Self.iconRange.upperBound) : 15
    }

    var snapshot: (current: TermMoment, next: TermMoment)? {
        SolarTerms.current(now: now)
    }

    /// 面板里正在看的那一个节气：默认跟随“当前节气”
    var focused: (moment: TermMoment, isCurrent: Bool)? {
        guard let snap = snapshot else { return nil }
        if let idx = selectedIndex, let date = SolarTerms.nearest(index: idx, to: now) {
            return (TermMoment(index: idx, date: date), idx == snap.current.index)
        }
        return (snap.current, true)
    }

    func startTicking() {
        ticker?.invalidate()
        now = Date()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in self.now = Date() }
        }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    func stopTicking() {
        ticker?.invalidate()
        ticker = nil
    }

    func menuBarTitle() -> String {
        guard style != .icon, let snap = snapshot else { return "" }
        switch style {
        case .name:
            return snap.current.info.name
        case .countdown:
            return "\(snap.current.info.name) \(Fmt.shortCountdown(snap.next.date.timeIntervalSince(now)))"
        case .icon:
            return ""
        }
    }
}

/// 用 LaunchAgent 实现开机自启，避免依赖签名状态
enum LaunchAtLogin {
    private static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/com.iwinkers.jieqi.plist")
    }

    static var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    static func set(_ enabled: Bool) {
        if enabled {
            let exec = Bundle.main.executablePath ?? ""
            let plist: [String: Any] = [
                "Label": "com.iwinkers.jieqi",
                "ProgramArguments": [exec],
                "RunAtLoad": true,
                "ProcessType": "Interactive"
            ]
            try? FileManager.default.createDirectory(
                at: plistURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
                try? data.write(to: plistURL)
            }
            run(["/bin/launchctl", "load", "-w", plistURL.path])
        } else {
            run(["/bin/launchctl", "unload", "-w", plistURL.path])
            try? FileManager.default.removeItem(at: plistURL)
        }
    }

    private static func run(_ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: args[0])
        p.arguments = Array(args.dropFirst())
        p.standardOutput = Pipe()
        p.standardError = Pipe()
        try? p.run()
        p.waitUntilExit()
    }
}
