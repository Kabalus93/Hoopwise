import SwiftUI
import AppKit

enum FilmCommand: String, CaseIterable {
    case off, play, markIn, markOut, highlight, observation, replay, previous, next, slow, back, forward, cancel

    var title: String {
        switch self {
        case .off: tr("Unassigned", "未分配")
        case .play: tr("Play / pause", "播放或暂停")
        case .markIn: tr("Mark In", "标记入点")
        case .markOut: tr("Mark Out", "标记出点")
        case .highlight: tr("Save highlight · 10s", "保存精彩片段 · 10 秒")
        case .observation: tr("New observation · 10s", "新建观察 · 10 秒")
        case .replay: tr("Replay last 8s", "回看前 8 秒")
        case .previous: tr("Previous action", "上一条记录")
        case .next: tr("Next action", "下一条记录")
        case .slow: tr("Slow motion · ½× / 1×", "慢放 · ½× / 1×")
        case .back: tr("Scrub backward", "快退")
        case .forward: tr("Scrub forward", "快进")
        case .cancel: tr("Dismiss rebound / selection", "取消篮板或选择")
        }
    }

    static func adjacent(_ times: [Double], from time: Double, forward: Bool, duration: Double) -> Double? {
        let valid = times.filter { $0.isFinite && $0 >= 0 && $0 <= duration }
        // Ignore the current frame when moving between event markers.
        return forward ? valid.filter { $0 > time + 0.001 }.min() : valid.filter { $0 < time - 0.001 }.max()
    }
}

enum FilmInput: String, CaseIterable {
    case middle, back, forward, thumb, top, shiftBack, shiftForward
    case h, u, p, j, l, v

    static let stepKey = "film.controls.step"
    static let wheelKey = "film.controls.wheel"
    static let reverseKey = "film.controls.reverse"
    static let steps = [0.25, 0.5, 1.0, 2.0, 5.0]
    static var step: Double {
        let value = UserDefaults.standard.double(forKey: stepKey)
        return steps.contains(value) ? value : 1
    }
    var key: String { "film.controls." + rawValue }
    var initial: FilmCommand {
        switch self {
        case .middle: .play
        case .back: .markIn
        case .forward: .markOut
        case .thumb: .replay
        case .top: .cancel
        case .shiftBack, .h: .highlight
        case .shiftForward, .u: .observation
        case .p: .replay
        case .j: .previous
        case .l: .next
        case .v: .slow
        }
    }
    var command: FilmCommand {
        UserDefaults.standard.string(forKey: key).flatMap(FilmCommand.init(rawValue:)) ?? initial
    }
    var label: String {
        switch self {
        case .middle: tr("Middle click", "中键")
        case .back: tr("Back · button 4", "后退 · 按钮 4")
        case .forward: tr("Forward · button 5", "前进 · 按钮 5")
        case .thumb: tr("Button 6", "按钮 6")
        case .top: tr("Button 7", "按钮 7")
        case .shiftBack: tr("Shift + Back", "Shift + 后退")
        case .shiftForward: tr("Shift + Forward", "Shift + 前进")
        default: rawValue.uppercased()
        }
    }

    static func mouse(_ number: Int, shift: Bool) -> FilmInput? {
        switch (number, shift) {
        case (2, false): .middle
        case (3, false): .back
        case (4, false): .forward
        case (5, false): .thumb
        case (6, false): .top
        case (3, true): .shiftBack
        case (4, true): .shiftForward
        default: nil
        }
    }
}

struct FilmControlSettings: View {
    @AppStorage(FilmInput.stepKey) private var step = 1.0
    @AppStorage(FilmInput.wheelKey) private var wheel = true
    @AppStorage(FilmInput.reverseKey) private var reverse = false

