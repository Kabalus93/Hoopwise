import XCTest
@testable import Hoopwise

/// Drawn faces (8 Dec 2026): the converted Notionists parts, the automatic
/// face from an athlete's id, the rules for children's faces and the stored
/// choice with its own writer.
@MainActor
final class DrawnFaceTests: XCTestCase {

    func testBothStylesLoadWithEveryPart() throws {
        let full = try XCTUnwrap(DrawnFaceLibrary.style(.full))
        XCTAssertEqual(full.size, 1744)
        XCTAssertEqual(full.layers.first, "head", "the head is drawn first")
        XCTAssertEqual(full.components["hair"]?.variants.count, 64)
        XCTAssertEqual(full.components["clothes"]?.variants.count, 25)
        XCTAssertTrue(full.components.values.allSatisfy { !$0.shapes.contains { $0.isEmpty } }, "every variant has shapes")
        let neutral = try XCTUnwrap(DrawnFaceLibrary.style(.neutral))
        XCTAssertNil(neutral.components["hair"], "the face-only style has no hair")
    }

    func testPathsParseNegativeNumbersAndExponents() {
        let path = DrawnFaceLibrary.path("M1-2L3 4C5 6 7-8 9 1e1Z")
        XCTAssertNotNil(path)
        let box = path!.boundingBox  // control points included
        XCTAssertEqual(box.minY, -8, accuracy: 0.01)
        XCTAssertEqual(box.maxY, 10, accuracy: 0.01)
    }

    func testTheAutomaticFaceIsStableAndChildFriendly() {
        let id = UUID()
        XCTAssertEqual(DrawnFace.automatic(seed: id), DrawnFace.automatic(seed: id), "same id, same face")

        var withGlasses = 0
        for _ in 0..<400 {
            let face = DrawnFace.automatic(seed: UUID())
            for part in DrawnFace.neverParts { XCTAssertNil(face.parts[part], "\(part) never drawn") }
            for (part, left) in DrawnFace.notAutomatic {
                if let v = face.parts[part] { XCTAssertFalse(left.contains(v), "\(part) \(v) is left out of automatic faces") }
            }
            XCTAssertNotEqual(face.parts["hair"], "variant14")
            XCTAssertNotNil(face.parts["hair"]); XCTAssertNotNil(face.parts["mouth"]); XCTAssertNotNil(face.parts["head"])
            if face.parts["glasses"] != nil { withGlasses += 1 }
        }
        XCTAssertTrue((20...110).contains(withGlasses), "about 15 % wear glasses (\(withGlasses) of 400)")
    }

    func testAChildsFaceDropsWhatItNeverShows() {
        let face = DrawnFace(style: .full, parts: ["hair": "variant14", "beard": "variant01", "gesture": "ok", "mouth": "variant03"])
        let child = face.forChild
        XCTAssertNil(child.parts["hair"]); XCTAssertNil(child.parts["beard"]); XCTAssertNil(child.parts["gesture"])
        XCTAssertEqual(child.parts["mouth"], "variant03")
        XCTAssertEqual(child.parts["head"], "variant01", "a full face always has its head")
        XCTAssertFalse(DrawnFace.choices("hair").contains("variant14"))
        XCTAssertTrue(DrawnFace.choices("hair").contains("hat"), "the cap can still be picked by hand")
        XCTAssertTrue(DrawnFace.choices("beard").isEmpty)
    }

    func testTheFaceDrawsIntoAClearPicture() throws {
        let data = try XCTUnwrap(DrawnFace.automatic(seed: UUID()).pngData(side: 200))
        XCTAssertTrue(ProfilePhotoEncoding.isTransparent(data: data), "the card reads it as a cut-out")
        let image = try XCTUnwrap(UIImage(data: data)?.cgImage)
        XCTAssertEqual(image.width, 200)
    }

    func testTheChoiceIsStoredWithItsOwnWriter() throws {
        let dm = SwiftDataManager.inMemoryForTesting()
        let kid = Student(name: "Maya Chen")
        dm.addStudent(kid)
        XCTAssertEqual(dm.students.first { $0.id == kid.id }?.drawnFace, DrawnFace.automatic(seed: kid.id), "automatic until chosen")

        var chosen = DrawnFace.automatic(seed: kid.id)
        chosen.parts["hair"] = "variant08"
        chosen.parts["beard"] = "variant02"
        dm.setDrawnFace(studentId: kid.id, chosen)
        let stored = try XCTUnwrap(dm.students.first { $0.id == kid.id })
        XCTAssertEqual(stored.mediaAssets.drawnFace?.parts["hair"], "variant08")
        XCTAssertNil(stored.mediaAssets.drawnFace?.parts["beard"], "stored as a child's face")

        // A whole-athlete save from an older copy keeps the stored face.
        var stale = kid
        stale.name = "Maya C."
        dm.updateStudent(stale)
        XCTAssertEqual(dm.students.first { $0.id == kid.id }?.mediaAssets.drawnFace?.parts["hair"], "variant08")

        dm.setDrawnFace(studentId: kid.id, nil)
        XCTAssertNil(dm.students.first { $0.id == kid.id }?.mediaAssets.drawnFace, "back to automatic")
    }

