import SwiftUI

// THE ROLL-CALL PHOTO'S BAND (lifted from the iPhone's session page, 14 Dec
// 2026, so the Mac exports the same picture). The band, the coach's Chinese
// name and the venue in Chinese; always Chinese — these photos go to WeChat
// groups.

/// The roll-call photo's band (October 2026 layout, Luther): one left edge,
/// three levels. The COUNT leads — who is present ("7 到场"; no total since
/// 19 Nov 2026) — then one line of WHEN THE PHOTO WAS TAKEN (weekday · date ·
/// time) and one of WHO/WHERE (coach · venue), always in Chinese, and the names of the
/// players present below a hairline. Attached with `.overlay(alignment:
/// .bottom)` so it can never overflow the photo's bottom edge — anchoring
/// with a ZStack clipped the last line of names on some aspect ratios.
struct AttendanceWatermarkOverlay: View {
    let photo: PlatformImage
    let coachName: String
    /// Day of week (e.g. "星期日").
    let weekdayText: String
    let dateText: String
    let location: String?
    /// Who is in the picture — the count stands alone (19 Nov 2026,
    /// Luther: no total); the band is always Chinese.
    let presentCount: Int
    let nameList: String

    /// Sizes are tuned for a 1024-wide photo (PhotoCaptureManager's max) and
    /// scale with it, clamped so WeChat thumbnails stay legible.
    private var s: CGFloat {
        max(0.6, photo.size.width / 1024.0)
    }

    var body: some View {
        Image(platformImage: photo)
            .resizable()
            .frame(width: photo.size.width, height: photo.size.height)
            .overlay(alignment: .bottom) {
                watermarkBand
            }
    }

