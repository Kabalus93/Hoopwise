import SwiftUI

// SELECTING AND REMOVING MEDIA (18 Dec 2026, Luther: "it feels like once
// added it's sealed in"). One way everywhere media is listed — an athlete's
// media, a session's Media tab, a clips card: Select, tap to tick, Select
// all, then Remove (or Move to other athletes), a question that says what
// goes, and Undo for a few seconds after. Remove never deletes from Photos
// (Models/MediaRemoval.swift, SwiftDataManager+MediaRemoval.swift).

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

// MARK: - Undo

/// The one Undo after a removal, shown wherever `.mediaUndoToast()` is.
@Observable
final class MediaUndoCenter {
    static let shared = MediaUndoCenter()

    struct Item: Identifiable {
        let id = UUID()
        let message: String
        let undo: () -> Void
    }

    private(set) var item: Item?

    func offer(_ message: String, undo: @escaping () -> Void) {
        item = Item(message: message, undo: undo)
    }

    func performUndo() {
        let current = item
        item = nil
        current?.undo()
    }

    func dismiss(_ id: UUID) { if item?.id == id { item = nil } }
}

extension MediaUndoCenter {
    /// "Removed 12 photos and videos · Undo".
    func offer(_ undo: SwiftDataManager.MediaUndo, message: String, dataManager: DataManager) {
        guard !undo.isEmpty else { return }
        offer(message) { dataManager.undo(undo) }
    }
}

private struct MediaUndoToast: View {
    private var center: MediaUndoCenter { .shared }

    var body: some View {
        if let item = center.item {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text(item.message).font(.subheadline.weight(.semibold)).lineLimit(2)
                Spacer(minLength: 8)
                Button {
                    withAnimation(.spring(response: 0.3)) { center.performUndo() }
                } label: {
                    Text(isChinese ? "撤销" : "Undo").font(.subheadline.weight(.bold))
                        .padding(.horizontal, 14).frame(minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .accessibilityIdentifier("media.undo")
            }
            .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 6)
            .filmGlass(.regular, in: .capsule)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .frame(maxWidth: 560)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: item.id) {
                try? await Task.sleep(for: .seconds(8))
                withAnimation(.spring(response: 0.3)) { center.dismiss(item.id) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("media.undoToast")
        }
    }
}

extension View {
    /// The Undo after a media removal, at the bottom of this view.
    func mediaUndoToast() -> some View {
        overlay(alignment: .bottom) {
            MediaUndoToast().animation(.spring(response: 0.3), value: MediaUndoCenter.shared.item?.id)
        }
    }
}

// MARK: - A tile's tick

extension View {
    /// A media tile in select mode: a tick circle at the top right, dimmed
    /// when not picked.
    func mediaSelectable(_ selecting: Bool, picked: Bool) -> some View {
        overlay(alignment: .topTrailing) {
            if selecting {
                Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, picked ? Color.accentColor : Color.black.opacity(0.25))
                    .shadow(color: .black.opacity(0.35), radius: 2)
                    .padding(6)
                    .accessibilityHidden(true)
            }
        }
        .opacity(selecting && !picked ? 0.75 : 1)
        .accessibilityAddTraits(selecting && picked ? .isSelected : [])
    }
}

// MARK: - The bar under a selection

