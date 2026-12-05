import SwiftUI

/// Settings → Game scoring (6 Dec 2026, Luther): how the iPad / Mac live game
/// reads a tap, how long a hold takes, haptics. Device settings — switchable
/// any time, even mid-session (the live game's ⋯ menu has the scheme too).
struct GameScoringSettingsView: View {
    @AppStorage(GameScoringSettings.schemeKey) private var schemeRaw = GameScoringScheme.tapMiss.rawValue
    @AppStorage(GameScoringSettings.holdKey) private var hold = GameScoringSettings.defaultHold
    @AppStorage(GameScoringSettings.hapticsKey) private var haptics = true
    private let zh = LocalizationManager.shared.currentLanguage == .chinese

    var body: some View {
        Form {
            Section {
                Picker(zh ? "记录方式" : "Gesture scheme", selection: $schemeRaw) {
                    ForEach(GameScoringScheme.allCases) { s in Text(s.title(chinese: zh)).tag(s.rawValue) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("gameScoring.scheme")
            } footer: {
                Text((GameScoringScheme(rawValue: schemeRaw) ?? .tapMiss).detail(chinese: zh)
                     + (zh ? "。只用于 iPad 和 Mac 的两队比赛；iPhone 的记录方式不变。" : ". Used on the iPad and the Mac with two teams on court; the iPhone keeps its own screen."))
            }

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(zh ? "按住时长" : "Hold duration")
                        Spacer()
                        Text(String(format: zh ? "%.2f 秒" : "%.2f s", GameScoringSettings.clampHold(hold)))
                            .monospacedDigit().foregroundStyle(.secondary)
                    }
                    Slider(value: $hold, in: GameScoringSettings.holdRange, step: 0.05)
                        .accessibilityIdentifier("gameScoring.hold")
                }
                .disabled(schemeRaw == GameScoringScheme.classic.rawValue)
            } footer: {
                Text(zh ? "按住球员这么久 = 进球（一圈光环沿卡片走完）。之前就移动手指 = 拖动。默认 0.3 秒。"
                        : "Hold a player this long for a basket (a ring traces the card). Moving the finger before it closes makes it a drag. Default 0.3 s.")
            }

            Section {
                Toggle(zh ? "触感反馈" : "Haptics", isOn: $haptics)
                    .accessibilityIdentifier("gameScoring.haptics")
            } footer: {
                Text(zh ? "iPad 没有震动马达：在 iPad 上，灯光就是全部提示。" : "An iPad has no haptic motor: there, the light on the card is the whole cue.")
            }
        }
        .navigationTitle(zh ? "比赛记录" : "Game Scoring")
        .navigationBarTitleDisplayMode(.inline)
    }
}
