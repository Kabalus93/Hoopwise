import SwiftUI

// REELS SENT HERE (LEDGER PLY-047, DRL-035): reels Film sent to a play or a
// drill (linked — they follow every later edit, `StudyReel.sentTo`). Each row
// opens the reel in its editor window. Nothing shows when none was sent.

struct ReelsSentList: View {
    @Environment(\.openWindow) private var openWindow
    @EnvironmentObject private var data: DataManager
    let kind: FilmTag.Kind
    let ref: String
    var aspect: UUID? = nil

    var reels: [StudyReel] { ReelStore.shared.reels(sentTo: kind, ref: ref, aspect: aspect) }

    var body: some View {
        ForEach(reels) { reel in
            Button { FilmDeskRouting.openReel(reel.id, data: data, openWindow: openWindow) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "film.stack").font(.title3).foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(reel.title).font(.body.weight(.semibold))
                        Text(FilmStudy.length(reel.duration) + " · " + tr("\(reel.clips.count) clips", "\(reel.clips.count) 个片段"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(tr("Open", "打开")).font(.caption).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(tr("Open the reel in its window", "在窗口中打开剪辑"))
            .accessibilityIdentifier("reels.sent.row")
        }
    }
}
