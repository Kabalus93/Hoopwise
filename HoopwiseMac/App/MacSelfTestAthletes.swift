#if DEBUG && HOOPWISE_MACDEV
import SwiftUI
import SwiftData
import PDFKit
import AVFoundation

/// Self-tests for athletes, the media vault and drawn faces (HOOPWISE_MAC_OPEN=selftest:<name>). Returns false for
/// a name it does not know. Demo store only; never Photos, Calendar or Spotlight.
@MainActor
enum MacSelfTestAthletes {
    static func run(_ name: String, data: DataManager, check: (String, Bool) -> Void, log: inout [String]) -> Bool {
        switch name {
        case "athletemore":
            evidence(data: data, check: check, log: &log)
            records(data: data, check: check, log: &log)
            faces(data: data, check: check, log: &log)
            vault(data: data, check: check, log: &log)
            transfer(data: data, check: check, log: &log)
            insights(data: data, check: check, log: &log)
            tools(data: data, check: check, log: &log)
        case "videopost":
            videoPost(data: data)
        default:
            return false
        }
        return true
    }

    /// An athlete in a group class (the sample season's U10 Development).
    private static func classAthlete(_ data: DataManager) -> (Program, Student)? {
        guard let program = data.programs.first(where: { $0.programType != .privateSessions && $0.enrolledStudentIds.count >= 4 }),
              let student = data.students.first(where: { program.enrolledStudentIds.contains($0.id) && GameStatsReport.player($0.id, sessions: data.sessionEvents).games > 0 })
                ?? data.students.first(where: { program.enrolledStudentIds.contains($0.id) }) else { return nil }
        return (program, student)
    }

    private static func renders<V: View>(_ view: V, width: CGFloat) -> CGSize {
        let renderer = ImageRenderer(content: view.frame(width: width).environment(\.colorScheme, .light))
        renderer.scale = 1
        return renderer.nsImage?.size ?? .zero
    }

    // MARK: All data, evidence, class table (CMP-052 … 056, CLS-020)

    private static func evidence(data: DataManager, check: (String, Bool) -> Void, log: inout [String]) {
        guard let (program, student) = classAthlete(data) else { log.append("FAIL no class with athletes"); return }
        log.append("info evidence on \(student.primaryDisplayName) in \(program.name)")
        let model = AthleteDataModel.make(student: student.id, program: program, players: data.players,
                                          sessions: data.sessionEvents, excluding: Set(data.staffCoaches.map(\.id)))
        check("all data worked out (games recent \(model.numbers[.recent]?.games ?? 0), all \(model.numbers[.all]?.games ?? 0))", model.ready)
        let body = AthleteDataBody(model: model, scope: .constant(.recent), isChinese: false)
        let size = renders(body, width: 700)
        check("All data page draws (\(Int(size.width))×\(Int(size.height)))", size.height > 400)
        let zhSize = renders(AthleteDataBody(model: model, scope: .constant(.all), isChinese: true), width: 700)
        check("All data page draws in Chinese (\(Int(zhSize.height)) pt high)", zhSize.height > 400)

        let axis = DrillAttribute.shooting
        let both = ClassInsights.blends(members: AthleteCardFacts.blendMembers(of: program, including: student.id),
                                        evaluations: Dictionary(data.players.map { ($0.studentId, $0.skills) }, uniquingKeysWith: { a, _ in a }),
                                        sessions: data.sessionEvents)
        let games = SkillEvidenceBody.recentGames(of: student.id, sessions: data.sessionEvents)
        let ev = SkillEvidenceBody(axis: axis, className: program.name, skill: both.now.athletes[student.id]?[axis],
                                   classAverage: both.now.average[axis],
                                   ratings: data.player(for: student.id)?.skills.series(axis) ?? [],
                                   ratedOn: data.player(for: student.id)?.skills.lastEvaluatedDate,
                                   games: games, isChinese: false)
        check("evidence page draws with \(games.count) recent games (\(Int(renders(ev, width: 640).height)) pt)", renders(ev, width: 640).height > 200)

        for scope in AthleteDataScope.allCases {
            let rows = ClassStatTable.rows(program: program, scope: scope, students: data.students,
                                           staff: Set(data.staffCoaches.map(\.id)), sessions: data.sessionEvents)
            let athletes = rows.filter { !$0.isAverage }
            check("class table \(scope.rawValue): \(athletes.count) athletes with games + the average", rows.last?.isAverage == true || rows.isEmpty)
            guard athletes.count >= 2 else { continue }
            let byName = rows.sorted(using: [ClassStatOrder(key: "name", order: .forward)])
            check("sorted by name, average still last", byName.last?.isAverage == true
                  && zip(byName.dropLast(), byName.dropLast().dropFirst()).allSatisfy { $0.name.localizedStandardCompare($1.name) != .orderedDescending })
            let byEff = rows.sorted(using: [ClassStatOrder(key: AdvancedStats.Metric.efficiency.rawValue, order: .reverse)])
            let values = byEff.filter { !$0.isAverage }.compactMap { $0.value(.efficiency) }
            check("sorted by EFF, high first (\(values.map { String(format: "%.1f", $0) }.joined(separator: " ")))",
                  zip(values, values.dropFirst()).allSatisfy { $0 >= $1 } && byEff.last?.isAverage == true)
        }
    }

