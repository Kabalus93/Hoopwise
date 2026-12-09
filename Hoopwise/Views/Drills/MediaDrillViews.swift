import SwiftUI
import PhotosUI
import Photos

// MEDIA DRILLS ON SCREEN (3 Dec 2026, Luther — Models/MediaDrill.swift): the
// form that makes one (name, description, clips from Photos, an optional court
// drawing), its row in the drills library's Media drills section, and the line
// under its row in a session's plan that opens the clips while coaching. The
// drill's own page shows its clips with the shared ClipsCard / ClipViewer.

/// New media drill. `clips` starts it from footage already picked (a session
/// clip being saved to the library).
struct MediaDrillForm: View {
    @EnvironmentObject var dataManager: DataManager
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var description = ""
    @State private var clips: [SessionClip]
    @State private var drawing: DrillDrawing?
    @State private var drawingOpen = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var importingFiles = false
    @State private var access = PhotoVault.hasAccess
    @FocusState private var nameFocused: Bool

    init(clips: [SessionClip] = []) {
        // A copy of its own: the session's clip keeps its id and its note.
        // The copy takes the clip's moments and its trim with it.
        _clips = State(initialValue: clips.map {
            SessionClip(media: $0.media, note: $0.note, moments: $0.moments, trim: $0.trim)
        })
        _description = State(initialValue: clips.count == 1 ? (clips[0].trimmedNote ?? "") : "")
    }

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(isChinese ? "名称" : "Name", text: $name)
                        .focused($nameFocused)
                        .accessibilityIdentifier("mediaDrill.name")
                    TextField(isChinese ? "说明：练什么、看什么" : "Description: what it trains, what to look for",
                              text: $description, axis: .vertical)
                        .lineLimit(3...8)
                        .accessibilityIdentifier("mediaDrill.description")
                }

                Section {
                    if clips.isEmpty {
                        Text(isChinese ? "用 + 从“照片”添加视频或照片。" : "Add videos or photos from Photos with +.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else if !access {
                        Button { Task { access = await PhotoVault.requestAccess() } } label: {
                            Label(isChinese ? "允许访问照片以查看" : "Allow access to Photos to see them", systemImage: "lock")
                        }
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(SessionClipAssets.resolve(clips), id: \.clip.id) { item in
                                    VaultThumbnail(asset: item.asset, side: 300)
                                        .frame(width: 140, height: 92)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .overlay(alignment: .topTrailing) {
                                            Button { clips.removeAll { $0.id == item.clip.id } } label: {
                                                Image(systemName: "xmark.circle.fill")
                                                    .font(.title3)
                                                    .symbolRenderingMode(.palette)
                                                    .foregroundStyle(.white, .black.opacity(0.6))
                                                    .padding(4)
                                            }
                                            .buttonStyle(.plain)
                                            .accessibilityLabel(isChinese ? "移出" : "Remove")
                                            .accessibilityIdentifier("mediaDrill.clip.remove")
                                        }
                                        .accessibilityIdentifier("mediaDrill.clip")
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                    }
                } header: {
                    HStack {
                        Text(isChinese ? "视频片段" : "Clips")
                        if !clips.isEmpty { Text("· \(clips.count)") }
                        Spacer()
                        VaultAddButton(picked: $picked, importingFiles: $importingFiles,
                                       matching: .any(of: [.videos, .images]), identifier: "mediaDrill.clips.add")
                            .textCase(nil)
                    }
                } footer: {
                    Text(isChinese ? "视频仍保存在“照片”里；通过 iCloud 照片，你的其他设备上也能看到。"
                                   : "The footage stays in Photos; through iCloud Photos it shows on your other devices too.")
                }

                Section {
                    if let drawing {
                        DrillDrawingPlayer(drawing: drawing)
                            .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                            .listRowBackground(Color.clear)
                        Button { drawingOpen = true } label: {
                            Label(isChinese ? "编辑图示" : "Edit diagram", systemImage: "pencil.and.outline")
                        }
                        Button(role: .destructive) { self.drawing = nil } label: {
                            Label(isChinese ? "移除图示" : "Remove diagram", systemImage: "trash")
                        }
                    } else {
                        Button { drawingOpen = true } label: {
                            Label(isChinese ? "在球场上绘制" : "Draw on the court", systemImage: "pencil.and.outline")
                        }
                        .accessibilityIdentifier("mediaDrill.draw")
                    }
                } header: {
                    Text(isChinese ? "图示（可选）" : "Diagram (optional)")
                }
            }
            .navigationTitle(isChinese ? "新建视频训练" : "New Media Drill")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(isChinese ? "取消" : "Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isChinese ? "创建" : "Create") { create() }
                        .disabled(trimmedName.isEmpty)
                        .accessibilityIdentifier("mediaDrill.create")
                }
            }
            .fullScreenCover(isPresented: $drawingOpen) {
                DrillDrawingEditor(drawing: drawing ?? DrillDrawing.new()) { drawing = $0 }
            }
            .onChange(of: picked) { _, items in
                let ids = items.compactMap(\.itemIdentifier)
                picked = []
                file(ids)
            }
            .vaultFileImport(isPresented: $importingFiles) { ids in file(ids) }
            .onAppear { if name.isEmpty { nameFocused = true } }
        }
    }

    private func file(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        Task {
            access = await PhotoVault.requestAccess()
            clips = SessionClips.adding(PhotoVault.entries(localIds: ids), to: clips)
        }
    }

    private func create() {
        let id = UUID()
        var media: [DrillMedia] = []
        if let drawing, let saved = DrillDrawingMedia.save(drawing, drillId: id, existing: nil, sortOrder: 0) {
            media.append(saved)
        }
        dataManager.addDrill(DrillItem.mediaDrill(id: id, name: trimmedName, description: description, clips: clips, media: media))
        dismiss()
    }
}

