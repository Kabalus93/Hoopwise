import SwiftUI

/// WHAT THE BACK OF A PLAYER CARD SHOWS (15 Dec 2026, Luther: "I want the
/// back of the card to be a feel good place … kids compare to each other").
/// One choice for the organization; the print setup and the share sheet can
/// still change it for one print.
struct CardBackSettingsView: View {
    @EnvironmentObject var dataManager: DataManager
    @State private var chosen = CardBackStyle.current
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        Form {
            Section {
                ForEach(CardBackStyle.allCases) { style in
                    Button {
                        chosen = style
                        dataManager.setCardBackStyle(style)
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: chosen == style ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(chosen == style ? Color.accentColor : .secondary)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(style.title(chinese: zh)).font(.body.weight(.semibold)).foregroundStyle(.primary)
                                Text(style.summary(chinese: zh)).font(.footnote).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(chosen == style ? .isSelected : [])
                    .accessibilityIdentifier("cardBack.\(style.rawValue)")
                }
            } footer: {
                Text(zh ? "整个机构用同一种背面。打印全班或分享单张时仍可改。同一张打印页上的卡片背面都一样。"
                        : "One back for the whole organization. You can still change it when printing a class or sharing one card; every card on a print sheet has the same back.")
            }
        }
        .navigationTitle(zh ? "球员卡背面" : "Player Card Back")
        .navigationBarTitleDisplayMode(.inline)
    }
}
