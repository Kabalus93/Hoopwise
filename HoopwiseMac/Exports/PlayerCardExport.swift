import SwiftUI
import PDFKit
import UniformTypeIdentifiers

// THE PLAYER CARD ON THE MAC (LEDGER CMP-001…011): one athlete's card — the two
// sides as they will be sent, the month, the photo background, a word from the
// coach — saved or shared as the WeChat image, or laid on an A4 sheet to print;
// a class's (or a session's) cards for the print shop — who gets one, the
// month, copies, the background, how the shop prints. The cards and the sheet
// are the iPhone's own (Shared/Documents/AthleteCardViews.swift).

/// Files an export writes before it is saved, shared or printed.
enum ExportFiles {
    static func write(_ data: Data, name: String) -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Exports-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name.replacingOccurrences(of: "/", with: "-"))
        do { try data.write(to: url); return url } catch { return nil }
    }

    static func png(_ image: NSImage?) -> Data? { image?.pngData() }

    @MainActor
    static func print(pdf url: URL) -> Bool {
        guard let document = PDFDocument(url: url),
              let operation = document.printOperation(for: NSPrintInfo.shared, scalingMode: .pageScaleNone, autoRotate: false) else { return false }
        operation.runModal(for: NSApp.keyWindow ?? NSWindow(), delegate: nil, didRun: nil, contextInfo: nil)
        return true
    }
}

// MARK: - Shared pieces

/// Keep each athlete's level colour behind a cut-out photo, or one colour for all.
struct CardBackdropRow: View {
    @Binding var backdrop: CardBackdrop
    /// On a Progress card the automatic colour is the class's (15 Dec 2026).
    var back: CardBackStyle = .current

    var body: some View {
        HStack(spacing: 8) {
            Text(tr("Photo background", "照片背景"))
            Spacer()
            Button(tr("Level Colour", "水平颜色")) { backdrop = .level }
                .buttonStyle(.bordered)
                .tint(backdrop == .level ? .accentColor : nil)
                .help(tr("Each athlete's level in their class, as in the app", "每位学员在班里的水平颜色，和应用里一样"))
            ForEach(PhotoPalette.all, id: \.self) { hex in
                Button { backdrop = .color(hex) } label: {
                    Circle().fill(Color(hex: hex)).frame(width: 18, height: 18)
                        .overlay(Circle().stroke(Color.primary, lineWidth: backdrop == .color(hex) ? 2 : 0).padding(-3))
                }
                .buttonStyle(.plain)
                .help(hex)
            }
        }
        .accessibilityIdentifier("cardBackdrop.row")
    }
}

/// How the print shop prints the A4 sheet: the flip, the cut guide, lighter
/// for a dark printer, the backs moved, and the shop's instructions to copy.
struct CardPrintOptionsForm: View {
    @State private var flip = CardPrint.flip
    @State private var guide = CardPrint.cutGuide
    @State private var lighten = CardPrint.lighten
    @State private var shift = CardPrint.backShift
    @State private var copied = false
    let changed: () -> Void
    private var zh: Bool { AreaLanguage.isChinese(.playerCard) }

