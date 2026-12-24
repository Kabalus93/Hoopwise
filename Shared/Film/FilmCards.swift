import SwiftUI
import ImageIO

// THE FILM DESK'S CARDS (sheet L2): one card at a time, sitting on the dock's
// pill and growing upward, 410 pt wide; Esc closes it; it never fades while
// the film plays. Step 2: the NEW-RANGE card (sheet B2) — the name (selected
// for typing when it opens; the default counts up), where it is filed (+ or T
// opens the picker; the places stay for the next clip), the result (1 to 4,
// a click on the lit one clears it) and the range's length.

private var cardChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
private func cardTr(_ en: String, _ zh: String) -> String { cardChinese ? zh : en }

struct FilmDeskCard<Content: View>: View {
    @Environment(\.filmDeskWideCards) private var wide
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
        .frame(maxWidth: wide ? .infinity : Self.width, alignment: .leading)
        .frame(width: wide ? nil : Self.width)
        .filmDeskGlass(RoundedRectangle(cornerRadius: 18), card: true)
        .foregroundStyle(.white)
    }
}

/// The card for a clip: a range just marked (kicker "New clip") or a saved
/// clip (kicker "Clip 6 of 14", with its footer — the athlete copy lines,
/// Add to Reel, Play clip, the bin; sheet B3).
struct FilmClipCard<Footer: View>: View {
    let kicker: String
    @Binding var name: String
    @Binding var tags: [FilmTag]
    @Binding var result: FilmResult?
    let length: Double?
    var focus: FocusState<Bool>.Binding
    let chooseTags: () -> Void
    let leaveField: () -> Void
    /// A game film (19 Dec 2026): who did what — the session's players as
    /// bubbles, in place of "Filed under" and the result.
    var credits: Binding<[FilmCredit]>? = nil
    var people: [FilmDeskPerson] = []
    var reviewPlayer: ((UUID?) -> Void)? = nil
    @ViewBuilder var footer: () -> Footer

    var body: some View {
        FilmDeskCard(kicker: kicker,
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

            if let credits {
                FilmCreditRow(credits: credits, people: people, reviewPlayer: reviewPlayer)
                if let reviewPlayer {
                    Button { reviewPlayer(nil) } label: {
                        Label(cardTr("Coaching review", "教练复盘"), systemImage: "text.bubble")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: FilmDeskPlatform.touch ? 40 : 30)
                            .background(Color.orange.opacity(0.16), in: RoundedRectangle(cornerRadius: 8))
                    }.buttonStyle(.plain).foregroundStyle(.orange).disabled(length == nil)
                }
                FilmDeskTagRow(tags: $tags, add: chooseTags)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text(cardTr("Filed under", "归档到")).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                    FilmDeskTagRow(tags: $tags, add: chooseTags)
                }
                FilmDeskResultPicker(result: $result)
            }
            footer()
        }
        .accessibilityIdentifier("filmDesk.card.clip")
    }
}

extension FilmClipCard where Footer == EmptyView {
    /// The new-range card (sheet B2).
    init(kicker: String = cardTr("New clip", "新片段"), name: Binding<String>, tags: Binding<[FilmTag]>, result: Binding<FilmResult?>, length: Double?,
         focus: FocusState<Bool>.Binding, chooseTags: @escaping () -> Void, leaveField: @escaping () -> Void,
         credits: Binding<[FilmCredit]>? = nil, people: [FilmDeskPerson] = [], reviewPlayer: ((UUID?) -> Void)? = nil) {
        self.init(kicker: kicker, name: name, tags: tags, result: result, length: length,
                  focus: focus, chooseTags: chooseTags, leaveField: leaveField,
                  credits: credits, people: people, reviewPlayer: reviewPlayer) { EmptyView() }
    }
}

/// A player on the clip card: a bubble with their initial.
struct FilmDeskPerson: Identifiable, Hashable {
    let id: UUID
    let name: String
    /// Their photo, small (19 Dec 2026, Luther: "Faces aren't appearing").
    var photo: PlatformImage? = nil
    /// "Chén Yǔ Tóng" → "CY", as the avatars elsewhere; a name in Chinese
    /// characters keeps its first one.
    var initial: String {
        let words = name.split(separator: " ")
        guard words.count > 1, let a = words[0].first, a.isASCII || a.isLetter, !a.isCJK else {
            return name.first.map { String($0).uppercased() } ?? "?"
        }
        return words.prefix(2).compactMap(\.first).map { String($0).uppercased() }.joined()
    }
}

