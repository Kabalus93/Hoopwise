import SwiftUI
import Charts
import CoreImage
#if canImport(UIKit)
import UIKit
#endif

// The athlete card's two sides (Services/AthleteCardFacts.swift has the facts).
// A collectible: 5 : 7, the size of a trading card when printed, always in
// light colours (it is printed and shared, whatever the phone's theme). The
// front is who they are and their month; the back is what their classes
// trained, their games and a word from the coach.

enum AthleteCardLayout {
    /// The card in points (5 : 7). Printed at 2.5 × 3.5 inches.
    static let size = CGSize(width: 360, height: 504)
    /// From the back's side edges to its content (see AthleteCardBack).
    static let backInset: CGFloat = 26
}

/// HOW A CARD'S EDGE IS DRAWN (1 Dec 2026, the print shop's review of the
/// first run: the cut cards showed the brown border on two sides only and a
/// white sliver on the others). The card has SQUARE corners and NO frame (a
/// thin border at the edge is the first thing an off cut shows) — ON SCREEN
/// TOO (same day, Luther: "make the screen card match the printed one"; it
/// kept rounded corners and the brown frame for a few hours). The one
/// difference left is BLEED, which only paper needs: for print every
/// background runs `bleed` card points past the cut line on all four sides,
/// so a cut that lands a millimetre off still lands on the card's own colour.
/// Everything that must be read stays 3 mm or more inside the cut line.
enum AthleteCardEdge: Equatable {
    case screen
    /// `bleed` in the card's own points (the card is 360 × 504).
    case print(bleed: CGFloat)

    var bleed: CGFloat {
        if case .print(let bleed) = self { return bleed }
        return 0
    }
    var isPrint: Bool { self != .screen }
}

private extension View {
    /// The card's outline: square and unframed everywhere. On screen it
    /// ends at the cut line; for print its backgrounds run into the bleed.
    @ViewBuilder func cardOutline(_ edge: AthleteCardEdge) -> some View {
        if edge.isPrint {
            self.padding(edge.bleed)
        } else {
            self.clipped()
        }
    }
}

private struct AthleteCardWords {
    let zh = AreaLanguage.isChinese(.playerCard)

    func month(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: zh ? "zh_CN" : "en_US")
        f.dateFormat = zh ? "yyyy年M月" : "MMMM yyyy"
        return f.string(from: date)
    }
}

/// The original card's colours (17 Nov 2026, Luther: "make improvements
/// based on the card I had originally"): cream stock, a saddle-brown frame,
/// the name in capitals over the court, the photo overlapping the header, a
/// diamond, the member-since pill and the six-cell stats grid.
private enum AthleteCardStyle {
    static let stock = AppTheme.cream
    static let frame = AppTheme.saddleBrown
    static let label = AppTheme.neutral600
    static let rule = Color.gray.opacity(0.3)
    static let frameWidth: CGFloat = 5
}

struct AthleteCardFront: View {
    static let headerHeight: CGFloat = 206
    let card: AthleteCardFacts
    var edge: AthleteCardEdge = .screen
    private let w = AthleteCardWords()

    private var accent: Color { Color(hex: card.accentHex) }
    /// The gradient's outer colour: the photo's background, else the program's.
    private var headerColor: Color { Color(hex: card.photoBackgroundHex ?? card.accentHex) }
    /// A pale background (white, cream, light grey swatches) takes dark type.
    private var headerIsLight: Bool { AthleteCardFacts.luminance(ofHex: card.photoBackgroundHex ?? card.accentHex) > 0.72 }
    private var headerInk: Color { headerIsLight ? Color.black.opacity(0.8) : .white }

