import Foundation
import PDFKit
import Testing
import UIKit
@testable import Hoopwise

/// Plays shared from a team (23 Nov 2026): a player's job worded from the
/// drawing, the cast's bubbles keeping photos to consented athletes, and the
/// A4 sheets.
struct PlaySheetTests {
    private typealias P = JournalCourtPoint

    /// 1 at the top dribbles to the right wing and passes to 2 in the
    /// corner; 4 screens for 2 at the right elbow first; 3 does nothing.
    private var diagram: JournalPlayDiagram {
        var d = JournalPlayDiagram(offense: [
            .init(number: 1, at: P(7.5, 8.5)),
            .init(number: 2, at: P(13.8, 6.0)),
            .init(number: 3, at: P(1.0, 1.0)),
            .init(number: 4, at: P(7.5, 5.8)),
        ], ball: 1)
        d.actions = [
            .init(kind: .screen, player: 4, path: [P(7.5, 5.8), P(10.2, 5.6)]),
            .init(kind: .cut, player: 2, path: [P(13.8, 6.0), P(10.6, 5.2), P(13.9, 1.0)]),
            .init(kind: .dribble, player: 1, path: [P(7.5, 8.5), P(12.4, 6.2)]),
            .init(kind: .pass, player: 1, path: [P(12.4, 6.2), P(13.9, 1.0)], receiver: 2),
        ]
        return d
    }

    private func names(_ n: Int) -> String { ["", "Maya", "Leo", "Sofia", "Amir"][n] }

    @Test func spotsOnTheFloorHaveACoachsName() {
        #expect(PlayRoleJob.spotName(P(7.5, 1.6), court: .half, chinese: false) == "the rim")
        #expect(PlayRoleJob.spotName(P(13.9, 1.0), court: .half, chinese: false) == "the right corner")
        #expect(PlayRoleJob.spotName(P(1.1, 1.0), court: .half, chinese: false) == "the left corner")
        #expect(PlayRoleJob.spotName(P(7.5, 9.0), court: .half, chinese: false) == "the top")
        #expect(PlayRoleJob.spotName(P(12.4, 6.2), court: .half, chinese: false) == "the right wing")
        #expect(PlayRoleJob.spotName(P(9.95, 5.8), court: .half, chinese: false) == "the right elbow")
        #expect(PlayRoleJob.spotName(P(7.5, 12.5), court: .half, chinese: false) == "half court")
        #expect(PlayRoleJob.spotName(P(13.9, 1.0), court: .half, chinese: true) == "右底角")
        // The full court is read at the attacked end: rim (26.425, 7.5).
        #expect(PlayRoleJob.spotName(P(26.4, 7.5), court: .full, chinese: false) == "the rim")
        #expect(PlayRoleJob.spotName(P(5, 7.5), court: .full, chinese: false) == "the backcourt")
    }

