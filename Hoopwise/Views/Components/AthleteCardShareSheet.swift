import SwiftUI
import ImageIO

/// What fills the background of a cut-out photo on a shared or printed card
/// (20 Nov 2026, Luther: the level colour is shown in the app; before sharing
/// or printing the coach chooses to keep it or pick one colour).
enum CardBackdrop: Equatable {
    /// Each athlete's skill level colour (in the card's program).
    case level
    /// One colour for every card.
    case color(String)
}

extension DataManager {
    /// The athlete's card for this month (Services/AthleteCardFacts.swift).
    /// `levelProgram` = the group whose level colours the photo (nil = their
    /// primary program). `shared` = the card leaves the app (share image, A4):
    /// the athlete's drawn face stands in for the photo where they chose it
    /// (DrawnFacePlace .cardShared, else .cardInApp).
    func athleteCard(for original: Student, coachLine: String = "", backdrop: CardBackdrop = .level,
                     levelProgram: UUID? = nil, now: Date = Date(),
                     period: AthleteCardFacts.Period = .live,
                     blend: SkillBlend.ClassBlend? = nil, shared: Bool = false) -> AthleteCardFacts {
        let student = withStoredFace(original).showingDrawnFace(in: shared ? .cardShared : .cardInApp)
        // The athlete's own organization's name and logo (ORGANIZATIONS.md).
        let organization = organizationScope.of(student)
        let academy = ProgramGuideStore.academyName(for: organization).trimmingCharacters(in: .whitespacesAndNewlines)
        let backdropHex: String
        switch backdrop {
        case .level: backdropHex = photoBackdropHex(for: student.id, program: levelProgram)
        case .color(let hex): backdropHex = hex
        }
        // The class's blend the levels were built from (classBlends), when it
        // covers this athlete — the card is drawn in `body` (profile, Quick
        // Peep), and working the blend out again read every session on every
        // draw: ~97 ms a card at the coach's size, ~39 ms with it (audit).
        let cached = blend ?? AthleteCardFacts.comparisonClass(of: student, in: programs).flatMap { program in
            program.enrolledStudentIds.contains(student.id) ? classBlends[program.id] : nil
        }
        var facts = AthleteCardFacts.make(
            student: student, players: players, programs: programs, sessions: sessionEvents, drills: drills,
            categoryHex: ageCategory(for: student)?.colorHex ?? "#007AFF",
            coach: coach.name, academy: academy, coachLine: coachLine, backdropHex: backdropHex,
            blend: cached, now: now, period: period)
        facts.organizationId = organization
        return facts
    }

    /// The class an athlete's card is compared with (as AthleteCardFacts picks it).
    private func cardProgramId(of student: Student) -> UUID? {
        AthleteCardFacts.comparisonClass(of: student, in: programs)?.id
    }

    /// A class's blended skills (Services/SkillBlend.swift), worked out once
    /// for a whole sheet of cards.
    func skillBlend(for program: Program, now: Date = Date()) -> SkillBlend.ClassBlend {
        SkillBlend.make(members: program.enrolledStudentIds,
                        evaluations: Dictionary(players.map { ($0.studentId, $0.skills) }, uniquingKeysWith: { a, _ in a }),
                        sessions: sessionEvents, now: now)
    }

    /// Cards for everyone a session expects, plus anyone marked at it — the
    /// roster the session page shows (its stored roster is often empty and
    /// the program's enrolment stands in).
    /// A sheet's cards are all ONE month: the one chosen, else the month just
    /// ended through the 7th.
    func athleteCards(forSession session: SessionEvent, backdrop: CardBackdrop = .level,
                      month: Date? = nil) -> [AthleteCardFacts] {
        var ids = AttendanceMath.expectedIds(of: session, programs: programs)
        for id in session.actualAttendeeIds + session.excusedAbsences + session.unexcusedAbsences where !ids.contains(id) {
            ids.append(id)
        }
        return ids.compactMap { id in students.first { $0.id == id } }
            .sorted { $0.primaryDisplayName < $1.primaryDisplayName }
            .map { athleteCard(for: $0, backdrop: backdrop, levelProgram: session.programId,
                               period: month.map { .month($0) } ?? .byDate, shared: true) }
    }