    var body: some View {
        VStack(spacing: 0) {
            header
            middle
            HStack(spacing: 4) {
                monthPill
                if !card.rackEmblems.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(card.rackEmblems.prefix(4)) { role in
                            RackDisc(badge: role, size: 26)
                        }
                        if card.rackEmblems.count > 4 {
                            Text("+\(card.rackEmblems.count - 4)")
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(AthleteCardStyle.label)
                                .frame(width: 26, height: 26)
                                .background(.black.opacity(0.06), in: Circle())
                        }
                    }
                    .fixedSize()
                    .padding(.leading, 4)
                }
            }
            statsGrid
        }
        .frame(width: AthleteCardLayout.size.width, height: AthleteCardLayout.size.height, alignment: .top)
        .background { AthleteCardStyle.stock.padding(-edge.bleed) }
        .cardOutline(edge)
        .environment(\.colorScheme, .light)
    }

    /// What lies behind the header's words. For print it runs `bleed` past
    /// the card's top, left and right; the gradient's centre and reach, the
    /// court and the shade stay exactly where they are on screen.
    private var headerBackground: some View {
        let bleed = edge.bleed
        return ZStack(alignment: .bottom) {
            // A radial gradient from the photo (17 Nov 2026, Luther): clear
            // at the photo, the PHOTO'S OWN BACKGROUND colour at the edges
            // (else the program's), the court over it.
            // The photo's centre sits on the header's bottom edge, mid-width;
            // the gradient reaches the far corners.
            RadialGradient(stops: [.init(color: headerColor.opacity(0), location: 0),
                                   .init(color: headerColor.opacity(0), location: 0.2),
                                   .init(color: headerColor, location: 1)],
                           center: UnitPoint(x: 0.5, y: 1), startRadius: 0,
                           endRadius: (pow(AthleteCardLayout.size.width / 2, 2) + pow(Self.headerHeight, 2)).squareRoot())
            CourtArtwork(style: .halfCourt)
                .frame(width: AthleteCardLayout.size.width, height: Self.headerHeight)
                .clipped()
            // A light shade under the name so white type reads (none behind
            // dark type on a pale background).
            if !headerIsLight {
                VStack(spacing: 0) {
                    Color.black.opacity(0.22).frame(height: bleed)
                    LinearGradient(colors: [.black.opacity(0.22), .clear], startPoint: .top, endPoint: .center)
                        .frame(height: Self.headerHeight)
                }
            }
        }
        .frame(width: AthleteCardLayout.size.width + 2 * bleed, height: Self.headerHeight + bleed)
    }

    // The court in the program's colour, the name over it, the number.
    private var header: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 4) {
                Text(card.name.uppercased())
                    .font(.system(size: 24, weight: .heavy))
                    .tracking(1)
                    .foregroundStyle(headerInk)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if let second = card.secondName {
                    Text(second)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(headerInk.opacity(0.88))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 66)
            .padding(.top, 34)
            // The month's number (1 Dec 2026, Luther: the card is shared once
            // a month — 12 on December's). It was the jersey number, on the
            // few cards that had one.
            Text("\(card.monthNumber)")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(headerInk)
                .frame(width: 44, height: 44)
                .overlay(Circle().stroke(headerInk, lineWidth: 2))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 18)
                .padding(.top, 18)
        }
        .frame(width: AthleteCardLayout.size.width, height: Self.headerHeight, alignment: .top)
        .background(alignment: .bottom) { headerBackground }
    }

    // The diamond | the photo over the header's edge | age, grade, height.
    private var middle: some View {
        ZStack(alignment: .top) {
            photo.offset(y: -58)
            HStack(alignment: .center, spacing: 0) {
                diamond
                    .frame(width: 96, alignment: .leading)
                Spacer()
                VStack(alignment: .trailing, spacing: 5) {
                    // In Chinese the grade names itself ("二年级"), so no label.
                    if let grade = card.schoolGrade { factRow(w.zh ? "" : "GRADE", grade) }
                }
                .frame(width: 96, alignment: .trailing)
            }
            .padding(.horizontal, 20)
            .frame(maxHeight: .infinity)
        }
        .frame(height: 82)
    }

    @ViewBuilder
    private var diamond: some View {
        if let badge = card.ageBadge {
            ZStack {
                Rectangle()
                    .fill(.white)
                    .frame(width: 50, height: 50)
                    .overlay(Rectangle().stroke(AthleteCardStyle.rule, lineWidth: 1))
                    .rotationEffect(.degrees(45))
                Text(badge)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.black)
            }
            .frame(width: 72, height: 72)
        }
    }

    private func factRow(_ label: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            if !label.isEmpty {
                Text(label)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(AthleteCardStyle.label)
            }
            Text(value)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.black)
                .frame(minWidth: 30, alignment: .leading)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var photo: some View {
        let size: CGFloat = 116
        Group {
            if let data = card.photo, let image = PlatformImage(data: data) {
                Image(platformImage: image).resizable().scaledToFill()
                    .background(card.backdropHex.map { Color(hex: $0) } ?? .clear)
            } else {
                monogram
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(AthleteCardStyle.frame, lineWidth: 3))
        .background(Circle().fill(.white).frame(width: size + 8, height: size + 8))
    }

    private var monogram: some View {
        ZStack {
            accent.opacity(0.85)
            Text(String(card.name.prefix(1)))
                .font(.system(size: 50, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
    }

    /// The card's month (17 Nov 2026, Luther: the month, not "SINCE 2026").
    private var monthPill: some View {
        Text(w.month(card.month).uppercased())
            .font(.system(size: 12, weight: .bold))
            .lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(.white)
            .padding(.horizontal, card.rackEmblems.isEmpty ? 20 : 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(accent))
            .frame(height: 44)
    }

    // PPG APG RPG / STL BLK GAMES — averages over every game. A private
    // client's card (12 Dec 2026, Luther): their workout instead —
    // 3PT 2PT FT / FG% SHOTS SESSIONS, over every session they had.
    private var statsGrid: some View {
        VStack(spacing: 0) {
            Rectangle().fill(AthleteCardStyle.rule).frame(height: 1).padding(.horizontal, -edge.bleed)
            if let workout = card.workout {
                HStack(spacing: 0) {
                    statCell(percent(workout.threes), w.zh ? "三分" : "3PT")
                    divider
                    statCell(percent(workout.twos), w.zh ? "两分" : "2PT")
                    divider
                    statCell(percent(workout.freeThrows), w.zh ? "罚球" : "FT")
                }
                Rectangle().fill(AthleteCardStyle.rule).frame(height: 1).padding(.horizontal, -edge.bleed)
                HStack(spacing: 0) {
                    statCell(percent(workout.all), w.zh ? "总命中率" : "FG%")
                    lastRowDivider
                    statCell(workout.all.map { "\(Int($0.attempted.rounded()))" } ?? "—", w.zh ? "出手" : "SHOTS")
                    lastRowDivider
                    statCell("\(workout.sessionsAttended)", w.zh ? "课时" : "SESSIONS")
                }
            } else {
                HStack(spacing: 0) {
                    statCell(average(.points), w.zh ? "得分" : "PPG")
                    divider
                    statCell(average(.assists), w.zh ? "助攻" : "APG")
                    divider
                    statCell(average(.rebounds), w.zh ? "篮板" : "RPG")
                }
                Rectangle().fill(AthleteCardStyle.rule).frame(height: 1).padding(.horizontal, -edge.bleed)
                HStack(spacing: 0) {
                    statCell(average(.steals), w.zh ? "抢断" : "STL")
                    lastRowDivider
                    statCell(average(.blocks), w.zh ? "盖帽" : "BLK")
                    lastRowDivider
                    statCell("\(card.gamesPlayed)", w.zh ? "比赛" : "GAMES")
                }
            }
        }
        .frame(maxHeight: .infinity)
        .padding(.bottom, AthleteCardStyle.frameWidth)
    }

    private var divider: some View {
        Rectangle().fill(AthleteCardStyle.rule).frame(width: 1)
    }

    /// The bottom row's dividers run to the card's foot — and off it, into
    /// the bleed, for print.
    private var lastRowDivider: some View {
        Rectangle().fill(AthleteCardStyle.rule).frame(width: 1)
            .padding(.bottom, -(edge.bleed + AthleteCardStyle.frameWidth))
    }

    private func percent(_ value: ShotZoneValue?) -> String {
        guard let value, value.attempted > 0 else { return "—" }
        return "\(Int((value.share * 100).rounded()))%"
    }

    private func average(_ metric: GameStatsReport.Metric) -> String {
        guard card.gamesPlayed > 0, let value = card.perGame[metric] else { return "—" }
        return String(format: "%.1f", value)
    }

    private func statCell(_ value: String, _ label: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(.black)
                .monospacedDigit()
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(AthleteCardStyle.label)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct AthleteCardBack: View {
    let card: AthleteCardFacts
    var edge: AthleteCardEdge = .screen
    private let w = AthleteCardWords()

    private var accent: Color { Color(hex: card.accentHex) }

    /// The Progress back (15 Dec 2026) — except for a private client with
    /// shots, whose shot chart back was always against their own past.
    private var showsProgress: Bool {
        card.backStyle == .progress && card.progress != nil && card.workout?.hasShots != true
    }

    var body: some View {
        Group {
            if showsProgress { progressContent } else { comparisonContent }
        }
        // The academy stands at the card's foot on its own (17 Nov 2026,
        // Luther: no coach name, no Hoopsidian credit) — not as the stack's
        // last line: there a spacer and two gaps came with it, and a card
        // with two strengths ran 16 points past its margins.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.bottom, card.academy.isEmpty ? 0 : 18)
        .overlay(alignment: .bottom) {
            if !card.academy.isEmpty {
                Text(card.academy)
                    .withAcademyLogo(14, spacing: 5)
                    .environment(\.academyOrganization, card.organizationId)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(AthleteCardStyle.label)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
        }
        // ROOM AT THE EDGES (2 Dec 2026): a duplex machine prints the back a
        // millimetre or so off its front, and the card is cut by its front.
        // The back's content therefore stays 4.6 mm (26 points) inside the
        // cut at the sides and top and 4.2 mm at the foot — it was 3.5 and
        // 2.8 — so a back that sits off keeps a margin all round.
        .padding(.horizontal, AthleteCardLayout.backInset)
        .padding(.top, 24)
        .padding(.bottom, 24)
        .frame(width: AthleteCardLayout.size.width, height: AthleteCardLayout.size.height)
        .background { AthleteCardStyle.stock.padding(-edge.bleed) }
        .cardOutline(edge)
        .environment(\.colorScheme, .light)
    }

    /// The month and the name, at the top of either back.
    private var nameBlock: some View {
        VStack(spacing: 2) {
            Text(w.month(card.month).uppercased())
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .tracking(1)
                .foregroundStyle(AthleteCardStyle.label)
            Text(card.name)
                .font(.system(size: 21, weight: .bold))
                .foregroundStyle(.black)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        // Its own height: a long name shrinks to fit the WIDTH, never
        // because the stack shared the card's height out unevenly.
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: The Progress back

    /// THE CHILD AGAINST THEIR OWN PAST (15 Dec 2026, Luther: "a feel good
    /// place … showing the kid's improvements and something particular about
    /// them that stood out"). Top to bottom: the month's highlight, the
    /// skills then and now (else what their sessions worked on), two lines of
    /// progress, the coach's word. Nothing compared with anyone; nothing that
    /// went down.
    private var progressContent: some View {
        let progress = card.progress!
        let highlight = card.highlight
        let lines = progress.lines(after: highlight)
        let wordShares = !card.coachLine.isEmpty
        return VStack(spacing: 10) {
            nameBlock

            if let highlight {
                VStack(spacing: 6) {
                    sectionHeader(w.zh ? "本月亮点" : "This month's highlight")
                    VStack(spacing: 0) {
                        Rectangle().fill(AthleteCardStyle.frame).frame(height: 1.5)
                        ruledRow(title: highlight.title, detail: highlight.detail, figure: highlight.figure,
                                 label: highlight.figureLabel, large: true)
                        Rectangle().fill(AthleteCardStyle.frame).frame(height: 1.5)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 2) {
                if progress.hasGrowthShape {
                    sectionHeader(w.zh ? "技能 · 过去与现在" : "Skills · then and now")
                    AttributeOctagon(values: progress.now, tint: accent, standing: progress.start,
                                     standingColor: Color.black.opacity(0.6), chineseLabels: w.zh)
                        .frame(height: wordShares ? 138 : 150)
                        .frame(maxWidth: .infinity)
                    HStack(spacing: 14) {
                        legendItem(swatch: AnyView(RoundedRectangle(cornerRadius: 2).fill(accent.opacity(0.35))
                            .overlay(RoundedRectangle(cornerRadius: 2).stroke(accent, lineWidth: 1.2))),
                                   w.zh ? "现在" : "Now")
                        legendItem(swatch: AnyView(Capsule().stroke(Color.black.opacity(0.6),
                            style: StrokeStyle(lineWidth: 1.6, dash: [4, 2])).frame(height: 2)),
                                   progress.since.map { (w.zh ? "" : "In ") + w.month($0) } ?? (w.zh ? "开始时" : "At the start"))
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    sectionHeader(w.zh ? "训练内容" : "What we worked on")
                    if card.trained.isEmpty {
                        Text(w.zh ? "参加有计划的课程后，这里会显示练了什么。" : "Shows what sessions worked on once they attend planned sessions.")
                            .font(.system(size: 12))
                            .foregroundStyle(AthleteCardStyle.label)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, minHeight: 120)
                    } else {
                        AttributeOctagon(values: card.trained, tint: accent, chineseLabels: w.zh)
                            .frame(height: wordShares ? 138 : 158)
                            .frame(maxWidth: .infinity)
                    }
                }
            }

            if !lines.isEmpty {
                if !wordShares {
                    VStack(spacing: 6) {
                        sectionHeader(w.zh ? "进步" : "Progress")
                        VStack(spacing: 0) {
                            Rectangle().fill(AthleteCardStyle.frame).frame(height: 1.5)
                            ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                                if index > 0 { Rectangle().fill(AthleteCardStyle.frame.opacity(0.35)).frame(height: 0.5) }
                                ruledRow(title: line.title, detail: line.detail, figure: line.figure,
                                         label: line.figureLabel, large: false)
                            }
                            Rectangle().fill(AthleteCardStyle.frame).frame(height: 1.5)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                } else if let line = lines.first {
                    Text("\(Text(line.title).font(.system(size: 12, weight: .heavy)).foregroundStyle(.black))  \(Text(line.detail).font(.system(size: 11, weight: .medium)).foregroundStyle(AthleteCardStyle.label))")
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
            }

            if wordShares { coachWord }
        }
    }

    /// One line of a printed table: what it is and the fact behind it at the
    /// left, its number large at the right over what the number counts.
    private func ruledRow(title: String, detail: String, figure: String?, label: String?, large: Bool) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: large ? 16 : 14, weight: .heavy))
                    .foregroundStyle(.black)
                Text(detail)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(AthleteCardStyle.label)
                    .monospacedDigit()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let figure {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(figure)
                        .font(.system(size: large ? 26 : 18, weight: .bold, design: .rounded))
                        .foregroundStyle(large ? accent : .black)
                        .monospacedDigit()
                    if let label {
                        Text(label)
                            .font(.system(size: 8, weight: .semibold))
                            .tracking(0.6)
                            .foregroundStyle(AthleteCardStyle.label)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.vertical, large ? 7 : 5)
        .padding(.horizontal, 2)
    }

    private var coachWord: some View {
        Text("“\(card.coachLine)”")
            .font(.system(size: 13, weight: .medium))
            .italic()
            .foregroundStyle(.black.opacity(0.8))
            .lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: The class comparison back

    private var comparisonContent: some View {
        VStack(spacing: card.strengths.isEmpty ? 12 : 10) {
            VStack(spacing: 2) {
                Text(w.month(card.month).uppercased())
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1)
                    .foregroundStyle(AthleteCardStyle.label)
                Text(card.name)
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(.black)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            // Its own height: a long name shrinks to fit the WIDTH, never
            // because the stack shared the card's height out unevenly (a
            // short name came out smaller on the cards with two strengths).
            .fixedSize(horizontal: false, vertical: true)

            // THE ATHLETE AGAINST THE GROUP (27 Nov 2026, Luther's markup:
            // "make this a comparison against other players in the group —
            // dots is the group and blue is the athlete"). Once the athlete
            // is rated the octagon is their ratings (the filled shape) over
            // the group's average (the dashed line). It was what the classes
            // worked on with the athlete's ratings dashed over it; an athlete
            // who is not rated yet still gets what their classes worked on.
            if let workout = card.workout, workout.hasShots {
                AthleteCardShooting(workout: workout, zh: w.zh, compact: !card.coachLine.isEmpty)
            } else {
            VStack(spacing: 2) {
                if !card.evaluation.isEmpty {
                    // With the preset the graph was read under, when there
                    // is one ("Skills · Balanced").
                    sectionHeader((w.zh ? "技能" : "Skills")
                                  + (card.ratingPreset.map { " · " + $0.title(chinese: w.zh) } ?? ""))
                    // Against the group (1 Dec 2026): the group's average is
                    // the even middle ring and the athlete is drawn by their
                    // distance from it — on the whole 0–10 scale every card
                    // was the same shape (AthleteCardFacts.comparison).
                    let compared = card.comparison
                    AttributeOctagon(values: compared?.athlete ?? card.evaluation, tint: accent,
                                     standing: compared?.group ?? (card.groupEvaluation.isEmpty ? nil : card.groupEvaluation),
                                     standingColor: Color.black.opacity(0.75),
                                     chineseLabels: w.zh)
                        .frame(height: card.groupEvaluation.isEmpty ? 178 : 160)
                        .frame(maxWidth: .infinity)
                    if !card.groupEvaluation.isEmpty {
                        HStack(spacing: 14) {
                            legendItem(swatch: AnyView(RoundedRectangle(cornerRadius: 2).fill(accent.opacity(0.35))
                                .overlay(RoundedRectangle(cornerRadius: 2).stroke(accent, lineWidth: 1.2))),
                                       card.name)
                            legendItem(swatch: AnyView(Capsule().stroke(Color.black.opacity(0.75),
                                style: StrokeStyle(lineWidth: 1.6, dash: [4, 2])).frame(height: 2)),
                                       w.zh ? "本组平均" : "Group average")
                        }
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    sectionHeader(w.zh ? "训练内容" : "What we worked on")
                    if card.trained.isEmpty {
                        Text(w.zh ? "参加有计划的课程后，这里会显示练了什么。" : "Shows what sessions worked on once they attend planned sessions.")
                            .font(.system(size: 12))
                            .foregroundStyle(AthleteCardStyle.label)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, minHeight: 150)
                    } else {
                        AttributeOctagon(values: card.trained, tint: accent, chineseLabels: w.zh)
                            .frame(height: 178)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            }

            if let workout = card.workout, workout.hasShots {
                // The shot chart is the hero (12 Dec 2026, Luther: "the chart
                // is too small, it should be the hero"): the month is one line.
                Text("\(Text((w.zh ? "本月" : "THIS MONTH")).font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(AthleteCardStyle.label))   \(Text(card.classesExpected > 0 ? "\(card.classesAttended)/\(card.classesExpected)" : "—").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.black)) \(Text(w.zh ? "到课" : "sessions").font(.system(size: 11, weight: .medium)).foregroundStyle(AthleteCardStyle.label))   \(Text("\(workout.shotsThisMonth)").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.black)) \(Text(w.zh ? "出手" : "shots").font(.system(size: 11, weight: .medium)).foregroundStyle(AthleteCardStyle.label))")
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
            } else {
            VStack(spacing: 6) {
                sectionHeader(w.zh ? "本月" : "This month")
                HStack(spacing: 0) {
                    figure(card.classesExpected > 0 ? "\(card.classesAttended)/\(card.classesExpected)" : "—",
                           w.zh ? "到课" : "SESSIONS")
                    Rectangle().fill(AthleteCardStyle.rule).frame(width: 1, height: 34)
                    if let workout = card.workout {
                        figure("\(workout.shotsThisMonth)", w.zh ? "出手" : "SHOTS")
                    } else {
                        figure("\(card.gamesThisMonth)", w.zh ? "比赛" : "GAMES")
                    }
                }
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            }

            // WHAT THEY ARE GOOD AT (1 Dec 2026, Luther: the empty lower half
            // "can automatically say something about the student's actual
            // strength … backed by the data"). SET LIKE PRINT, not like a
            // screen (same day: the first version — a rounded panel with
            // coloured bars — "look[ed] like it's destined for digital UI not
            // a printed card"): a ruled table in the frame's brown, a heavy
            // rule above and below and a hairline between the lines, the
            // strength at the left and its number set large at the right like
            // the front's stats. Two lines; one line of running text when the
            // coach also wrote something, so both fit.
            if !card.strengths.isEmpty {
                // The shot chart takes the room the table had: a private
                // client's strength is one line, as beside a coach's line.
                if card.coachLine.isEmpty && card.workout?.hasShots != true {
                    VStack(spacing: 6) {
                        sectionHeader(w.zh ? "亮点" : "Strengths")
                        VStack(spacing: 0) {
                            let shown = AthleteStrengths.lead(card.strengths)
                            Rectangle().fill(AthleteCardStyle.frame).frame(height: 1.5)
                            ForEach(Array(shown.enumerated()), id: \.element.id) { index, strength in
                                if index > 0 { Rectangle().fill(AthleteCardStyle.frame.opacity(0.35)).frame(height: 0.5) }
                                strengthRow(strength)
                            }
                            Rectangle().fill(AthleteCardStyle.frame).frame(height: 1.5)
                        }
                    }
                    // Its own height, always: sharing the card's height out,
                    // the stack offered this block less than it needs and
                    // the lines shrank to 70 % with room to spare below.
                    .fixedSize(horizontal: false, vertical: true)
                } else if let strength = card.strengths.first,
                          card.workout?.hasShots != true || card.coachLine.isEmpty {
                    Text("\(Text(strength.title).font(.system(size: 12, weight: .heavy)).foregroundStyle(.black))  \(Text(strength.short).font(.system(size: 11, weight: .medium)).foregroundStyle(AthleteCardStyle.label))")
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
            }

            if !card.coachLine.isEmpty { coachWord }
        }
    }

    /// One strength as a line of a printed table: what it is and the fact
    /// behind it at the left, its number large at the right over what the
    /// number counts.
    private func strengthRow(_ strength: AthleteStrengths.Strength) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(strength.title)
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(.black)
                Text(strength.detail)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(AthleteCardStyle.label)
                    .monospacedDigit()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let figure = strength.figure {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(figure)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                        .monospacedDigit()
                    if let label = strength.figureLabel {
                        Text(label)
                            .font(.system(size: 8, weight: .semibold))
                            .tracking(0.6)
                            .foregroundStyle(AthleteCardStyle.label)
                    }
                }
                .lineLimit(1)
                .fixedSize()
            }
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 2)
    }

    private func legendItem(swatch: AnyView, _ label: String) -> some View {
        HStack(spacing: 5) {
            swatch.frame(width: 14, height: 9)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(AthleteCardStyle.label)
                .lineLimit(1)
        }
    }

    /// A centred caps header (no icon).
    private func sectionHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .foregroundStyle(AthleteCardStyle.label)
            .frame(maxWidth: .infinity)
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(.black)
                .monospacedDigit()
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(AthleteCardStyle.label)
        }
        .frame(maxWidth: .infinity)
    }
}

/// A private client's back (12 Dec 2026, Luther: "here the shot chart with
/// the trend"): their shot chart — every session, free throws on the line —
/// then 3PT · 2PT · FT, each with how the latest session stands against the
/// ones before, and the three lines session by session once there are two.
private struct AthleteCardShooting: View {
    let workout: AthleteCardFacts.Workout
    let zh: Bool
    /// The coach's word shares the back: the graph steps aside (the map never
    /// shrinks — it is the back's hero).
    var compact = false
    private typealias Kind = ShootingTrendView.Kind

    var body: some View {
        VStack(spacing: 8) {
            // The back's hero: the whole width of the card.
            ShotChartMap(zones: workout.zones, showCounts: true, forImage: true,
                         freeThrow: workout.freeThrows, chineseLabels: zh)
                .frame(maxWidth: .infinity)
            VStack(spacing: 2) {
                HStack(spacing: 6) {
                    ForEach(Kind.allCases) { figure($0) }
                }
                if workout.trend.count >= 2 && !compact { chart }
            }
        }
    }

    private var kinds: [Kind] { Kind.allCases.filter { k in workout.trend.contains { k.value($0) != nil } } }

    private var chart: some View {
        Chart {
            ForEach(kinds) { kind in
                ForEach(Array(workout.trend.enumerated()), id: \.offset) { i, p in
                    if let v = kind.value(p) {
                        LineMark(x: .value("Session", i), y: .value("%", v.share),
                                 series: .value("Kind", kind.rawValue))
                            .interpolationMethod(.monotone)
                            .foregroundStyle(kind.colour)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        PointMark(x: .value("Session", i), y: .value("%", v.share))
                            .foregroundStyle(kind.colour)
                            .symbolSize(i == workout.trend.count - 1 ? 28 : 12)
                    }
                }
            }
        }
        .chartYScale(domain: 0...1)
        .chartXScale(domain: -0.3...(Double(workout.trend.count - 1) + 0.3))
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: [0, 0.5, 1]) { v in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3])).foregroundStyle(Color.black.opacity(0.25))
                AxisValueLabel {
                    if let d = v.as(Double.self) {
                        Text("\(Int(d * 100))%").font(.system(size: 8, weight: .medium)).foregroundStyle(AthleteCardStyle.label)
                    }
                }
            }
        }
        .frame(height: 44)
    }

    /// The kind's share over every session, ↑/↓ the latest session against
    /// the ones before it.
    private func figure(_ kind: Kind) -> some View {
        let points = workout.trend
        func total(_ list: ArraySlice<ShootingHistory.SessionShooting>) -> ShotZoneValue? {
            let v = list.compactMap(kind.value)
            let att = v.reduce(0) { $0 + $1.attempted }
            return att > 0 ? ShotZoneValue(made: v.reduce(0) { $0 + $1.made }, attempted: att) : nil
        }
        let all = total(points[...])
        let latestIndex = points.lastIndex { kind.value($0) != nil }
        let before = latestIndex.flatMap { total(points[..<$0]) }
        let latest = latestIndex.flatMap { kind.value(points[$0]) }
        let delta: Double? = (latest != nil && before != nil) ? latest!.share - before!.share : nil
        return VStack(spacing: 1) {
            HStack(spacing: 4) {
                Circle().fill(kind.colour).frame(width: 7, height: 7)
                Text(kind.title(chinese: zh))
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(AthleteCardStyle.label)
            }
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(all.map { "\(Int(($0.share * 100).rounded()))%" } ?? "—")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
                    .monospacedDigit()
                if let delta, abs(delta) >= 0.005 {
                    Text((delta > 0 ? "↑" : "↓") + "\(Int((abs(delta) * 100).rounded()))")
                        .font(.system(size: 10, weight: .heavy))
                        .monospacedDigit()
                        .foregroundStyle(delta > 0 ? Color(red: 0.05, green: 0.5, blue: 0.2) : Color(red: 0.75, green: 0.1, blue: 0.1))
                }
            }
            Text(all.map { "\(Int($0.made.rounded()))/\(Int($0.attempted.rounded()))" } ?? " ")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(AthleteCardStyle.label)
                .monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
    }

}

/// Front and back side by side: the image shared on WeChat.
struct AthleteCardSpread: View {
    let card: AthleteCardFacts
    static let gap: CGFloat = 24

    var body: some View {
        HStack(spacing: Self.gap) {
            AthleteCardFront(card: card)
            AthleteCardBack(card: card)
        }
        .padding(Self.gap)
        .background(Color(red: 0.94, green: 0.94, blue: 0.95))
        .environment(\.colorScheme, .light)
    }
}

/// The card IN the app (the quick peep): the very two sides that are shared
/// and printed, tap to flip (17 Nov 2026, Luther: "make the in app card match
/// what is going to be exported"). Scaled down when the space is narrower
/// than the card.
struct AthleteCardFlip: View {
    @EnvironmentObject var dataManager: DataManager
    let student: Student

    @State private var flipped = false
    @State private var degrees = 0.0
    @State private var available: CGFloat = AthleteCardLayout.size.width

    var body: some View {
        let card = dataManager.athleteCard(for: student)
        let scale = min(1, available / AthleteCardLayout.size.width)
        ZStack {
            AthleteCardFront(card: card)
                .opacity(flipped ? 0 : 1)
                .rotation3DEffect(.degrees(degrees), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            AthleteCardBack(card: card)
                .opacity(flipped ? 1 : 0)
                .rotation3DEffect(.degrees(degrees + 180), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        }
        // The flip's animation is set HERE, on the card, keyed to the turn —
        // not by withAnimation at the tap. The Quick Peep's stage strips
        // animations from everything inside it (so a drag never animates the
        // page's layout), and that took the flip with it (25 Nov 2026).
        .animation(.spring(response: 0.6, dampingFraction: 0.8), value: degrees)
        .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
        .scaleEffect(scale)
        .frame(width: AthleteCardLayout.size.width * scale, height: AthleteCardLayout.size.height * scale)
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { available = max(120, $0) }
        .contentShape(Rectangle())
        .onTapGesture {
            flipped.toggle()
            degrees += 180
        }
        .accessibilityElement()
        .accessibilityLabel(LocalizationManager.shared.currentLanguage == .chinese ? "球员卡，轻点翻面" : "Player card, tap to flip")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("athleteCard.flip")
    }
}

/// Renders the card for sharing and printing, through SwiftUI's ImageRenderer
/// (the old exporter hosted the interactive card in an off-screen controller).
@MainActor
enum AthleteCardRenderer {
    static func image<V: View>(_ view: V, scale: CGFloat) -> PlatformImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        #if canImport(UIKit)
        return renderer.uiImage
        #else
        return renderer.nsImage
        #endif
    }

    /// The WeChat image: front and back side by side.
    static func shareImage(_ card: AthleteCardFacts, scale: CGFloat = 3) -> PlatformImage? {
        image(AthleteCardSpread(card: card), scale: scale)
    }

    // MARK: A4 print sheets

    // EDGE TO EDGE, ONE CUT BETWEEN CARDS (2 Dec 2026, Luther after the first
    // A4 run: "the double bleed lines / marks were not appreciated by the
    // printer employee … cards be one next to the other with one single cut
    // line in between each. maybe try dashed lines that run edge to edge").
    // A4 landscape, EIGHT cards a sheet (4 × 2), the cards touching: five
    // cuts down the sheet and three across. It was a 6 mm gutter (each
    // card's own 3 mm of bleed) and two cuts between neighbours.
    // · BLEED only round the OUTSIDE of the block (and beside an empty
    //   place): between two cards the neighbour is the bleed.
    // · THE SECOND ROW IS PRINTED HEAD DOWN, front and back: the cut between
    //   the rows then runs foot to foot through the same plain stock on both
    //   cards, instead of one card's cream foot against the next one's
    //   coloured header, where a cut half a millimetre off would show.
    // · THE CUT LINES are dashed and run from one edge of the sheet to the
    //   other; on the FRONT they cross the cards (the cutter works from the
    //   front). On the BACK they stop at the cards: a machine never lays the
    //   back exactly behind the front, and a line printed there would land
    //   INSIDE a card.

    /// A4 landscape in points — 297 × 210 mm exactly (841.89 × 595.28).
    static let pageSize = CGSize(width: 297.0 * 72 / 25.4, height: 210.0 * 72 / 25.4)
    /// 2.5 × 3.5 inches — where the card is cut.
    static let printSize = CGSize(width: 180, height: 252)
    /// 3 mm past the outer cut lines.
    static let bleed: CGFloat = 3 * 72 / 25.4
    /// From the sheet's edge to the outer cut lines, at least: the bleed and
    /// room for the sheet's words, inside what an office laser can print.
    static let margin: CGFloat = bleed + 18

    static var columns: Int { Int((pageSize.width - 2 * margin) / printSize.width) }
    static var rows: Int { Int((pageSize.height - 2 * margin) / printSize.height) }
    static var perPage: Int { columns * rows }

    /// The block of cards is CENTRED on the page (27 Nov 2026, Luther: the
    /// printed backs sat "on the opposite end of the back page"), so the card
    /// places are the same on both sides whichever way the sheet is turned.
    static var gridOrigin: CGPoint {
        CGPoint(x: (pageSize.width - CGFloat(columns) * printSize.width) / 2,
                y: (pageSize.height - CGFloat(rows) * printSize.height) / 2)
    }

    /// The row and column card `index` of a page is printed in. The back
    /// takes the place that lies BEHIND its front once the sheet is turned:
    /// across the short edge the columns swap, across the long edge the rows.
    static func cell(index: Int, back: Bool, flip: CardPrint.Flip) -> (row: Int, col: Int) {
        var row = index / columns, col = index % columns
        if back {
            switch flip {
            case .shortEdge: col = columns - 1 - col
            case .longEdge: row = rows - 1 - row
            }
        }
        return (row, col)
    }

    /// Where card `index` of a page is CUT, front or back.
    static func frame(index: Int, back: Bool, flip: CardPrint.Flip) -> CGRect {
        let place = cell(index: index, back: back, flip: flip)
        return CGRect(x: gridOrigin.x + CGFloat(place.col) * printSize.width,
                      y: gridOrigin.y + CGFloat(place.row) * printSize.height,
                      width: printSize.width, height: printSize.height)
    }

    /// Every odd row is printed head down — on the fronts AND the backs,
    /// whichever way the sheet turns: turned on the short edge a back keeps
    /// its row and its front's direction; turned on the long edge it changes
    /// row and is printed the other way up, which is again "odd rows head
    /// down". So the cut card always turns over like a page.
    static func isHeadDown(index: Int, back: Bool, flip: CardPrint.Flip) -> Bool {
        cell(index: index, back: back, flip: flip).row % 2 == 1
    }

    /// The card's whole picture on the page: its cut rectangle and 3 mm
    /// round it. Only the part inside `printedFrame` is printed.
    static func bleedFrame(index: Int, back: Bool, flip: CardPrint.Flip) -> CGRect {
        frame(index: index, back: back, flip: flip).insetBy(dx: -bleed, dy: -bleed)
    }

    /// What is PRINTED for card `index` on a page of `count` cards: its cut
    /// rectangle, and the bleed on every side where no other card touches it.
    static func printedFrame(index: Int, count: Int, back: Bool, flip: CardPrint.Flip) -> CGRect {
        let place = cell(index: index, back: back, flip: flip)
        let taken = Set((0..<count).map { i -> Int in
            let other = cell(index: i, back: back, flip: flip)
            return other.row * columns + other.col
        })
        func free(_ row: Int, _ col: Int) -> Bool {
            row < 0 || col < 0 || row >= rows || col >= columns || !taken.contains(row * columns + col)
        }
        var rect = frame(index: index, back: back, flip: flip)
        if free(place.row, place.col - 1) { rect.origin.x -= bleed; rect.size.width += bleed }
        if free(place.row, place.col + 1) { rect.size.width += bleed }
        if free(place.row - 1, place.col) { rect.origin.y -= bleed; rect.size.height += bleed }
        if free(place.row + 1, place.col) { rect.size.height += bleed }
        return rect
    }

    /// One side as it is printed: square, unframed, with the bleed round it.
    static func printPicture(_ card: AthleteCardFacts, back: Bool, lighten: CardPrint.Lighten = .off) -> PlatformImage? {
        let printScale = printSize.width / AthleteCardLayout.size.width
        let edge = AthleteCardEdge.print(bleed: bleed / printScale)
        let side: AnyView = back ? AnyView(AthleteCardBack(card: card, edge: edge)) : AnyView(AthleteCardFront(card: card, edge: edge))
        // 4× the print size: about 290 dpi on paper.
        return image(side, scale: 4 * printScale).map { lighten.applied(to: $0) }
    }

    /// Fronts on one page, backs on the next, each back behind its own front
    /// when printed double-sided the way `flip` says. `backShift` (in
    /// millimetres, right and down as the back page is looked at) moves
    /// everything on the back pages, to take out a machine's own shift.
    static func printSheet(_ cards: [AthleteCardFacts], flip: CardPrint.Flip = CardPrint.flip,
                           lighten: CardPrint.Lighten = CardPrint.lighten,
                           guide: CardPrint.CutGuide = CardPrint.cutGuide,
                           backShift: CGSize = CardPrint.backShift,
                           chinese: Bool = AreaLanguage.isChinese(.playerCard)) -> Data? {
        guard !cards.isEmpty else { return nil }
        let sheets = (cards.count + perPage - 1) / perPage
        // Each sheet is two pages: its fronts, then its backs.
        func page(_ n: Int, _ cg: CGContext) {
            let start = (n / 2) * perPage
            let back = n % 2 == 1
            let batch = Array(cards[start..<min(start + perPage, cards.count)])
            cg.saveGState()
            if back { cg.translateBy(x: backShift.width * 72 / 25.4, y: backShift.height * 72 / 25.4) }
            for (i, card) in batch.enumerated() {
                guard let picture = printPicture(card, back: back, lighten: lighten) else { continue }
                let whole = bleedFrame(index: i, back: back, flip: flip)
                cg.saveGState()
                cg.clip(to: printedFrame(index: i, count: batch.count, back: back, flip: flip))
                if isHeadDown(index: i, back: back, flip: flip) {
                    cg.translateBy(x: whole.midX, y: whole.midY)
                    cg.rotate(by: .pi)
                    PrintDrawing.image(picture, in: CGRect(x: -whole.width / 2, y: -whole.height / 2,
                                                           width: whole.width, height: whole.height))
                } else {
                    PrintDrawing.image(picture, in: whole)
                }
                cg.restoreGState()
            }
            cutGuides(in: cg, count: batch.count, back: back, flip: flip, guide: guide)
            pageFurniture(in: cg, back: back, sheet: start / perPage + 1, of: sheets, flip: flip,
                          guide: guide, backShift: back ? backShift : .zero,
                          preset: batch.compactMap(\.ratingPreset).first, chinese: chinese)
            cg.restoreGState()
        }
        #if canImport(UIKit)
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize))
        return renderer.pdfData { context in
            for n in 0..<(sheets * 2) {
                context.beginPage()
                page(n, context.cgContext)
            }
        }
        #else
        return MacPDFPages.data(size: pageSize, count: sheets * 2, draw: page)
        #endif
    }

    /// Every cut of a page of `count` cards: the edges of the places that
    /// hold a card, each ONCE — neighbours share theirs. A full sheet has
    /// five down and three across; the back's are the front's, mirrored.
    static func cutLines(count: Int? = nil, back: Bool = false, flip: CardPrint.Flip = .shortEdge) -> (x: [CGFloat], y: [CGFloat]) {
        let count = count ?? perPage
        var xs: [CGFloat] = [], ys: [CGFloat] = []
        func add(_ value: CGFloat, to list: inout [CGFloat]) {
            if !list.contains(where: { abs($0 - value) < 0.01 }) { list.append(value) }
        }
        for index in 0..<min(count, perPage) {
            let rect = frame(index: index, back: back, flip: flip)
            add(rect.minX, to: &xs); add(rect.maxX, to: &xs)
            add(rect.minY, to: &ys); add(rect.maxY, to: &ys)
        }
        return (xs.sorted(), ys.sorted())
    }

    /// The outer edge of everything printed for a full sheet's cards.
    static var inkBounds: CGRect {
        CGRect(x: gridOrigin.x, y: gridOrigin.y, width: CGFloat(columns) * printSize.width,
               height: CGFloat(rows) * printSize.height).insetBy(dx: -bleed, dy: -bleed)
    }

    /// The four crosses for checking the two sides against the light: in
    /// the sheet's corners, clear of every cut line, and the same places
    /// whichever way the sheet is turned over.
    static var registrationCrosses: [CGPoint] {
        let x: CGFloat = 30, y: CGFloat = 22
        return [CGPoint(x: x, y: y), CGPoint(x: pageSize.width - x, y: y),
                CGPoint(x: x, y: pageSize.height - y), CGPoint(x: pageSize.width - x, y: pageSize.height - y)]
    }

    /// The dashed cut lines, from one edge of the sheet to the other. Over
    /// the cards only on the front and only when the coach wants them
    /// there; otherwise they stop at the printed block.
    private static func cutGuides(in context: CGContext, count: Int, back: Bool, flip: CardPrint.Flip, guide: CardPrint.CutGuide) {
        let lines = cutLines(count: count, back: back, flip: flip)
        let printed = (0..<count).map { printedFrame(index: $0, count: count, back: back, flip: flip) }
        let page = CGRect(origin: .zero, size: pageSize)
        let overCards = guide == .dashed && !back
        func path() -> CGMutablePath {
            let path = CGMutablePath()
            for x in lines.x { path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: page.height)) }
            for y in lines.y { path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: page.width, y: y)) }
            return path
        }
        context.saveGState()
        context.setLineWidth(0.4)
        if overCards {
            // White in the gaps of the black dashes, on the cards only: the
            // line is seen on the dark header as well as on the pale stock.
            context.saveGState()
            context.clip(to: printed)
            context.setStrokeColor(PlatformColor.white.cgColor)
            context.setLineDash(phase: 4, lengths: [4, 4])
            context.addPath(path())
            context.strokePath()
            context.restoreGState()
        } else {
            // Everywhere but on the cards — one card at a time: taken out
            // together, two neighbours' overlap (exactly where the cut line
            // runs) would count as outside again.
            for rect in printed {
                context.addRect(page)
                context.addRect(rect.insetBy(dx: -markGap, dy: -markGap))
                context.clip(using: .evenOdd)
            }
        }
        context.setStrokeColor(PlatformColor.black.cgColor)
        context.setLineDash(phase: 0, lengths: [4, 4])
        context.addPath(path())
        context.strokePath()
        context.restoreGState()
    }
    /// Between the printed block and where a cut line starts, off the cards.
    static let markGap: CGFloat = 3

    /// The words and marks in the margins, each between two cut lines: over
    /// the first card which side and sheet it is, over the last a 50 mm
    /// rule to check the sheet was not scaled, under the cards how to print
    /// and cut it, and in the corners four crosses for the light.
    private static func pageFurniture(in cg: CGContext, back: Bool, sheet: Int, of sheets: Int,
                                      flip: CardPrint.Flip, guide: CardPrint.CutGuide, backShift: CGSize,
                                      preset: SkillBlend.Preset? = nil, chinese zh: Bool) {
        let grey = PlatformColor(white: 0.3, alpha: 1)
        let ink = inkBounds
        let top = ink.minY - 16, bottom = ink.maxY + 6
        func column(_ col: Int) -> CGFloat { gridOrigin.x + CGFloat(col) * printSize.width + 5 }
        /// One line that stays between its column's two cut lines.
        func write(_ text: String, column col: Int, y: CGFloat) {
            var size: CGFloat = 6.5
            var attributes: [NSAttributedString.Key: Any] = [.font: PlatformFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: grey]
            while size > 4.5, (text as NSString).size(withAttributes: attributes).width > printSize.width - 10 {
                size -= 0.25
                attributes[.font] = PlatformFont.systemFont(ofSize: size, weight: .semibold)
            }
            (text as NSString).draw(at: CGPoint(x: column(col), y: y), withAttributes: attributes)
        }
        let side = back ? (zh ? "背面" : "BACK") : (zh ? "正面" : "FRONT")
        write(zh ? "\(side) · 第 \(sheet)/\(sheets) 张 · Hoopsidian 球员卡" : "\(side) · sheet \(sheet) of \(sheets) · Hoopsidian player cards",
              column: 0, y: top)
        for (col, line) in CardPrint.sheetLines(flip: flip, guide: guide, chinese: zh).enumerated() {
            write(line, column: col, y: bottom)
        }
        // A moved back says so, so a remembered setting is never silent.
        let moves = [(backShift.width, true), (backShift.height, false)].filter { abs($0.0) >= CardPrint.shiftStep / 2 }
            .map { CardPrint.shiftWords(Double($0.0), horizontal: $0.1, chinese: zh) }
        if !moves.isEmpty {
            write((zh ? "背面已移动：" : "Backs moved: ") + moves.joined(separator: zh ? "，" : ", "), column: 1, y: top)
        }
        // Which rating preset the skill graphs were read under.
        if let preset {
            write((zh ? "评定方式：" : "Rating preset: ") + preset.title(chinese: zh), column: 2, y: top)
        }

        cg.saveGState()
        cg.setStrokeColor(grey.cgColor)
        cg.setLineWidth(0.4)
        // Held to the light, the four crosses of the two sides must sit on
        // each other.
        for centre in registrationCrosses {
            cg.move(to: CGPoint(x: centre.x - 5, y: centre.y)); cg.addLine(to: CGPoint(x: centre.x + 5, y: centre.y))
            cg.move(to: CGPoint(x: centre.x, y: centre.y - 5)); cg.addLine(to: CGPoint(x: centre.x, y: centre.y + 5))
            cg.strokePath()
            cg.strokeEllipse(in: CGRect(x: centre.x - 2.5, y: centre.y - 2.5, width: 5, height: 5))
        }
        // 50 mm, to be measured: shorter or longer and the sheet was scaled.
        let rule = scaleRule
        cg.move(to: rule.start); cg.addLine(to: rule.end)
        for x in [rule.start.x, rule.end.x] {
            cg.move(to: CGPoint(x: x, y: rule.start.y - 3)); cg.addLine(to: CGPoint(x: x, y: rule.start.y + 3))
        }
        cg.strokePath()
        cg.restoreGState()
        let label = zh ? "这条线应为 50 毫米" : "This line is 50 mm"
        (label as NSString).draw(at: CGPoint(x: rule.start.x + 4, y: rule.start.y - 10),
                                 withAttributes: [.font: PlatformFont.systemFont(ofSize: 6, weight: .semibold), .foregroundColor: grey])

        // The print shop's check, on the front only: eleven greys from white
        // to black (each step must be told from the next) and six colours.
        guard !back else { return }
        let patch: CGFloat = 8, y = bottom
        let start = column(columns - 1)
        var x = start
        for step in 0...10 {
            cg.setFillColor(PlatformColor(white: 1 - CGFloat(step) / 10, alpha: 1).cgColor)
            cg.fill(CGRect(x: x, y: y, width: patch, height: patch))
            x += patch
        }
        cg.setStrokeColor(PlatformColor(white: 0.6, alpha: 1).cgColor)
        cg.setLineWidth(0.3)
        cg.stroke(CGRect(x: start, y: y, width: patch * 11, height: patch))
        x += 6
        for colour in [PlatformColor.red, .green, .blue, .cyan, .magenta, .yellow] {
            cg.setFillColor(colour.cgColor)
            cg.fill(CGRect(x: x, y: y, width: patch, height: patch))
            x += patch
        }
    }

    /// A line exactly 50 mm long over the last column, on both sides.
    static var scaleRule: (start: CGPoint, end: CGPoint) {
        let x = gridOrigin.x + CGFloat(columns - 1) * printSize.width + 18
        let y = inkBounds.minY - 9
        return (CGPoint(x: x, y: y), CGPoint(x: x + 50 * 72 / 25.4, y: y))
    }
}

/// HOW THE CARD SHEETS ARE PRINTED (A4 since 1 Dec 2026; they were A3) (27 Nov 2026, Luther: the backs came
/// out off their fronts and the colours "absolutely dark" — "add
/// instructions for printing quality and colour calibrating so this process
/// isn't a headache"). Two device settings and the words for the print shop.
enum CardPrint {
    /// Which way the print shop's machine turns the sheet over.
    enum Flip: String, CaseIterable, Identifiable {
        /// Across the short edge — the usual choice for a landscape sheet.
        case shortEdge
        case longEdge
        var id: String { rawValue }
        func title(chinese zh: Bool) -> String {
            switch self {
            case .shortEdge: zh ? "短边翻转" : "Short edge"
            case .longEdge: zh ? "长边翻转" : "Long edge"
            }
        }
    }

    /// Lifts the cards for a printer that prints dark.
    enum Lighten: String, CaseIterable, Identifiable {
        case off, some, more
        var id: String { rawValue }
        /// Gamma below 1 lifts the mid-tones and leaves black and white alone.
        var gamma: Double {
            switch self {
            case .off: 1
            case .some: 0.85
            case .more: 0.72
            }
        }
        func title(chinese zh: Bool) -> String {
            switch self {
            case .off: zh ? "不调整" : "As it is"
            case .some: zh ? "稍亮" : "A little lighter"
            case .more: zh ? "更亮" : "Lighter"
            }
        }
        func applied(to image: PlatformImage) -> PlatformImage {
            #if canImport(UIKit)
            guard self != .off, let input = CIImage(image: image),
                  let filter = CIFilter(name: "CIGammaAdjust") else { return image }
            #else
            guard self != .off, let bitmap = image.bitmap,
                  let filter = CIFilter(name: "CIGammaAdjust") else { return image }
            let input = CIImage(cgImage: bitmap)
            #endif
            filter.setValue(input, forKey: kCIInputImageKey)
            filter.setValue(gamma, forKey: "inputPower")
            guard let output = filter.outputImage,
                  let cg = CIContext().createCGImage(output, from: input.extent) else { return image }
            #if canImport(UIKit)
            return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
            #else
            return NSImage(cgImage: cg, size: image.size)
            #endif
        }
    }

    static var flip: Flip {
        get { Flip(rawValue: UserDefaults.standard.string(forKey: "cards.print.flip") ?? "") ?? .shortEdge }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "cards.print.flip") }
    }
    static var lighten: Lighten {
        get { Lighten(rawValue: UserDefaults.standard.string(forKey: "cards.print.lighten") ?? "") ?? .off }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "cards.print.lighten") }
    }

    /// How the cut lines are shown (2 Dec 2026, the print shop: one cut line
    /// between cards; Luther: "maybe try dashed lines that run edge to edge").
    enum CutGuide: String, CaseIterable, Identifiable {
        /// Dashed lines from one edge of the sheet to the other, across the
        /// fronts. (Never across the backs: a back is always printed a
        /// little off its front, so a line there would land inside a card.)
        case dashed
        /// The same lines in the margins only, nothing printed on a card.
        case marks
        var id: String { rawValue }
        func title(chinese zh: Bool) -> String {
            switch self {
            case .dashed: zh ? "虚线贯穿整张" : "Dashed, across the sheet"
            case .marks: zh ? "只在页边" : "In the margins only"
            }
        }
    }
    static var cutGuide: CutGuide {
        get { CutGuide(rawValue: UserDefaults.standard.string(forKey: "cards.print.cutGuide") ?? "") ?? .dashed }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "cards.print.cutGuide") }
    }

    // MOVE THE BACKS (2 Dec 2026, Luther after the A4 run: "there was still
    // a bit of an offset between front and back. check accurate a4
    // measurements"). The page IS A4 to the hundredth of a point and every
    // back's place is its front's, mirrored about the sheet's middle — what
    // is left is the MACHINE: no duplex printer lays the second side exactly
    // behind the first, and each is off by much the same amount every time.
    // So the coach measures it once at the corner crosses and the app prints
    // the backs that far the other way.

    /// How far everything on the back pages is moved, in millimetres: right
    /// (+) or left, down (+) or up, as the BACK page is looked at.
    static var backShift: CGSize {
        get {
            CGSize(width: clampedShift(UserDefaults.standard.double(forKey: "cards.print.backShiftX")),
                   height: clampedShift(UserDefaults.standard.double(forKey: "cards.print.backShiftY")))
        }
        set {
            UserDefaults.standard.set(clampedShift(newValue.width), forKey: "cards.print.backShiftX")
            UserDefaults.standard.set(clampedShift(newValue.height), forKey: "cards.print.backShiftY")
        }
    }
    static let shiftStep = 0.5
    static let maxShift = 5.0
    /// To the half millimetre, never past what a sheet could need.
    static func clampedShift(_ mm: Double) -> Double {
        min(maxShift, max(-maxShift, (mm / shiftStep).rounded() * shiftStep))
    }
    /// "1.5 mm right" / "0.5 mm up" / "Not moved".
    static func shiftWords(_ mm: Double, horizontal: Bool, chinese zh: Bool) -> String {
        guard abs(mm) >= shiftStep / 2 else { return zh ? "不移动" : "Not moved" }
        let amount = String(format: "%.1f", abs(mm))
        let way = horizontal ? (mm > 0 ? (zh ? "向右" : "right") : (zh ? "向左" : "left"))
                             : (mm > 0 ? (zh ? "向下" : "down") : (zh ? "向上" : "up"))
        return zh ? "\(way) \(amount) 毫米" : "\(amount) mm \(way)"
    }

    // WHO GETS A CARD (1 Dec 2026, Luther, on the class print setup: "let me
    // select things like: only print for student that have game data, or
    // that attended at least a session this month, or a couple more option
    // relevant to convenience when printing"). Four conditions the coach can
    // switch on — an athlete must meet EVERY one that is on —, then names
    // unticked by hand, then how many copies of each. The conditions are
    // remembered on the device (the sheet always shows what is on and how
    // many cards that leaves, so a remembered condition is never silent); a
    // hand-picked list and the copies are for that one print.

    /// A condition an athlete must meet to get a card.
    enum Only: String, CaseIterable, Identifiable {
        /// Has played a game — the front's numbers are not dashes.
        case playedGame
        /// Present at one class or more in the card's month.
        case attended
        /// Has a profile photo (else the card shows an initial).
        case hasPhoto
        /// Rated by the coach — the back has the octagon against the group.
        case evaluated
        var id: String { rawValue }

        func passes(_ card: AthleteCardFacts) -> Bool {
            switch self {
            case .playedGame: card.gamesPlayed > 0
            case .attended: card.classesAttended > 0
            case .hasPhoto: card.photo != nil
            case .evaluated: !card.evaluation.isEmpty
            }
        }
        /// "Played a game" — `month` is the card's month in words.
        func title(month: String, chinese zh: Bool) -> String {
            switch self {
            case .playedGame: zh ? "打过比赛（有比赛数据）" : "Have played a game"
            case .attended: zh ? "\(month)至少到课一次" : "Came to a session in \(month)"
            case .hasPhoto: zh ? "有头像照片" : "Have a photo"
            case .evaluated: zh ? "教练已评估技能" : "Have been evaluated"
            }
        }
        /// Why an athlete is left out, beside their name.
        func reason(month: String, chinese zh: Bool) -> String {
            switch self {
            case .playedGame: zh ? "没有比赛数据" : "No games yet"
            case .attended: zh ? "\(month)没有到课" : "Not at a session in \(month)"
            case .hasPhoto: zh ? "没有照片" : "No photo"
            case .evaluated: zh ? "尚未评估" : "Not evaluated"
            }
        }
    }

    /// The conditions switched on, remembered on this device.
    static var only: Set<Only> {
        get { Set((UserDefaults.standard.stringArray(forKey: "cards.print.only") ?? []).compactMap(Only.init(rawValue:))) }
        set { UserDefaults.standard.set(newValue.map(\.rawValue).sorted(), forKey: "cards.print.only") }
    }

    /// The first condition (in the list's order) an athlete fails; nil when
    /// they meet every one that is on.
    static func leftOut(_ card: AthleteCardFacts, by only: Set<Only>) -> Only? {
        Only.allCases.first { only.contains($0) && !$0.passes(card) }
    }

    /// Who is printed and how many times.
    struct Selection: Equatable {
        /// The athletes to print.
        var ids: Set<UUID>
        var copies = 1
        /// The month the sheet's cards are for (nil = by the date).
        var month: Date? = nil
        /// What every back on the sheet shows — one for the whole sheet: a
        /// class where some backs say "top 15%" and others not is a
        /// comparison in itself.
        var back: CardBackStyle = .current

        static func everyone(_ cards: [AthleteCardFacts]) -> Selection { Selection(ids: Set(cards.map(\.studentId))) }

        /// Those who meet the conditions and were not unticked by hand.
        static func make(cards: [AthleteCardFacts], only: Set<Only>, unticked: Set<UUID>, copies: Int) -> Selection {
            let ids = cards.filter { leftOut($0, by: only) == nil && !unticked.contains($0.studentId) }.map(\.studentId)
            return Selection(ids: Set(ids), copies: min(maxCopies, max(1, copies)))
        }

        /// The cards to lay out, in the order given, each athlete's copies
        /// side by side.
        func apply(to cards: [AthleteCardFacts]) -> [AthleteCardFacts] {
            cards.filter { ids.contains($0.studentId) }.flatMap { Array(repeating: $0, count: max(1, copies)) }
        }
        /// How many cards that is.
        var cardCount: Int { ids.count * max(1, copies) }
    }
    static let maxCopies = 4

    /// The three short lines printed under the cards, one a column.
    static func sheetLines(flip: Flip, guide: CutGuide = .dashed, chinese zh: Bool) -> [String] {
        let cut = guide == .dashed ? (zh ? "沿每条虚线直切一刀" : "One straight cut along each dashed line")
                                   : (zh ? "对准页边的虚线，每条直切一刀" : "One straight cut at each dashed mark")
        return zh ? ["A4 横向 · 实际大小 100%（不要“适合页面”）", "双面打印 · \(flip.title(chinese: true))", cut]
                  : ["A4 landscape · actual size 100 %, never “fit to page”",
                     "Double-sided · flip on the \(flip.title(chinese: false).lowercased())", cut]
    }

    /// The full instructions, to read in the app and to send with the file.
    static func instructions(flip: Flip, chinese zh: Bool) -> [String] {
        zh ? [
            "纸张：A4，横向，每张 8 张卡。250–300 克铜版纸或哑粉纸（普通 80 克纸会透、会软）。",
            "大小：实际大小 / 100%。不要选“适合页面”或“缩放以适合”。每张纸右上方有一条线，量出来应当正好 50 毫米——不是 50 毫米就说明被缩放了。",
            "双面：双面打印，\(flip.title(chinese: true))。每张背面正好在自己正面的背后。如果打印店的机器只能另一种翻法，在这里改成另一种再导出。",
            "先打一张：对着光看，四个角上的十字正反面应当重合。每次都偏同样的距离，是机器本身的偏移：量一下偏多少，在这里的“移动背面”里填上，再导出。",
            "裁切：卡片一张挨一张，两张之间只有一条裁切线。沿每条虚线直切一刀（切到底）：竖 5 刀，横 3 刀。成品 63.5 × 88.9 毫米，直角。",
            "下面一排是倒着印的，这是有意的：两排之间那一刀切在两张卡同样的浅色底上，切偏一点也看不出来。",
            "出血：整版四周超出裁切线 3 毫米；卡片没有边框。背面四周都是同一种底色，所以背面略有偏移时，只是内容稍微偏一点，不会露出别的颜色。",
            "颜色：文件是 sRGB。请用彩色、照片/图像模式打印，关闭“省墨”“鲜艳”“自动增强”。",
            "偏暗时：看正面右下角的灰阶条——11 级应每级都能分清。最深的几级糊在一起，说明机器偏深：请店家调低浓度（密度），或在这里选“稍亮 / 更亮”重新导出。",
        ] : [
            "Paper: A4, landscape, eight cards a sheet. 250–300 gsm coated or matte card (plain 80 gsm paper shows through and goes limp).",
            "Size: actual size / 100 %. Never “fit to page” or “scale to fit”. The line at the top right of every sheet must measure exactly 50 mm — if it does not, the sheet was scaled.",
            "Two sides: double-sided, flip on the \(flip.title(chinese: false).lowercased()). Each back lies exactly behind its own front. If the shop’s machine can only turn the other way, change it here and export again.",
            "One sheet first: hold it to the light. The crosses in the four corners must sit on each other, front and back. If they are off by the same amount every time, that is the machine’s own shift: measure it, enter it under “Move the backs” here, and export again.",
            "Cutting: the cards sit edge to edge with ONE cut line between them. One straight cut along each dashed line, right across the sheet: five down, three across. A finished card is 63.5 × 88.9 mm (2.5 × 3.5 in), square corners.",
            "The bottom row is printed head down on purpose: the cut between the two rows then runs through the same pale stock on both cards, so a cut that lands slightly off does not show.",
            "Bleed: the block of cards runs 3 mm past its outer cut lines, and the cards have no border. The backs are the same plain colour on every edge, so a back that sits slightly off only moves its content a little — no other colour shows.",
            "Colour: the file is sRGB. Print in colour, photo / image mode, with “toner save”, “vivid” and “auto enhance” off.",
            "If it comes out dark: look at the grey bar at the bottom right of the fronts — all 11 steps should be told apart. If the darkest ones merge, the machine prints heavy: ask the shop to lower the density, or choose “A little lighter / Lighter” here and export again.",
        ]
    }
}
