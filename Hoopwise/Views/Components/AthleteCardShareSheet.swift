import SwiftUI
import ImageIO

/// Share an athlete's card: the card as it will be sent (front and back), a
/// line from the coach, then Share image (WeChat) or an A4 print sheet.
struct AthleteCardShareSheet: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let student: Student

    @State private var showingPrintOptions = false
    @State private var coachLine = ""
    @State private var backdrop: CardBackdrop = .level
    @State private var back = CardBackStyle.current
    @State private var highlight: String?
    @State private var shareItems: [Any]?
    @State private var working = false
    @State private var problem: String?

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    /// The month chosen here; nil = the month the card in the app shows.
    @State private var month: Date?
    @State private var showBadges = true
    private var card: AthleteCardFacts {
        var result = dataManager.athleteCard(for: student, coachLine: coachLine, backdrop: backdrop,
                                period: month.map { .month($0) } ?? .live, shared: true,
                                back: back, highlightId: highlight)
        if !showBadges {
            result.emblems = []
            result.achievements = []
        }
        return result
    }
    /// Only a cut-out photo has a background to choose.
    private var photoIsCutOut: Bool { card.backdropHex != nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    preview
                    if dataManager.badgeShelves[student.id]?.collection.isEmpty == false {
                        Toggle(isChinese ? "显示已获得的徽章" : "Show earned badges", isOn: $showBadges)
                            .frame(maxWidth: 620)
                    }
                    CardMonthPicker(month: Binding(get: { month ?? card.month }, set: { month = $0 }))
                        .frame(maxWidth: 620)
                    CardBackPicker(back: $back)
                        .frame(maxWidth: 620)
                    if back == .progress {
                        CardHighlightPicker(card: card, picked: $highlight)
                            .frame(maxWidth: 620)
                    }
                    if photoIsCutOut {
                        CardBackdropPicker(backdrop: $backdrop,
                                           levelHex: dataManager.automaticBackdropHex(for: student, back: back),
                                           back: back)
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
                    Text(isChinese ? "卡片只显示应用里记录的内容：到课、比赛数据、评估和所上课程的训练重点。"
                                   : "The card shows only what the app has recorded: sessions, game stats, evaluations and what their sessions worked on.")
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
    /// This athlete's automatic colour (or one per athlete on a print sheet: nil).
    var levelHex: String?
    /// The back the card has: on a Progress card the automatic colour is the
    /// class's, not the level's.
    var back: CardBackStyle = .current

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
                            Text(isChinese ? "组内水平颜色" : "Level in the class")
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

/// THE PRINT SETUP for a class's or a program's cards (16 Dec 2026, Luther:
/// "give me control over [the back] here … improve this page so that it
/// doesn't get messy with the options we add"). One page in three parts:
/// THE CARD (a live preview of the cards that will print — paged with ‹ › —
/// then the month, the back and the photo colour), WHO GETS A CARD, and
/// PRINTING — the printer settings, set once for a print shop, folded into one
/// row that opens their own page. New per-print choices go under The card;
/// new printer settings go on the Printing page.
struct CardBackdropSheet: View {
    @Environment(\.dismiss) private var dismiss
    /// The roster's cards (the session's or the program's) for a month and a
    /// back — what the "who" choices count and the preview shows.
    let cards: (Date, CardBackStyle) -> [AthleteCardFacts]
    let onChoose: (CardBackdrop, CardPrint.Selection) -> Void
    /// The month every card on the sheet is for.
    @State private var month = AthleteCardFacts.cardMonth(for: Date()).lowerBound
    @State private var backdrop: CardBackdrop = .level
    @State private var back = CardBackStyle.current
    @State private var roster: [AthleteCardFacts] = []
    @State private var only = CardPrint.only
    @State private var unticked: Set<UUID> = []
    @State private var copies = 1
    /// Which of the cards to print the preview shows.
    @State private var previewIndex = 0
    /// The printer settings in a few words, read again on coming back.
    @State private var printingSummary = ""

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var selection: CardPrint.Selection {
        var chosen = CardPrint.Selection.make(cards: roster, only: only, unticked: unticked, copies: copies)
        chosen.month = month
        chosen.back = back
        return chosen
    }
    /// The cards that will print (else the whole roster, so there is always
    /// something to look at).
    private var previewCards: [AthleteCardFacts] {
        let chosen = roster.filter { selection.ids.contains($0.studentId) }
        return chosen.isEmpty ? roster : chosen
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    PrintSetupSection(isChinese ? "卡片" : "The card") {
                        preview
                        PrintSetupDivider()
                        CardMonthPicker(month: $month)
                        PrintSetupDivider()
                        CardBackChoice(back: $back)
                        PrintSetupDivider()
                        CardBackdropPicker(backdrop: $backdrop, levelHex: nil, back: back)
                    }
                    PrintSetupSection(isChinese ? "给谁打印" : "Who gets a card") {
                        CardPrintWho(cards: roster, only: $only, unticked: $unticked, copies: $copies, titled: false)
                    }
                    PrintSetupSection(isChinese ? "打印" : "Printing") {
                        NavigationLink {
                            ScrollView { CardPrintOptions().padding(20) }
                                .filmRoomPage()
                                .navigationTitle(isChinese ? "打印设置" : "Printing")
                                .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "printer")
                                    .font(.title3)
                                    .foregroundStyle(Color.accentColor)
                                    .frame(width: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(isChinese ? "打印机与打印店说明" : "Printer and print shop")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(printingSummary)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("cardPrint.printing")
                    }
                }
                .padding(20)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .filmRoomPage()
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
            .onAppear { printingSummary = Self.printingWords(chinese: isChinese) }
        }
        .presentationDetents([.large])
        // Read after the tap has drawn (a class's cards take a moment), so
        // the month or back chosen shows at once.
        .task(id: "\(month.timeIntervalSince1970)|\(back.rawValue)") {
            await Task.yield()
            roster = cards(month, back)
        }
        .onChange(of: only) { _, value in CardPrint.only = value }
    }

    // MARK: Preview

    /// The front and back of one card as it will print, with ‹ name › to go
    /// through the others. The photo colour picked is laid on at once.
    private var preview: some View {
        let list = previewCards
        let index = list.isEmpty ? 0 : min(previewIndex, list.count - 1)
        return VStack(spacing: 10) {
            if list.indices.contains(index) {
                let card = withBackdrop(list[index])
                GeometryReader { proxy in
                    let natural = CGSize(width: AthleteCardLayout.size.width * 2 + AthleteCardSpread.gap * 3,
                                         height: AthleteCardLayout.size.height + AthleteCardSpread.gap * 2)
                    let scale = min(1, proxy.size.width / natural.width)
                    AthleteCardSpread(card: card)
                        .scaleEffect(scale, anchor: .topLeading)
                        .frame(width: natural.width * scale, height: natural.height * scale, alignment: .topLeading)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .aspectRatio((AthleteCardLayout.size.width * 2 + AthleteCardSpread.gap * 3)
                             / (AthleteCardLayout.size.height + AthleteCardSpread.gap * 2), contentMode: .fit)
                .accessibilityElement()
                .accessibilityLabel(isChinese ? "球员卡预览" : "Player card preview")
                .accessibilityIdentifier("cardPrint.preview")
                HStack(spacing: 12) {
                    previewStep("chevron.left", enabled: index > 0) { previewIndex = index - 1 }
                        .accessibilityIdentifier("cardPrint.preview.previous")
                    VStack(spacing: 1) {
                        Text(list[index].name)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        Text("\(index + 1) / \(list.count)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    previewStep("chevron.right", enabled: index < list.count - 1) { previewIndex = index + 1 }
                        .accessibilityIdentifier("cardPrint.preview.next")
                }
            } else {
                Text(isChinese ? "没有可打印的球员" : "No athletes to print")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            }
        }
    }

    /// The card with the photo colour picked here (the roster is read with
    /// the automatic colour; only a cut-out photo has one to change).
    private func withBackdrop(_ card: AthleteCardFacts) -> AthleteCardFacts {
        guard case .color(let hex) = backdrop, card.backdropHex != nil else { return card }
        var shown = card
        shown.backdropHex = hex
        return shown
    }

    private func previewStep(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.bold))
                .frame(width: 40, height: 36)
                .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.3)
    }

    /// "Short edge · dashed lines across the sheet · backs moved 1 mm right"
    static func printingWords(chinese zh: Bool) -> String {
        var parts = [CardPrint.flip.title(chinese: zh), CardPrint.cutGuide.title(chinese: zh)]
        let shift = CardPrint.backShift
        if shift == .zero {
            parts.append(zh ? "背面未移动" : "backs not moved")
        } else {
            parts.append(zh ? "背面已移动" : "backs moved")
        }
        if CardPrint.lighten != .off { parts.append(CardPrint.lighten.title(chinese: zh)) }
        return parts.joined(separator: " · ")
    }
}

/// One part of the print setup: a caps heading over a quiet rounded panel.
struct PrintSetupSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
            VStack(alignment: .leading, spacing: 14) { content }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.filmCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

struct PrintSetupDivider: View {
    var body: some View { Divider().padding(.horizontal, -16) }
}

/// THE BACK OF THE CARD as two choices side by side, each saying what it
/// shows; the organization's choice (Settings) is where it starts, and the
/// choice here is for this print only.
struct CardBackChoice: View {
    @Binding var back: CardBackStyle
    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(isChinese ? "卡片背面" : "Card back")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 10) { tiles }
                VStack(spacing: 10) { tiles }
            }
            if back != CardBackStyle.current {
                Text(isChinese ? "只用于这次打印；默认背面在 设置 → 教练 → 球员卡背面。"
                               : "For this print only — the usual back is set in Settings → Coaching → Player Card Back.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("cardPrint.back")
    }

    @ViewBuilder private var tiles: some View {
        tile(.progress, symbol: "chart.line.uptrend.xyaxis",
             line: isChinese ? "本月亮点、技能的过去与现在、进步。只和自己比。"
                             : "This month's highlight, skills then and now, progress. Only against their own past.")
        tile(.comparison, symbol: "person.3",
             line: isChinese ? "技能图与本班平均比较，亮点以“本组前 N%”表示。"
                             : "Skills against the class average, strengths as \"top N% of the group\".")
    }

    private func tile(_ style: CardBackStyle, symbol: String, line: String) -> some View {
        let on = back == style
        return Button { back = style } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(on ? Color.accentColor : Color.secondary)
                    Text(style.title(chinese: isChinese))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer(minLength: 4)
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(on ? Color.accentColor : Color.secondary.opacity(0.5))
                }
                Text(line)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(minWidth: 240, maxWidth: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(on ? Color.accentColor.opacity(0.08) : Color.primary.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(on ? Color.accentColor : Color.clear, lineWidth: 1.5))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("cardPrint.back.\(style.rawValue)")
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
    /// "Who gets a card" over the summary (off where a section names it).
    var titled = true

    init(cards: [AthleteCardFacts], only: Binding<Set<CardPrint.Only>>, unticked: Binding<Set<UUID>>,
         copies: Binding<Int>, namesOpen: Bool = false, titled: Bool = true) {
        self.cards = cards
        self.titled = titled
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
                if titled {
                    Text(isChinese ? "给谁打印" : "Who gets a card")
                        .font(.headline)
                }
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
