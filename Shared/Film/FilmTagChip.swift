import SwiftUI

// Lifted from Hoopwise/Views/Hub/FilmStudyViews.swift (14 Dec 2026). Unchanged.

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

/// A place a cut is filed under, as a small coloured chip.
struct FilmTagChip: View {
    @EnvironmentObject var dataManager: DataManager
    let tag: FilmTag
    var compact = false

    var body: some View {
        Text(compact ? name : kindWord + " · " + name)
            .font((compact ? Font.caption2 : Font.caption).weight(.semibold))
            .lineLimit(1)
            .foregroundStyle(FilmTagChip.ink(tag.kind))
            .padding(.horizontal, compact ? 7 : 10)
            .frame(height: compact ? 22 : 30)
            .background(Capsule().fill(FilmTagChip.ink(tag.kind).opacity(0.16)))
    }

    private var kindWord: String { FilmTagChip.word(tag.kind) }

    /// The place's name now (an athlete renamed shows the new name).
    private var name: String {
        switch tag.kind {
        case .athlete:
            if let id = tag.uuid, let student = dataManager.students.first(where: { $0.id == id }) { return student.primaryDisplayName }
        case .drill:
            if let id = tag.uuid, let drill = dataManager.drills.first(where: { $0.id == id }) { return drill.localizedName }
        case .study:
            if let id = tag.uuid, let player = dataManager.studyPlayer(id) {
                let aspect = tag.aspect.flatMap { player.aspect($0)?.name }
                return aspect.map { "\(player.name) · \($0)" } ?? player.name
            }
        case .play: break
        }
        return tag.label
    }

    static func word(_ kind: FilmTag.Kind) -> String {
        switch kind {
        case .play: return isChinese ? "战术" : "Play"
        case .athlete: return isChinese ? "学员" : "Athlete"
        case .drill: return isChinese ? "训练" : "Drill"
        case .study: return isChinese ? "球员" : "Player"
        }
    }

    static func ink(_ kind: FilmTag.Kind) -> Color {
        switch kind {
        case .play: return .blue
        case .athlete: return .green
        case .drill: return .orange
        case .study: return .gray
        }
    }
}
