import SwiftUI
import UIKit

// Share the phase grid (iPhone / iPad): preview, PDF, print. Chinese first.

struct GuidePhaseGridShare: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let target: GuidePhaseGridTarget

    @State private var track: String
    @State private var phase: Int
    @State private var chineseFirst = UserDefaults.standard.object(forKey: "guide.phaseGrid.chineseFirst") as? Bool ?? true
    @State private var pages: [AnyView] = []
    @State private var sharing: [Any]?
    @State private var facts: GuidePhaseGridFacts?

    init(target: GuidePhaseGridTarget) {
        self.target = target
        _track = State(initialValue: target.track)
        _phase = State(initialValue: target.phase)
    }

    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var pageSize: CGSize { GuideSheetRenderer.landscapeSize }
    private var pathway: Guide.Pathway? { Guide.shared.pathway(age: target.age, track: track) }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let scale = min((geo.size.width - 32) / pageSize.width, 1)
                ScrollView {
                    VStack(spacing: 16) {
                        controls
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
                .accessibilityIdentifier("phaseGrid.preview")
            }
            .filmRoomPage()
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    Button { share() } label: {
                        Label(zh ? "分享 PDF" : "Share PDF", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 30)
                    }
                    .accessibilityIdentifier("phaseGrid.sharePdf")
                    Button { printPages() } label: {
                        Label(zh ? "打印" : "Print", systemImage: "printer").frame(maxWidth: .infinity, minHeight: 30)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(pages.isEmpty)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.filmBar)
            }
            .navigationTitle(zh ? "阶段计划" : "Phase plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(zh ? "完成" : "Done") { dismiss() } }
            }
            .sheet(isPresented: Binding(get: { sharing != nil }, set: { if !$0 { sharing = nil } })) {
                ShareSheet(items: sharing ?? [])
            }
            .onAppear { build() }
            .onChange(of: track) { _, _ in build() }
            .onChange(of: phase) { _, _ in build() }
            .onChange(of: chineseFirst) { _, _ in
                UserDefaults.standard.set(chineseFirst, forKey: "guide.phaseGrid.chineseFirst")
                build()
            }
        }
        .presentationSizing(.page)
    }

    @ViewBuilder
    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            if target.programId == nil {
                Picker(zh ? "级别" : "Level", selection: $track) {
                    ForEach(["C", "B", "A"].filter { Guide.shared.pathway(age: target.age, track: $0) != nil }, id: \.self) {
                        Text(zh ? "\($0)级" : "Level \($0)").tag($0)
                    }
                }
                .pickerStyle(.segmented)
                if let pathway {
                    Picker(zh ? "阶段" : "Phase", selection: $phase) {
                        ForEach(pathway.phases, id: \.phase) { p in
                            Text(zh ? "第 \(p.phase) 阶段" : "Phase \(p.phase)").tag(p.phase)
                        }
                    }
                }
            }
            Picker(zh ? "语言" : "Language", selection: $chineseFirst) {
                Text("中文在前").tag(true)
                Text("English first").tag(false)
            }
            .pickerStyle(.segmented)
        }
        .padding(16)
        .frame(maxWidth: 620)
    }

    private func build() {
        if let id = target.programId, let program = dataManager.programs.first(where: { $0.id == id }) {
            facts = GuidePhaseGridFacts.ofClass(program, sessions: dataManager.sessionEvents, drills: dataManager.drills,
                                                phase: target.phase, chineseFirst: chineseFirst)
        } else {
            facts = GuidePhaseGridFacts.guide(age: target.age, track: track, phase: phase, chineseFirst: chineseFirst)
        }
        pages = facts.map { GuidePhaseGridRenderer.pages($0) } ?? []
    }

    private func file() -> URL {
        let stem = facts?.fileStem ?? "PhasePlan"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(stem + ".pdf")
        try? GuideSheetRenderer.pdf(pages, size: pageSize).write(to: url)
        return url
    }

    private func share() { sharing = [file()] }

    private func printPages() {
        let controller = UIPrintInteractionController.shared
        controller.printingItem = GuideSheetRenderer.pdf(pages, size: pageSize)
        controller.present(animated: true)
    }
}
