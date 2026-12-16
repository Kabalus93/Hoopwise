import SwiftUI
import UIKit

// The Guide's weekly sheet, set up and shared (iPhone / iPad). The pages, their
// facts and the pace are in Shared/Documents/GuideWeeklySheet.swift.

struct GuideWeeklySheetShare: View {
    @EnvironmentObject private var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    let age: String
    @State private var settings: GuideWeeklySettings?
    @State private var pages: [AnyView] = []
    @State private var stem = "Guide"
    @State private var sharing: [Any]?
    @State private var working = false
    @State private var facts: GuideWeeklyFacts?
    @State private var editing: GuideWeeklyEditTarget?

    private let g = Guide.shared
    private let pageSize = GuideSheetRenderer.pageSize
    private var zh: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let scale = min((geo.size.width - 32) / pageSize.width, 1)
                ScrollView {
                    VStack(spacing: 16) {
                        if let binding = Binding($settings) { controls(binding) }
                        if let facts {
                            GuideWeeklyChangesList(facts: facts, age: age) { editing = GuideWeeklyEditTarget(item: $0) }
                                .padding(.horizontal, 16)
                                .frame(maxWidth: 620, alignment: .leading)
                        }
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
                .accessibilityIdentifier("guideWeekly.preview")
                .environment(\.guideWeeklyEdit) { editing = GuideWeeklyEditTarget(item: $0) }
            }
            .filmRoomPage()
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    Button { share() } label: {
                        Label(zh ? "分享 PDF" : "Share PDF", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 30)
                    }
                    .accessibilityIdentifier("guideWeekly.share")
                    Button { printPages() } label: {
                        Label(zh ? "打印" : "Print", systemImage: "printer").frame(maxWidth: .infinity, minHeight: 30)
                    }
                    .accessibilityIdentifier("guideWeekly.print")
                }
                .buttonStyle(.borderedProminent)
                .font(.body.weight(.semibold))
                .disabled(pages.isEmpty || working)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.filmBar)
            }
            .navigationTitle(zh ? "每周训练单" : "Weekly sheet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(zh ? "完成" : "Done") { dismiss() } }
            }
            .sheet(item: $editing) { target in
                GuideWeeklyItemEditor(item: target.item, age: age)
                    .environmentObject(dataManager)
            }
            .sheet(isPresented: Binding(get: { sharing != nil }, set: { if !$0 { sharing = nil } })) {
                ShareSheet(items: sharing ?? [])
            }
            .onAppear {
                if settings == nil {
                    settings = GuideWeeklySettings.suggested(age: age, programs: dataManager.programs,
                                                             sessions: dataManager.sessionEvents)
                }
            }
            .task(id: BuildKey(settings: settings, edits: GuideWeeklyEditStore.shared.edits)) { build() }
        }
    }

    private func controls(_ s: Binding<GuideWeeklySettings>) -> some View {
        let season = s.wrappedValue.seasonWeeks()
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(zh ? "级别" : "Levels").font(.subheadline.weight(.semibold))
                Spacer()
                ForEach(["C", "B", "A"].filter { g.pathway(age: age, track: $0) != nil }, id: \.self) { t in
                    let on = s.wrappedValue.tracks.contains(t)
                    Button {
                        var tracks = s.wrappedValue.tracks
                        if on { if tracks.count > 1 { tracks.removeAll { $0 == t } } } else { tracks.append(t) }
                        s.wrappedValue.tracks = ["C", "B", "A"].filter(tracks.contains)
                    } label: {
                        Text(zh ? "\(t)级" : "Level \(t)")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(on ? GuideWeeklyFacts.tint(t) : Color.secondary.opacity(0.14), in: Capsule())
                            .foregroundStyle(on ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("guideWeekly.level.\(t)")
                }
            }
            Stepper(value: s.week, in: 1...max(season, 1)) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(zh ? "第 \(s.wrappedValue.week) 周" : "Week \(s.wrappedValue.week)").font(.headline)
                    Text(zh ? "共 \(season) 周" : "of \(season) in the season").font(.caption).foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("guideWeekly.week")
            HStack {
                Text(zh ? "每周课次" : "Sessions a week").font(.subheadline)
                Spacer()
                Picker("", selection: s.perWeek) { ForEach(1...3, id: \.self) { Text("\($0)").tag($0) } }
                    .pickerStyle(.segmented).frame(width: 150)
                    .accessibilityIdentifier("guideWeekly.perWeek")
            }
            HStack {
                Text(zh ? "一张单上几周" : "Weeks on the sheet").font(.subheadline)
                Spacer()
                Picker("", selection: s.weeks) { Text("1").tag(1); Text("2").tag(2) }
                    .pickerStyle(.segmented).frame(width: 150)
                    .accessibilityIdentifier("guideWeekly.weeks")
            }
            HStack {
                Text(zh ? "语言" : "Language").font(.subheadline)
                Spacer()
                Picker("", selection: s.chineseFirst) {
                    Text("中文在前").tag(true)
                    Text("English first").tag(false)
                }
                .pickerStyle(.segmented).frame(width: 220)
                .accessibilityIdentifier("guideWeekly.language")
            }
            Text(zh ? "一周 = 这周的课次，按指南的节奏数：每个阶段 20 节课。"
                    : "A week is that week's sessions, counted at the Guide's pace: 20 held sessions a phase.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .frame(maxWidth: 620)
        .padding(.horizontal, 16)
        .onChange(of: s.wrappedValue.perWeek) { _, _ in
            s.wrappedValue.week = min(s.wrappedValue.week, s.wrappedValue.seasonWeeks())
        }
    }

    private func build() {
        guard let settings else { return }
        settings.remember()
        let facts = GuideWeeklyFacts.make(settings, organizationId: dataManager.organizationForNewRecords,
                                          edits: GuideWeeklyEditStore.shared.edits)
        self.facts = facts
        stem = facts.fileStem
        pages = GuideWeeklyRenderer.pages(facts)
    }

    private func share() {
        working = true
        defer { working = false }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("GuideWeekly-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(stem + ".pdf")
        do {
            try GuideSheetRenderer.pdf(pages).write(to: url)
            sharing = [url]
        } catch {}
    }

    private func printPages() {
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = stem
        controller.printInfo = info
        controller.printingItem = GuideSheetRenderer.pdf(pages)
        controller.present(animated: true)
    }
}

/// What the sheet is rebuilt for: the choices and the coach's changes.
private struct BuildKey: Hashable {
    var settings: GuideWeeklySettings?
    var edits: [String: GuideWeeklyReplacement]
}