    private var whenLine: String {
        [weekdayText, dateText].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var whoWhereLine: String {
        var parts: [String] = []
        if !coachName.isEmpty { parts.append("\(coachName)教练") }
        if let location, !location.isEmpty { parts.append(location) }
        return parts.joined(separator: " · ")
    }

    private var watermarkBand: some View {
        VStack(alignment: .leading, spacing: 18 * s) {
            HStack(alignment: .center, spacing: 28 * s) {
                countBlock
                Rectangle()
                    .fill(.white.opacity(0.35))
                    .frame(width: 2 * s)
                    .frame(maxHeight: 120 * s)
                VStack(alignment: .leading, spacing: 8 * s) {
                    if !whenLine.isEmpty {
                        Text(whenLine)
                            .font(.system(size: 40 * s, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    if !whoWhereLine.isEmpty {
                        Text(whoWhereLine)
                            .font(.system(size: 28 * s, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                Spacer(minLength: 0)
            }
            .fixedSize(horizontal: false, vertical: true)

            if !nameList.isEmpty {
                Rectangle()
                    .fill(.white.opacity(0.25))
                    .frame(height: 1.5 * s)
                Text(nameList)
                    .font(.system(size: 28 * s, weight: .medium))
                    .foregroundStyle(.white.opacity(0.95))
                    .lineLimit(3)
                    .lineSpacing(6 * s)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 36 * s)
        .padding(.top, 60 * s)
        .padding(.bottom, 30 * s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                stops: [.init(color: .black.opacity(0), location: 0),
                        .init(color: .black.opacity(0.78), location: 0.3),
                        .init(color: .black.opacity(0.92), location: 1)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    /// "7" large, "到场" under it.
    private var countBlock: some View {
        VStack(alignment: .leading, spacing: 2 * s) {
            HStack(alignment: .firstTextBaseline, spacing: 2 * s) {
                Text("\(presentCount)")
                    .font(.system(size: 92 * s, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }
            Text("到场")
                .font(.system(size: 26 * s, weight: .bold))
                .foregroundStyle(Color(red: 0.62, green: 0.88, blue: 0.80))
        }
        .monospacedDigit()
        .fixedSize()
    }
}

extension SwiftDataManager {
    /// The coach's Chinese name on the roll-call photo: their profile's, else
    /// their own row in the organization's, else (nothing in Chinese
    /// anywhere) their name.
    func rollCallCoachName(for session: SessionEvent) -> String {
        let coach = self.coach
        func chinese(_ s: String?) -> String? {
            guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
            return t
        }
        if let zh = myChineseName { return zh }
        // 6 Dec 2026 (Luther: the photo said "Luther mutombo 教练"): also
        // look at the class's own coach and a staff row whose name only
        // starts the same ("Luther" / "Luther Mutombo").
        func folded(_ s: String) -> String {
            s.trimmingCharacters(in: .whitespacesAndNewlines)
                .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        }
        let mine = folded(coach.name)
        let firstWord = mine.split(separator: " ").first.map(String.init) ?? mine
        let classCoachId = session.programId.flatMap { id in
            programs.first { $0.id == id }?.coachId
        }
        let candidates: [StaffCoach?] = [
            staffCoaches.first { $0.id == loggedInCoachId },
            staffCoaches.first { folded($0.name) == mine },
            staffCoaches.first { $0.id == classCoachId },
            staffCoaches.first {
                let theirs = folded($0.name)
                return !firstWord.isEmpty
                    && (theirs.split(separator: " ").first.map(String.init) ?? theirs) == firstWord
            }
        ]
        for candidate in candidates {
            if let zh = chinese(candidate?.chineseName) { return zh }
        }
        return coach.name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The venue in CHINESE on the roll-call photo (6 Dec 2026, Luther: the
    /// photo is the internal record behind an attendance claim). The first
    /// of: what the session says, the venue's name in Organization, its
    /// city, its address — that contains Chinese; else the session's own
    /// words (a venue named only in English stays English).
    func rollCallVenue(for session: SessionEvent) -> String? {
        let typed = session.location?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        func hasHanzi(_ s: String?) -> Bool {
            (s ?? "").unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
        }
        if hasHanzi(typed) { return typed }
        let folded = typed.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let program = session.programId.flatMap { id in programs.first { $0.id == id } }
        let programVenue = program?.locationName
        let venue = locations.first {
            $0.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) == folded
        } ?? locations.first { $0.id == program?.locationId }
        for candidate in [venue?.name, programVenue, venue?.city, venue?.address] where hasHanzi(candidate) {
            return candidate?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return typed.isEmpty ? nil : typed
    }

    /// The roll-call photo with its band, as one picture (the photo's own size).
    func watermarkedRollCallPhoto(_ photo: PlatformImage, session: SessionEvent, takenAt stamp: Date) -> PlatformImage? {
        let present = students.filter { session.actualAttendeeIds.contains($0.id) }
        let names = present.compactMap { s -> String? in
            let n = s.primaryName(chinese: true).trimmingCharacters(in: .whitespacesAndNewlines)
            return n.isEmpty ? nil : n
        }
        let zh = Locale(identifier: "zh_CN")
        let date = DateFormatter(); date.locale = zh; date.dateFormat = "yyyy年M月d日 HH:mm"
        let weekday = DateFormatter(); weekday.locale = zh; weekday.dateFormat = "EEEE"
        let size = photo.size
        guard size.width > 0, size.height > 0 else { return nil }
        let overlay = AttendanceWatermarkOverlay(photo: photo, coachName: rollCallCoachName(for: session),
                                                 weekdayText: weekday.string(from: stamp), dateText: date.string(from: stamp),
                                                 location: rollCallVenue(for: session), presentCount: present.count,
                                                 nameList: names.joined(separator: "、"))
        let renderer = ImageRenderer(content: overlay)
        renderer.proposedSize = ProposedViewSize(width: size.width, height: size.height)
        renderer.isOpaque = true
        #if canImport(UIKit)
        renderer.scale = max(photo.scale, 1)
        return renderer.uiImage
        #else
        return renderer.nsImage
        #endif
    }
}