    /// Cards for a program's enrolled athletes.
    func athleteCards(forProgram program: Program, backdrop: CardBackdrop = .level,
                      month: Date? = nil) -> [AthleteCardFacts] {
        let blend = skillBlend(for: program)
        return program.enrolledStudentIds.compactMap { id in students.first { $0.id == id } }
            .sorted { $0.primaryDisplayName < $1.primaryDisplayName }
            // The class's blend only for cards whose class this is (an
            // athlete whose own class is another one is compared there).
            .map { student in
                athleteCard(for: student, backdrop: backdrop, levelProgram: program.id,
                            period: month.map { .month($0) } ?? .byDate,
                            blend: cardProgramId(of: student) == program.id ? blend : nil, shared: true)
            }
    }
}

/// Share an athlete's card: the card as it will be sent (front and back), a
/// line from the coach, then Share image (WeChat) or an A4 print sheet.
struct AthleteCardShareSheet: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let student: Student

    @State private var showingPrintOptions = false
    @State private var coachLine = ""
    @State private var backdrop: CardBackdrop = .level
    @State private var shareItems: [Any]?
    @State private var working = false
    @State private var problem: String?

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    /// The month chosen here; nil = the month the card in the app shows.
    @State private var month: Date?
    private var card: AthleteCardFacts {
        dataManager.athleteCard(for: student, coachLine: coachLine, backdrop: backdrop,
                                period: month.map { .month($0) } ?? .live, shared: true)
    }
    /// Only a cut-out photo has a background to choose.
    private var photoIsCutOut: Bool { card.backdropHex != nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    preview
                    CardMonthPicker(month: Binding(get: { month ?? card.month }, set: { month = $0 }))
                        .frame(maxWidth: 620)
                    if photoIsCutOut {
                        CardBackdropPicker(backdrop: $backdrop,
                                           levelHex: dataManager.photoBackdropHex(for: student.id))
                            .frame(maxWidth: 620)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(isChinese ? "教练寄语（可选）" : "A word from the coach (optional)")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                        TextField(isChinese ? "例如：这个月传球进步很大！" : "e.g. Big step forward with passing this month!",
                                  text: $coachLine, axis: .vertical)
                            .lineLimit(1...3)
                            .padding(12)
                            .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .accessibilityIdentifier("athleteCard.coachLine")
                    }
                    .frame(maxWidth: 620)
                    VStack(spacing: 10) {
                        Button(action: shareImage) {
                            Label(isChinese ? "分享图片" : "Share image", systemImage: "square.and.arrow.up")
                                .font(.body.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.glassProminent)
                        .accessibilityIdentifier("athleteCard.shareImage")
                        Button(action: printSheet) {
                            Label(isChinese ? "A4 打印页" : "A4 print sheet", systemImage: "printer")
                                .font(.body.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.glass)
                        .accessibilityIdentifier("athleteCard.print")
                    }
                    .frame(maxWidth: 620)
                    .disabled(working)
                    Button { showingPrintOptions = true } label: {
                        Label(isChinese ? "打印设置与给打印店的说明" : "Printing: settings and notes for the print shop",
                              systemImage: "info.circle")
                            .font(.footnote)
                    }
                    .accessibilityIdentifier("athleteCard.printOptions")
                    .sheet(isPresented: $showingPrintOptions) { CardPrintOptionsSheet() }
                    Text(isChinese ? "卡片只显示应用里记录的内容：本月到课、比赛数据和所上课程的训练重点。"
                                   : "The card shows only what the app has recorded: this month's sessions, game stats and what their sessions worked on.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 620)
                }
                .padding(20)
                .frame(maxWidth: .infinity)
            }
            .filmRoomPage()
            .navigationTitle(isChinese ? "球员卡" : "Player card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "完成" : "Done") { dismiss() }
                }
            }
            .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
                if let items = shareItems { ShareSheet(items: items) }
            }
            .alert(isChinese ? "无法生成" : "Couldn't make the card",
                   isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(problem ?? "")
            }
        }
    }

    /// The spread, scaled to the width there is.
    private var preview: some View {
        GeometryReader { proxy in
            let natural = CGSize(width: AthleteCardLayout.size.width * 2 + AthleteCardSpread.gap * 3,
                                 height: AthleteCardLayout.size.height + AthleteCardSpread.gap * 2)
            let scale = min(1, proxy.size.width / natural.width)
            AthleteCardSpread(card: card)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: natural.width * scale, height: natural.height * scale, alignment: .topLeading)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .frame(maxWidth: .infinity)
        }
        .aspectRatio((AthleteCardLayout.size.width * 2 + AthleteCardSpread.gap * 3)
                     / (AthleteCardLayout.size.height + AthleteCardSpread.gap * 2), contentMode: .fit)
        .frame(maxWidth: 900)
        .accessibilityElement()
        .accessibilityLabel(isChinese ? "球员卡预览" : "Player card preview")
        .accessibilityIdentifier("athleteCard.preview")
    }

    private var fileStem: String {
        let month = AthleteCardMonth.label(card.month, chinese: isChinese)
        return "\(student.primaryDisplayName.replacingOccurrences(of: "/", with: "-")) - \(month)"
    }

    private func shareImage() {
        working = true
        defer { working = false }
        guard let image = AthleteCardRenderer.shareImage(card), let data = image.pngData() else {
            problem = isChinese ? "生成图片失败" : "The image could not be made."
            return
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(fileStem).png")
        do {
            try data.write(to: url, options: .atomic)
            shareItems = [url]
        } catch {
            problem = error.localizedDescription
        }
    }

    private func printSheet() {
        working = true
        defer { working = false }
        guard let pdf = AthleteCardRenderer.printSheet([card]) else {
            problem = isChinese ? "生成 PDF 失败" : "The PDF could not be made."
            return
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(fileStem) - A4.pdf")
        do {
            try pdf.write(to: url, options: .atomic)
            shareItems = [url]
        } catch {
            problem = error.localizedDescription
        }
    }
}

enum AthleteCardMonth {
    static func label(_ date: Date, chinese: Bool) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: chinese ? "zh_CN" : "en_US")
        f.dateFormat = chinese ? "yyyy年M月" : "MMMM yyyy"
        return f.string(from: date)
    }
}