/// A person's photo decoded once, small, for the bubbles (ImageIO, so the
/// full photo is never decoded per redraw).
enum FilmDeskFaces {
    nonisolated(unsafe) private static var cache: [String: PlatformImage] = [:]

    static func image(_ data: Data?, key: UUID) -> PlatformImage? {
        guard let data, !data.isEmpty else { return nil }
        let k = "\(key.uuidString)-\(data.count)"
        if let hit = cache[k] { return hit }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 144] as CFDictionary) else { return nil }
        let image = PlatformImage(cgImage: cg)
        cache[k] = image
        return image
    }
}

private extension Character {
    var isCJK: Bool { unicodeScalars.first.map { (0x4E00...0x9FFF).contains($0.value) } ?? false }
}

/// The session's players as bubbles; a tap asks what they did (a basket of
/// 1, 2 or 3, an assist, a highlight move). A credited bubble is lit with its
/// act on a badge; the same act again takes it off.
struct FilmCreditRow: View {
    @Binding var credits: [FilmCredit]
    let people: [FilmDeskPerson]
    var reviewPlayer: ((UUID?) -> Void)? = nil

    var body: some View {
        if people.isEmpty {
            Text(cardTr("Take the roll call to credit the players here.", "点名后，可在这里记下球员。"))
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(people) { person in bubble(person) }
                }
                .padding(.vertical, 2)
            }
            .accessibilityIdentifier("filmDesk.card.players")
        }
    }

    private func bubble(_ person: FilmDeskPerson) -> some View {
        let act = FilmCredits.act(of: person.id, in: credits)
        return Menu {
            ForEach(FilmCreditAct.allCases, id: \.self) { choice in
                Button {
                    credits = FilmCredits.toggled(credits, player: person.id, act: choice)
                } label: {
                    if act == choice {
                        Label(choice.title(chinese: cardChinese), systemImage: "checkmark")
                    } else {
                        Label(choice.title(chinese: cardChinese), systemImage: choice.symbol)
                    }
                }
                .accessibilityIdentifier("filmDesk.credit.\(choice.rawValue)")
                if choice == .three { Divider() }
            }
            if let reviewPlayer {
                Divider()
                Button { reviewPlayer(person.id) } label: {
                    Label(cardTr("Coaching review…", "教练复盘…"), systemImage: "text.bubble")
                }
            }
        } label: {
            VStack(spacing: 4) {
                Group {
                    if let photo = person.photo {
                        Image(platformImage: photo)
                            .resizable().scaledToFill()
                            .frame(width: 44, height: 44)
                            .background(Color.white.opacity(0.12))
                            .clipShape(Circle())
                            .overlay(Circle().strokeBorder(act == nil ? Color.white.opacity(0.18) : FilmDeskInk.here,
                                                           lineWidth: act == nil ? 1 : 3))
                    } else {
                        Text(person.initial)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(act == nil ? Color.white : .black)
                            .frame(width: 44, height: 44)
                            .background(act == nil ? Color.white.opacity(0.12) : FilmDeskInk.here, in: Circle())
                    }
                }
                    .overlay(alignment: .topTrailing) {
                        if let act {
                            Text(act.badge)
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundStyle(.white)
                                .frame(minWidth: 18, minHeight: 18)
                                .background(FilmDeskInk.act, in: Circle())
                                .offset(x: 4, y: -4)
                        }
                    }
                Text(person.name)
                    .font(.system(size: 11, weight: act == nil ? .regular : .semibold))
                    .foregroundStyle(.white.opacity(act == nil ? 0.7 : 1))
                    .lineLimit(1)
                    .frame(width: 60)
            }
            .contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .accessibilityLabel(person.name + (act.map { ", " + $0.title(chinese: cardChinese) } ?? ""))
        .accessibilityIdentifier("filmDesk.card.player")
    }
}

