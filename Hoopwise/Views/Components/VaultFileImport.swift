import Photos
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// THE MAC VAULT TAKES FILES (3 Dec 2026, Luther: "do the same for the media
/// vault on the Mac" — after roll-call photos moved into Photos). On a Mac the
/// coach's pictures are often files in Finder, not in Photos. A file added to
/// a vault (Add from Files…, or dropped on the card) is IMPORTED INTO PHOTOS
/// first — the vault only ever names Photos assets, by their iCloud id — so
/// it reaches the iPhone and iPad like any other vault photo. The file in
/// Finder is left where it is.
@MainActor
enum VaultFileImport {
    static let types: [UTType] = [.image, .movie]

    /// Imports the files into Photos; the new photos' local identifiers.
    static func importIntoPhotos(_ urls: [URL]) async -> [String] {
        guard !urls.isEmpty, await PhotoVault.requestAccess() else { return [] }
        var ids: [String] = []
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let type = UTType(filenameExtension: url.pathExtension)
            let isVideo = type?.conforms(to: .movie) == true
            guard isVideo || type?.conforms(to: .image) == true else { continue }
            var placeholder: String?
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    let request = PHAssetCreationRequest.forAsset()
                    let options = PHAssetResourceCreationOptions()
                    options.shouldMoveFile = false
                    options.originalFilename = url.lastPathComponent
                    request.addResource(with: isVideo ? .video : .photo, fileURL: url, options: options)
                    placeholder = request.placeholderForCreatedAsset?.localIdentifier
                }
            } catch {
                debugLog("📷 vault import \(url.lastPathComponent): \(error)")
            }
            if let placeholder { ids.append(placeholder) }
        }
        return ids
    }
}

extension View {
    /// Mac only: a file importer (shown while `isPresented`) and drop of image
    /// / video files from Finder onto the view; both import into Photos and
    /// hand the new photos' identifiers to `onImport`.
    func vaultFileImport(isPresented: Binding<Bool>, onImport: @escaping ([String]) -> Void) -> some View {
        modifier(VaultFileImportModifier(isPresented: isPresented, onImport: onImport))
    }
}

private struct VaultFileImportModifier: ViewModifier {
    @Binding var isPresented: Bool
    let onImport: ([String]) -> Void
    @State private var dropTargeted = false
    @State private var importing = false

    func body(content: Content) -> some View {
        if FilmRoom.isOn {
            content
                .overlay {
                    if dropTargeted || importing {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                            .overlay {
                                if importing { ProgressView() }
                            }
                            .allowsHitTesting(false)
                    }
                }
                .dropDestination(for: URL.self) { urls, _ in
                    let files = urls.filter(\.isFileURL)
                    guard !files.isEmpty else { return false }
                    run(files)
                    return true
                } isTargeted: { dropTargeted = $0 }
                .fileImporter(isPresented: $isPresented, allowedContentTypes: VaultFileImport.types,
                              allowsMultipleSelection: true) { result in
                    if case .success(let urls) = result { run(urls) }
                }
        } else {
            content
        }
    }

    private func run(_ urls: [URL]) {
        importing = true
        Task { @MainActor in
            let ids = await VaultFileImport.importIntoPhotos(urls)
            importing = false
            if !ids.isEmpty { onImport(ids) }
        }
    }
}

/// The vault's + : the Photos picker; on the Mac a menu — From Photos… /
/// From Files….
struct VaultAddButton: View {
    @Binding var picked: [PhotosPickerItem]
    @Binding var importingFiles: Bool
    var matching: PHPickerFilter
    var identifier: String
    @State private var showingPhotos = false

    private var isChinese: Bool { LocalizationManager.shared.currentLanguage == .chinese }

    private var plus: some View {
        Image(systemName: "plus").font(.subheadline.weight(.bold))
            .frame(width: 32, height: 32)
            .background(Circle().fill(Color(.tertiarySystemFill)))
    }

    var body: some View {
        if FilmRoom.isOn {
            Menu {
                Button { showingPhotos = true } label: {
                    Label(isChinese ? "从照片添加…" : "From Photos…", systemImage: "photo.on.rectangle")
                }
                Button { importingFiles = true } label: {
                    Label(isChinese ? "从文件添加…" : "From Files…", systemImage: "folder")
                }
            } label: { plus }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .fixedSize()
            .accessibilityIdentifier(identifier)
            .photosPicker(isPresented: $showingPhotos, selection: $picked, matching: matching, photoLibrary: .shared())
        } else {
            PhotosPicker(selection: $picked, matching: matching, photoLibrary: .shared()) { plus }
                .accessibilityIdentifier(identifier)
        }
    }
}
