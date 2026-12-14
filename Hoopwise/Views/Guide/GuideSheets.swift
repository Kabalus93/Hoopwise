import SwiftUI
import UIKit

// The Guide's printed sheets' share screens (iPhone / iPad). The pages, their
// facts and the renderer are in Shared/Documents/GuideSheetDocument.swift.

private let pageSize = GuideSheetRenderer.pageSize

// MARK: Share sheets

private struct GuideSheetShare: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let fileStem: String
    let pages: [AnyView]
    let previewId: String
    @State private var sharing: [Any]?

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let scale = min((geo.size.width - 32) / pageSize.width, 1)
                ScrollView {
                    VStack(spacing: 16) {
                        ForEach(pages.indices, id: \.self) { i in
                            pages[i]
                                .compositingGroup()
                                .scaleEffect(scale)
                                .frame(width: pageSize.width * scale, height: pageSize.height * scale)
                                .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                }
                .accessibilityIdentifier(previewId)
            }
            .filmRoomPage()
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    Button {
                        let url = file(fileStem + ".pdf")
                        try? GuideSheetRenderer.pdf(pages).write(to: url)
                        sharing = [url]
                    } label: { Label("PDF", systemImage: "doc.richtext").frame(maxWidth: .infinity, minHeight: 30) }
                    .accessibilityIdentifier("guideSheet.pdf")
                    Button {
                        let controller = UIPrintInteractionController.shared
                        let info = UIPrintInfo(dictionary: nil)
                        info.outputType = .general
                        info.jobName = title
                        controller.printInfo = info
                        controller.printingItem = GuideSheetRenderer.pdf(pages)
                        controller.present(animated: true)
                    } label: { Label(zh ? "打印" : "Print", systemImage: "printer").frame(maxWidth: .infinity, minHeight: 30) }
                    .accessibilityIdentifier("guideSheet.print")
                }
                .buttonStyle(.borderedProminent)
                .font(.body.weight(.semibold))
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.filmBar)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(zh ? "完成" : "Done") { dismiss() } }
            }
            .sheet(isPresented: Binding(get: { sharing != nil }, set: { if !$0 { sharing = nil } })) {
                ShareSheet(items: sharing ?? [])
            }
        }
    }

    private func file(_ name: String) -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("GuideSheets", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(name)
    }
}

struct GuidePhaseSheetShare: View {
    private let facts: GuidePhaseSheetFacts?
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    init(program: Program, guide: GuideClass) {
        facts = GuidePhaseSheetFacts.make(program: program, guide: guide)
    }

    /// The pathway's own phase, no class (the age category page).
    init(pathway: Guide.Pathway, phase: Int) {
        facts = GuidePhaseSheetFacts.make(age: pathway.age, track: pathway.track, phaseNumber: phase,
                                          className: "\(pathway.age) \(pathway.track)")
    }

    var body: some View {
        if let facts {
            GuideSheetShare(title: zh ? "阶段计划单" : "Phase sheet", fileStem: facts.fileStem,
                            pages: GuideSheetRenderer.phasePages(facts), previewId: "guideSheet.phase")
        }
    }
}

struct GuideSessionSheetShare: View {
    let session: SessionEvent
    let plan: GuideFill.Plan
    let pathway: Guide.Pathway
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let facts = GuideSessionSheetFacts.make(session: session, plan: plan, pathway: pathway)
        GuideSheetShare(title: zh ? "课程单" : "Session sheet", fileStem: facts.fileStem,
                        pages: GuideSheetRenderer.sessionPages(facts), previewId: "guideSheet.session")
    }
}
