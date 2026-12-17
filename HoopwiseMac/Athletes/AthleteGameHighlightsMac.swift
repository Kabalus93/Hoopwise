import SwiftUI

// AN ATHLETE'S GAME HIGHLIGHTS ON THE MAC (17 Dec 2026 — the game camera;
// Models/GameFilm.swift; multicam the same day — Services/GameAngles.swift).
// The plays the game cameras cut, credited to this athlete, from the latest
// game with some — each once, however many angles filmed it. A row opens the
// game film window on that play's angle; Make Reel puts them on a reel in the
// reel editor.
struct AthleteGameHighlightsSection: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.openWindow) private var openWindow
    let student: Student

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let ids = Set(data.studyFilms.compactMap { $0.game?.sessionId })
        let games = ids.compactMap { id -> (session: UUID, films: [StudyFilm], plays: [GamePlay])? in
            let films = data.gameAngles(ofSession: id)
            let plays = GameAngles.plays(of: student.id, in: GameAngles.plays(films))
            return plays.isEmpty ? nil : (id, films, plays)
        }
        .sorted { ($0.plays.first?.time ?? .distantPast) > ($1.plays.first?.time ?? .distantPast) }
        if let latest = games.first, let first = latest.films.first {
            let sessionGames = data.games(of: first)
            CardSection(title: tr("Game Highlights · \(latest.plays.count)", "比赛精彩片段 · \(latest.plays.count)"), id: "athlete.highlights") {
                Button(tr("Make Reel", "做成集锦")) {
                    if let id = data.makeAthleteReel(athlete: student, session: latest.session, chinese: zh) {
                        openWindow(id: ReelEditorWindow.id, value: ReelTarget(reel: id))
                    }
                }
                .accessibilityIdentifier("athlete.highlights.reel")
            } content: {
                VStack(alignment: .leading, spacing: 6) {
                    Text(data.sessionFilmTitle(first, chinese: zh)
                         + (latest.films.count > 1 ? tr(" · \(latest.films.count) angles", " · \(latest.films.count) 个角度") : "")
                         + (games.count > 1 ? tr(" · \(games.count) games filmed", " · 共 \(games.count) 场") : ""))
                        .font(.caption).foregroundStyle(.secondary)
                    ForEach(latest.plays.prefix(8)) { play in
                        let film = latest.films.first { $0.id == play.chosen.filmId } ?? first
                        Button {
                            // The film desk opens at that highlight (DEBUG until step 7).
                            if FilmDeskRouting.opensDesk {
                                openWindow(id: FilmWindow.id, value: FilmWindowTarget(film: film.id, cut: play.chosen.cut.id))
                            } else {
                                openWindow(id: GameFilmWindow.id, value: GameFilmTarget(session: latest.session, film: film.id))
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "play.circle.fill").foregroundStyle(.orange)
                                Text(GameHighlights.title(of: play.chosen.cut, in: film, games: sessionGames,
                                                          chinese: zh, name: data.shortName))
                                    .lineLimit(1)
                                Spacer()
                                if play.angles.count > 1 {
                                    Text(tr("\(play.angles.count) angles", "\(play.angles.count) 个角度")).font(.caption).foregroundStyle(.secondary)
                                }
                                Text(FilmStudy.label(play.chosen.cut.start)).font(.caption).monospacedDigit().foregroundStyle(.secondary)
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