    // MARK: Game shooting, team practices, birthday (ATH-015, TEM-070/071, COA-006, HOM-025)

    private static func records(data: DataManager, check: (String, Bool) -> Void, log: inout [String]) {
        let shooters = data.students.compactMap { s -> (Student, [GameShootingRecord.Game])? in
            let g = GameShootingRecord.games(of: s.id, sessions: data.sessionEvents)
            return g.isEmpty ? nil : (s, g)
        }
        if let (s, games) = shooters.first {
            let made = games.reduce(0) { $0 + $1.made }, att = games.reduce(0) { $0 + $1.attempts }
            let line = GameStatsReport.shooting(sessions: data.sessionEvents).first { $0.playerId == s.id }
            check("shooting in games: \(made)/\(att) over \(games.count) games = the Games tab's line (\(line?.made ?? -1)/\(line?.attempts ?? -1))",
                  line?.made == made && line?.attempts == att && line?.games == games.count)
        } else {
            log.append("info no athlete with games counting misses in this store")
        }
        // Two scratch team practices (one attended, one excused), undone after.
        if let (_, kid) = classAthlete(data) {
            let coach = data.staffCoaches.first?.id
            var cur = SessionCurriculum(); cur.teamId = data.teams.first?.id
            if let coach { cur.coachIds = [coach] }
            let a = data.createSession(SessionCreation.Intent(group: .unassigned, sessionType: .teamPractice,
                start: Date().addingTimeInterval(-86400 * 3), durationMinutes: 60, title: "Selftest Practice A",
                roster: [kid.id], curriculum: cur, actualAttendeeIds: [kid.id]))
            let b = data.createSession(SessionCreation.Intent(group: .unassigned, sessionType: .teamPractice,
                start: Date().addingTimeInterval(-86400 * 1), durationMinutes: 60, title: "Selftest Practice B",
                roster: [kid.id], curriculum: cur))
            data.setStudentAttendanceState(sessionId: b.session.id, studentId: kid.id, state: .excused)
            let rows = TeamPracticesRecordSheet.rows(kid.id, in: data)
            check("team practices record: \(rows.count) rows = the practices list", rows.count == teamPractices(of: kid.id, in: data).count && rows.count >= 2)
            check("rows newest first", zip(rows, rows.dropFirst()).allSatisfy { $0.date >= $1.date })
            check("marks read: newest excused, older present", rows.first { $0.id == b.session.id }?.tone == 1 && rows.first { $0.id == a.session.id }?.tone == 0)
            if let coach {
                check("the coach's record has them too (COA-006)", teamPractices(of: coach, in: data).contains { $0.id == a.session.id })
            }
            data.undoSessionCreation(b)
            data.undoSessionCreation(a)
            check("scratch practices removed", !data.sessionEvents.contains { $0.id == a.session.id || $0.id == b.session.id })
        }
        var kid = Student(name: "Birthday Test")
        let cal = Calendar.current
        kid.birthdate = cal.date(from: DateComponents(year: 2016, month: cal.component(.month, from: Date()), day: cal.component(.day, from: Date())))
        check("a birthday today is seen", hasBirthdayToday(kid))
        kid.birthdate = cal.date(byAdding: .day, value: 3, to: kid.birthdate!)
        check("another day is not", !hasBirthdayToday(kid))
        kid.birthdate = cal.date(from: DateComponents(year: 2016, month: 9, day: 1))
        kid.schoolGrade = .primary3
        let sept = cal.date(from: DateComponents(year: 2026, month: 9, day: 1))!
        check("a grade's 1 September estimate is not a birthday", !hasBirthdayToday(kid, now: sept))
    }