/// "3 selected · Select all · Move… · Remove" — at the bottom of a page while
/// selecting.
struct MediaSelectionBar: View {
    let count: Int
    let total: Int
    var canMove = false
    let selectAll: () -> Void
    let selectNone: () -> Void
    var move: () -> Void = {}
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(count == total && total > 0 ? (isChinese ? "全不选" : "Select None") : (isChinese ? "全选" : "Select All")) {
                count == total && total > 0 ? selectNone() : selectAll()
            }
            .font(.subheadline.weight(.semibold))
            .disabled(total == 0)
            .accessibilityIdentifier("media.selectAll")
            Spacer(minLength: 4)
            Text(isChinese ? "已选 \(count) 项" : "\(count) selected")
                .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                .accessibilityIdentifier("media.selectedCount")
            Spacer(minLength: 4)
            if canMove {
                Button(isChinese ? "移给…" : "Move…", action: move)
                    .font(.subheadline.weight(.semibold))
                    .disabled(count == 0)
                    .accessibilityIdentifier("media.move")
            }
            Button(role: .destructive, action: remove) {
                Label(isChinese ? "移出" : "Remove", systemImage: "minus.circle")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(count == 0)
            .accessibilityIdentifier("media.remove")
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}

// MARK: - The question before a removal

/// What goes, said before it goes. A selection holding highlights asks
/// whether their stats go too — keeping them is the first, plain answer
/// (Luther: "make the app prompt me what I want to do. the default should be
/// that the stat is untouched").
struct MediaRemoveQuestion: Identifiable {
    let id = UUID()
    let picks: Set<MediaPick>
    /// Where it is taken from: "Wú Chén's media", "this session".
    let from: String
}

extension View {
    func mediaRemoveDialog(_ question: Binding<MediaRemoveQuestion?>, dataManager: DataManager,
                           onDone: @escaping () -> Void = {}) -> some View {
        modifier(MediaRemoveDialog(question: question, dataManager: dataManager, onDone: onDone))
    }
}

private struct MediaRemoveDialog: ViewModifier {
    @Binding var question: MediaRemoveQuestion?
    let dataManager: DataManager
    let onDone: () -> Void

    func body(content: Content) -> some View {
        let q = question
        let what = q.map { MediaRemoval.describe($0.picks, chinese: isChinese) } ?? ""
        let highlights: Set<MediaPick> = q.map { $0.picks.filter(\.isHighlight) } ?? []
        let stats = highlightStatCount(highlights)
        content.confirmationDialog(
            isChinese ? "从\(q?.from ?? "")移出\(what)？" : "Remove \(what) from \(q?.from ?? "")?",
            isPresented: Binding(get: { question != nil }, set: { if !$0 { question = nil } }),
            titleVisibility: .visible,
            presenting: q
        ) { q in
            if highlights.isEmpty {
                Button(isChinese ? "移出" : "Remove", role: .destructive) { run(q, alsoStats: false) }
            } else {
                Button(isChinese ? "移出，保留数据" : "Remove — keep the stats") { run(q, alsoStats: false) }
                    .accessibilityIdentifier("media.remove.keepStats")
                if stats > 0 {
                    Button(isChinese ? "移出，并删除 \(stats) 条数据" : "Remove and delete \(stats) stat\(stats == 1 ? "" : "s")",
                           role: .destructive) { run(q, alsoStats: true) }
                        .accessibilityIdentifier("media.remove.withStats")
                }
            }
            Button(isChinese ? "取消" : "Cancel", role: .cancel) {}
        } message: { _ in
            Text(highlights.isEmpty
                 ? (isChinese ? "它们仍保留在“照片”App 中。" : "They stay in your Photos library.")
                 : (isChinese ? "录像仍在“照片”中。数据（得分、篮板…）默认保留；删除数据会改变比分和球员数据。"
                              : "The film stays in Photos. The stats (points, rebounds…) stay unless you choose to delete them — that changes the score and the players' numbers."))
        }
    }

    private func highlightStatCount(_ picks: Set<MediaPick>) -> Int {
        var bySession: [UUID: Set<String>] = [:]
        for pick in picks { if case .highlight(let s, let k) = pick { bySession[s, default: []].insert(k) } }
        return bySession.reduce(0) { $0 + dataManager.highlightStats(keys: $1.value, session: $1.key).count }
    }

    private func run(_ q: MediaRemoveQuestion, alsoStats: Bool) {
        let undo = dataManager.remove(q.picks, alsoStats: alsoStats)
        let what = MediaRemoval.describe(q.picks, chinese: isChinese)
        MediaUndoCenter.shared.offer(undo, message: isChinese ? "已移出\(what)" : "Removed \(what)", dataManager: dataManager)
        HapticFeedback.impact(.light)
        onDone()
    }
}
