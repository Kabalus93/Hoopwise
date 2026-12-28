import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// THE ROLL-CALL PHOTO (LEDGER ATT-013…018, SPG-037, EXT-002), under the roster:
// no photo → Add Photo (from Photos or from a file — a Mac has no shutter here);
// a photo → its thumbnail (click to see it full size, zoom to 5×), Replace,
// Save with Names… (the iPhone's export: the band in Chinese — count present,
// when it was taken, coach · venue, the names — as one picture), Share, and
// Remove (the photo stays in Photos). A saved photo is written on this Mac
// first, then into Photos › Hoopsidian › Roll calls so every device sees it —
// never from the development copy, which shares the real Photos library.

struct RollCallPhotoStrip: View {
    @EnvironmentObject private var data: DataManager
    let session: SessionEvent

    @State private var picking = false
    @State private var importing = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var viewing = false
    @State private var confirmRemove = false
    @State private var exporting: Data?
    @State private var shareURL: URL?
    @State private var failed: String?

    private var stored: String? {
        let path = data.sessionEvents.first { $0.id == session.id }?.attendancePhotoPath ?? session.attendancePhotoPath
        return (path?.isEmpty ?? true) ? nil : path
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "camera").foregroundStyle(.secondary)
            Text(tr("Roll-Call Photo", "考勤照片")).font(.mac(.headline))
            if let stored {
                RollCallPhotoLoader(stored: stored) { image in
                    Image(platformImage: image).resizable().scaledToFill()
                        .frame(width: 64, height: 44).clipShape(RoundedRectangle(cornerRadius: 6))
                        .onTapGesture { viewing = true }
                        .help(tr("Click to see it full size", "点按查看大图"))
                        .accessibilityAddTraits(.isButton)
                        .accessibilityIdentifier("session.photo.thumbnail")
                } placeholder: { failed in
                    Text(failed ? tr("Unable to load photo", "无法载入照片") : tr("Loading…", "载入中…"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let when = takenAt(stored) {
                    Text(when.shown(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(tr("Save with Names…", "存储带名单的照片…")) { saveWatermarked() }
                    .accessibilityIdentifier("session.photo.export")
                if let shareURL {
                    ShareLink(item: shareURL) { Label(tr("Share…", "分享…"), systemImage: "square.and.arrow.up") }
                }
                addMenu(title: tr("Replace…", "替换…"))
                Button(tr("Remove…", "移除…"), role: .destructive) { confirmRemove = true }
                    .accessibilityIdentifier("session.photo.remove")
            } else {
                Text(tr("None yet", "还没有")).foregroundStyle(.secondary)
                Spacer()
                addMenu(title: tr("Add Photo…", "添加照片…"))
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .task(id: stored) { await prepareShare() }
        .photosPicker(isPresented: $picking, selection: $pickerItem, matching: .images)
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                if let raw = try? await item.loadTransferable(type: Data.self), let image = NSImage(data: raw) { await save(image) }
                pickerItem = nil
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let image = NSImage(contentsOf: url) { Task { await save(image) } } else { failed = tr("That file is not a picture.", "这个文件不是图片。") }
        }
        .fileExporter(isPresented: Binding(get: { exporting != nil }, set: { if !$0 { exporting = nil } }),
                      document: DataDocument(data: exporting ?? Data()), contentType: .jpeg,
                      defaultFilename: "RollCall_\(session.startTime.formatted(.iso8601.year().month().day())).jpg") { _ in }
        .sheet(isPresented: $viewing) { if let stored { RollCallPhotoViewer(stored: stored) } }
        .confirmationDialog(tr("Remove the roll-call photo?", "移除考勤照片？"), isPresented: $confirmRemove, titleVisibility: .visible) {
            Button(tr("Remove", "移除"), role: .destructive) { remove() }
        } message: {
            Text(tr("It leaves this session. A photo already in Photos stays there.", "照片从这节课移除。已在照片库里的照片会保留。"))
        }
        .alert(failed ?? "", isPresented: Binding(get: { failed != nil }, set: { if !$0 { failed = nil } })) { Button(tr("OK", "好")) {} }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("session.photo")
    }

    private func addMenu(title: String) -> some View {
        Menu(title) {
            Button(tr("From Photos…", "从照片库…")) { picking = true }
            Button(tr("From a File…", "从文件…")) { importing = true }
        }
        .fixedSize()
        .accessibilityIdentifier("session.photo.add")
    }

    private func takenAt(_ stored: String) -> Date? {
        RollCallPhotos.takenAt(for: stored) ?? PhotoCaptureManager.shared.attendancePhotoTakenDate(from: stored)
    }

    /// The local file first (shows at once), then Photos on the real app.
    private func save(_ image: NSImage) async {
        if let old = stored { RollCallPhotos.removeLocalCopy(for: old) }
        guard let path = PhotoCaptureManager.shared.saveAttendancePhoto(image, for: session.id) else {
            failed = tr("The photo could not be saved.", "无法存储照片。"); return
        }
        data.setSessionAttendancePhoto(sessionId: session.id, path: path)
        #if !HOOPWISE_MACDEV
        if let reference = await RollCallPhotos.save(image, for: session.id) {
            data.setAttendancePhotoReferences([session.id: reference], replacing: [session.id: path])
        }
        #endif
    }

    private func remove() {
        if let stored { RollCallPhotos.removeLocalCopy(for: stored) }
        data.setSessionAttendancePhoto(sessionId: session.id, path: nil)
    }

    private func watermarked() async -> Data? {
        guard let stored, let base = await RollCallPhotos.exportImage(for: stored) else { return nil }
        let current = data.sessionEvents.first { $0.id == session.id } ?? session
        let picture = data.watermarkedRollCallPhoto(base, session: current, takenAt: takenAt(stored) ?? Date()) ?? base
        return picture.jpegData(compressionQuality: 0.9)
    }

    private func saveWatermarked() {
        Task {
            if let jpeg = await watermarked() { exporting = jpeg } else { failed = tr("The photo could not be loaded.", "无法载入照片。") }
        }
    }

    private func prepareShare() async {
        shareURL = nil
        guard let jpeg = await watermarked() else { return }
        shareURL = ExportFiles.write(jpeg, name: "RollCall_\(session.startTime.formatted(.iso8601.year().month().day())).jpg")
    }
}

/// The roll-call photo full size: pinch or ⌘+ / ⌘− to zoom (to 5×), drag to move.
struct RollCallPhotoViewer: View {
    @Environment(\.dismiss) private var dismiss
    let stored: String
    @State private var zoom: CGFloat = 1
    @State private var base: CGFloat = 1

    var body: some View {
        VStack(spacing: 0) {
            RollCallPhotoLoader(stored: stored) { image in
                ScrollView([.horizontal, .vertical]) {
                    Image(platformImage: image).resizable().scaledToFit()
                        .frame(width: 900 * zoom, height: 620 * zoom)
                }
                .gesture(MagnifyGesture()
                    .onChanged { zoom = min(5, max(1, base * $0.magnification)) }
                    .onEnded { _ in base = zoom })
            } placeholder: { failed in
                ContentUnavailableView(failed ? tr("Unable to load photo", "无法载入照片") : tr("Loading…", "载入中…"), systemImage: "photo")
            }
            Divider()
            HStack {
                Button { set(zoom / 1.5) } label: { Image(systemName: "minus.magnifyingglass") }.keyboardShortcut("-")
                Button { set(zoom * 1.5) } label: { Image(systemName: "plus.magnifyingglass") }.keyboardShortcut("=")
                Text("\(Int((zoom * 100).rounded()))%").monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                Button(tr("Close", "关闭")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(10)
        }
        .frame(width: 940, height: 700)
        .accessibilityIdentifier("session.photo.viewer")
    }

    private func set(_ value: CGFloat) { zoom = min(5, max(1, value)); base = zoom }
}