    // MARK: Drawn faces (EDA-005, CMP-135, CMP-136)

    private static func faces(data: DataManager, check: (String, Bool) -> Void, log: inout [String]) {
        guard let (_, student) = classAthlete(data) else { return }
        let undo = UndoManager()
        undo.groupsByEvent = false
        let storedBefore = data.students.first { $0.id == student.id }!
        var draft = AthleteDraft(student: storedBefore, player: data.player(for: student.id),
                                 excluded: data.isExcludedFromExport(studentId: student.id))
        check("draft starts on the stored face (\(storedBefore.mediaAssets.drawnFace == nil ? "automatic" : "chosen"))",
              draft.drawnFace == storedBefore.mediaAssets.drawnFace && draft.facePlaces == storedBefore.drawnFacePlaces)
        var face = DrawnFace.automatic(seed: UUID()).forChild
        face.parts["glasses"] = nil
        draft.drawnFace = face
        draft.facePlaces = [.cardShared, .appPhotos]
        undo.beginUndoGrouping()
        data.saveAthlete(draft, studentId: student.id, undoManager: undo)
        undo.endUndoGrouping()
        let after = data.students.first { $0.id == student.id }!
        check("chosen face stored", after.mediaAssets.drawnFace == face)
        check("places stored (\(after.drawnFacePlaces.map(\.rawValue).sorted().joined(separator: ", ")))",
              after.drawnFacePlaces == [.cardShared, .appPhotos])
        check("the app's photo is now the drawn face (a clear PNG)",
              after.thumbnailData(for: .appPhotos).map(ProfilePhotoEncoding.isTransparent(data:)) == true)
        check("the report still has the photo", after.photoData(for: .report) == after.profileImageData)
        let png = DrawnFace.cachedPNG(face, side: 240).flatMap(NSImage.init(data:))
        check("the face draws on the Mac (\(Int(png?.size.width ?? 0)) px)", (png?.size.width ?? 0) > 100)
        undo.undo()
        let back = data.students.first { $0.id == student.id }!
        check("Undo puts the face and places back", back.mediaAssets.drawnFace == storedBefore.mediaAssets.drawnFace
              && back.drawnFacePlaces == storedBefore.drawnFacePlaces)
        // Children's rules hold through the writer.
        var rude = DrawnFace.automatic(seed: UUID())
        rude.parts["hair"] = "variant14"   // the cap never shown on a child (neverVariants)
        data.setDrawnFace(studentId: student.id, rude)
        let stored = data.students.first { $0.id == student.id }!.mediaAssets.drawnFace
        check("a part never shown on a child is dropped", stored == rude.forChild && stored?.parts["hair"] != "variant14")
        data.setDrawnFace(studentId: student.id, storedBefore.mediaAssets.drawnFace)
    }

    // MARK: Media vault (ATH-020, CMP-060 … 065, CMP-071)

