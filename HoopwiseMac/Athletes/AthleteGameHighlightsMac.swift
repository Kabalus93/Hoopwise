import SwiftUI

// AN ATHLETE'S GAME HIGHLIGHTS ON THE MAC (17 Dec 2026 — the game camera;
// Models/GameFilm.swift). The clips the iPhone on the Chameleon cut from a
// game film, credited to this athlete. A row opens the film in its cutting
// window on that clip (where it can be moved or renamed); Make Reel puts
// them on a reel in the reel editor.
struct AthleteGameHighlightsSection: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.openWindow) private var openWindow
    let student: Student

    var body: some View {
        let films = data.studyFilms.filter { $0.game != nil && !GameHighlights.cuts(of: student.id, in: $0).isEmpty }
        if let film = films.first {
            let cuts = GameHighlights.cuts(of: student.id, in: film)
            let games = data.games(of: film)
            CardSection(title: tr("Game Highlights · \(cuts.count)", "比赛精彩片段 · \(cuts.count)"), id: "athlete.highlights") {
                Button(tr("Make Reel", "做成集锦")) {
                    if let id = data.makeAthleteReel(athlete: student, film: film.id, chinese: LocalizationManager.shared.currentLanguage == .chinese) {
                        openWindow(id: ReelEditorWindow.id, value: ReelTarget(reel: id))
                    }
                }
                .accessibilityIdentifier("athlete.highlights.reel")
            } content: {
                VStack(alignment: .leading, spacing: 6) {
                    Text(film.title + (films.count > 1 ? tr(" · \(films.count) game films", " · 共 \(films.count) 场录像") : ""))
                        .font(.caption).foregroundStyle(.secondary)
                    ForEach(cuts.prefix(8)) { cut in
                        Button {
                            openWindow(id: FilmCutWindow.id, value: FilmCutTarget(film: film.id, cut: cut.id, startAt: cut.start))
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "play.circle.fill").foregroundStyle(.orange)
                                Text(GameHighlights.title(of: cut, in: film, games: games,
                                                          chinese: LocalizationManager.shared.currentLanguage == .chinese,
                                                          name: data.shortName))
                                    .lineLimit(1)
                                Spacer()
                                Text(FilmStudy.label(cut.start)).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    if !data.mayPublishMedia(for: student.id) {
                        Text(tr("No media consent on record — share with the family only.", "没有媒体发布许可：只发给家人。"))
                            .font(.caption).foregroundStyle(.orange)
                    }
                }
            }
        }
    }
}
