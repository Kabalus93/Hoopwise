import SwiftUI
import AVFoundation
import PhotosUI
import ImageIO

nonisolated struct VideoCollage {
    struct Tile: Sendable {
        let photo: CGImage
        let subject: CGImage?
    }
    var tiles: [Tile] = []
    var closing = false
    var light = false
}

@MainActor @Observable
final class CollageEditor {
    var selection: [PhotosPickerItem] = []
    var closing = false
    var light = false
    var busy = false
    var missing = 0
    private var tiles: [VideoCollage.Tile] = []
    private var task: Task<Void, Never>?
    private var key: Key?
    private struct Key: Equatable {
        let source: ObjectIdentifier
        let start: Double
        let duration: Double
        let photos: [PhotosPickerItem]
    }
    var result: VideoCollage { VideoCollage(tiles: tiles, closing: closing, light: light) }

    func cancel() {
        task?.cancel()
        task = nil
        busy = false
    }

    func prepare(source: AVAsset, start: Double, duration: Double, done: @escaping @MainActor () -> Void) {
        cancel()
        let next = Key(source: ObjectIdentifier(source), start: start, duration: duration, photos: selection)
        if key == next { done(); return }
        busy = true
        missing = 0
        task = Task {
            let generator = AVAssetImageGenerator(asset: source)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 920, height: 920)
            let tolerance = CMTime(seconds: min(0.08, duration / 24), preferredTimescale: 600)
            generator.requestedTimeToleranceBefore = tolerance
            generator.requestedTimeToleranceAfter = tolerance
            var output: [VideoCollage.Tile] = []
            var skipped = 0
            for i in 0..<8 {
                guard !Task.isCancelled else { return }
                var image: CGImage?
                if i < next.photos.count {
                    if let data = try? await next.photos[i].loadTransferable(type: Data.self) {
                        image = await Task.detached(priority: .userInitiated) { Self.decode(data) }.value
                    }
                    if image == nil { skipped += 1 }
                }
                if image == nil {
                    let t = start + duration * (Double(i) + 0.5) / 8
                    image = try? await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)).image
                }
                guard let image, !Task.isCancelled else { continue }
                let tile = await Task.detached(priority: .userInitiated) {
                    let mask = ProfileBackgroundRemoval.cutOut(image)
                    return VideoCollage.Tile(photo: image, subject: mask.flatMap(ProfileBackgroundRemoval.transparent))
                }.value
                output.append(tile)
            }
            guard !Task.isCancelled else { return }
            tiles = output
            missing = skipped + 8 - output.count
            key = missing == 0 ? next : nil
            busy = false
            task = nil
            done()
        }
    }

    nonisolated private static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 920,
            kCGImageSourceCreateThumbnailWithTransform: true
        ] as CFDictionary)
    }
}

struct CollageControls: View {
    @Bindable var editor: CollageEditor
    let zh: Bool
    let update: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker(zh ? "位置" : "Position", selection: $editor.closing) {
                Text(zh ? "开场" : "Opening").tag(false)
                Text(zh ? "结尾" : "Finish").tag(true)
            }.pickerStyle(.segmented)
            Picker(zh ? "底色" : "Paper", selection: $editor.light) {
                Text(zh ? "黑色" : "Black").tag(false)
                Text(zh ? "白色" : "White").tag(true)
            }.pickerStyle(.segmented)
            let count = editor.selection.count
            HStack {
                PhotosPicker(selection: $editor.selection, maxSelectionCount: 8, selectionBehavior: .ordered, matching: .images) {
                    Label(zh ? "选照片 · \(count)/8" : "Choose photos · \(count)/8", systemImage: "photo.stack")
                }
                if !editor.selection.isEmpty {
                    Button(zh ? "清除" : "Clear") { editor.selection = [] }
                }
            }
            if editor.busy {
                ProgressView(zh ? "正在制作拼贴…" : "Building collage…")
            } else if editor.missing > 0 {
                Text(zh ? "部分素材不可用，已使用可用画面。" : "Some images were unavailable. Using the available frames.")
                Button(zh ? "重试" : "Retry", action: update)
            }
            Text(zh ? "空位自动使用片段中的画面。请确认所有出镜者的发布许可。" : "Clip frames fill empty slots. Check consent for everyone pictured.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .onChange(of: editor.selection) { _, _ in update() }
        .onChange(of: editor.light) { _, _ in update() }
        .onChange(of: editor.closing) { _, _ in update() }
    }
}