    private static func vault(data: DataManager, check: (String, Bool) -> Void, log: inout [String]) {
        guard let (_, student) = classAthlete(data) else { return }
        check("this build never writes to Photos", !VaultPhotosWrites.allowed)
        let undo = UndoManager()
        undo.groupsByEvent = false
        let before = data.students.first { $0.id == student.id }!.mediaAssets.vault
        let a = VaultPhoto(localId: "selftest-a", cloudId: "cloud-a", addedAt: Date(), takenAt: Date())
        let b = VaultPhoto(localId: "selftest-b", cloudId: nil, addedAt: Date())
        undo.beginUndoGrouping(); data.addToVault([a, b], of: student.id, undoManager: undo); undo.endUndoGrouping()
        func vault() -> [VaultPhoto] { data.students.first { $0.id == student.id }!.mediaAssets.vault }
        check("two added (\(vault().count - before.count))", vault().count == before.count + 2)
        data.addToVault([VaultPhoto(localId: "other-device-id", cloudId: "cloud-a", addedAt: Date())], of: student.id, undoManager: nil)
        check("the same photo by its iCloud id is not added twice", vault().count == before.count + 2)
        let storedA = vault().first { $0.localId == "selftest-a" }!
        undo.beginUndoGrouping(); data.removeFromVault(storedA, of: student.id, undoManager: undo); undo.endUndoGrouping()
        check("one removed", vault().count == before.count + 1 && !vault().contains { $0.localId == "selftest-a" })
        undo.undo()
        check("Undo puts it back", vault().contains { $0.localId == "selftest-a" })
        undo.undo()
        check("Undo the add: back as it was", vault() == before)
        // Session photos: the athletes offered are the session's.
        if let session = data.sessionEvents.filter({ $0.startTime < Date() && !$0.actualAttendeeIds.isEmpty }).max(by: { $0.startTime < $1.startTime }) {
            let offered = SessionPhotosSheetMac.athletes(of: session, in: data)
            check("session photos offer who was present (\(offered.count) of \(session.actualAttendeeIds.count))",
                  Set(offered.map(\.id)) == Set(session.actualAttendeeIds).intersection(data.students.map(\.id)))
        }
        for t in VideoOverlayTemplate.allCases {
            let layer = VideoOverlay.layer(t, facts: AthletePostFacts.make(student: student, jersey: nil, colorHex: "#2A78D6", academy: "Selftest",
                                                                          sessions: data.sessionEvents, source: .allTime, chinese: false),
                                           size: VideoPostAspect.story.size, duration: 8)
            check("overlay \(t.rawValue) builds \(layer.sublayers?.count ?? 0) parts", (layer.sublayers?.count ?? 0) > 0)
        }
    }

    // MARK: Export / import (ATL-012, ATL-013)

    private static func transfer(data: DataManager, check: (String, Bool) -> Void, log: inout [String]) {
        let two = Array(data.students.prefix(2))
        guard two.count == 2 else { return }
        let bundle = StudentTransferBundle.make(students: two, dataManager: data)
        guard let file = StudentTransferBundle.encode(bundle), let back = try? StudentTransferBundle.decode(file) else {
            check("bundle written and read back", false); return
        }
        check("bundle written and read back (\(file.count / 1024) KB, \(back.students.count) athletes, \(back.contracts.count) contracts)",
              back.students.map(\.id) == two.map(\.id) && back.contracts.count == bundle.contracts.count)
        check("file name \(StudentTransferBundle.fileName())", StudentTransferBundle.fileName().hasPrefix("Hoopsidian-Students-")
              && StudentTransferBundle.fileName().hasSuffix(".hoopwise.json"))
        let count = data.students.count
        let result = data.importStudentBundle(back)
        check("importing athletes already here skips them (added \(result.added), skipped \(result.skipped))",
              result.added == 0 && result.skipped == 2 && data.students.count == count)
    }

    // MARK: Quick Peep insights (CMP-036, CMP-037)

    private static func insights(data: DataManager, check: (String, Bool) -> Void, log: inout [String]) {
        guard let (_, student) = classAthlete(data) else { return }
        let lines = CoachInsightsSection.insights(for: student, in: data)
        log.append("info insights for \(student.primaryDisplayName): " + lines.map(\.title).joined(separator: " · "))
        check("coach insights worked out (\(lines.count))", !lines.isEmpty)
        check("highest priority first", zip(lines, lines.dropFirst()).allSatisfy { $0.priority >= $1.priority })
        let picks = data.sessionEvents.filter { $0.manOfTheMatchId == student.id && !SessionLifecycle.didNotHappen($0) }.count
        let pick = StudentInsightEngine.sessionPicks(for: student.id, sessions: data.sessionEvents)
        check("Player of the Session ×\(picks)", picks == 0 ? pick.isEmpty : pick.first?.title == "Player of the Session ×\(picks)")
    }

    // MARK: Photo backgrounds and levels (ATL-010, ATL-011)

    private static func tools(data: DataManager, check: (String, Bool) -> Void, log: inout [String]) {
        let withPhoto = data.students.filter { $0.profileImageData != nil }.count
        let waiting = ProfileBackgroundBatch.candidates(in: data.students).count
        log.append("info photos: \(withPhoto), still with a background: \(waiting), restorable: \(ProfileBackgroundBatch.restorable(in: data.students).count)")
        check("candidates are photos that are not cut out", waiting <= withPhoto)
        data.rebuildSkillTiers()
        let ranked = data.students.filter { data.skillTier(for: $0.id) != nil }.count
        check("levels worked out again (\(ranked) of \(data.students.count) ranked)", ranked <= data.students.count)
    }

