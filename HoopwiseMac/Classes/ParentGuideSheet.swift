import SwiftUI
import PDFKit
import UniformTypeIdentifiers

// THE PARENT GUIDE (LEDGER CLS-007, CLS-037, CLS-038): the class's guide for
// parents, rendered from its own data (ProgramGuideDocument — the iPhone's
// document, shared): the A4 pages as they go, what is still generic (opens
// the wording), Edit Wording, Save PDF…, Save Long Image… (the single-column
// picture for WeChat), Share, Print. The wording is device-local
// (ProgramGuideStore); the letterhead is the class's organization's name.

struct ParentGuideSheet: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let program: Program

    @State private var notes = ProgramGuideNotes()
    @State private var academyName = ""
    @State private var pdfURL: URL?
    @State private var gaps: [String] = []
    @State private var errorMessage: String?
    @State private var editing = false
    @State private var exporting: ExportFile?
    @State private var failed = false
    @State private var loaded = false

    private struct ExportFile: Identifiable {
        let url: URL
        let type: UTType
        var id: URL { url }
    }

    private var current: Program { data.programs.first { $0.id == program.id } ?? program }
    private var phases: [MicroCycle] {
        data.microCycles.filter { $0.programId == program.id }.sorted { $0.phaseNumber < $1.phaseNumber }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(tr("Parent Guide", "家长版训练班指南")).font(.headline)
                Text(current.name).foregroundStyle(.secondary)
                Spacer()
                Button(tr("Edit Wording…", "编辑文字…")) { editing = true }
                    .keyboardShortcut("e")
                    .accessibilityIdentifier("parentGuide.edit")
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            if !gaps.isEmpty {
                Button { editing = true } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "text.badge.plus").foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr("Make the guide specific", "让指南更具体")).font(.callout.weight(.semibold))
                            Text(gaps.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                    .padding(10)
                    .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 20).padding(.bottom, 10)
                .accessibilityIdentifier("parentGuide.gaps")
            }
            Divider()
            Group {
                if let pdfURL {
                    GuidePagesPreview(url: pdfURL).accessibilityIdentifier("parentGuide.preview")
                } else if let errorMessage {
                    ContentUnavailableView(tr("Could not create the guide", "无法生成指南"), systemImage: "exclamationmark.triangle",
                                           description: Text(errorMessage))
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack {
                Text(tr("Language: Languages by Area ▸ Exported PDFs", "语言：分区语言 ▸ 导出的 PDF"))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                Spacer()
                if let pdfURL {
                    ShareLink(item: pdfURL) { Label(tr("Share…", "分享…"), systemImage: "square.and.arrow.up") }
                }
                Button(tr("Print…", "打印…"), action: print).keyboardShortcut("p").disabled(pdfURL == nil)
                Button(tr("Save Long Image…", "存储长图…"), action: saveLongImage).disabled(pdfURL == nil)
                    .accessibilityIdentifier("parentGuide.longImage")
                Button(tr("Save PDF…", "存储 PDF…")) {
                    if let pdfURL { exporting = ExportFile(url: pdfURL, type: .pdf) }
                }
                .keyboardShortcut("s")
                .disabled(pdfURL == nil)
                .accessibilityIdentifier("parentGuide.pdf")
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 760, height: 860)
        .accessibilityIdentifier("parentGuide.sheet")
        .onAppear {
            guard !loaded else { return }
            loaded = true
            notes = ProgramGuideStore.notes(for: program.id)
            academyName = ProgramGuideStore.academyName(for: data.organizationScope.of(program))
            regenerate()
            #if DEBUG
            if ProcessInfo.processInfo.environment["HOOPWISE_MAC_CLASS_SHEET"] == "wording" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { editing = true }
            }
            #endif
        }
        .sheet(isPresented: $editing) {
            ParentGuideWordingSheet(program: current, phases: phases, notes: $notes, academyName: $academyName) {
                ProgramGuideStore.save(notes, for: program.id)
                saveAcademyName()
                regenerate()
            }
        }
        .fileExporter(isPresented: Binding(get: { exporting != nil }, set: { if !$0 { exporting = nil } }),
                      document: DataDocument(data: exporting.flatMap { try? Data(contentsOf: $0.url) } ?? Data()),
                      contentType: exporting?.type ?? .pdf,
                      defaultFilename: exporting?.url.lastPathComponent ?? "") { result in
            if case .failure = result { failed = true }
            exporting = nil
        }
        .alert(tr("The file could not be saved", "无法存储这个文件"), isPresented: $failed) { Button(tr("OK", "好")) {} }
    }

    private func makeInput() -> ProgramGuideDocument.Input {
        ProgramGuideDocument.makeInput(program: current, dataManager: data, notes: notes, academyName: academyName,
                                       isChinese: AreaLanguage.isChinese(.exports))
    }

    /// Each rendering goes to a file of its own, so the preview reloads.
    private func regenerate() {
        let input = makeInput()
        gaps = ProgramGuideDocument.gaps(in: input)
        do {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ParentGuide-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            pdfURL = try ProgramGuideDocument.renderPDF(input, to: folder.appendingPathComponent(ProgramGuideDocument.filename(for: input) + ".pdf"))
            errorMessage = nil
        } catch {
            pdfURL = nil
            errorMessage = error.localizedDescription
        }
    }

    private func saveLongImage() {
        do {
            exporting = ExportFile(url: try ProgramGuideDocument.renderLongImage(makeInput()), type: .jpeg)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func print() {
        guard let pdfURL, let pdf = PDFDocument(url: pdfURL),
              let operation = pdf.printOperation(for: NSPrintInfo.shared, scalingMode: .pageScaleToFit, autoRotate: false) else {
            failed = true; return
        }
        operation.runModal(for: NSApp.keyWindow ?? NSWindow(), delegate: nil, didRun: nil, contextInfo: nil)
    }

    /// The name typed here goes onto the class's organization — never the
    /// other one (the home organization keeps its device-local fallback).
    private func saveAcademyName() {
        let organization = data.organizationScope.of(program)
        if organization == OrganizationStore.recordId {
            ProgramGuideStore.academyName = academyName
            return
        }
        let trimmed = academyName.trimmingCharacters(in: .whitespacesAndNewlines)
        var identity = OrganizationStore.identity(for: organization)
        guard !trimmed.isEmpty, identity.name != trimmed else { return }
        identity.name = trimmed
        data.saveOrganization(identity, logo: OrganizationStore.entry(for: organization).logoData, id: organization)
    }
}

/// The parent-facing words (CLS-038). Fields start from the class's own data
/// (introduction, phase names and descriptions); a value equal to it is not
/// stored as an override, so later edits to the class still flow through.
/// Empty optional sections are left out of the guide.
struct ParentGuideWordingSheet: View {
    @Environment(\.dismiss) private var dismiss
    let program: Program
    let phases: [MicroCycle]
    @Binding var notes: ProgramGuideNotes
    @Binding var academyName: String
    let onSave: () -> Void

    @State private var draft = ProgramGuideNotes()
    @State private var academyDraft = ""
    @State private var purposeDraft = ""
    @State private var titleDrafts: [String: String] = [:]
    @State private var summaryDrafts: [String: String] = [:]

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField(tr("Academy or club name", "学院或球队名称"), text: $academyDraft)
                        .accessibilityIdentifier("parentGuide.academy")
                } header: {
                    Text(tr("Letterhead", "抬头"))
                } footer: {
                    Text(tr("Shared by all classes. Leave empty to use the coach's name.", "所有训练班共用。留空则使用教练姓名。"))
                }
                Section {
                    editor($purposeDraft, height: 90)
                } header: {
                    Text(tr("About this class", "关于本训练班"))
                } footer: {
                    Text(tr("In plain words for parents: what this class is for and who it suits.", "用家长听得懂的话说明这个训练班的目的。"))
                }
                ForEach(phases) { phase in
                    Section {
                        TextField(tr("Phase name", "阶段名称"), text: binding(phase, in: $titleDrafts))
                        editor(binding(phase, in: $summaryDrafts), height: 70)
                    } header: {
                        Text(tr("Phase \(phase.phaseNumber)", "第\(phase.phaseNumber)阶段"))
                    } footer: {
                        Text(tr("A meaningful name, then why this phase matters and what it builds. Practice points and example activities come from the phase's objectives and drills.",
                                "给阶段起一个有意义的名字，并说明它为什么重要、会培养什么。练习重点和示例活动来自阶段的目标和训练内容。"))
                    }
                }
                Section {
                    editor($draft.sessionNote, height: 60)
                } header: {
                    Text(tr("Typical session (note)", "一节课的样子（补充说明）"))
                } footer: {
                    Text(tr("Timings and activities are read from a planned session.", "时间分配和活动取自一节已计划的训练课。"))
                }
                Section {
                    editor($draft.reviewNote, height: 60)
                } header: {
                    Text(tr("Progress and feedback", "进度与反馈"))
                } footer: {
                    Text(tr("How and when parents will hear about their child's progress.", "家长会在何时、以什么方式了解孩子的进度。"))
                }
                Section(tr("A note from the coach", "教练寄语")) {
                    editor($draft.coachNote, height: 80)
                }
                Section {
                    editor($draft.homeActivity, height: 60)
                } header: {
                    Text(tr("Try at home", "在家可以练"))
                } footer: {
                    Text(tr("Empty sections are left out of the guide.", "留空的部分不会出现在指南里。"))
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Text(tr("Kept on this Mac.", "保存在这台 Mac 上。")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(tr("Cancel", "取消"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Done", "完成"), action: save).keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("parentGuide.done")
            }
            .padding(14)
        }
        .frame(width: 600, height: 760)
        .accessibilityIdentifier("parentGuide.wording")
        .onAppear(perform: load)
    }

    private func editor(_ text: Binding<String>, height: CGFloat) -> some View {
        TextEditor(text: text)
            .font(.body)
            .frame(minHeight: height)
            .scrollContentBackground(.hidden)
            .padding(4)
            .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
    }

    private func binding(_ phase: MicroCycle, in store: Binding<[String: String]>) -> Binding<String> {
        let key = phase.id.uuidString
        return Binding(get: { store.wrappedValue[key] ?? "" }, set: { store.wrappedValue[key] = $0 })
    }

    private func load() {
        draft = notes
        academyDraft = academyName
        purposeDraft = notes.purpose.isEmpty ? (program.description ?? "") : notes.purpose
        for phase in phases {
            let key = phase.id.uuidString
            titleDrafts[key] = notes.phaseTitles[key] ?? phase.title
            let zh = LocalizationManager.shared.currentLanguage == .chinese
            summaryDrafts[key] = notes.phaseSummaries[key]
                ?? ProgramGuideDocument.defaultPhaseSummary(for: phase, program: program, isChinese: zh)
        }
    }

    private func save() {
        var result = draft
        let purpose = trimmed(purposeDraft)
        result.purpose = purpose == trimmed(program.description ?? "") ? "" : purpose
        var titles: [String: String] = [:]
        var summaries: [String: String] = [:]
        for phase in phases {
            let key = phase.id.uuidString
            let title = trimmed(titleDrafts[key] ?? "")
            if !title.isEmpty && title != trimmed(phase.title) { titles[key] = title }
            let summary = trimmed(summaryDrafts[key] ?? "")
            let zh = LocalizationManager.shared.currentLanguage == .chinese
            let fallback = trimmed(ProgramGuideDocument.defaultPhaseSummary(for: phase, program: program, isChinese: zh))
            if !summary.isEmpty && summary != fallback { summaries[key] = summary }
        }
        result.phaseTitles = titles
        result.phaseSummaries = summaries
        result.sessionNote = trimmed(result.sessionNote)
        result.reviewNote = trimmed(result.reviewNote)
        result.coachNote = trimmed(result.coachNote)
        result.homeActivity = trimmed(result.homeActivity)
        notes = result
        academyName = trimmed(academyDraft)
        onSave()
        dismiss()
    }

    private func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// The A4 pages as pictures, one under the other, on the window's grey —
/// drawn from the PDF each time it is rendered again.
private struct GuidePagesPreview: View {
    let url: URL
    @State private var pages: [NSImage] = []

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ForEach(Array(pages.enumerated()), id: \.offset) { _, page in
                    Image(nsImage: page).resizable().aspectRatio(contentMode: .fit)
                        .frame(maxWidth: 620)
                        .shadow(color: .black.opacity(0.25), radius: 4, y: 1)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .background(Color(nsColor: .underPageBackgroundColor))
        .task(id: url) {
            guard let pdf = PDFDocument(url: url) else { pages = []; return }
            pages = (0..<pdf.pageCount).compactMap { i in
                guard let page = pdf.page(at: i) else { return nil }
                let box = page.bounds(for: .mediaBox)
                return page.thumbnail(of: NSSize(width: box.width * 2, height: box.height * 2), for: .mediaBox)
            }
        }
    }
}
