import SwiftUI

private extension Font {
    static func songti(_ size: CGFloat) -> Font {
        if NSFont(name: "Songti SC", size: size) != nil {
            return .custom("Songti SC", size: size)
        }
        return .system(size: size, design: .serif)
    }
}

struct PanelView: View {
    @ObservedObject var model: AppModel
    @State private var hover: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let snap = model.snapshot, let focus = model.focused {
                header(snap: snap, focus: focus)
                separator
                detail(focus: focus)
                separator
                nextCard(next: snap.next)
                separator
                grid(snap: snap)
                footer
            } else {
                Text("节气数据暂不可用（支持 1950–2100 年）")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .frame(width: 372)
        .onAppear { model.startTicking() }
        .onDisappear { model.stopTicking() }
    }

    private var separator: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.07))
            .frame(height: 1)
            .padding(.vertical, 9)
    }

    // MARK: - 头部

    private func header(snap: (current: TermMoment, next: TermMoment),
                        focus: (moment: TermMoment, isCurrent: Bool)) -> some View {
        let info = focus.moment.info
        let accent = info.season.accent
        let length = SolarTerms.termLength(before: snap.next)
        let elapsed = model.now.timeIntervalSince(snap.current.date)
        let progress = min(1, max(0, elapsed / length))
        let dayNo = Int(elapsed / 86400) + 1
        let totalDays = max(1, Int((length / 86400).rounded()))

        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(info.season.rawValue) · 本季第 \(Catalog.seasonalOrdinal(of: info)) 个节气 · 太阳黄经 \(info.longitude)°")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(info.name)
                            .font(.songti(30))
                            .foregroundStyle(.primary)
                        if !focus.isCurrent {
                            Text(focus.moment.date > model.now ? "未到" : "已过")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(Color.primary.opacity(0.08)))
                        }
                        Spacer(minLength: 0)
                    }
                }
                Spacer(minLength: 0)
                Button {
                    guard !focus.isCurrent else { return }
                    model.selectedIndex = nil
                } label: {
                    Image(systemName: focus.isCurrent ? info.season.symbol : "arrow.uturn.backward")
                        .font(.system(size: 15))
                        .foregroundStyle(accent)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .help(focus.isCurrent ? info.season.rawValue : "回到当前节气")
            }
            .padding(.bottom, 6)

            HStack(spacing: 6) {
                Text(Fmt.point(focus.moment.date, reference: model.now))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Text("·").foregroundStyle(.tertiary)
                if focus.isCurrent {
                    Text("第 \(dayNo) 天 / 共 \(totalDays) 天")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                } else if focus.moment.date > model.now {
                    Text("距现在还有 \(Fmt.countdown(focus.moment.date.timeIntervalSince(model.now)))")
                        .font(.system(size: 11.5))
                        .foregroundStyle(accent)
                } else {
                    Text("已经过去 \(Fmt.countdown(model.now.timeIntervalSince(focus.moment.date)))")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.bottom, 9)

            if focus.isCurrent {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.08))
                        Capsule()
                            .fill(LinearGradient(colors: [accent.opacity(0.6), accent],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(3, geo.size.width * progress))
                    }
                }
                .frame(height: 3)
            }
        }
    }

    // MARK: - 释义

    private func detail(focus: (moment: TermMoment, isCurrent: Bool)) -> some View {
        let info = focus.moment.info
        let accent = info.season.accent

        return VStack(alignment: .leading, spacing: 8) {
            Text(info.meaning)
                .font(.system(size: 12))
                .foregroundStyle(Color.primary.opacity(0.82))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 5) {
                Text("三候")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .padding(.trailing, 1)
                ForEach(info.hou, id: \.self) { hou in
                    Text(hou)
                        .font(.system(size: 10.5))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(accent.opacity(0.13)))
                }
            }

            HStack(alignment: .top, spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
                    .padding(.top, 2)
                Text(info.custom)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - 下一个节气

    private func nextCard(next: TermMoment) -> some View {
        let accent = next.info.season.accent
        let remain = next.date.timeIntervalSince(model.now)
        let isToday = Calendar.current.isDate(next.date, inSameDayAs: model.now)

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("下一个节气")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Text(next.info.name)
                    .font(.songti(16))
                    .foregroundStyle(.primary)
                if isToday {
                    Text("今天")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(accent))
                }
                Spacer(minLength: 0)
                Text(Fmt.point(next.date, reference: model.now))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("还有")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Text(Fmt.countdown(remain))
                    .font(.system(size: 16.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(accent)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(accent.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(accent.opacity(0.16), lineWidth: 1)
        )
    }

    // MARK: - 二十四节气（按四季分组）

    private func grid(snap: (current: TermMoment, next: TermMoment)) -> some View {
        let year = Calendar.current.component(.year, from: snap.current.date)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 6)

        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("二十四节气")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("按四季排列 · 点击查看释义")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.tertiary)
            }
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Catalog.seasonalOrder, id: \.self) { idx in
                    cell(idx: idx, snap: snap, year: year)
                }
            }
        }
    }

    private func cell(idx: Int, snap: (current: TermMoment, next: TermMoment), year: Int) -> some View {
        let info = Catalog.all[idx]
        let isCurrent = idx == snap.current.index
        let isSelected = (model.selectedIndex ?? snap.current.index) == idx
        let date = SolarTerms.nearest(index: idx, to: model.now)
        let isPast = !isCurrent && (date ?? .distantPast) < snap.current.date
        let accent = info.season.accent

        return Button {
            model.selectedIndex = isCurrent ? nil : idx
        } label: {
            VStack(spacing: 1) {
                Text(info.name)
                    .font(.system(size: 11.5, weight: isCurrent || isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.white
                                     : (isCurrent ? accent : Color.primary.opacity(isPast ? 0.40 : 0.88)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
            }
            .frame(maxWidth: .infinity, minHeight: 26)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSelected ? accent.opacity(0.92)
                          : (hover == idx ? Color.primary.opacity(0.07)
                             : (isCurrent ? accent.opacity(0.13) : Color.clear)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(accent.opacity(isCurrent && !isSelected ? 0.45 : 0), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { inside in
            if inside { hover = idx } else if hover == idx { hover = nil }
        }
        .help(date.map { "\(info.name) · \(Fmt.point($0, reference: model.now))" } ?? info.name)
    }

    // MARK: - 底栏

    private var footer: some View {
        HStack(spacing: 8) {
            stylePicker
            Spacer(minLength: 0)
            iconButton(symbol: "power", active: model.launchAtLogin,
                       hint: model.launchAtLogin ? "已设为开机自启，点击关闭" : "开机自启") {
                model.launchAtLogin.toggle()
            }
            iconButton(symbol: "xmark", active: false, hint: "退出节气") {
                NSApp.terminate(nil)
            }
        }
        .padding(.top, 10)
    }

    private var stylePicker: some View {
        HStack(spacing: 1) {
            ForEach(MenuBarStyle.allCases) { option in
                let selected = model.style == option
                Text(option.label)
                    .font(.system(size: 10.5, weight: selected ? .medium : .regular))
                    .foregroundStyle(selected ? Color.primary : Color.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(selected ? Color.primary.opacity(0.10) : Color.clear)
                    )
                    .contentShape(Rectangle())
                    .onTapGesture { model.style = option }
                    .help("菜单栏显示：\(option.label)")
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
    }

    private func iconButton(symbol: String, active: Bool, hint: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(active ? Color.white : Color.secondary)
                .frame(width: 20, height: 20)
                .background(
                    Circle().fill(active ? Color.accentColor : Color.primary.opacity(0.06))
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help(hint)
    }
}
