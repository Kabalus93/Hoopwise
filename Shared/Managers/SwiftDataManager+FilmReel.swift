import Foundation
import SwiftData
import Combine

// MARK: - Reels (Film Study step 2 — Models/FilmReel.swift)
//
// One SDDrillMedia row a reel (kind "studyReel", no drill); its voice-over in
// a second row (kind "studyReelVoice"). `setReel` is THE writer of a reel;
// `setReelVoice` of its voice.
extension SwiftDataManager {

    private func reelRows() -> [SDDrillMedia] {
        let kind = Reels.kind
        let descriptor = FetchDescriptor<SDDrillMedia>(predicate: #Predicate { $0.kindRaw == kind })
        return ((try? modelContext.fetch(descriptor)) ?? []).sorted { $0.updatedAt > $1.updatedAt }
    }

    private func reelRows(of id: UUID) -> [SDDrillMedia] {
        reelRows().filter { Reels.decode(caption: $0.caption)?.id == id }
    }

    private func voiceRows(of reel: UUID) -> [SDDrillMedia] {
        let kind = Reels.voiceKind
        let descriptor = FetchDescriptor<SDDrillMedia>(predicate: #Predicate { $0.kindRaw == kind })
        return ((try? modelContext.fetch(descriptor)) ?? [])
            .filter { Reels.reelId(fromVoice: $0.caption) == reel }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    func loadReels() {
        let reels = Reels.listed(reelRows().compactMap { Reels.decode(caption: $0.caption) })
        guard reels != ReelStore.shared.reels else { return }
        ReelStore.shared.set(reels)
        FilmPreviews.schedule(self)
        objectWillChange.send()
    }

    var studyReels: [StudyReel] { ReelStore.shared.reels }

    func studyReel(_ id: UUID) -> StudyReel? { ReelStore.shared.reel(id) }

    func addReel(_ reel: StudyReel) {
        guard reelRows(of: reel.id).isEmpty else { return }
        let row = SDDrillMedia(id: reel.id, caption: Reels.caption(reel))
        row.kindRaw = Reels.kind
        modelContext.insert(row)
        do { try modelContext.save() } catch { debugLog("❌ addReel: \(error)") }
        loadReels()
    }

    /// THE writer of a reel: edits the STORED record, keeps the id, folds two
    /// rows of one reel into one, keeps moments and timed drawings inside it.
    func setReel(_ id: UUID, _ change: (inout StudyReel) -> Void) {
        let rows = reelRows(of: id)
        guard let row = rows.first, let stored = Reels.decode(caption: row.caption) else { return }
        var reel = stored
        change(&reel)
        reel.id = stored.id
        reel = Reels.clamped(reel)
        guard reel != stored || rows.count > 1 else { return }
        for extra in rows.dropFirst() { modelContext.delete(extra) }
        row.caption = Reels.caption(reel)
        row.updatedAt = Date()
        do { try modelContext.save() } catch { debugLog("❌ setReel: \(error)") }
        loadReels()
    }

    /// Removes the reel and its voice-over. The films stay; a copy already
    /// sent stays where it went.
    func deleteReel(_ id: UUID) {
        let rows = reelRows(of: id) + voiceRows(of: id)
        guard !rows.isEmpty else { return }
        for row in rows { modelContext.delete(row) }
        do { try modelContext.save() } catch { debugLog("❌ deleteReel: \(error)") }
        ReelVoiceFiles.remove(reel: id)
        loadReels()
    }

    // MARK: Voice-over

    /// The voice-over's audio (AAC), from this device's file else its row.
    func reelVoiceData(_ reel: UUID) -> Data? {
        if let data = ReelVoiceFiles.data(reel: reel) { return data }
        guard let row = voiceRows(of: reel).first, let stored = row.remoteURL, stored.hasPrefix(Reels.audioPrefix),
              let data = Data(base64Encoded: String(stored.dropFirst(Reels.audioPrefix.count))) else { return nil }
        ReelVoiceFiles.write(data, reel: reel)
        return data
    }

    /// THE writer of a reel's voice: the audio in its row and where it sits on
    /// the reel; nil removes it.
    func setReelVoice(_ reel: UUID, audio: Data?, start: Double, length: Double) {
        let rows = voiceRows(of: reel)
        if let audio {
            let stored = Reels.audioPrefix + audio.base64EncodedString()
            if let row = rows.first {
                for extra in rows.dropFirst() { modelContext.delete(extra) }
                row.remoteURL = stored
                row.updatedAt = Date()
            } else {
                let row = SDDrillMedia(remoteURL: stored, caption: Reels.voiceCaption(reel: reel))
                row.kindRaw = Reels.voiceKind
                modelContext.insert(row)
            }
            ReelVoiceFiles.write(audio, reel: reel)
            do { try modelContext.save() } catch { debugLog("❌ setReelVoice: \(error)") }
            setReel(reel) { $0.voice = ReelVoice(start: start, length: length) }
        } else {
            for row in rows { modelContext.delete(row) }
            do { try modelContext.save() } catch { debugLog("❌ setReelVoice: \(error)") }
            ReelVoiceFiles.remove(reel: reel)
            setReel(reel) { $0.voice = nil }
        }
    }
}

/// This device's copy of each reel's voice-over (what the player reads).
enum ReelVoiceFiles {
    static var folder: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("ReelVoices", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func url(reel: UUID) -> URL { folder.appendingPathComponent(reel.uuidString + ".m4a") }

    static func data(reel: UUID) -> Data? { try? Data(contentsOf: url(reel: reel)) }

    static func write(_ data: Data, reel: UUID) { try? data.write(to: url(reel: reel), options: .atomic) }

    static func remove(reel: UUID) { try? FileManager.default.removeItem(at: url(reel: reel)) }
}
