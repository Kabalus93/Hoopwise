import SwiftUI

// THE FILM DESK'S CARDS (sheet L2): one card at a time, sitting on the dock's
// pill and growing upward, 410 pt wide; Esc closes it; it never fades while
// the film plays. Step 2: the NEW-RANGE card (sheet B2) — the name (selected
// for typing when it opens; the default counts up), where it is filed (+ or T
// opens the picker; the places stay for the next clip), the result (1 to 4,
// a click on the lit one clears it) and the range's length.

private var cardChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
private func cardTr(_ en: String, _ zh: String) -> String { cardChinese ? zh : en }

struct FilmDeskCard<Content: View>: View {
    let kicker: String
    var trailing: String = ""
    @ViewBuilder var content: () -> Content

    static var width: CGFloat { 410 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(kicker.uppercased())
                    .font(.system(size: 11, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(.white.opacity(0.55))
                Spacer()
                if !trailing.isEmpty {
                    Text(trailing).font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(FilmDeskInk.here)
                }
            }
            content()
        }
        .padding(16)
        .frame(width: Self.width, alignment: .leading)
        .filmDeskGlass(RoundedRectangle(cornerRadius: 18), card: true)
        .foregroundStyle(.white)
    }
}

/// The card for a range just marked: what the new clip will be.
struct FilmNewRangeCard: View {
    @Binding var name: String
    @Binding var tags: [FilmTag]
    @Binding var result: FilmResult?
    let length: Double?
    var focus: FocusState<Bool>.Binding
    let chooseTags: () -> Void
    let leaveField: () -> Void

    var body: some View {
        FilmDeskCard(kicker: cardTr("New clip", "新片段"),
                     trailing: length.map { String(format: cardChinese ? "%.1f 秒" : "%.1f s", $0) } ?? cardTr("Too short", "太短")) {
            TextField(cardTr("Name", "名称"), text: $name)
                .textFieldStyle(.plain)
                .font(.system(size: 17, weight: .semibold))
                .focused(focus)
                .onKeyPress(.escape) { leaveField(); return .handled }
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityIdentifier("filmDesk.card.name")

            VStack(alignment: .leading, spacing: 6) {
                Text(cardTr("Filed under", "归档到")).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                FilmDeskTagRow(tags: $tags, add: chooseTags)
            }

            FilmDeskResultPicker(result: $result)
        }
        .accessibilityIdentifier("filmDesk.card.newRange")
    }
}

/// The places a clip is filed under, and + to choose.
struct FilmDeskTagRow: View {
    @Binding var tags: [FilmTag]
    let add: () -> Void

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(tags) { tag in
                HStack(spacing: 2) {
                    FilmTagChip(tag: tag, compact: true)
                    Button { tags.removeAll { $0.id == tag.id } } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 11))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.white.opacity(0.5))
                    .accessibilityLabel(cardTr("Remove", "移除"))
                }
                .accessibilityIdentifier("filmDesk.card.tag")
            }
            Button(action: add) {
                HStack(spacing: 4) {
                    Image(systemName: "plus")
                    if tags.isEmpty { Text(cardTr("Choose where", "选择归档")) }
                    Text("T").foregroundStyle(.white.opacity(0.45))
                }
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 10)
                .frame(height: 22)
                .background(Color.white.opacity(0.1), in: Capsule())
            }
            .buttonStyle(.plain)
            .help(cardTr("File under…  T", "归档到…  T"))
            .accessibilityIdentifier("filmDesk.card.tag.add")
        }
    }
}

/// Make · Miss · TO · Foul, keys 1 to 4; a click on the lit one clears it.
struct FilmDeskResultPicker: View {
    @Binding var result: FilmResult?

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(FilmResult.allCases.enumerated()), id: \.element) { i, r in
                let on = result == r
                Button { result = on ? nil : r } label: {
                    HStack(spacing: 5) {
                        Text(r.title(chinese: cardChinese))
                        Text("\(i + 1)").foregroundStyle(on ? Color.black.opacity(0.45) : .white.opacity(0.4))
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(on ? Color.black : .white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 28)
                    .background(on ? FilmDeskInk.here : Color.white.opacity(0.08), in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("filmDesk.card.result.\(r.rawValue)")
            }
        }
    }
}

/// The one action, at the pill's right end (sheet L1).
struct FilmDeskActionButton: View {
    let action: FilmDeskAction
    let run: () -> Void

    var body: some View {
        Button(action: run) {
            HStack(spacing: 6) {
                Text(action.title(chinese: cardChinese))
                if !action.key.isEmpty {
                    Text(action.key).foregroundStyle(.white.opacity(0.55))
                }
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(action == .tooShort ? Color.white.opacity(0.4) : .white)
            .padding(.horizontal, 14)
            .frame(height: 34)
            .background(action.commits ? FilmDeskInk.act : Color.white.opacity(0.12), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(action == .tooShort)
        .accessibilityIdentifier("filmDesk.action")
    }
}
