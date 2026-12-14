import SwiftUI
import UIKit

// The progress report's share screen (iPhone / iPad). The page and its
// renderer are in Shared/Documents/ProgressReportDocument.swift.

struct ProgressReportSheet: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let student: Student

    @State private var period: ProgressReportPeriod = .term
    @State private var coachWords = ""
    @State private var focus: [DrillAttribute]?
    @State private var sharing: [Any]?
    /// A report that left this sheet is logged once in the family contacts.
    @State private var logged = false

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var skills: SkillsEvaluation? { dataManager.players.first { $0.studentId == student.id }?.skills }
    private var chosenFocus: [DrillAttribute] { focus ?? dataManager.athleteFocus(student.id) }

    private var facts: ProgressReportFacts {
        dataManager.progressReport(for: student, period: period, coachWords: coachWords, focus: chosenFocus)
    }

    var body: some View {
        let facts = facts
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker(isChinese ? "时间范围" : "Period", selection: $period) {
                        ForEach(ProgressReportPeriod.allCases) { Text($0.title(chinese: isChinese)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("report.period")

                    GeometryReader { geo in
                        let scale = min(1, geo.size.width / ProgressReportPage.size.width)
                        ProgressReportPage(facts: facts)
                            .compositingGroup()
                            .scaleEffect(scale, anchor: .topLeading)
                            .frame(width: ProgressReportPage.size.width * scale, height: ProgressReportPage.size.height * scale, alignment: .topLeading)
                            .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
                            .frame(maxWidth: .infinity)
                    }
                    .aspectRatio(ProgressReportPage.size.width / ProgressReportPage.size.height, contentMode: .fit)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(isChinese ? "成长报告预览" : "Progress report preview")
                    .accessibilityIdentifier("report.preview")

                    VStack(alignment: .leading, spacing: 8) {
                        Text(isChinese ? "接下来的重点（最多两项）" : "WHAT WE WORK ON NEXT (UP TO TWO)")
                            .font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        FlowLayout(spacing: 8) {
                            ForEach(DrillAttribute.allCases, id: \.self) { axis in
                                let on = chosenFocus.contains(axis)
                                Button { toggle(axis) } label: {
                                    Text(axis.title)
                                        .font(.subheadline.weight(on ? .semibold : .regular))
                                        .padding(.horizontal, 12).padding(.vertical, 7)
                                        .background(Capsule().fill(on ? Color.accentColor : Color(.tertiarySystemFill)))
                                        .foregroundStyle(on ? Color.white : Color.primary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("report.focus.\(axis.rawValue)")
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                        Text(isChinese ? "教练的话" : "A WORD FROM THE COACH")
                            .font(.caption.weight(.bold)).foregroundStyle(.secondary).padding(.top, 6)
                        TextField(isChinese ? "写给家长的话（只在这份报告里，不保存）" : "A few lines for the parents (on this report only, not saved)",
                                  text: $coachWords, axis: .vertical)
                            .lineLimit(3...8)
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.filmCard))
                            .accessibilityIdentifier("report.words")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(16)
                .frame(maxWidth: 700)
                .frame(maxWidth: .infinity)
            }
            .filmRoomPage()
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    action("PDF", "doc.richtext", id: "report.pdf") {
                        let url = file(facts.fileStem + ".pdf")
                        try? ProgressReportDocument.pdf(facts).write(to: url)
                        sharing = [url]
                    }
                    action(isChinese ? "图片" : "Image", "photo", id: "report.image") {
                        guard let data = ProgressReportDocument.image(facts)?.jpegData(compressionQuality: 0.92) else { return }
                        let url = file(facts.fileStem + ".jpg")
                        try? data.write(to: url)
                        sharing = [url]
                    }
                    action(isChinese ? "打印" : "Print", "printer", id: "report.print") {
                        let controller = UIPrintInteractionController.shared
                        let info = UIPrintInfo(dictionary: nil)
                        info.outputType = .general
                        info.jobName = facts.fileStem
                        controller.printInfo = info
                        controller.printingItem = ProgressReportDocument.pdf(facts)
                        controller.present(animated: true)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.filmBar)
            }
            .navigationTitle(isChinese ? "成长报告" : "Progress report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "完成" : "Done") { dismiss() }
                }
            }
            .sheet(isPresented: Binding(get: { sharing != nil }, set: { if !$0 { sharing = nil } })) {
                ShareSheet(items: sharing ?? [])
            }
        }
    }

    private func toggle(_ axis: DrillAttribute) {
        var list = chosenFocus
        if let i = list.firstIndex(of: axis) { list.remove(at: i) }
        else { list.append(axis); if list.count > AthleteFocus.most { list.removeFirst() } }
        focus = list
    }

    private func action(_ title: String, _ symbol: String, id: String, run: @escaping () -> Void) -> some View {
        Button {
            run()
            if !logged {
                logged = true
                dataManager.logParentContact(studentId: student.id, type: .reportCard,
                                             note: isChinese ? "成长报告" : "Progress report")
            }
        } label: {
            Label(title, systemImage: symbol).font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 30)
        }
        .buttonStyle(.borderedProminent)
        .accessibilityIdentifier(id)
    }

    private func file(_ name: String) -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ProgressReports", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(name)
    }
}
