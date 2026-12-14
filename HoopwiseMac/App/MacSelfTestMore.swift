#if DEBUG && HOOPWISE_MACDEV
import SwiftUI
import SwiftData
import PDFKit
import AppKit

/// Self-tests for games, roll call, shot charts, plays, drills, Today and organizations (HOOPWISE_MAC_OPEN=selftest:<name>). Returns false for
/// a name it does not know. Demo store only; never Photos, Calendar or Spotlight.
@MainActor
enum MacSelfTestMore {
    /// ~/HoopwiseEvidence/<name> (the real home, outside the sandbox container).
    static func evidence(_ name: String) -> URL {
        let home = getpwuid(getuid())?.pointee.pw_dir.map { String(cString: $0) } ?? NSHomeDirectory()
        let folder = URL(fileURLWithPath: home).appendingPathComponent("HoopwiseEvidence")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(name)
    }

    static func run(_ name: String, data: DataManager, check: (String, Bool) -> Void, log: inout [String]) -> Bool {
        switch name {
        case "rollphoto":
            // The roll-call photo on the Mac: saved on this Mac (never Photos from
            // the development copy), read back, the Chinese band composed at the
            // photo's size, removed again.
            guard let session = data.sessionEvents.filter({ $0.startTime < Date() && !$0.actualAttendeeIds.isEmpty })
                .max(by: { $0.startTime < $1.startTime }) else { log.append("FAIL no past session with roll call"); break }
            let size = NSSize(width: 1600, height: 1200)
            let picture = NSImage(size: size, flipped: false) { rect in
                NSColor.systemTeal.setFill(); rect.fill()
                NSColor.white.setFill(); NSBezierPath(ovalIn: rect.insetBy(dx: 500, dy: 300)).fill()
                return true
            }
            let path = PhotoCaptureManager.shared.saveAttendancePhoto(picture, for: session.id)
            check("saved on this Mac: \(path ?? "nil")", path != nil)
            data.setSessionAttendancePhoto(sessionId: session.id, path: path)
            let stored = data.sessionEvents.first { $0.id == session.id }?.attendancePhotoPath
            check("the session holds it", stored == path)
            check("it reads back", stored.flatMap { PhotoCaptureManager.shared.loadAttendancePhoto(from: $0) } != nil)
            let coach = data.rollCallCoachName(for: session)
            check("coach on the band: \(coach)", !coach.isEmpty)
            if let stored, let base = PhotoCaptureManager.shared.loadAttendancePhoto(from: stored) {
                let marked = data.watermarkedRollCallPhoto(base, session: session, takenAt: Date())
                check("band composed \(Int(marked?.size.width ?? 0))×\(Int(marked?.size.height ?? 0)) (photo \(Int(base.size.width))×\(Int(base.size.height)))",
                      marked != nil && abs((marked?.size.width ?? 0) - base.size.width) < 1)
                if let jpeg = marked?.jpegData(compressionQuality: 0.9) {
                    let url = MacSelfTestMore.evidence("rollcall-band.jpg")
                    check("band picture → \(url.path)", (try? jpeg.write(to: url)) != nil)
                }
            }
            if let stored { RollCallPhotos.removeLocalCopy(for: stored) }
            data.setSessionAttendancePhoto(sessionId: session.id, path: nil)
            check("removed", data.sessionEvents.first { $0.id == session.id }?.attendancePhotoPath == nil)

        case "shotshare":
            // The court's numbers and the share picture (the iPhone's 600 pt
            // light card at 3×) drawn on the Mac.
            var zones = [ShotZoneValue?](repeating: nil, count: 10)
            zones[0] = ShotZoneValue(made: 7, attempted: 10); zones[5] = ShotZoneValue(made: 3, attempted: 10); zones[7] = ShotZoneValue(made: 5, attempted: 8)
            let totals = ShotChartTotals(zones: zones, zoneCount: 10)
            check("totals \(Int(totals.total.made)) of \(Int(totals.total.attempted)), best zone \(totals.extremes?.best ?? -1)", totals.total.made == 15 && totals.total.attempted == 28 && totals.extremes?.best == 0)
            let card = SessionShotChartShareCard(student: data.students.first, groupName: "Group", date: Date(), zones: zones,
                                                 colour: .bands, comparison: ("Last time: 40%", true), chinese: false)
            let image = card.image()
            check("share picture \(Int(image?.size.width ?? 0))×\(Int(image?.size.height ?? 0)) pt", Int(image?.size.width ?? 0) == 600)
            if let png = image?.pngData() {
                let url = MacSelfTestMore.evidence("shotchart-share.png")
                check("written → \(url.path)", (try? png.write(to: url)) != nil)
            }

        case "games5":
            // Who's up (a waiting team swapped in before anything happened, not
            // after), a planned sub skipped, the octagon data for New Game, and
            // the quarter split read for a game played in quarters.
            guard let session = data.sessionEvents.filter({ $0.startTime < Date() && !SessionLifecycle.didNotHappen($0) && $0.actualAttendeeIds.count >= 6 })
                .max(by: { $0.startTime < $1.startTime }) else { log.append("FAIL no session with six present"); break }
            let ids = Array(session.actualAttendeeIds.prefix(6))
            let presets = GameTeam.presetColors
            var teams: [GameTeam] = (0..<3).map { i in
                var t = GameTeam(name: presets[i].name, colorHex: presets[i].hex); t.playerIds = Array(ids[(i * 2)..<(i * 2 + 2)]); t.starters = 2; return t
            }
            var game = SessionGame(sessionId: session.id, gameNumber: 99, gameType: .twoTeam, teams: teams,
                                   durationMinutes: 8, basketValue: 2, status: .ready)
            game.periods = GamePeriods(mode: .time, minutes: 2, points: 30)
            teams = game.teams
            let live = MacLiveGame(game: game, sessionId: session.id, data: data)
            check("a waiting team: \(live.game.waitingTeams.count)", live.game.waitingTeams.count == 1)
            check("lineup editable before anything happened", live.lineupEditable)
            guard let waiting = live.game.waitingTeams.first, let current = live.game.teamsForScoring.first else { break }
            live.putOnCourt(waiting, replacing: current)
            check("the waiting team is on", live.game.activeTeamIds.contains(waiting.id) && !live.game.activeTeamIds.contains(current.id))
            check("the replaced team waits", live.game.waitingTeams.contains { $0.id == current.id })
            live.log(GameStatAction(playerId: live.game.teamsForScoring[0].playerIds[0], teamId: live.game.teamsForScoring[0].id, kind: .points(2)))
            check("not editable after a basket", !live.lineupEditable)
            let sub = PlannedSub(playerIn: ids[0], playerOut: nil, when: "Q2")
            live.skipPlannedSub(sub)
            check("a skipped planned sub is done", live.game.plannedSubsDone?.contains(sub.id) == true)
            check("this game is split by quarter (stat logged in Q1)", GameQuarters.quarters(of: live.game).first?.lines.isEmpty == false)
            let shape = TeamBalance.shape(of: ids, profiles: TeamBalance.profiles(players: ids, evaluations: [:], tiers: [:],
                                                                                 blend: SkillBlend.make(members: ids, evaluations: [:], sessions: data.sessionEvents)))
            check("a team shape for \(shape.players) players", shape.players == ids.count)
        default:
            return false
        }
        return true
    }
}
#endif
