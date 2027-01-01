import XCTest
@testable import Hoopwise

/// Mac calendar multi-select and the bulk skip / delete split. The view
/// applies these; skip still goes through SessionLifecycle.
@MainActor
final class CalendarSessionSelectionTests: XCTestCase {

    private let a = UUID(uuidString: "A0000000-0000-0000-0000-000000000001")!
    private let b = UUID(uuidString: "A0000000-0000-0000-0000-000000000002")!
    private let c = UUID(uuidString: "A0000000-0000-0000-0000-000000000003")!
    private let d = UUID(uuidString: "A0000000-0000-0000-0000-000000000004")!
    private var ordered: [UUID] { [a, b, c, d] }

    private func click(_ id: UUID, _ state: CalendarSessionSelection.State,
                       command: Bool = false, shift: Bool = false) -> CalendarSessionSelection.State {
        CalendarSessionSelection.click(id, state: state, ordered: ordered, command: command, shift: shift)
    }

    func testClickSelectsOnlyThatSession() {
        let next = click(b, .empty)
        XCTAssertEqual(next.ids, [b])
        XCTAssertEqual(next.anchor, b)
    }

    func testCommandClickAddsAndRemoves() {
        var state = click(a, .empty)
        state = click(c, state, command: true)
        XCTAssertEqual(state.ids, [a, c])
        state = click(a, state, command: true)
        XCTAssertEqual(state.ids, [c])
        XCTAssertEqual(state.anchor, a)
    }

    func testShiftClickSelectsTheRangeFromTheAnchor() {
        var state = click(b, .empty)
        state = click(d, state, shift: true)
        XCTAssertEqual(state.ids, [b, c, d])
        XCTAssertEqual(state.anchor, b)
        state = click(a, state, shift: true)
        XCTAssertEqual(state.ids, [a, b], "Shift-click still ranges from the original anchor")
    }

    func testCommandShiftClickAddsTheRange() {
        var state = click(a, .empty)
        state = click(c, state, command: true)
        state = click(d, state, command: true, shift: true)
        XCTAssertEqual(state.ids, [a, c, d])
    }

    func testRightClickOutsideTheSelectionSelectsOnlyThatSession() {
        let multi = CalendarSessionSelection.State(ids: [a, b], anchor: a)
        let kept = CalendarSessionSelection.rightClick(b, state: multi)
        XCTAssertEqual(kept.ids, [a, b])
        let replaced = CalendarSessionSelection.rightClick(d, state: multi)
        XCTAssertEqual(replaced.ids, [d])
        XCTAssertEqual(replaced.anchor, d)
    }

    func testSelectAllTakesEveryVisibleSession() {
        let all = CalendarSessionSelection.selectAll(ordered)
        XCTAssertEqual(all.ids, Set(ordered))
        XCTAssertEqual(all.anchor, a)
    }

    // MARK: - Marquee

    func testMarqueeRectNormalizesFromEitherCorner() {
        let rect = CalendarSessionSelection.rect(from: CGPoint(x: 40, y: 80), to: CGPoint(x: 10, y: 20))
        XCTAssertEqual(rect.origin.x, 10)
        XCTAssertEqual(rect.origin.y, 20)
        XCTAssertEqual(rect.width, 30)
        XCTAssertEqual(rect.height, 60)
    }

    func testMarqueeSelectsEverySessionTheRectangleTouches() {
        let frames: [UUID: CGRect] = [
            a: CGRect(x: 0, y: 0, width: 20, height: 20),
            b: CGRect(x: 30, y: 0, width: 20, height: 20),
            c: CGRect(x: 0, y: 40, width: 20, height: 20),
            d: CGRect(x: 80, y: 80, width: 20, height: 20),
        ]
        let box = CGRect(x: 15, y: 10, width: 20, height: 40)
        XCTAssertEqual(CalendarSessionSelection.ids(touching: box, frames: frames), [a, b, c])
        XCTAssertTrue(CalendarSessionSelection.touches(box, CGRect(x: 35, y: 10, width: 10, height: 10)),
                      "An edge touch counts")
        XCTAssertFalse(CalendarSessionSelection.touches(box, frames[d]!))
        XCTAssertTrue(CalendarSessionSelection.hitsSession(CGPoint(x: 5, y: 5), frames: frames))
        XCTAssertFalse(CalendarSessionSelection.hitsSession(CGPoint(x: 25, y: 5), frames: frames))
    }

    func testMarqueeReplacesTheSelectionUnlessAdding() {
        let hit: Set<UUID> = [b, c]
        let replaced = CalendarSessionSelection.marquee(hit, state: .init(ids: [a], anchor: a),
                                                        adding: false, ordered: ordered)
        XCTAssertEqual(replaced.ids, [b, c])
        XCTAssertEqual(replaced.anchor, b)
        let added = CalendarSessionSelection.marquee(hit, state: .init(ids: [a], anchor: a),
                                                     adding: true, ordered: ordered)
        XCTAssertEqual(added.ids, [a, b, c])
        XCTAssertEqual(added.anchor, a)
        let emptied = CalendarSessionSelection.marquee([], state: .init(ids: [a], anchor: a),
                                                       adding: false, ordered: ordered)
        XCTAssertEqual(emptied, .empty)
        let kept = CalendarSessionSelection.marquee([], state: .init(ids: [a], anchor: a),
                                                    adding: true, ordered: ordered)
        XCTAssertEqual(kept.ids, [a])
    }

    // MARK: - Bulk skip / delete

    private let start = Date(timeIntervalSince1970: 1_777_000_000)

    private func session(_ status: SessionEventStatus, title: String) -> SessionEvent {
        SessionEvent(title: title, date: start, startTime: start,
                     endTime: start.addingTimeInterval(3600), status: status)
    }

    func testSkipAppliesToSessionsThatHaveNotAlreadyBeenMarkedAsNotHappening() {
        let scheduled = session(.scheduled, title: "Scheduled")
        let live = session(.inProgress, title: "Live")
        let done = session(.completed, title: "Done")
        let skipped = session(.skipped, title: "Skipped")
        let cancelled = session(.cancelled, title: "Cancelled")
        let split = CalendarBulkSessionActions.partitionSkip([scheduled, live, done, skipped, cancelled])
        XCTAssertEqual(split.apply, [scheduled.id, live.id, done.id])
        XCTAssertEqual(split.leftOut, [skipped.id, cancelled.id])
        XCTAssertTrue(CalendarBulkSessionActions.canSkip(done),
                      "A completed session that never took place can still be skipped")
        XCTAssertFalse(CalendarBulkSessionActions.canSkip(skipped))
        XCTAssertFalse(CalendarBulkSessionActions.canSkip(cancelled))
    }

    func testDeleteAppliesToEverySelectedSession() {
        let sessions = [session(.scheduled, title: "A"), session(.skipped, title: "B")]
        let split = CalendarBulkSessionActions.partitionDelete(sessions)
        XCTAssertEqual(split.apply, sessions.map(\.id))
        XCTAssertTrue(split.leftOut.isEmpty)
    }

    func testMissingIdsAreThoseNoLongerInTheStore() {
        let kept = session(.scheduled, title: "Kept")
        let gone = UUID()
        XCTAssertEqual(CalendarBulkSessionActions.missing(selected: [kept.id, gone], found: [kept]), [gone])
    }
}