/// An athlete copy's state on the saved-clip card: Copying…, Copied, or
/// Couldn't save with Retry (the copies the old inspector showed).
struct FilmDeskCopyLine: View {
    enum State { case copying, copied, failed }
    let athlete: String
    let state: State
    let retry: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            switch state {
            case .copying:
                ProgressView().controlSize(.mini)
                Text(cardTr("Copying to \(athlete)'s media…", "正在复制到\(athlete)的媒体…"))
            case .copied:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(FilmDeskInk.voice)
                Text(cardTr("Copied to \(athlete)'s media", "已复制到\(athlete)的媒体"))
            case .failed:
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text(cardTr("Couldn't save to \(athlete)'s media", "无法保存到\(athlete)的媒体"))
                Spacer(minLength: 4)
                Button(cardTr("Retry", "重试"), action: retry)
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 10).frame(height: 22)
                    .background(Color.white.opacity(0.12), in: Capsule())
                    .accessibilityIdentifier("filmDesk.card.copy.retry")
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(.white.opacity(0.75))
        .accessibilityIdentifier("filmDesk.card.copy")
    }
}

/// The saved-clip card's last row: Add to Reel, Play clip, the bin.
struct FilmDeskClipFooter: View {
    struct ReelChoice: Identifiable { let id: UUID; let title: String }
    /// The window was opened from this reel: one click adds to it.
    let attachedReel: ReelChoice?
    let recentReels: [ReelChoice]
    let addTo: (UUID?) -> Void
    let play: () -> Void
    let delete: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            if let attachedReel {
                pillButton(cardTr("Add to \(attachedReel.title)", "加入\(attachedReel.title)"), symbol: "film.stack") { addTo(attachedReel.id) }
                    .accessibilityIdentifier("filmDesk.card.addToReel")
            } else {
                Menu {
                    ForEach(recentReels) { reel in Button(reel.title) { addTo(reel.id) } }
                    if !recentReels.isEmpty { Divider() }
                    Button(cardTr("New Reel", "新剪辑")) { addTo(nil) }
                } label: {
                    Label(cardTr("Add to Reel", "加入剪辑"), systemImage: "film.stack")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12).frame(height: FilmDeskMetrics.control)
                        .background(Color.white.opacity(0.1), in: Capsule())
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .accessibilityIdentifier("filmDesk.card.addToReel")
            }
            pillButton(cardTr("Play clip", "播放片段"), symbol: "play.fill", key: "↩", action: play)
                .accessibilityIdentifier("filmDesk.card.play")
            Spacer(minLength: 0)
            Button(action: delete) {
                Image(systemName: "trash")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(FilmDeskInk.stop)
                    .frame(width: 28, height: 28)
                    .background(Color.white.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .help(cardTr("Delete clip  ⌫", "删除片段  ⌫"))
            .accessibilityLabel(cardTr("Delete clip", "删除片段"))
            .accessibilityIdentifier("filmDesk.card.delete")
        }
    }

