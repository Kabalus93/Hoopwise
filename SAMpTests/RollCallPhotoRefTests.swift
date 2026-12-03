import XCTest
@testable import Hoopwise

/// Roll-call photos live in Photos (3 Dec 2026): the session's synced
/// `attendancePhotoPath` holds a reference, not a file path.
final class RollCallPhotoRefTests: XCTestCase {
    func testTheReferenceRoundTripsThroughTheStoredString() {
        let session = UUID()
        let taken = Date(timeIntervalSince1970: 1_796_000_000)
        let ref = RollCallPhotoRef(localId: "ABC/L0/001", cloudId: "CLOUD:001:xyz", takenAt: taken, sessionId: session)
        let stored = ref.stored
        XCTAssertTrue(stored.hasPrefix("photos:"))
        XCTAssertTrue(RollCallPhotoRef.isReference(stored))
        XCTAssertEqual(RollCallPhotoRef(stored: stored), ref)
    }

    func testOldPathsAreNotReferences() {
        XCTAssertNil(RollCallPhotoRef(stored: "AttendancePhotos/attendance_x.jpg"))
        XCTAssertNil(RollCallPhotoRef(stored: "https://example.com/a.jpg"))
        XCTAssertNil(RollCallPhotoRef(stored: "photos:not-base64!"))
        XCTAssertNil(RollCallPhotoRef(stored: nil))
    }

    func testTheTakenDateComesFromTheReference() {
        let taken = Date(timeIntervalSince1970: 1_796_000_000)
        let ref = RollCallPhotoRef(localId: "L", cloudId: nil, takenAt: taken, sessionId: UUID())
        XCTAssertEqual(PhotoCaptureManager.shared.attendancePhotoTakenDate(from: ref.stored), taken)
    }

    func testTheCacheIsNamedByThePhotoNotOnlyTheSession() {
        let session = UUID()
        let a = RollCallPhotoRef(localId: "one", cloudId: nil, takenAt: Date(), sessionId: session)
        let b = RollCallPhotoRef(localId: "two", cloudId: nil, takenAt: Date(), sessionId: session)
        XCTAssertNotEqual(a.cacheFileName, b.cacheFileName)
        XCTAssertTrue(a.cacheFileName.contains(session.uuidString))
    }
}