    var body: some View {
        Form {
            Section(tr("Score from Film", "录像计分")) {
                Picker(tr("Arrow and wheel step", "方向键与滚轮步长"), selection: $step) {
                    ForEach(FilmInput.steps, id: \.self) { value in
                        Text("\(value.formatted()) s").tag(value)
                    }
                }
                Toggle(tr("Scrub with horizontal mouse wheel", "使用横向滚轮快进快退"), isOn: $wheel)
                if wheel { Toggle(tr("Reverse wheel direction", "反转滚轮方向"), isOn: $reverse) }
                Text(tr("Space plays or pauses. I and O mark a clip. Shift + arrows always moves 5 seconds.",
                        "空格播放或暂停，I 和 O 标记片段，Shift + 方向键固定移动 5 秒。"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section(tr("Mouse", "鼠标")) {
                bindings(mouse: true)
                Text(tr("If Logi Options+ intercepts a button, assign it a keyboard shortcut below in the Hoopsidian profile.",
                        "如果 Logi Options+ 接管了按钮，请在 Hoopsidian 配置中为它分配下方的快捷键。"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section(tr("Quick keys", "快捷键")) {
                bindings(mouse: false)
                Button(tr("Restore film controls", "恢复录像控制默认设置")) {
                    step = 1
                    wheel = true
                    reverse = false
                    for input in FilmInput.allCases { UserDefaults.standard.set(input.initial.rawValue, forKey: input.key) }
                }
            }
        }.formStyle(.grouped).frame(height: 470)
    }

    private func bindings(mouse: Bool) -> some View {
        ForEach(FilmInput.allCases.filter { ($0.rawValue.count > 1) == mouse }, id: \.self) { input in
            FilmBindingRow(input: input)
        }
    }
}

private struct FilmBindingRow: View {
    let input: FilmInput
    @AppStorage private var command: FilmCommand
    init(input: FilmInput) {
        self.input = input
        _command = AppStorage(wrappedValue: input.initial, input.key)
    }
    var body: some View {
        Picker(input.label, selection: $command) {
            ForEach(FilmCommand.allCases, id: \.self) { action in
                Text(action.title).tag(action)
            }
        }
    }
}

/// Only the active scoring window handles film commands. Text editors, sheets,
/// ordinary scrolling and trackpad gestures keep their native behavior.
struct FilmControls: NSViewRepresentable {
    let perform: (FilmCommand, Double) -> Void

    func makeNSView(context: Context) -> Anchor { Anchor() }
    func updateNSView(_ view: Anchor, context: Context) { view.run = perform }
    static func dismantleNSView(_ view: Anchor, coordinator: ()) { view.stop() }

    final class Anchor: NSView {
        var run: ((FilmCommand, Double) -> Void)?
        private var monitor: Any?
        private var lastWheel = -1.0

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .otherMouseDown, .scrollWheel]) { [weak self] event in
                guard let self, let window = self.window, event.window === window,
                      window.isKeyWindow, window.attachedSheet == nil, !self.isHiddenOrHasHiddenAncestor,
                      !(window.firstResponder is NSTextView), !(window.firstResponder is NSTextField),
                      let action = FilmControls.command(event), action != .off, let run = self.run else { return event }
                if event.type == .keyDown && event.isARepeat && action != .back && action != .forward { return nil }
                if event.type == .scrollWheel {
                    guard event.timestamp - self.lastWheel >= 0.06 else { return nil }
                    self.lastWheel = event.timestamp
                }
                let fast = event.type == .keyDown && event.modifierFlags.contains(.shift)
                run(action, fast ? 5 : FilmInput.step)
                return nil
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }

    static func command(_ event: NSEvent) -> FilmCommand? {
        let flags = event.modifierFlags
        guard flags.intersection([.command, .control, .option]).isEmpty else { return nil }
        let shift = flags.contains(.shift)
        switch event.type {
        case .otherMouseDown:
            return FilmInput.mouse(event.buttonNumber, shift: shift)?.command
        case .scrollWheel:
            guard !shift, event.phase.isEmpty, event.momentumPhase.isEmpty,
                  abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY),
                  UserDefaults.standard.object(forKey: FilmInput.wheelKey) as? Bool ?? true else { return nil }
            let reverse = UserDefaults.standard.bool(forKey: FilmInput.reverseKey)
            return (event.scrollingDeltaX > 0) != reverse ? .back : .forward
        case .keyDown:
            if event.keyCode == 123 { return .back }
            if event.keyCode == 124 { return .forward }
            guard !shift, let key = event.charactersIgnoringModifiers?.lowercased() else { return nil }
            switch key {
            case " ": return .play
            case "i": return .markIn
            case "o": return .markOut
            default: return FilmInput(rawValue: key)?.command
            }
        default: return nil
        }
    }
}
