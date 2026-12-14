import SwiftUI

// The game sheet's share screen (iPhone / iPad). The sheet itself — facts,
// page and renderer — is in Shared/Documents/GameSheetDocument.swift.

/// Preview, then PDF / picture / print.
struct GameSheetShareSheet: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let session: SessionEvent
    @State private var sharing: [Any]?

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var facts: GameSheetFacts {
        let stored = dataManager.sessionEvents.first { $0.id == session.id } ?? session
        return GameSheetFacts.make(session: stored, dataManager: dataManager, chinese: AreaLanguage.isChinese(.exports))
    }

    var body: some View {
        let facts = facts
        NavigationStack {
            GeometryReader { geo in
                let scale = min((geo.size.width - 32) / GameSheetPage.size.width,
                                (geo.size.height - 24) / GameSheetPage.size.height)
                GameSheetPage(facts: facts)
                    .compositingGroup()
                    .scaleEffect(scale)
                    .frame(width: GameSheetPage.size.width * scale, height: GameSheetPage.size.height * scale)
                    .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(isChinese ? "比赛计划单预览" : "Game sheet preview")
                    .accessibilityIdentifier("gameSheet.preview")
            }
            .filmRoomPage()
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    action(isChinese ? "PDF" : "PDF", "doc.richtext", id: "gameSheet.pdf") {
                        let url = file(facts.fileStem + ".pdf")
                        try? GameSheetDocument.pdf(facts).write(to: url)
                        sharing = [url]
                    }
                    action(isChinese ? "图片" : "Image", "photo", id: "gameSheet.image") {
                        guard let data = GameSheetDocument.image(facts)?.jpegData(compressionQuality: 0.92) else { return }
                        let url = file(facts.fileStem + ".jpg")
                        try? data.write(to: url)
                        sharing = [url]
                    }
                    action(isChinese ? "打印" : "Print", "printer", id: "gameSheet.print") {
                        let controller = UIPrintInteractionController.shared
                        let info = UIPrintInfo(dictionary: nil)
                        info.outputType = .general
                        info.jobName = facts.title
                        controller.printInfo = info
                        controller.printingItem = GameSheetDocument.pdf(facts)
                        controller.present(animated: true)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.filmBar)
            }
            .navigationTitle(isChinese ? "比赛计划单" : "Game sheet")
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

    private func action(_ title: String, _ symbol: String, id: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(title, systemImage: symbol)
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 30)
        }
        .buttonStyle(.borderedProminent)
        .accessibilityIdentifier(id)
    }

    private func file(_ name: String) -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("GameSheets", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(name)
    }
}