    var body: some View {
        Section(tr("Printing", "打印")) {
            Picker(tr("Turned over on the", "翻转方式"), selection: $flip) {
                ForEach(CardPrint.Flip.allCases) { Text($0.title(chinese: zh)).tag($0) }
            }
            .accessibilityIdentifier("cardPrint.flip")
            Picker(tr("Cut lines", "裁切线"), selection: $guide) {
                ForEach(CardPrint.CutGuide.allCases) { Text($0.title(chinese: zh)).tag($0) }
            }
            .accessibilityIdentifier("cardPrint.cutGuide")
            Picker(tr("For a printer that prints dark", "打印偏暗时"), selection: $lighten) {
                ForEach(CardPrint.Lighten.allCases) { Text($0.title(chinese: zh)).tag($0) }
            }
            .accessibilityIdentifier("cardPrint.lighten")
            shiftRow(tr("Move the backs across", "背面左右移动"), value: $shift.width, horizontal: true)
            shiftRow(tr("Move the backs up or down", "背面上下移动"), value: $shift.height, horizontal: false)
            if shift != .zero {
                Button(tr("Don't Move the Backs", "背面不移动")) { shift = .zero }
                    .accessibilityIdentifier("cardPrint.shift.reset")
            }
            DisclosureGroup(tr("Instructions for the print shop", "给打印店的说明")) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(CardPrint.instructions(flip: flip, chinese: zh), id: \.self) { Text("· " + $0).font(.callout) }
                    Button(copied ? tr("Copied", "已拷贝") : tr("Copy the Instructions", "拷贝说明")) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(CardPrint.instructions(flip: flip, chinese: zh).joined(separator: "\n"), forType: .string)
                        copied = true
                    }
                    .accessibilityIdentifier("cardPrint.copy")
                }
                .padding(.top, 4)
            }
        }
        .onChange(of: flip) { _, v in CardPrint.flip = v; changed() }
        .onChange(of: guide) { _, v in CardPrint.cutGuide = v; changed() }
        .onChange(of: lighten) { _, v in CardPrint.lighten = v; changed() }
        .onChange(of: shift) { _, v in CardPrint.backShift = v; changed() }
    }

    private func shiftRow(_ label: String, value: Binding<CGFloat>, horizontal: Bool) -> some View {
        LabeledContent(label) {
            HStack(spacing: 8) {
                Text(CardPrint.shiftWords(Double(value.wrappedValue), horizontal: horizontal, chinese: zh)).monospacedDigit()
                Stepper("", value: Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = CGFloat(CardPrint.clampedShift($0)) }),
                        in: -CardPrint.maxShift...CardPrint.maxShift, step: CardPrint.shiftStep)
                    .labelsHidden()
            }
        }
        .help(tr("Print one sheet, hold it to the light with the back facing you, and move the backs by what the corner crosses are off.",
                 "先打印一张，背面朝自己对着光看，四角的十字差多少就把背面移多少。"))
        .accessibilityIdentifier(horizontal ? "cardPrint.shift.x" : "cardPrint.shift.y")
    }
}

