import SwiftUI

/// One session (SPEC.md §4.3), in the main window's detail or a window of its own.
struct SessionPage: View {
    @EnvironmentObject private var data: DataManager
    let sessionId: UUID

    private var session: SessionEvent? { data.sessionEvents.first { $0.id == sessionId } }

    var body: some View {
        if let session {
            SessionHeader(session: session)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .navigationTitle(session.title)
        } else {
            ContentUnavailableView(tr("Session not found", "找不到这节课"), systemImage: "calendar.badge.exclamationmark",
                                   description: Text(tr("It may have been deleted on another device.", "它可能已在其他设备上删除。")))
        }
    }
}

/// The session's identity: class colour, title, when and where, status.
struct SessionHeader: View {
    @EnvironmentObject private var data: DataManager
    let session: SessionEvent

    private var program: Program? { session.programId.flatMap { id in data.programs.first { $0.id == id } } }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            RoundedRectangle(cornerRadius: 3)
                .fill(program.map { Color(hex: $0.colorHex) } ?? Color.accentColor)
                .frame(width: 6, height: 52)
            VStack(alignment: .leading, spacing: 4) {
                Text(session.title)
                    .font(.mac(.title))
                    .textSelection(.enabled)
                Text(detail)
                    .font(.mac(.subheadline))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(session.status.title)
                .font(.mac(.callout))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(.quaternary, in: Capsule())
        }
        .padding(20)
    }

    private var detail: String {
        let day = session.startTime.formatted(.dateTime.weekday(.wide).day().month(.wide))
        let start = session.startTime.formatted(date: .omitted, time: .shortened)
        let end = session.endTime.formatted(date: .omitted, time: .shortened)
        var parts = [day, "\(start) – \(end)"]
        if let place = session.location, !place.isEmpty { parts.append(place) }
        return parts.joined(separator: " · ")
    }
}
