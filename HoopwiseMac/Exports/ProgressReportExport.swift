import SwiftUI
import UniformTypeIdentifiers

// THE PROGRESS REPORT ON THE MAC (LEDGER CMP-0xx, athlete "Progress Report…"):
// one A4 page for a parent over a period — the iPhone's own page
// (Shared/Documents/ProgressReportDocument.swift). The period, what we work on
// next (up to two skills), a word from the coach (on this report only), the
// page as it will go; Save PDF…, Save Image…, Share…, Print…. The first report
// that leaves the sheet is logged in the family contacts, as on the iPhone.

struct ProgressReportExportSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let studentId: UUID

    @State private var period: ProgressReportPeriod = .term
    @State private var coachWords = ""
    @State private var focus: [DrillAttribute]?
    @State private var exporting: Export?
    @State private var failed = false
    @State private var logged = false
    @State private var pdfURL: URL?

    private struct Export { let data: Data; let type: UTType; let name: String }
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var student: Student? { data.students.first { $0.id == studentId } }
    private var chosenFocus: [DrillAttribute] { focus ?? data.athleteFocus(studentId) }
    private var facts: ProgressReportFacts? {
        student.map { data.progressReport(for: $0, period: period, coachWords: coachWords, focus: chosenFocus) }
    }

    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                Color(nsColor: .underPageBackgroundColor)
                if let facts {
                    GeometryReader { geo in
                        let size = ProgressReportPage.size
                        let scale = min((geo.size.width - 32) / size.width, (geo.size.height - 32) / size.height, 1)
                        ProgressReportPage(facts: facts)
                            .compositingGroup()
                            .scaleEffect(scale)
                            .frame(width: size.width * scale, height: size.height * scale)
                            .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .accessibilityIdentifier("report.preview")
            Divider()
            VStack(spacing: 0) {
                Form {
                    Picker(tr("Period", "时间范围"), selection: $period) {
                        ForEach(ProgressReportPeriod.allCases) { Text($0.title(chinese: zh)).tag($0) }
                    }
                    .accessibilityIdentifier("report.period")
                    Section(tr("What we work on next (up to two)", "接下来的重点（最多两项）")) {
                        ForEach(DrillAttribute.allCases, id: \.self) { axis in
                            Toggle(axis.title(chinese: zh), isOn: Binding(get: { chosenFocus.contains(axis) }, set: { _ in toggle(axis) }))
                                .toggleStyle(.checkbox)
                                .accessibilityIdentifier("report.focus.\(axis.rawValue)")
                        }
                    }
                    Section(tr("A word from the coach", "教练的话")) {
                        TextField("", text: $coachWords, prompt: Text(tr("A few lines for the parents (on this report only, not saved)",
                                                                         "写给家长的话（只在这份报告里，不保存）")), axis: .vertical)
                            .lineLimit(3...8)
                            .labelsHidden()
                            .accessibilityIdentifier("report.words")
                    }
                }
                .formStyle(.grouped)
                Divider()
                VStack(spacing: 8) {
                    HStack {
                        Button(tr("Save PDF…", "存储 PDF…")) { savePDF() }.accessibilityIdentifier("report.pdf")
                        Button(tr("Save Image…", "存储图片…")) { saveImage() }.accessibilityIdentifier("report.image")
                        Spacer()
                    }
                    HStack {
                        if let pdfURL {
                            ShareLink(item: pdfURL) { Label(tr("Share…", "分享…"), systemImage: "square.and.arrow.up") }
                                .simultaneousGesture(TapGesture().onEnded { logOnce() })
                        }
                        Button(tr("Print…", "打印…")) { printReport() }.keyboardShortcut("p").accessibilityIdentifier("report.print")
                        Spacer()
                        Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
                    }
                }
                .padding(12)
            }
            .frame(width: 320)
        }
        .frame(width: 1000, height: 780)
        .task(id: "\(period.rawValue)|\(coachWords)|\(chosenFocus.map(\.rawValue))") { makePDF() }
        .fileExporter(isPresented: Binding(get: { exporting != nil }, set: { if !$0 { exporting = nil } }),
                      document: DataDocument(data: exporting?.data ?? Data()),
                      contentType: exporting?.type ?? .pdf, defaultFilename: exporting?.name) { result in
            switch result {
            case .success: logOnce()
            case .failure: failed = true
            }
        }
        .alert(tr("The report could not be made", "无法生成报告"), isPresented: $failed) { Button(tr("OK", "好")) {} }
    }

    private func toggle(_ axis: DrillAttribute) {
        var list = chosenFocus
        if let i = list.firstIndex(of: axis) { list.remove(at: i) }
        else { list.append(axis); if list.count > AthleteFocus.most { list.removeFirst() } }
        focus = list
    }

    private func makePDF() {
        guard let facts else { pdfURL = nil; return }
        pdfURL = ExportFiles.write(ProgressReportDocument.pdf(facts), name: facts.fileStem + ".pdf")
    }

    private func savePDF() {
        guard let facts else { return }
        exporting = Export(data: ProgressReportDocument.pdf(facts), type: .pdf, name: facts.fileStem + ".pdf")
    }

    private func saveImage() {
        guard let facts, let jpeg = ProgressReportDocument.image(facts)?.jpegData(compressionQuality: 0.92) else { failed = true; return }
        exporting = Export(data: jpeg, type: .jpeg, name: facts.fileStem + ".jpg")
    }

    private func printReport() {
        guard let pdfURL, ExportFiles.print(pdf: pdfURL) else { failed = true; return }
        logOnce()
    }

    /// A report that left the sheet is noted once in the family contacts.
    private func logOnce() {
        guard !logged else { return }
        logged = true
        data.logParentContact(studentId: studentId, type: .reportCard, note: zh ? "成长报告" : "Progress report")
    }
}
