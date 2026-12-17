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

enum UpdateStatus: Equatable {
    case idle          // 还没查
    case checking
    case upToDate      // 已是最新
    case newer(String) // 远端发现更新版本
    case failed
}

/// 面板液态玻璃浓度：系统 popover 自带毛玻璃，这里只在上面叠一层可调浓度
enum GlassLevel: String, CaseIterable, Identifiable {
    case clear
    case standard
    case frosted

    var id: String { rawValue }

    var label: String {
        switch self {
        case .clear: return "更通透"
        case .standard: return "标准"
        case .frosted: return "更磨砂"
        }
    }

    /// 覆盖在毛玻璃上的底色浓度：0 = 纯系统毛玻璃
    var veil: Double {
        switch self {
        case .clear: return 0
        case .standard: return 0.22
        case .frosted: return 0.46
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

    /// 仓库地址（检查更新 / 下载新版）
    static let repoURL = URL(string: "https://github.com/iwinkers/jieqi-menubar")!
    private static let versionProbe = URL(
        string: "https://raw.githubusercontent.com/iwinkers/jieqi-menubar/main/build.sh")!
    /// 最新 Release，用来取安装包附件的直链
    private static let releaseAPI = URL(
        string: "https://api.github.com/repos/iwinkers/jieqi-menubar/releases/latest")!

    /// 本次查询到的安装包直链（Release 里的 .dmg 附件），没有就是 nil
    private(set) var downloadURL: URL?

    /// 面板玻璃浓度
    @Published var glass: GlassLevel {
        didSet {
            UserDefaults.standard.set(glass.rawValue, forKey: "glassLevel")
            onStateChange?()
        }
    }

    @Published var updateStatus: UpdateStatus = .idle

    var onStateChange: (() -> Void)?

    private var ticker: Timer?

    init() {
        let saved = UserDefaults.standard.string(forKey: "menuBarStyle") ?? MenuBarStyle.name.rawValue
        style = MenuBarStyle(rawValue: saved) ?? .name
        launchAtLogin = LaunchAtLogin.isEnabled
        glass = GlassLevel(rawValue: UserDefaults.standard.string(forKey: "glassLevel") ?? "") ?? .clear
        let fs = UserDefaults.standard.double(forKey: "menuBarFontSize")
        menuBarFontSize = fs > 0 ? min(max(fs, Self.fontRange.lowerBound), Self.fontRange.upperBound) : 12.5
        let isz = UserDefaults.standard.double(forKey: "menuBarIconSize")
        menuBarIconSize = isz > 0 ? min(max(isz, Self.iconRange.lowerBound), Self.iconRange.upperBound) : 15
    }

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    /// 向仓库拉一次 build.sh，读出里面的 VERSION 作为线上版本；发现新版再去找 Release 里的安装包
    func checkForUpdates(completion: ((UpdateStatus, URL?) -> Void)? = nil) {
        guard updateStatus != .checking else { return }
        updateStatus = .checking
        downloadURL = nil
        var request = URLRequest(url: Self.versionProbe)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 12
        URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
            var remote: String?
            if let data, let text = String(data: data, encoding: .utf8),
               let head = text.range(of: "VERSION=\"") {
                let rest = text[head.upperBound...]
                if let end = rest.firstIndex(of: "\"") {
                    let value = String(rest[..<end]).trimmingCharacters(in: .whitespaces)
                    remote = value.isEmpty ? nil : value
                }
            }
            Task { @MainActor in
                guard let self else { return }
                guard let remote else {
                    self.updateStatus = .failed
                    completion?(self.updateStatus, nil)
                    return
                }
                guard Self.isNewer(remote, than: self.currentVersion) else {
                    self.updateStatus = .upToDate
                    completion?(self.updateStatus, nil)
                    return
                }
                self.updateStatus = .newer(remote)
                self.resolveDownloadURL { url in
                    self.downloadURL = url
                    completion?(.newer(remote), url)
                }
            }
        }.resume()
    }

    /// 从最新 Release 的附件里挑一个 .dmg 直链
    private func resolveDownloadURL(_ done: @escaping (URL?) -> Void) {
        var request = URLRequest(url: Self.releaseAPI)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 12
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: request) { data, _, _ in
            var found: URL?
            if let data,
               let obj = try? JSONSerialization.jsonObject(with: data),
               let json = obj as? [String: Any],
               let assets = json["assets"] as? [[String: Any]] {
                for asset in assets {
                    guard let name = asset["name"] as? String,
                          name.lowercased().hasSuffix(".dmg"),
                          let link = asset["browser_download_url"] as? String,
                          let url = URL(string: link) else { continue }
                    found = url
                    break
                }
            }
            Task { @MainActor in done(found) }
        }.resume()
    }

    static func isNewer(_ candidate: String, than current: String) -> Bool {
        func parts(_ s: String) -> [Int] {
            s.split(whereSeparator: { $0 == "." || $0 == "-" }).map { Int($0) ?? 0 }
        }
        let a = parts(candidate), b = parts(current)
        for i in 0..<max(a.count, b.count) {
            let l = i < a.count ? a[i] : 0
            let r = i < b.count ? b[i] : 0
            if l != r { return l > r }
        }
        return false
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

    /// 面板打开时才走节拍。面板里 天/小时/分 级别的倒计时按分钟对齐即可，
    /// 只有最后一小时内文案会显示秒，这时才逐秒刷新，省掉 59/60 的无谓重绘。
    func startTicking() {
        scheduleTick()
    }

    func stopTicking() {
        ticker?.invalidate()
        ticker = nil
    }

    /// 面板重新出现 / 唤醒后立即对一次时
    func resync() {
        now = Date()
        if ticker != nil { scheduleTick() }
    }

    private func scheduleTick() {
        ticker?.invalidate()
        now = Date()
        let interval = nextTickInterval(from: now)
        let t = Timer(timeInterval: interval, repeats: false) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                self.now = Date()
                self.scheduleTick()
            }
        }
        // 给系统留合并唤醒的余地，别让每一次都精确到毫秒踩点
        t.tolerance = min(1.0, interval * 0.1)
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    /// 面板文案只到「天」，所以只在跨天（第 N 天 / 还有 N 天）、交节、过零点（「今天」标记）时醒一次
    private func nextTickInterval(from reference: Date) -> TimeInterval {
        guard let snap = snapshot else { return 3600 }
        var points: [Date] = [snap.next.date]
        let elapsed = reference.timeIntervalSince(snap.current.date)
        if elapsed >= 0 {
            let n = (elapsed / 86400).rounded(.down) + 1
            points.append(snap.current.date.addingTimeInterval(n * 86400))
        }
        if let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: reference),
           let midnight = Calendar.current.date(bySettingHour: 0, minute: 0, second: 5, of: tomorrow) {
            points.append(midnight)
        }
        let next = points.filter { $0 > reference }.min() ?? reference.addingTimeInterval(3600)
        return max(0.5, next.timeIntervalSince(reference) + 0.2)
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
            // 只写 plist：写入后立刻 load 会被 launchd 当场再拉起一个实例，菜单栏出现两个节气；
            // 下次登录时 launchd 会自动加载这个 LaunchAgent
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