/// WHICH MONTH THE CARD IS FOR (3 Dec 2026, Luther): the month just ended or
/// this one. The card in the app moves to this month by itself as soon as the
/// athlete has something in it; a sheet printed for a class is one month for
/// everyone, so the coach says which.
struct CardMonthPicker: View {
    @Binding var month: Date
    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let choices = AthleteCardFacts.monthChoices()
        VStack(alignment: .leading, spacing: 6) {
            Text(isChinese ? "卡片月份" : "Card month")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            Picker("", selection: Binding(
                get: { choices.first { Calendar.current.isDate($0, equalTo: month, toGranularity: .month) } ?? month },
                set: { month = $0 })) {
                ForEach(choices, id: \.self) { date in
                    Text(AthleteCardMonth.label(date, chinese: isChinese)).tag(date)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("cardPrint.month")
            Text(isChinese ? "到课、比赛场次和角上的数字都按这个月。"
                           : "Sessions, games and the corner number are this month's.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Choosing the card background

/// "Keep the level colour, or pick one" — the share sheet's row of swatches.
/// The level colour comes first and is the default; its meaning is never
/// written (the card goes to the child and parents).
struct CardBackdropPicker: View {
    @Binding var backdrop: CardBackdrop
    /// This athlete's level colour (or one per athlete on a print sheet: nil).
    var levelHex: String?

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(isChinese ? "照片背景" : "Photo background")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    Button { backdrop = .level } label: {
                        HStack(spacing: 8) {
                            if let levelHex {
                                Circle().fill(Color(hex: levelHex)).frame(width: 22, height: 22)
                            } else {
                                Image(systemName: "circle.hexagongrid.fill").font(.title3)
                            }
                            Text(isChinese ? "保留水平颜色" : "Keep level colour")
                                .font(.subheadline.weight(.semibold))
                        }
                        .padding(.horizontal, 12).frame(minHeight: 40)
                        .background(Capsule().fill(Color.filmCard))
                        .overlay(Capsule().strokeBorder(backdrop == .level ? Color.accentColor : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(backdrop == .level ? .isSelected : [])
                    .accessibilityIdentifier("cardBackdrop.level")
                    ForEach(PhotoPalette.all, id: \.self) { hex in
                        Button { backdrop = .color(hex) } label: {
                            Circle().fill(Color(hex: hex))
                                .frame(width: 34, height: 34)
                                .padding(3)
                                .overlay(Circle().strokeBorder(backdrop == .color(hex) ? Color.accentColor : .clear, lineWidth: 2.5))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(backdrop == .color(hex) ? .isSelected : [])
                        .accessibilityIdentifier("cardBackdrop.\(hex)")
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }
}

/// How the A4 sheet is printed (27 Nov 2026): which way the shop's machine
/// turns the sheet, a lift for a machine that prints dark, and the
/// instructions for the print shop — to read here and to copy into a message.
struct CardPrintOptions: View {
    @State private var flip = CardPrint.flip
    @State private var lighten = CardPrint.lighten
    @State private var guide = CardPrint.cutGuide
    @State private var shift = CardPrint.backShift
    @State private var copied = false

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    /// The print shop reads the sheet's language.
    private var sheetChinese: Bool { AreaLanguage.isChinese(.playerCard) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(isChinese ? "双面翻转方式" : "The sheet is turned over on its")
                    .font(.subheadline.weight(.semibold))
                Picker("", selection: $flip) {
                    ForEach(CardPrint.Flip.allCases) { Text($0.title(chinese: isChinese)).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("cardPrint.flip")
                Text(isChinese ? "横向 A4 一般选短边翻转。正反面对不上、背面倒过来时，换另一种。"
                               : "Short edge is the usual one for a landscape A4. If the backs come out on the wrong cards or upside down, choose the other.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(isChinese ? "裁切线" : "Cut lines")
                    .font(.subheadline.weight(.semibold))
                Picker("", selection: $guide) {
                    ForEach(CardPrint.CutGuide.allCases) { Text($0.title(chinese: isChinese)).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("cardPrint.cutGuide")
                Text(isChinese ? "卡片一张挨一张，两张之间只切一刀。虚线只印在正面的卡片上；背面的线停在卡片外。"
                               : "The cards sit edge to edge, with one cut between them. The dashed lines cross the cards on the front only; on the back they stop short of the cards.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            CardPrintBackShift(shift: $shift)
            VStack(alignment: .leading, spacing: 6) {
                Text(isChinese ? "打印偏暗时" : "If the print comes out dark")
                    .font(.subheadline.weight(.semibold))
                Picker("", selection: $lighten) {
                    ForEach(CardPrint.Lighten.allCases) { Text($0.title(chinese: isChinese)).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("cardPrint.lighten")
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(isChinese ? "给打印店的说明" : "For the print shop")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button {
                        UIPasteboard.general.string = CardPrint.instructions(flip: flip, chinese: sheetChinese)
                            .enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
                        copied = true
                    } label: {
                        Label(copied ? (isChinese ? "已复制" : "Copied") : (isChinese ? "复制" : "Copy"),
                              systemImage: copied ? "checkmark" : "doc.on.doc")
                            .font(.subheadline)
                    }
                    .accessibilityIdentifier("cardPrint.copy")
                }
                ForEach(Array(CardPrint.instructions(flip: flip, chinese: isChinese).enumerated()), id: \.offset) { i, line in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(i + 1)").font(.caption.weight(.bold)).foregroundStyle(.secondary).frame(width: 14)
                        Text(line).font(.footnote).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("cardPrint.instructions")
        }
        .onChange(of: flip) { _, value in CardPrint.flip = value; copied = false }
        .onChange(of: lighten) { _, value in CardPrint.lighten = value }
        .onChange(of: guide) { _, value in CardPrint.cutGuide = value }
        .onChange(of: shift) { _, value in CardPrint.backShift = value }
    }
}

/// MOVE THE BACKS: takes out the print shop machine's own front-to-back
/// shift (see `CardPrint.backShift`). Two rows of arrows in half
/// millimetres; drawn without system controls so a test can render it.
struct CardPrintBackShift: View {
    @Binding var shift: CGSize
    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(isChinese ? "移动背面" : "Move the backs")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if shift != .zero {
                    Button(isChinese ? "归零" : "Reset") { shift = .zero }
                        .font(.subheadline)
                        .accessibilityIdentifier("cardPrint.shift.reset")
                }
            }
            row(horizontal: true)
            row(horizontal: false)
            Text(isChinese
                 ? "没有哪台机器能把背面正好印在正面的背后，而且每次偏的距离差不多。先打一张，背面朝自己、对着光看四角的十字：背面的十字在正面十字的左边多少，就把背面向右移多少（上下同理）。只记在这台设备上。"
                 : "No machine prints the back exactly behind the front, and each is off by much the same amount every time. Print one sheet and hold it to the light with the BACK facing you: if the back’s corner crosses sit left of the front’s, move the backs right by that much (the same for up and down). Remembered on this device.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("cardPrint.shift")
    }

    private func row(horizontal: Bool) -> some View {
        let value = Double(horizontal ? shift.width : shift.height)
        let key = horizontal ? "x" : "y"
        func move(_ by: Double) {
            let next = CardPrint.clampedShift(value + by)
            if horizontal { shift.width = next } else { shift.height = next }
        }
        return HStack(spacing: 10) {
            Text(horizontal ? (isChinese ? "左右" : "Sideways") : (isChinese ? "上下" : "Up or down"))
                .font(.subheadline)
            Spacer()
            arrow(horizontal ? "arrow.left" : "arrow.up", disabled: value <= -CardPrint.maxShift) { move(-CardPrint.shiftStep) }
                .accessibilityIdentifier("cardPrint.shift.\(key).less")
            Text(CardPrint.shiftWords(value, horizontal: horizontal, chinese: isChinese))
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(abs(value) < 0.01 ? Color.secondary : Color.primary)
                .frame(minWidth: 104)
                .accessibilityIdentifier("cardPrint.shift.\(key)")
            arrow(horizontal ? "arrow.right" : "arrow.down", disabled: value >= CardPrint.maxShift) { move(CardPrint.shiftStep) }
                .accessibilityIdentifier("cardPrint.shift.\(key).more")
        }
    }

    private func arrow(_ symbol: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .frame(width: 40, height: 34)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1)
    }
}

/// The print options on their own, from the single card's share sheet.
struct CardPrintOptionsSheet: View {
    @Environment(\.dismiss) private var dismiss
    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        NavigationStack {
            ScrollView {
                CardPrintOptions().padding(20)
            }
            .navigationTitle(isChinese ? "打印设置" : "Printing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "完成" : "Done") { dismiss() }
                }
            }
        }
    }
}

/// THE PRINT SETUP for a class's or a program's cards: who gets a card, what
/// goes behind the cut-out photos, and how the sheet is printed.
struct CardBackdropSheet: View {
    @Environment(\.dismiss) private var dismiss
    /// The roster's cards (the session's or the program's), read when the
    /// sheet opens — what the "who" choices count.
    let cards: (Date) -> [AthleteCardFacts]
    let onChoose: (CardBackdrop, CardPrint.Selection) -> Void
    /// The month every card on the sheet is for.
    @State private var month = AthleteCardFacts.cardMonth(for: Date()).lowerBound
    @State private var backdrop: CardBackdrop = .level
    @State private var roster: [AthleteCardFacts] = []
    @State private var only = CardPrint.only
    @State private var unticked: Set<UUID> = []
    @State private var copies = 1

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var selection: CardPrint.Selection {
        var chosen = CardPrint.Selection.make(cards: roster, only: only, unticked: unticked, copies: copies)
        chosen.month = month
        return chosen
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    CardMonthPicker(month: $month)
                    CardPrintWho(cards: roster, only: $only, unticked: $unticked, copies: $copies)
                    Divider()
                    Text(isChinese ? "抠图照片的背景用什么颜色？" : "What colour goes behind the cut-out photos?")
                        .font(.headline)
                    CardBackdropPicker(backdrop: $backdrop, levelHex: nil)
                    Divider()
                    CardPrintOptions()
                }
                .padding(20)
            }
            .navigationTitle(isChinese ? "打印球员卡" : "Print player cards")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isChinese ? "取消" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "打印 \(selection.cardCount) 张" : "Print \(selection.cardCount)") {
                        onChoose(backdrop, selection)
                        dismiss()
                    }
                    .disabled(selection.ids.isEmpty)
                    .accessibilityIdentifier("cardBackdrop.print")
                }
            }
        }
        .presentationDetents([.large])
        .onAppear { if roster.isEmpty { roster = cards(month) } }
        .onChange(of: month) { _, value in roster = cards(value) }
        .onChange(of: only) { _, value in CardPrint.only = value }
    }
}

/// WHO GETS A CARD (1 Dec 2026, Luther: "only print for student that have
/// game data, or that attended at least a session this month, or a couple
/// more option relevant to convenience when printing"): conditions to tick,
/// the names with a tick each (an athlete a condition leaves out says why),
/// copies of each card, and what that comes to in cards and A4 sheets.
/// Drawn without system switches or steppers so it can be looked at as a
/// picture.
struct CardPrintWho: View {
    let cards: [AthleteCardFacts]
    @Binding var only: Set<CardPrint.Only>
    @Binding var unticked: Set<UUID>
    @Binding var copies: Int
    @State private var showsNames: Bool

    init(cards: [AthleteCardFacts], only: Binding<Set<CardPrint.Only>>, unticked: Binding<Set<UUID>>,
         copies: Binding<Int>, namesOpen: Bool = false) {
        self.cards = cards
        _only = only
        _unticked = unticked
        _copies = copies
        _showsNames = State(initialValue: namesOpen)
    }

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var month: String {
        guard let first = cards.first else { return "" }
        let f = DateFormatter()
        f.locale = Locale(identifier: isChinese ? "zh_CN" : "en_US")
        f.dateFormat = isChinese ? "M月" : "MMMM"
        return f.string(from: first.month)
    }
    private var selection: CardPrint.Selection {
        CardPrint.Selection.make(cards: cards, only: only, unticked: unticked, copies: copies)
    }
    /// A4 sheets of paper (a front and a back each).
    private var sheets: Int {
        #if canImport(UIKit)
        let perPage = max(1, AthleteCardRenderer.perPage)
        #else
        let perPage = 8
        #endif
        return (selection.cardCount + perPage - 1) / perPage
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(isChinese ? "给谁打印" : "Who gets a card")
                    .font(.headline)
                Text(summary)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(selection.ids.isEmpty ? Color.red : Color.accentColor)
                    .monospacedDigit()
                    .accessibilityIdentifier("cardPrint.summary")
            }

            VStack(alignment: .leading, spacing: 0) {
                Text(isChinese ? "只打印这些学员" : "Only athletes who")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 4)
                ForEach(CardPrint.Only.allCases) { condition in
                    let meeting = cards.filter(condition.passes).count
                    tickRow(on: only.contains(condition),
                            title: condition.title(month: month, chinese: isChinese),
                            trailing: "\(meeting)/\(cards.count)") {
                        if only.contains(condition) { only.remove(condition) } else { only.insert(condition) }
                    }
                    .accessibilityIdentifier("cardPrint.only.\(condition.rawValue)")
                }
            }

            VStack(alignment: .leading, spacing: 0) {
                Button { showsNames.toggle() } label: {
                    HStack {
                        Text(isChinese ? "逐个挑选" : "Choose by name")
                            .font(.footnote.weight(.semibold))
                        if !unticked.isEmpty {
                            Text(isChinese ? "已取消 \(unticked.count) 人" : "\(unticked.count) unticked")
                                .font(.footnote)
                        }
                        Spacer()
                        Image(systemName: showsNames ? "chevron.up" : "chevron.down").font(.footnote.weight(.semibold))
                    }
                    .foregroundStyle(.secondary)
                    .frame(minHeight: 36)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("cardPrint.names")
                if showsNames {
                    HStack(spacing: 16) {
                        Button(isChinese ? "全选" : "Tick all") { unticked = [] }
                            .accessibilityIdentifier("cardPrint.names.all")
                        Button(isChinese ? "全不选" : "Untick all") { unticked = Set(cards.map(\.studentId)) }
                            .accessibilityIdentifier("cardPrint.names.none")
                    }
                    .font(.footnote)
                    .padding(.bottom, 4)
                    ForEach(cards, id: \.studentId) { card in
                        let out = CardPrint.leftOut(card, by: only)
                        tickRow(on: out == nil && !unticked.contains(card.studentId),
                                title: card.name,
                                trailing: out?.reason(month: month, chinese: isChinese) ?? "",
                                dimmed: out != nil, face: card) {
                            if unticked.contains(card.studentId) { unticked.remove(card.studentId) } else { unticked.insert(card.studentId) }
                        }
                        .disabled(out != nil)
                        .accessibilityIdentifier("cardPrint.athlete")
                    }
                }
            }

            HStack(spacing: 12) {
                Text(isChinese ? "每人份数" : "Copies of each card")
                    .font(.subheadline)
                Spacer()
                stepButton("minus", enabled: copies > 1) { copies -= 1 }
                    .accessibilityIdentifier("cardPrint.copies.less")
                Text("\(copies)")
                    .font(.headline.monospacedDigit())
                    .frame(minWidth: 22)
                    .accessibilityIdentifier("cardPrint.copies")
                stepButton("plus", enabled: copies < CardPrint.maxCopies) { copies += 1 }
                    .accessibilityIdentifier("cardPrint.copies.more")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("cardPrint.who")
    }

    /// "14 of 24 athletes · 14 cards · 2 sheets of A4"
    private var summary: String {
        let athletes = selection.ids.count
        guard athletes > 0 else {
            return isChinese ? "没有人符合条件（共 \(cards.count) 人）" : "No one of \(cards.count) meets this"
        }
        if isChinese {
            return "\(cards.count) 人中的 \(athletes) 人 · \(selection.cardCount) 张卡 · \(sheets) 张 A4 纸"
        }
        return "\(athletes) of \(cards.count) athletes · \(selection.cardCount) \(selection.cardCount == 1 ? "card" : "cards") · \(sheets) \(sheets == 1 ? "sheet" : "sheets") of A4"
    }

    private func tickRow(on: Bool, title: String, trailing: String, dimmed: Bool = false,
                         face: AthleteCardFacts? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(on ? Color.accentColor : Color.secondary.opacity(0.6))
                if let face {
                    CardPrintFace(card: face)
                        .opacity(dimmed ? 0.55 : 1)
                }
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(dimmed ? Color.secondary : Color.primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(trailing)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .frame(minHeight: face == nil ? 40 : 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func stepButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.bold))
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.filmCard))
                .foregroundStyle(enabled ? Color.primary : Color.secondary.opacity(0.4))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// The athlete's photo beside their name in "Choose by name" (3 Dec 2026,
/// Luther: "add photos next to names") — the card's own photo, small, over the
/// colour the card paints behind a cut-out; initials on the card's colour when
/// there is no photo. Decoded once at thumbnail size and kept.
struct CardPrintFace: View {
    let card: AthleteCardFacts
    var side: CGFloat = 34

    var body: some View {
        Group {
            if let image = Self.thumbnail(for: card) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .background(Color(hex: card.backdropHex ?? card.photoBackgroundHex ?? card.accentHex))
            } else {
                Text(Self.initials(card.name))
                    .font(.system(size: side * 0.4, weight: .semibold, design: .rounded))
                    .foregroundStyle(AgeBadge.ink(on: Color(hex: card.accentHex)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(hex: card.accentHex))
            }
        }
        .frame(width: side, height: side)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        .accessibilityHidden(true)
    }

    /// One or two letters: a Chinese name's last character, else the first
    /// letters of the first two words.
    static func initials(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard let first = trimmed.unicodeScalars.first else { return "" }
        if first.value >= 0x4E00 && first.value <= 0x9FFF { return String(trimmed.suffix(1)) }
        return trimmed.split(separator: " ").prefix(2).compactMap { $0.first.map(String.init) }.joined().uppercased()
    }

    private static let cache = NSCache<NSString, UIImage>()

    static func thumbnail(for card: AthleteCardFacts) -> UIImage? {
        guard let data = card.photo else { return nil }
        let key = "\(card.studentId.uuidString)-\(data.count)" as NSString
        if let kept = cache.object(forKey: key) { return kept }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 144,
              ] as CFDictionary) else { return nil }
        let image = UIImage(cgImage: cg)
        cache.setObject(image, forKey: key)
        return image
    }
}