/// A media drill's row in the library: its first clip small, its name, how
/// many clips and the start of its description.
struct MediaDrillRowLabel: View {
    let drill: DrillItem
    @State private var asset: PHAsset?

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let clips = drill.clips
        HStack(spacing: 12) {
            Group {
                if let asset {
                    VaultThumbnail(asset: asset, side: 160)
                } else {
                    Color(.tertiarySystemFill)
                        .overlay(Image(systemName: "film").foregroundStyle(.secondary))
                }
            }
            .frame(width: 64, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(drill.localizedName).font(.body.weight(.semibold))
                Text(subtitle(clips.count))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .task(id: clips.first?.media.id) {
            guard PhotoVault.hasAccess, let first = clips.first else { asset = nil; return }
            asset = PhotoVault.assets(for: [first.media]).first?.asset
        }
    }

    private func subtitle(_ count: Int) -> String {
        let n = isChinese ? "\(count) 个片段" : (count == 1 ? "1 clip" : "\(count) clips")
        let words = drill.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        return words.isEmpty ? n : "\(n) · \(words)"
    }
}

/// Under a media drill's row in a session's plan: its clips, one tap from the
/// coaching player.
struct MediaClipsLine: View {
    let drill: DrillItem
    @EnvironmentObject var dataManager: DataManager
    @State private var opened: SessionClip?
    @State private var access = PhotoVault.hasAccess

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    var body: some View {
        let clips = dataManager.clips(of: .drill(drill.id))
        let found = access ? SessionClipAssets.resolve(clips) : []
        if !clips.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Label(isChinese ? "\(clips.count) 个片段" : (clips.count == 1 ? "1 clip" : "\(clips.count) clips"),
                          systemImage: "play.rectangle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                    ForEach(found, id: \.clip.id) { item in
                        Button { opened = item.clip } label: {
                            VaultThumbnail(asset: item.asset, side: 200)
                                .frame(width: 92, height: 60)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("plan.media.clip")
                    }
                    if !access {
                        Button(isChinese ? "允许访问照片" : "Allow Photos") { Task { access = await PhotoVault.requestAccess() } }
                            .font(.caption)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("plan.media")
            .sheet(item: $opened) { clip in
                NavigationStack { ClipViewer(owner: .drill(drill.id), start: clip.id, canEdit: false) }
                    .environmentObject(dataManager)
                    .presentationSizing(.page)
            }
        }
    }
}