    func testOlderRecordsWithoutAFaceStillDecode() throws {
        let old = #"{"photoReady":true,"videoHighlightPending":false,"photoUrls":[],"videoUrls":[]}"#
        XCTAssertNil(try JSONDecoder().decode(MediaAssetStatus.self, from: Data(old.utf8)).drawnFace)

        var assets = MediaAssetStatus()
        assets.drawnFace = DrawnFace(style: .full, parts: ["hair": "variant03", "head": "variant01"])
        let back = try JSONDecoder().decode(MediaAssetStatus.self, from: JSONEncoder().encode(assets))
        XCTAssertEqual(back.drawnFace, assets.drawnFace)
        let empty = String(decoding: try JSONEncoder().encode(MediaAssetStatus()), as: UTF8.self)
        XCTAssertFalse(empty.contains("drawnFace"), "nothing written until a face is chosen")
    }

    // MARK: Places (step 4)

    func testNothingChangesUntilAPlaceIsTurnedOn() {
        var kid = Student(name: "Maya Chen")
        kid.profileImageData = Data([1, 2, 3])
        XCTAssertTrue(kid.drawnFacePlaces.isEmpty, "the photo everywhere by default")
        for place in DrawnFacePlace.allCases {
            XCTAssertFalse(kid.usesDrawnFace(place))
            XCTAssertEqual(kid.photoData(for: place), Data([1, 2, 3]))
        }
        XCTAssertEqual(kid.showingDrawnFace(in: .cardShared).profileImageData, Data([1, 2, 3]))

        kid.mediaAssets.drawnFacePlaces = ["cardShared", "plays", "somethingNew"]
        XCTAssertEqual(kid.drawnFacePlaces, [.cardShared, .plays], "an unknown place is ignored")
        let face = kid.photoData(for: .cardShared)
        XCTAssertNotEqual(face, Data([1, 2, 3]))
        XCTAssertTrue(face.map(ProfilePhotoEncoding.isTransparent(data:)) ?? false, "a clear face, read as a cut-out")
        XCTAssertEqual(kid.photoData(for: .report), Data([1, 2, 3]), "only the places chosen")
        XCTAssertEqual(kid.showingDrawnFace(in: .cardShared).profileImageData, face)
        XCTAssertEqual(DrawnFace.cachedPNG(kid.drawnFace, side: 800), face, "drawn once, then remembered")
    }

    func testThePlacesHaveTheirOwnWriter() throws {
        let dm = SwiftDataManager.inMemoryForTesting()
        let kid = Student(name: "Leo Martin")
        dm.addStudent(kid)
        dm.setDrawnFacePlaces(studentId: kid.id, [.report, .cardShared])
        XCTAssertEqual(dm.students.first { $0.id == kid.id }?.mediaAssets.drawnFacePlaces, ["cardShared", "report"],
                       "stored in the menu's order")

        var stale = kid
        stale.name = "Leo M."
        dm.updateStudent(stale)
        XCTAssertEqual(dm.students.first { $0.id == kid.id }?.drawnFacePlaces, [.report, .cardShared],
                       "a whole-athlete save from an older copy keeps them")
        XCTAssertEqual(dm.withStoredFace(stale).drawnFacePlaces, [.report, .cardShared])

        dm.setDrawnFacePlaces(studentId: kid.id, [])
        XCTAssertNil(dm.students.first { $0.id == kid.id }?.mediaAssets.drawnFacePlaces, "none = nothing written")
    }

    func testTheSharedCardCarriesTheFaceAndTheAppCardThePhoto() throws {
        let dm = SwiftDataManager.inMemoryForTesting()
        var kid = Student(name: "Ava Lin")
        kid.profileImageData = UIImage(systemName: "person.fill")?.jpegData(compressionQuality: 0.8)
        dm.addStudent(kid)
        dm.setDrawnFacePlaces(studentId: kid.id, [.cardShared])
        let stored = try XCTUnwrap(dm.students.first { $0.id == kid.id })

        XCTAssertEqual(dm.athleteCard(for: stored).photo, kid.profileImageData, "the card in the app keeps the photo")
        let shared = dm.athleteCard(for: kid, shared: true)  // an older copy: the stored places still apply
        XCTAssertNotEqual(shared.photo, kid.profileImageData)
        XCTAssertNotNil(shared.backdropHex, "the face is a cut-out: the level colour shows behind it")
    }
}
