import SwiftUI

// SENDING AND EXPORTING A REEL (Film Study step 4 — 10 Dec 2026, the agreed
// board "4 · Send the finished reel"). Single clips were filed by their tags
// while cutting; this is for the FINISHED reel:
// · LINKED — a player you study, a play, a drill: the reel itself shows on
//   that page and follows every later edit (`StudyReel.sentTo`);
// · COPY — an athlete: the reel exported as a video with the drawings and
//   voice burned in, in Photos › Hoopwise › <athlete> and their media; it
//   stays as it was sent.
// Export: a video to Photos or the share sheet, 16:9, 9:16 or 1:1.

private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

struct ReelSendSheet: View {
    let reelId: UUID
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var tags: [FilmTag] = []
    @State private var choosing = false
    @State private var sending = false
    @State private var outcome: String?

    private var reel: StudyReel? { dataManager.studyReel(reelId) }

    var body: some View {
        NavigationStack {
            Form {
                if let reel {
                    Section {
                        HStack(spacing: 12) {
                            Image(systemName: "film.stack").font(.title2).foregroundStyle(Color.accentColor)
                                .frame(width: 52, height: 52)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(0.14)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(reel.title).font(.headline)
                                Text(summary(reel)).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Section {
                        if tags.isEmpty {
                            Text(isChinese ? "还没有选择发送到哪里。" : "Nowhere chosen yet.").foregroundStyle(.secondary)
                        }
                        ForEach(tags) { tag in
                            HStack {
                                FilmTagChip(tag: tag)
                                Spacer()
                                Text(tag.isLinked ? (isChinese ? "链接 · 随编辑更新" : "Linked · updates when you edit")
                                                  : (isChinese ? "副本 · 保持发送时的样子" : "Copy · stays as sent"))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .onDelete { tags.remove(atOffsets: $0) }
                        Button { choosing = true } label: {
                            Label(isChinese ? "选择发送到…" : "Choose where…", systemImage: "plus")
                        }
                        .accessibilityIdentifier("reel.send.choose")
                    } header: {
                        Text(isChinese ? "发送到——一个或多个" : "SEND TO — ONE OR SEVERAL")
                    } footer: {
                        Text(isChinese
                             ? "研究的球员、战术和训练得到这个剪辑的链接：页面上直接显示它，以后修改也会跟着更新。学员得到一段视频副本（标注和旁白已合成），存进“照片”和他们的媒体库。单个片段在剪辑时已按标签归档，这里发送的是完成的剪辑。"
                             : "A player you study, a play and a drill get the reel LINKED: it shows on their page and follows later edits. An athlete gets a COPY — a video with the drawings and voice burned in, in Photos and their media. Single clips were already filed by their tags while cutting — this sends the finished reel.")
                    }
                    if !ReelExport.burnsDrawings, tags.contains(where: { !$0.isLinked }) {
                        Section {
                            Label(isChinese ? "在模拟器上副本不含标注。" : "On the simulator a copy has no drawings.", systemImage: "exclamationmark.triangle")
                                .font(.footnote).foregroundStyle(.orange)
                        }
                    }
                    if let outcome {
                        Section { Text(outcome).font(.footnote) }
                    }
                }
            }
            .navigationTitle(isChinese ? "发送完成的剪辑" : "Send the finished reel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(isChinese ? "关闭" : "Close") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if sending {
                        ProgressView()
                    } else {
                        Button(isChinese ? "发送到 \(tags.count) 处" : "Send to \(tags.count)") { Task { await send() } }
                            .disabled(tags.isEmpty || (reel?.clips.isEmpty ?? true))
                            .accessibilityIdentifier("reel.send.go")
                    }
                }
            }
            .sheet(isPresented: $choosing) { FilmTagPicker(tags: $tags).environmentObject(dataManager) }
            .onAppear { tags = reel?.sentTo ?? [] }
        }
        .presentationSizing(.page)
    }

    private func summary(_ reel: StudyReel) -> String {
        let length = FilmStudy.length(reel.duration)
        let n = reel.clips.count, d = reel.drawingCount
        if isChinese { return "\(length) · \(n) 个片段 · \(d) 个标注" + (reel.voice != nil ? " · 旁白" : "") }
        return "\(length) · \(n) \(n == 1 ? "clip" : "clips") · \(d) \(d == 1 ? "drawing" : "drawings")" + (reel.voice != nil ? " · voice-over" : "")
    }

    private func send() async {
        guard let reel else { return }
        sending = true
        defer { sending = false }
        let linked = tags.filter(\.isLinked)
        dataManager.setReel(reelId) { $0.sentTo = linked }
        let athletes = tags.filter { $0.kind == .athlete }.compactMap(\.uuid)
        var lines: [String] = []
        if !linked.isEmpty {
            lines.append(isChinese ? "已链接到 \(linked.count) 处。" : "Linked to \(linked.count) \(linked.count == 1 ? "place" : "places").")
        }
        if !athletes.isEmpty {
            do {
                let voice = reel.voice != nil && dataManager.reelVoiceData(reel.id) != nil ? ReelVoiceFiles.url(reel: reel.id) : nil
                let url = try await ReelExport.export(reel, aspect: .wide, voice: voice)
                defer { try? FileManager.default.removeItem(at: url) }
                guard let id = await ReelExport.saveToPhotos(url, album: isChinese ? "录像研究" : "Film Study") else {
                    throw NSError(domain: "Reel", code: 12, userInfo: [NSLocalizedDescriptionKey: isChinese ? "无法存进“照片”" : "Could not save to Photos"])
                }
                for athlete in athletes {
                    let name = dataManager.students.first { $0.id == athlete }?.name ?? ""
                    if !name.isEmpty { PhotoVault.file(localIds: [id], inAlbumFor: name) }
                }
                dataManager.addToVaults(PhotoVault.entries(localIds: [id]), studentIds: athletes)
                lines.append(isChinese ? "视频副本已存进 \(athletes.count) 名学员的媒体库。" : "A video copy is in \(athletes.count) \(athletes.count == 1 ? "athlete's" : "athletes'") media.")
            } catch {
                lines.append((isChinese ? "副本没能做好：" : "The copy could not be made: ") + error.localizedDescription)
            }
        }
        outcome = lines.joined(separator: " ")
    }
}

struct ReelExportSheet: View {
    let reelId: UUID
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var aspect: ReelAspect = .wide
    @State private var working = false
    @State private var shared: URL?
    @State private var outcome: String?

    var body: some View {
        NavigationStack {
            Form {
                Section(isChinese ? "画面" : "Shape") {
                    Picker("", selection: $aspect) {
                        ForEach(ReelAspect.allCases) { Text($0.title(chinese: isChinese)).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden()
                    .accessibilityIdentifier("reel.export.aspect")
                    Text(aspect == .wide ? (isChinese ? "整个画面，必要时留黑边。" : "The whole picture, with bars where shapes differ.")
                                         : (isChinese ? "填满画面，居中裁切。" : "Fills the frame, cropped around the centre."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    Button { Task { await run(save: true) } } label: {
                        Label(isChinese ? "存进“照片”" : "Save to Photos", systemImage: "photo.on.rectangle")
                    }
                    .disabled(working)
                    .accessibilityIdentifier("reel.export.photos")
                    Button { Task { await run(save: false) } } label: {
                        Label(isChinese ? "分享…" : "Share…", systemImage: "square.and.arrow.up")
                    }
                    .disabled(working)
                    .accessibilityIdentifier("reel.export.share")
                } footer: {
                    Text(ReelExport.burnsDrawings
                         ? (isChinese ? "标注和旁白会合成进视频。" : "The drawings and the voice-over are burned into the video.")
                         : (isChinese ? "在模拟器上导出的视频不含标注。" : "On the simulator the video is exported without its drawings."))
                }
                if working { Section { HStack { ProgressView(); Text(isChinese ? "正在制作视频…" : "Making the video…") } } }
                if let outcome { Section { Text(outcome).font(.footnote) } }
            }
            .navigationTitle(isChinese ? "导出" : "Export")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(isChinese ? "完成" : "Done") { dismiss() } } }
            .sheet(item: Binding(get: { shared.map { SharedFile(url: $0) } }, set: { if $0 == nil { shared = nil } })) { file in
                ShareSheet(items: [file.url])
            }
        }
        .presentationDetents([.medium, .large])
    }

    private struct SharedFile: Identifiable { let url: URL; var id: String { url.path } }

    private func run(save: Bool) async {
        guard let reel = dataManager.studyReel(reelId) else { return }
        working = true
        defer { working = false }
        do {
            let voice = reel.voice != nil && dataManager.reelVoiceData(reel.id) != nil ? ReelVoiceFiles.url(reel: reel.id) : nil
            let url = try await ReelExport.export(reel, aspect: aspect, voice: voice)
            if save {
                let id = await ReelExport.saveToPhotos(url, album: isChinese ? "录像研究" : "Film Study")
                try? FileManager.default.removeItem(at: url)
                outcome = id != nil ? (isChinese ? "已存进“照片”› Hoopwise。" : "Saved to Photos › Hoopwise.")
                                    : (isChinese ? "没能存进“照片”。" : "Could not save to Photos.")
            } else {
                shared = url
            }
        } catch {
            outcome = (isChinese ? "导出失败：" : "Export failed: ") + error.localizedDescription
        }
    }
}

/// The reels sent (linked) to a place, on that place's page.
struct ReelsSentCard: View {
    let kind: FilmTag.Kind
    let ref: String
    var aspect: UUID? = nil
    @EnvironmentObject var dataManager: DataManager

    var body: some View {
        let reels = ReelStore.shared.reels(sentTo: kind, ref: ref, aspect: aspect)
        if !reels.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label {
                    Text(isChinese ? "剪辑" : "REELS").font(.caption2.weight(.bold)).monospaced()
                } icon: { Image(systemName: "film.stack").font(.caption) }
                .foregroundStyle(Color.accentColor)
                ForEach(reels) { reel in
                    NavigationLink(destination: ReelScreen(reelId: reel.id).environmentObject(dataManager)) {
                        HStack(spacing: 10) {
                            Image(systemName: "play.rectangle.fill").font(.title3).foregroundStyle(Color.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(reel.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                Text(FilmStudy.length(reel.duration) + " · " + (isChinese ? "\(reel.clips.count) 个片段" : "\(reel.clips.count) clips"))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("reels.sent.row")
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .filmGlass(.regular, in: .rect(cornerRadius: 22))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("reels.sent")
        }
    }
}