    // MARK: A video post exported (CMP-069, CMP-070) — async, its own lines.

    private static func videoPost(data: DataManager) {
        Task { @MainActor in
            var out: [String] = ["selftest videopost"]
            func c(_ l: String, _ ok: Bool) { out.append("\(ok ? "PASS" : "FAIL") \(l)") }
            defer { FileHandle.standardError.write(Data((out.joined(separator: "\n") + "\n").utf8)) }
            guard let student = data.students.first(where: { GameStatsReport.player($0.id, sessions: data.sessionEvents).games > 0 }) ?? data.students.first,
                  let url = try? await film() else { c("a film to cut", false); return }
            let source = AVURLAsset(url: url)
            let facts = AthletePostFacts.make(student: student, jersey: nil, colorHex: "#E5484D", academy: "Selftest Academy",
                                              sessions: data.sessionEvents, source: .allTime, chinese: false)
            for (template, aspect) in [(VideoOverlayTemplate.lowerThird, VideoPostAspect.story), (.countUp, .square)] {
                do {
                    let cut = try await VideoPost.cut(source, start: 0.5, length: 3, aspect: aspect)
                    let layer = VideoOverlay.layer(template, facts: facts, size: cut.renderSize, duration: cut.duration)
                    let started = Date()
                    let made = try await VideoPost.export(cut, overlay: layer, name: "selftest \(template.rawValue)")
                    let asset = AVURLAsset(url: made)
                    let length = (try? await asset.load(.duration))?.seconds ?? 0
                    let track = try? await asset.loadTracks(withMediaType: .video).first
                    let size = (try? await track?.load(.naturalSize)) ?? .zero
                    c("\(template.rawValue) \(aspect.rawValue): \(String(format: "%.2f", length)) s, \(Int(size.width))×\(Int(size.height)), in \(String(format: "%.1f", Date().timeIntervalSince(started))) s",
                      abs(length - 3) < 0.2 && Int(size.width) == Int(cut.renderSize.width))
                    // A frame late in the clip: the overlay burnt over the grey film.
                    let gen = AVAssetImageGenerator(asset: asset)
                    gen.requestedTimeToleranceBefore = .zero; gen.requestedTimeToleranceAfter = .zero
                    if let frame = try? await gen.image(at: CMTime(seconds: 2.0, preferredTimescale: 600)).image {
                        let differs = notAllGrey(frame)
                        c("\(template.rawValue): the overlay shows on the frame", differs)
                        if let home = getpwuid(getuid())?.pointee.pw_dir.map({ String(cString: $0) }) {
                            let png = URL(fileURLWithPath: home).appendingPathComponent("HoopwiseEvidence/videopost-\(template.rawValue).png")
                            try? FileManager.default.createDirectory(at: png.deletingLastPathComponent(), withIntermediateDirectories: true)
                            if let data = NSBitmapImageRep(cgImage: frame).representation(using: .png, properties: [:]) { try? data.write(to: png) }
                            out.append("info frame → \(png.path)")
                        }
                    }
                    try? FileManager.default.removeItem(at: made)
                } catch {
                    c("\(template.rawValue) export: \(error)", false)
                }
            }
        }
    }

    private static func notAllGrey(_ image: CGImage) -> Bool {
        let w = 64, h = 64
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var off = 0
        for i in stride(from: 0, to: px.count, by: 4) where abs(Int(px[i]) - 0x80) > 24 || abs(Int(px[i + 1]) - 0x80) > 24 { off += 1 }
        return off > 40
    }

    /// A 4 s, 1280×720 mid-grey film in tmp (never Photos).
    private static func film() async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("selftest-videopost.mov")
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 1280, AVVideoHeightKey: 720,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 1280, kCVPixelBufferHeightKey as String: 720,
        ])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        for i in 0..<120 {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 1280, 720, kCVPixelFormatType_32BGRA, nil, &buffer)
            guard let buffer else { continue }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let base = CVPixelBufferGetBaseAddress(buffer) { memset(base, 0x80, CVPixelBufferGetDataSize(buffer)) }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: 30))
        }
        input.markAsFinished()
        await writer.finishWriting()
        return url
    }
}
#endif
