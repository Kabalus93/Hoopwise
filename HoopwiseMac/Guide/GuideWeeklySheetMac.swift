import SwiftUI
import PDFKit
import AppKit
import UniformTypeIdentifiers

// The Guide's weekly sheet on the Mac (16 Dec 2026): the choices on the left,
// the PDF as it will go on the right, Share… / Print… / Save PDF…. The pages,
// their facts and the pace are in Shared/Documents/GuideWeeklySheet.swift.

struct GuideWeeklySheetMac: View {
    @EnvironmentObject private var data: DataManager
    @Environment(\.dismiss) private var dismiss
    let age: String
    @State private var settings: GuideWeeklySettings?
    @State private var url: URL?
    @State private var saving = false
    @State private var failed = false

    private let g = Guide.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if let s = Binding($settings) { controls(s).frame(width: 290) }
                Divider()
                Group {
                    if let url { PDFPreview(url: url) } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityIdentifier("guideWeekly.preview")
            }
            Divider()
            HStack {
                Text(url?.lastPathComponent ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                if let url {
                    ShareLink(item: url) { Label(tr("Share…", "分享…"), systemImage: "square.and.arrow.up") }
                        .accessibilityIdentifier("guideWeekly.share")
                }
                Button(tr("Print…", "打印…")) { printPDF() }.keyboardShortcut("p").disabled(url == nil)
                Button(tr("Save PDF…", "存储 PDF…")) { saving = true }.keyboardShortcut("s").disabled(url == nil)
                Button(tr("Done", "完成")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 1000, height: 820)
        .onAppear {
            if settings == nil {
                settings = GuideWeeklySettings.suggested(age: age, programs: data.programs, sessions: data.sessionEvents)
            }
        }
        .task(id: settings) { build() }
        .fileExporter(isPresented: $saving,
                      document: DataDocument(data: url.flatMap { try? Data(contentsOf: $0) } ?? Data()),
                      contentType: .pdf, defaultFilename: url?.lastPathComponent ?? "Guide.pdf") { result in
            if case .failure = result { failed = true }
        }
        .alert(tr("The file could not be saved", "无法存储这个文件"), isPresented: $failed) { Button(tr("OK", "好")) {} }
    }

    private func controls(_ s: Binding<GuideWeeklySettings>) -> some View {
        let season = s.wrappedValue.seasonWeeks()
        return Form {
            Section {
                Text(tr("Weekly sheet · \(age)", "每周训练单 · \(age)")).font(.title3.weight(.semibold))
                Text(tr("For your coaches: each level's week, in the Guide's three blocks, as a table of goals, items and details.",
                        "给教练们：每个级别这一周的内容，按指南的三个板块，分成目标、项目、细节。"))
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section(tr("Levels", "级别")) {
                ForEach(["C", "B", "A"].filter { g.pathway(age: age, track: $0) != nil }, id: \.self) { t in
                    Toggle(isOn: Binding(get: { s.wrappedValue.tracks.contains(t) }, set: { on in
                        var tracks = s.wrappedValue.tracks
                        if on { tracks.append(t) } else if tracks.count > 1 { tracks.removeAll { $0 == t } }
                        s.wrappedValue.tracks = ["C", "B", "A"].filter(tracks.contains)
                    })) {
                        Text(g.trackTitle(t, chinese: LocalizationManager.shared.currentLanguage == .chinese))
                    }
                    .accessibilityIdentifier("guideWeekly.level.\(t)")
                }
            }
            Section(tr("Week", "周")) {
                Stepper(tr("Week \(s.wrappedValue.week) of \(season)", "第 \(s.wrappedValue.week) 周（共 \(season) 周）"),
                        value: s.week, in: 1...max(season, 1))
                    .accessibilityIdentifier("guideWeekly.week")
                Picker(tr("Sessions a week", "每周课次"), selection: s.perWeek) { ForEach(1...3, id: \.self) { Text("\($0)").tag($0) } }
                    .accessibilityIdentifier("guideWeekly.perWeek")
                Picker(tr("Weeks on the sheet", "一张单上几周"), selection: s.weeks) { Text("1").tag(1); Text("2").tag(2) }
                    .accessibilityIdentifier("guideWeekly.weeks")
            }
            Section(tr("Language", "语言")) {
                Picker(tr("First", "在前"), selection: s.chineseFirst) {
                    Text("中文在前").tag(true)
                    Text("English first").tag(false)
                }
                .pickerStyle(.radioGroup)
                .accessibilityIdentifier("guideWeekly.language")
            }
            Section {
                Text(tr("A week is that week's sessions, counted at the Guide's pace: 20 held sessions a phase.",
                        "一周 = 这周的课次，按指南的节奏数：每个阶段 20 节课。"))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onChange(of: s.wrappedValue.perWeek) { _, _ in
            s.wrappedValue.week = min(s.wrappedValue.week, s.wrappedValue.seasonWeeks())
        }
    }

    private func build() {
        guard let settings else { return }
        settings.remember()
        let facts = GuideWeeklyFacts.make(settings, organizationId: data.organizationForNewRecords)
        url = GuideSheetFile.write(GuideWeeklyRenderer.pages(facts), stem: facts.fileStem)
    }

    private func printPDF() {
        guard let url, let pdf = PDFDocument(url: url),
              let operation = pdf.printOperation(for: NSPrintInfo.shared, scalingMode: .pageScaleToFit, autoRotate: false) else {
            failed = true; return
        }
        operation.runModal(for: NSApp.keyWindow ?? NSWindow(), delegate: nil, didRun: nil, contextInfo: nil)
    }
}