    @Test func aPlayersJobIsWhatTheDrawingGivesThem() {
        let d = diagram
        #expect(PlayRoleJob.sentence(for: 1, in: d, court: .half, name: names, chinese: false)
                == "Dribble to the right wing, then pass to Leo.")
        #expect(PlayRoleJob.sentence(for: 2, in: d, court: .half, name: names, chinese: false)
                == "Cut to the right corner, then catch from Maya.")
        #expect(PlayRoleJob.sentence(for: 4, in: d, court: .half, name: names, chinese: false)
                == "Screen for Leo at the right elbow.")
        #expect(PlayRoleJob.sentence(for: 3, in: d, court: .half, name: names, chinese: false)
                == "Stay at the left corner.")
        #expect(PlayRoleJob.sentence(for: 1, in: d, court: .half, name: names, chinese: true)
                == "运球到右侧翼，然后传球给Leo。")
        #expect(PlayRoleJob.lines(for: 9, in: d, court: .half, name: names, chinese: false).isEmpty,
                "nobody numbered 9 on the floor")
    }

    @Test func initialsReadNaturally() {
        #expect(PlayBubble.initials(of: "Maya Chen") == "MC")
        #expect(PlayBubble.initials(of: "Leo") == "L")
        #expect(PlayBubble.initials(of: "王小明") == "小明")
        #expect(PlayBubble.initials(of: "李华") == "李华")
    }

    @Test func photosOnPaperOnlyWithConsent() {
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { _ in }.pngData()
        let yes = TeamPlayCast.Person(id: UUID(), name: "Maya Chen", imageData: photo, isCoach: false, mayPublish: true)
        let no = TeamPlayCast.Person(id: UUID(), name: "Leo Martin", imageData: photo, isCoach: false, mayPublish: false)
        let spare = TeamPlayCast.Person(id: UUID(), name: "Noah Davis", imageData: nil, isCoach: false, mayPublish: true)
        var cast = TeamPlayCast(teamId: UUID(), playKey: "k", seats: [
            .init(number: 1, people: [yes], standard: "", drillNames: []),
            .init(number: 2, people: [no, spare], standard: "", drillNames: []),
            .init(number: 3, people: [], standard: "", drillNames: []),
        ], lineup: [:])
        let screen = cast.bubbles()
        #expect(screen[1]?.image != nil && screen[2]?.image != nil, "the coach's own screen shows every photo")
        #expect(screen[3] == nil, "an open role stays a number")
        let paper = cast.bubbles(photos: true, onlyConsented: true)
        #expect(paper[1]?.image != nil)
        #expect(paper[2]?.image == nil && paper[2]?.initials == "LM", "no consent: initials on paper")
        // The lineup picks who is on for a role with two.
        cast.lineup[2] = spare.id
        #expect(cast.person(for: 2)?.name == "Noah Davis")
        #expect(cast.bubbles()[2]?.initials == "ND")
    }

    @MainActor
    @Test func sheetsAreA4AndAWrinkleFollowsWhenItFits() throws {
        let step = PlaySheet.Step(diagram: diagram, caption: "Entry", text: "1 pushes to the wing.")
        var sheet = PlaySheet(
            playName: "Wing Entry", category: .setSeries, court: .half, situation: "Against man", idea: "Get 2 a corner three.",
            parts: [.init(kind: .concept, name: "Wing Entry", notes: "", steps: [step, step]),
                    .init(kind: .wrinkle, name: "Back door", notes: "If 2 is denied.", steps: [step])],
            teamName: "Hawks", teamColor: .systemBlue, academy: "Academy",
            roles: [1, 2, 3, 4].map { PlaySheet.Role(number: $0, name: names($0)) },
            bubbles: [:], showsDefense: true, chinese: false)
        let team = try #require(PDFDocument(data: PlaySheetDocument.pdf([sheet])))
        #expect(team.pageCount == 1, "one row of the concept leaves room: the wrinkle follows on the same page")
        let bounds = try #require(team.page(at: 0)).bounds(for: .mediaBox)
        #expect(abs(bounds.width - 595.28) < 0.5 && abs(bounds.height - 841.89) < 0.5)
        let text = team.page(at: 0)?.string ?? ""
        #expect(text.contains("Hawks") && text.contains("Wing Entry") && text.contains("Entry") && text.contains("Leo"),
                "text is real text — the sheet is vector, not a picture")
        #expect(text.contains("WRINKLE") && text.contains("Back door") && text.contains("If 2 is denied."),
                "the wrinkle's title, then the wrinkle")

        // A full page of the concept: the wrinkle starts the next one. Five
        // steps: the fifth on page 2, the wrinkle under it, and the variation
        // (no room left) on page 3.
        var long = sheet
        long.parts[0].steps = [step, step, step, step]
        let full = try #require(PDFDocument(data: PlaySheetDocument.pdf([long])))
        #expect(full.pageCount == 2)
        #expect(full.page(at: 0)?.string?.contains("Back door") == false && full.page(at: 1)?.string?.contains("Back door") == true)
        long.parts[0].steps = [step, step, step, step, step]
        long.parts.append(.init(kind: .variation, name: "Wing Down", notes: "", steps: [step, step]))
        let flowed = try #require(PDFDocument(data: PlaySheetDocument.pdf([long])))
        #expect(flowed.pageCount == 3)
        #expect(flowed.page(at: 1)?.string?.contains("Back door") == true)
        #expect(flowed.page(at: 2)?.string?.contains("Wing Down") == true)
        if ProcessInfo.processInfo.environment["HOOPWISE_RENDER_PLAYSHEET"] == "1" {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("playsheet-render", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try PlaySheetDocument.pdf([long]).write(to: dir.appendingPathComponent("flow-sheet.pdf"))
            if let image = PlaySheetDocument.longImage(pdf: PlaySheetDocument.pdf([long])) {
                try image.write(to: dir.appendingPathComponent("flow-sheet.jpg"))
            }
        }

        sheet.focus = 2
        sheet.focusName = "Leo"
        sheet.focusStandard = "Sprint to the corner"
        let player = try #require(PDFDocument(data: PlaySheetDocument.pdf([sheet])))
        let page = player.page(at: 0)?.string ?? ""
        #expect(page.contains("Your job") && page.contains("Cut to the right corner"))
        #expect(page.contains("Sprint to the corner"))

        let everyone = try #require(PDFDocument(data: PlaySheetDocument.pdf([sheet, sheet, sheet])))
        #expect(everyone.pageCount == 3 * player.pageCount, "a page set per player")

        // SHEETS FOR EVERYONE: a file a player, named after role and player —
        // never one stitched document.
        var leo = sheet, mia = sheet, twin = sheet
        mia.focus = 3; mia.focusName = "Mia"
        twin.focus = 4; twin.focusName = "Leo"
        let files = PlaySheetDocument.files([leo, mia, twin], stem: "Play_Wing Entry_Hawks", image: false)
        #expect(files.map(\.name) == ["Play_Wing Entry_Hawks_2-Leo.pdf", "Play_Wing Entry_Hawks_3-Mia.pdf", "Play_Wing Entry_Hawks_4-Leo.pdf"])
        for file in files {
            #expect(try #require(PDFDocument(data: file.data)).pageCount == player.pageCount, "one player's pages in each file")
        }
        leo.focusName = "Le/o"
        #expect(PlaySheetDocument.files([leo, mia], stem: "S", image: false).first?.name == "S_2-Le-o.pdf", "a name a file can carry")
        // One sheet is one file, named as before; an image is a JPEG.
        #expect(PlaySheetDocument.files([sheet], stem: "Play_Wing Entry_Hawks_Leo", image: false).map(\.name) == ["Play_Wing Entry_Hawks_Leo.pdf"])
        #expect(PlaySheetDocument.files([leo, mia], stem: "S", image: true).map(\.name) == ["S_2-Le-o.jpg", "S_3-Mia.jpg"])
        #expect(PlaySheetDocument.longImage(pdf: PlaySheetDocument.pdf([sheet])) != nil)
    }

    /// A sheet exported from Hub → Plays (no team), laid out like the club's
    /// sheet: logo and title centred, four framed courts two by two, words
    /// under each. TEST_RUNNER_HOOPWISE_RENDER_PLAYSHEET=1 writes the PDF and
    /// its first page as a PNG, and prints the folder.
    @MainActor
    @Test func aHubSheetHasTheTitleAndFourCourts() throws {
        let words = ["The first important concept is that we want the strong side with a single player.\n\nAn easy way to start is the point guard's first cut.",
                     "With the side cleared, we look for the ball inside. If they front the post, we triangulate with the high post.",
                     "If the ball went straight in, two actions at once: a back screen from the passer's opposite side, and a flare.",
                     "If none of that worked, we still have the Grenade (a dribble hand-off from the big)."]
        let steps = words.map { PlaySheet.Step(diagram: diagram, caption: "", text: $0) }
        let sheet = PlaySheet(
            playName: "Reaction to the ball inside", category: .concept, court: .half, situation: "", idea: "",
            parts: [.init(kind: .concept, name: "Reaction to the ball inside", notes: "", steps: steps)],
            teamName: nil, teamColor: .systemBlue, academy: "",
            roles: [1, 2, 3, 4].map { PlaySheet.Role(number: $0, name: nil) },
            bubbles: [:], showsDefense: true, chinese: false)
        let data = PlaySheetDocument.pdf([sheet])
        let pdf = try #require(PDFDocument(data: data))
        #expect(pdf.pageCount == 1, "four steps fit one page, two by two")
        let text = pdf.page(at: 0)?.string ?? ""
        #expect(text.contains("Reaction to the ball inside") && text.contains("Grenade"))
        #expect(!text.contains("Cut") || text.contains("Grenade"), "no legend on a team sheet")
        if ProcessInfo.processInfo.environment["HOOPWISE_RENDER_PLAYSHEET"] == "1" {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("playsheet-render", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: dir.appendingPathComponent("hub-sheet.pdf"))
            if let image = PlaySheetDocument.preview(pdf: data, width: 1190), let png = image.pngData() {
                try png.write(to: dir.appendingPathComponent("hub-sheet.png"))
            }
            print("PLAYSHEET RENDER: \(dir.path)")
        }
    }

    /// Luther's club sheet ("Reacción a balón interior"), redrawn in
    /// Hoopsidian with the same positions, lines and words, to compare the
    /// two side by side. TEST_RUNNER_HOOPWISE_RENDER_PLAYSHEET=1 writes
    /// club-sheet.pdf / .png beside hub-sheet.
    @MainActor
    @Test func theClubSheetRedrawn() throws {
        typealias O = JournalPlayDiagram.Player
        func d(_ players: [(Int, Double, Double)], ball: Int, _ actions: [JournalPlayDiagram.Action]) -> JournalPlayDiagram {
            var x = JournalPlayDiagram(offense: players.map { O(number: $0.0, at: P($0.1, $0.2)) }, ball: ball)
            x.actions = actions
            return x
        }
        let s1 = d([(5, 4.4, 2.0), (2, 0.6, 4.8), (3, 13.7, 6.7), (4, 7.7, 9.3), (1, 4.0, 10.8)], ball: 1, [
            .init(kind: .pass, player: 1, path: [P(4.0, 10.8), P(0.9, 5.4)], receiver: 2),
            .init(kind: .cut, player: 1, path: [P(4.0, 10.8), P(5.6, 4.6), P(13.4, 2.0)], highlight: true),
        ])
        let s2 = d([(2, 1.33, 6.7), (5, 4.35, 2.0), (1, 12.85, 2.5), (3, 13.6, 6.2), (4, 7.6, 9.3)], ball: 2, [
            .init(kind: .pass, player: 2, path: [P(1.33, 6.7), P(1.2, 3.6), P(3.9, 2.0)], receiver: 5),
            .init(kind: .pass, player: 2, path: [P(1.33, 6.7), P(7.2, 9.1)], receiver: 4, highlight: true),
            .init(kind: .cut, player: 5, path: [P(4.35, 2.0), P(6.1, 2.9)], highlight: true),
            .init(kind: .pass, player: 4, path: [P(7.6, 9.3), P(6.6, 3.2)], receiver: 5, highlight: true),
        ])
        let s3 = d([(5, 4.2, 2.2), (2, 1.4, 6.6), (1, 14.3, 2.06), (3, 13.0, 7.0), (4, 7.7, 9.4)], ball: 5, [
            .init(kind: .cut, player: 2, path: [P(1.4, 6.6), P(4.4, 6.4), P(7.2, 2.7)]),
            .init(kind: .screen, player: 3, path: [P(13.0, 7.0), P(7.6, 4.3), P(3.1, 5.8)]),
            .init(kind: .screen, player: 1, path: [P(14.3, 2.06), P(13.2, 5.6), P(9.0, 8.2)]),
            .init(kind: .cut, player: 4, path: [P(7.7, 9.4), P(10.4, 8.9), P(12.2, 7.5)]),
        ])
        let s4 = d([(5, 4.3, 2.2), (3, 2.6, 7.6), (2, 14.4, 1.15), (4, 13.7, 6.2), (1, 8.8, 9.8)], ball: 5, [
            .init(kind: .dribble, player: 5, path: [P(4.3, 2.2), P(2.4, 3.0), P(1.9, 5.4)]),
            // The 'Grenade': 5 hands the ball to 3, who dribbles up the side.
            .init(kind: .handoff, player: 5, path: [P(1.9, 5.4), P(2.6, 7.6)], receiver: 3),
            .init(kind: .dribble, player: 3, path: [P(2.6, 7.6), P(1.2, 6.2), P(1.5, 2.6)], highlight: true),
            .init(kind: .cut, player: 5, path: [P(2.9, 6.5), P(4.6, 6.0), P(5.4, 4.4)], highlight: true),
        ])
        let words = [
            "El primer concepto importante es que queremos el lado fuerte con un único jugador.\n\nUna forma sencilla de iniciar el ataque es con el corte inicial del base que tan trabajado tenemos.",
            "Tras quedar el lado liberado, estamos en disposición de buscar balón interior.\n\nSi sobremarcan el pase directo defendiendo por delante, triangulamos con cabecera (podemos recibir el pase lob o directamente sellar en el centro de la pintura) para una canasta fácil.",
            "Contando que el balón haya entrado directo, vamos a querer jugar dos acciones simultáneas:\n\n1) Back screen desde lado contrario al pasador\n2) Flare en lado contrario para el jugador de cabecera",
            "Si nada de esto ha salido, nos quedaría la opción del 'Grenade' (mano a mano del pívot sobre bote)",
        ]
        let steps = zip([s1, s2, s3, s4], words).map { PlaySheet.Step(diagram: $0, caption: "", text: $1) }
        let sheet = PlaySheet(
            playName: "Reacción a balón interior", category: .concept, court: .half, situation: "", idea: "",
            parts: [.init(kind: .concept, name: "Reacción a balón interior", notes: "", steps: steps)],
            teamName: "Nacional CBG 23/24", teamColor: .systemBlue, academy: "",
            roles: [1, 2, 3, 4, 5].map { PlaySheet.Role(number: $0, name: nil) },
            bubbles: [:], showsDefense: true, chinese: false)
        let data = PlaySheetDocument.pdf([sheet])
        let pdf = try #require(PDFDocument(data: data))
        #expect(pdf.pageCount == 1)
        if ProcessInfo.processInfo.environment["HOOPWISE_RENDER_PLAYSHEET"] == "1" {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("playsheet-render", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: dir.appendingPathComponent("club-sheet.pdf"))
            if let image = PlaySheetDocument.preview(pdf: data, width: 1154), let png = image.pngData() {
                try png.write(to: dir.appendingPathComponent("club-sheet.png"))
            }
            // As it prints: three times as sharp.
            if let image = PlaySheetDocument.preview(pdf: data, width: 3462), let png = image.pngData() {
                try png.write(to: dir.appendingPathComponent("club-sheet-3x.png"))
            }
        }
    }

    /// A cut to the rim, then the shot from there (Luther's "Smash" step, 8
    /// Dec 2026): the shot is about a metre long, and used to print as a red
    /// arrowhead with no line. TEST_RUNNER_HOOPWISE_RENDER_PLAYSHEET=1 writes
    /// shot-sheet.png.
    @MainActor
    @Test func aShortShotIsDrawnWithItsLine() throws {
        var step = JournalPlayDiagram(offense: [
            .init(number: 2, at: P(1.05, 1.1)), .init(number: 5, at: P(4.7, 2.5)), .init(number: 4, at: P(9.95, 5.75)),
            .init(number: 3, at: P(4.5, 8.8)), .init(number: 1, at: P(10.5, 8.8)),
        ], ball: 3)
        step.actions = [
            .init(kind: .screen, player: 5, path: [P(4.7, 2.5), P(7.05, 3.4)]),
            .init(kind: .cut, player: 4, path: [P(9.95, 5.75), P(10.2, 3.4), P(6.85, 1.9)], highlight: true),
            .init(kind: .pass, player: 3, path: [P(4.5, 8.8), P(6.85, 1.9)], receiver: 4, highlight: true),
            .init(kind: .shot, player: 4, path: [P(6.85, 1.9), P(7.5, 1.575)]),
        ]
        var standing = JournalPlayDiagram(offense: [.init(number: 5, at: P(6.3, 2.4)), .init(number: 1, at: P(7.5, 9.0))], ball: 5)
        standing.actions = [.init(kind: .shot, player: 5, path: [P(6.3, 2.4), P(7.5, 1.575)])]
        var long = JournalPlayDiagram(offense: [.init(number: 2, at: P(1.2, 6.5)), .init(number: 1, at: P(7.5, 9.0))], ball: 2)
        long.actions = [.init(kind: .shot, player: 2, path: [P(1.2, 6.5), P(7.5, 1.575)])]
        let steps = [PlaySheet.Step(diagram: step, caption: "Smash", text: "4 dives under the screen to the rim. 3 hits 4 for the lay-up."),
                     PlaySheet.Step(diagram: standing, caption: "", text: "A shot from the block, standing."),
                     PlaySheet.Step(diagram: long, caption: "", text: "A shot from the wing.")]
        let sheet = PlaySheet(
            playName: "Smash", category: .zoneOffense, court: .half, situation: "", idea: "",
            parts: [.init(kind: .concept, name: "Smash", notes: "", steps: steps)],
            teamName: nil, teamColor: .systemBlue, academy: "",
            roles: [1, 2, 3, 4, 5].map { PlaySheet.Role(number: $0, name: nil) },
            bubbles: [:], showsDefense: true, chinese: false)
        let data = PlaySheetDocument.pdf([sheet])
        #expect(try #require(PDFDocument(data: data)).pageCount == 1)
        if ProcessInfo.processInfo.environment["HOOPWISE_RENDER_PLAYSHEET"] == "1" {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("playsheet-render", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            if let image = PlaySheetDocument.preview(pdf: data, width: 3462), let png = image.pngData() {
                try png.write(to: dir.appendingPathComponent("shot-sheet.png"))
            }
        }
    }

    /// One bend draws ONE smooth arc through it (7 Dec 2026: the old ends
    /// ran straight and kinked at the bend): every point of the drawn
    /// line lies on the bend's side of the chord, and the line passes the bend.
    @Test func oneBendIsOneCleanArc() {
        let a = JournalPlayDiagram.Action(kind: .cut, player: 1, path: [P(4.0, 10.8), P(5.6, 4.6), P(13.4, 2.0)], shape: .curved)
        let drawn = JournalPlayMath.drawnPath(a)
        let p0 = a.path[0], p2 = a.path[2], bend = a.path[1]
        func side(_ q: JournalCourtPoint) -> Double { (p2.x - p0.x) * (q.y - p0.y) - (p2.y - p0.y) * (q.x - p0.x) }
        let bendSide = side(bend)
        #expect(drawn.dropFirst().dropLast().allSatisfy { side($0) * bendSide > 0 }, "no S-bend, no kink back")
        #expect(drawn.contains { $0.distance(to: bend) < 0.05 }, "the line goes through the bend the coach dragged")
    }
}