/// The two sides, scaled to fit.
struct CardSpreadPreview: View {
    let card: AthleteCardFacts
    var body: some View {
        let full = CGSize(width: AthleteCardLayout.size.width * 2 + AthleteCardSpread.gap * 3,
                          height: AthleteCardLayout.size.height + AthleteCardSpread.gap * 2)
        GeometryReader { geo in
            let scale = min(geo.size.width / full.width, geo.size.height / full.height, 1)
            AthleteCardSpread(card: card)
                .scaleEffect(scale)
                .frame(width: full.width * scale, height: full.height * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityIdentifier("athleteCard.preview")
    }
}

// MARK: - One athlete

struct PlayerCardSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let studentId: UUID

    @State private var month = AthleteCardFacts.monthChoices().first ?? Date()
    @State private var backdrop: CardBackdrop = .level
    @State private var back = CardBackStyle.current
    @State private var highlight: String?
    @State private var showBadges = true
    @State private var coachLine = ""
    @State private var copies = 1
    @State private var exporting: Export?
    @State private var failed = false
    @State private var printVersion = 0

    private struct Export { let data: Data; let type: UTType; let name: String }
    private var zh: Bool { AreaLanguage.isChinese(.playerCard) }
    private var student: Student? { data.students.first { $0.id == studentId } }

    private var card: AthleteCardFacts? {
        guard let student else { return nil }
        var result = data.athleteCard(for: student, coachLine: coachLine, backdrop: backdrop, period: .month(month), shared: true,
                                       back: back, highlightId: highlight)
        if !showBadges {
            result.emblems = []
            result.achievements = []
        }
        return result
    }
    private var stem: String {
        "\(student?.primaryDisplayName ?? "Athlete") card \(AthleteCardMonth.label(month, chinese: false))"
    }

    var body: some View {
        VStack(spacing: 0) {
            if let card {
                CardSpreadPreview(card: card).frame(height: 330).padding(16)
                    .background(Color(nsColor: .underPageBackgroundColor))
            }
            Form {
                Section {
                    Picker(tr("Month", "月份"), selection: $month) {
                        ForEach(AthleteCardFacts.monthChoices(), id: \.self) { Text(AthleteCardMonth.label($0, chinese: zh)).tag($0) }
                    }
                    .accessibilityIdentifier("cardPrint.month")
                    if data.badgeShelves[studentId]?.collection.isEmpty == false {
                        Toggle(tr("Show earned badges", "显示已获得的徽章"), isOn: $showBadges)
                    }
                    CardBackPicker(back: $back, chinese: zh)
                    if back == .progress, let card { CardHighlightPicker(card: card, picked: $highlight, chinese: zh) }
                    CardBackdropRow(backdrop: $backdrop, back: back)
                    TextField(tr("A word from the coach", "教练寄语"), text: $coachLine, prompt: Text(tr("Not stored — on this card only", "不保存——只印在这张卡上")))
                        .accessibilityIdentifier("athleteCard.coachLine")
                }
                CardPrintOptionsForm { printVersion += 1 }
                Section {
                    Stepper(tr("Copies on the A4 sheet: \(copies)", "A4 上印 \(copies) 张"), value: $copies, in: 1...CardPrint.maxCopies)
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Button(tr("Save Image…", "存储图片…")) { saveImage() }
                    .accessibilityIdentifier("athleteCard.shareImage")
                if let url = imageURL { ShareLink(item: url) { Label(tr("Share…", "分享…"), systemImage: "square.and.arrow.up") } }
                Spacer()
                Button(tr("Save A4 PDF…", "存储 A4 PDF…")) { saveSheet() }
                Button(tr("Print A4…", "打印 A4…")) { printSheet() }
                    .accessibilityIdentifier("athleteCard.print")
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 760, height: 820)
        .onAppear {
            // The month the card in the app shows (this month once the athlete
            // has something in it), as one of the two choices.
            let choices = AthleteCardFacts.monthChoices()
            if let s = student {
                let shown = data.athleteCard(for: s).month
                month = choices.first { Calendar.current.isDate($0, equalTo: shown, toGranularity: .month) } ?? choices.first ?? month
            }
        }
        .task(id: "\(showBadges)|\(data.badgeShelves[studentId]?.collection.map(\.rawValue).joined() ?? "")|\(coachLine)|\(month.timeIntervalSince1970)|\(String(describing: backdrop))|\(back.rawValue)|\(highlight ?? "")") { makeImage() }
        .fileExporter(isPresented: Binding(get: { exporting != nil }, set: { if !$0 { exporting = nil } }),
                      document: DataDocument(data: exporting?.data ?? Data()),
                      contentType: exporting?.type ?? .png, defaultFilename: exporting?.name) { result in
            if case .failure = result { failed = true }
        }
        .alert(tr("The file could not be made", "无法生成文件"), isPresented: $failed) { Button(tr("OK", "好")) {} }
    }

    @State private var imageURL: URL?

    private func makeImage() {
        guard let card, let png = ExportFiles.png(AthleteCardRenderer.shareImage(card)) else { imageURL = nil; return }
        imageURL = ExportFiles.write(png, name: stem + ".png")
    }

    private func saveImage() {
        guard let card, let png = ExportFiles.png(AthleteCardRenderer.shareImage(card)) else { failed = true; return }
        exporting = Export(data: png, type: .png, name: stem + ".png")
    }

    private func sheetPDF() -> Data? {
        guard let card else { return nil }
        return AthleteCardRenderer.printSheet(Array(repeating: card, count: copies))
    }

    private func saveSheet() {
        guard let pdf = sheetPDF() else { failed = true; return }
        exporting = Export(data: pdf, type: .pdf, name: stem + " A4.pdf")
    }

    private func printSheet() {
        guard let pdf = sheetPDF(), let url = ExportFiles.write(pdf, name: stem + " A4.pdf"), ExportFiles.print(pdf: url) else { failed = true; return }
    }
}

// MARK: - A class's cards

struct ClassCardsSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    /// The class, or a session's roster.
    let programId: UUID?
    let sessionId: UUID?

    /// One month for the whole sheet: through the 7th, the month just ended.
    @State private var month = AthleteCardFacts.cardMonth(for: Date()).lowerBound
    @State private var backdrop: CardBackdrop = .level
    @State private var back = CardBackStyle.current
    @State private var only = CardPrint.only
    @State private var unticked = Set<UUID>()
    @State private var copies = 1
    @State private var cards: [AthleteCardFacts] = []
    @State private var exporting: Data?
    @State private var failed = false

    private var zh: Bool { AreaLanguage.isChinese(.playerCard) }
    private var monthWords: String { AthleteCardMonth.label(month, chinese: zh) }
    private var selection: CardPrint.Selection {
        var s = CardPrint.Selection.make(cards: cards, only: only, unticked: unticked, copies: copies)
        s.month = month
        s.back = back
        return s
    }
    private var title: String {
        if let programId, let p = data.programs.first(where: { $0.id == programId }) { return p.displayName }
        if let sessionId, let s = data.sessionEvents.first(where: { $0.id == sessionId }) { return s.title }
        return tr("Player Cards", "球员卡")
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Picker(tr("Month", "月份"), selection: $month) {
                        ForEach(AthleteCardFacts.monthChoices(), id: \.self) { Text(AthleteCardMonth.label($0, chinese: zh)).tag($0) }
                    }
                    .accessibilityIdentifier("cardPrint.month")
                    CardBackPicker(back: $back, chinese: zh)
                    CardBackdropRow(backdrop: $backdrop, back: back)
                }
                Section(tr("Only athletes who", "只印")) {
                    ForEach(CardPrint.Only.allCases) { o in
                        Toggle(isOn: Binding(get: { only.contains(o) }, set: { on in
                            if on { only.insert(o) } else { only.remove(o) }
                            CardPrint.only = only
                        })) {
                            HStack {
                                Text(o.title(month: monthWords, chinese: zh))
                                Spacer()
                                Text("\(cards.filter(o.passes).count)/\(cards.count)").monospacedDigit().foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.checkbox)
                        .accessibilityIdentifier("cardPrint.only.\(o.rawValue)")
                    }
                }
                Section(tr("Athletes", "学员")) {
                    ForEach(cards, id: \.studentId) { card in
                        let reason = CardPrint.leftOut(card, by: only)
                        Toggle(isOn: Binding(get: { reason == nil && !unticked.contains(card.studentId) },
                                             set: { on in if on { unticked.remove(card.studentId) } else { unticked.insert(card.studentId) } })) {
                            HStack {
                                Text(card.name)
                                if let second = card.secondName { Text(second).foregroundStyle(.secondary) }
                                Spacer()
                                if let reason { Text(reason.reason(month: monthWords, chinese: zh)).font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                        .toggleStyle(.checkbox)
                        .disabled(reason != nil)
                        .accessibilityIdentifier("cardPrint.athlete")
                    }
                    HStack {
                        Button(tr("Tick All", "全选")) { unticked = [] }
                        Button(tr("Untick All", "全不选")) { unticked = Set(cards.map(\.studentId)) }
                    }
                    Stepper(tr("Copies of each card: \(copies)", "每张卡印 \(copies) 份"), value: $copies, in: 1...CardPrint.maxCopies)
                        .accessibilityIdentifier("cardPrint.copies")
                }
                CardPrintOptionsForm {}
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                let count = selection.cardCount
                Text(count == 0 ? tr("No one of \(cards.count) meets this", "\(cards.count) 人中没有人符合")
                                : tr("\(selection.ids.count) of \(cards.count) athletes · \(count) cards · \(sheets(count)) sheets of A4",
                                     "\(cards.count) 人中 \(selection.ids.count) 人 · \(count) 张卡 · \(sheets(count)) 张 A4"))
                    .foregroundStyle(count == 0 ? Color.red : .secondary)
                    .accessibilityIdentifier("cardPrint.summary")
                Spacer()
                Button(tr("Save PDF…", "存储 PDF…")) { save() }.disabled(count == 0)
                Button(tr("Print \(count)…", "打印 \(count) 张…")) { printCards() }.disabled(count == 0)
                    .accessibilityIdentifier("cardBackdrop.print")
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 620, height: 760)
        .navigationTitle(title)
        .task(id: "\(month.timeIntervalSince1970)|\(String(describing: backdrop))|\(back.rawValue)") { load() }
        .fileExporter(isPresented: Binding(get: { exporting != nil }, set: { if !$0 { exporting = nil } }),
                      document: DataDocument(data: exporting ?? Data()), contentType: .pdf,
                      defaultFilename: "\(title) player cards \(AthleteCardMonth.label(month, chinese: false)).pdf") { result in
            if case .failure = result { failed = true }
        }
        .alert(tr("The sheet could not be made", "无法生成卡片页"), isPresented: $failed) { Button(tr("OK", "好")) {} }
    }

    private func sheets(_ count: Int) -> Int { (count + AthleteCardRenderer.perPage - 1) / AthleteCardRenderer.perPage }

    private func load() {
        if let programId, let program = data.programs.first(where: { $0.id == programId }) {
            cards = data.athleteCards(forProgram: program, backdrop: backdrop, month: month, back: back)
        } else if let sessionId, let session = data.sessionEvents.first(where: { $0.id == sessionId }) {
            cards = data.athleteCards(forSession: session, backdrop: backdrop, month: month, back: back)
        }
    }

    private func pdf() -> Data? { AthleteCardRenderer.printSheet(selection.apply(to: cards)) }

    private func save() {
        guard let data = pdf() else { failed = true; return }
        exporting = data
    }

    private func printCards() {
        guard let data = pdf(), let url = ExportFiles.write(data, name: "\(title) player cards.pdf"), ExportFiles.print(pdf: url) else { failed = true; return }
    }
}