    private func pillButton(_ title: String, symbol: String, key: String = "", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                Text(title).lineLimit(1)
                if !key.isEmpty { Text(key).foregroundStyle(.white.opacity(0.45)) }
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12).frame(height: FilmDeskMetrics.control)
            .background(Color.white.opacity(0.1), in: Capsule())
        }
        .buttonStyle(.plain)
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
                    if tags.isEmpty { Text(cardTr("Link play, player or drill", "关联战术、球员或训练")) }
                    if !FilmDeskPlatform.touch { Text("T").foregroundStyle(.white.opacity(0.45)) }
                }
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 10)
                .frame(height: FilmDeskPlatform.touch ? 36 : 24)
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
                        if !FilmDeskPlatform.touch {
                            Text("\(i + 1)").foregroundStyle(on ? Color.black.opacity(0.45) : .white.opacity(0.4))
                        }
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(on ? Color.black : .white)
                    .frame(maxWidth: .infinity)
                    .frame(height: FilmDeskMetrics.control)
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
                if !action.key.isEmpty, !FilmDeskPlatform.touch {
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

struct FilmReviewDraft: Identifiable {
    let id = UUID()
    let player: UUID?
    let existing: FilmReview?
    let note: String
}

/// Existing points are chosen explicitly. Two similar notes may describe different habits.
struct ReviewTopicPicker: View {
    @EnvironmentObject private var data: DataManager
    let player: UUID
    let kind: FilmReview.Kind
    @Binding var attached: FilmReview?
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let options = ReviewTopic.list(data.studyFilms, player: player).filter { $0.review.kind == kind }
        if !options.isEmpty {
            Menu {
                Button(zh ? "新建复盘" : "New coaching point") { attached = nil }
                Divider()
                ForEach(options) { group in
                    let date = group.clips.first?.date.formatted(date: .abbreviated, time: .omitted) ?? ""
                    Button {
                        attached = group.attachment
                    } label: {
                        Text(group.review.note)
                        Text(date + " · " + (zh ? "\(group.clips.count) 段" : "\(group.clips.count) clips"))
                    }
                }
            } label: {
                Label(attached == nil ? (zh ? "添加到已有复盘" : "Add to existing point")
                      : (zh ? "更换复盘" : "Change coaching point"), systemImage: "link")
            }.fixedSize()
            if let attached {
                Text(attached.note).font(.callout).lineLimit(3).help(attached.note)
            }
        }
    }
}

struct FilmReviewEditor: View {
    let draft: FilmReviewDraft
    let players: [Student]
    let timing: String
    let save: (FilmReview) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selected: UUID?
    @State private var attached: FilmReview?
    @State private var kind = FilmReview.Kind.improve
    @State private var note = ""
    @FocusState private var writing: Bool

    private var clean: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        #if os(iOS)
        ScrollView { form }.scrollDismissesKeyboard(.interactively)
        #else
        form
        #endif
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(cardTr("Coaching review", "教练复盘"), systemImage: "text.bubble").font(.headline)
                Spacer()
                Text(timing).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Picker(cardTr("Player", "球员"), selection: $selected) {
                Text(cardTr("Choose player", "选择球员")).tag(nil as UUID?)
                ForEach(players) { student in
                    Text(student.primaryDisplayName).tag(Optional(student.id))
                }
            }.pickerStyle(.menu)
            Picker(cardTr("Focus", "重点"), selection: $kind) {
                ForEach([FilmReview.Kind.improve, .observation], id: \.self) { option in
                    Text(option.title(cardChinese)).tag(option)
                }
            }.pickerStyle(.segmented).labelsHidden()
            if draft.existing == nil, let selected {
                ReviewTopicPicker(player: selected, kind: kind, attached: $attached)
            }
            if attached == nil {
                TextField(cardTr("What happened? What should they do next time?", "发生了什么？下次应该怎么做？"),
                      text: $note, axis: .vertical)
                    .lineLimit(3...5).textFieldStyle(.roundedBorder).focused($writing)
            }
            Text(cardTr("Saved to the player’s profile and session. Excluded from highlight reels.",
                        "保存到球员档案和本节课的复盘中，不加入精彩集锦。"))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(cardTr("Cancel", "取消")) { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(cardTr("Save review", "保存复盘")) {
                    if let attached { save(attached); dismiss(); return }
                    guard let selected, !clean.isEmpty else { return }
                    let old = draft.existing
                    let keepStatus = old?.player == selected && old?.kind == kind && old?.note == clean
                    save(FilmReview(player: selected, kind: kind, note: clean,
                                    discussedAt: keepStatus ? old?.discussedAt : nil,
                                    topicID: old?.player == selected && old?.kind == kind ? old?.topicID : UUID()))
                    dismiss()
                }
                .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                .disabled((attached == nil && clean.isEmpty) || !players.contains { $0.id == selected })
            }
        }
        .padding(22)
        .frame(maxWidth: 480)
        .onChange(of: selected) { _, _ in attached = nil }
        .onChange(of: kind) { _, _ in attached = nil }
        .onAppear {
            selected = draft.player
            note = draft.note
            kind = draft.existing?.kind ?? .improve
            writing = selected != nil
        }
        #if os(macOS)
        .frame(width: 460)
        #endif
    }
}
