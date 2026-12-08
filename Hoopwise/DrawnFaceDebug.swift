#if DEBUG
import SwiftUI

/// HOOPWISE_SHOT=drawnFaces (step 1 of the drawn faces, 8 Dec 2026): the
/// automatic faces of the store's athletes in both styles on their level
/// colours, then the REAL player card front with their photo beside the same
/// card with the drawn face standing in for it (a clear PNG, so the card
/// treats it as a cut-out). Nothing is written to the store.
/// HOOPWISE_SHOT=faceBuilder opens the builder for the first enrolled athlete
/// (Done writes nothing there).
struct DrawnFacesGallery: View {
    @EnvironmentObject var dm: DataManager

    private var athletes: [Student] {
        let enrolled = Set(dm.programs.flatMap(\.enrolledStudentIds))
        return dm.students.filter { enrolled.contains($0.id) }
            .sorted { $0.primaryDisplayName < $1.primaryDisplayName }
    }

    private var cardStudent: Student? {
        athletes.max { ($0.profileImageData?.count ?? 0) < ($1.profileImageData?.count ?? 0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Drawn faces").font(.title2.bold())
                Text("Automatic faces from each athlete's id (no beards, gestures or hats; glasses 15 %), on their level colour.")
                    .font(.subheadline).foregroundStyle(.secondary)

                section("Head and shoulders", style: .full)
                section("Face only", style: .neutral)

                if let student = cardStudent {
                    Text("On the real player card").font(.headline).padding(.top, 8)
                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: 20) {
                            labelled("Photo") { AthleteCardFront(card: dm.athleteCard(for: student)) }
                            labelled("Drawn face") { AthleteCardFront(card: faceCard(for: student)) }
                            labelled("Back") { AthleteCardBack(card: faceCard(for: student)) }
                        }
                        .padding(.bottom, 8)
                    }
                    .environment(\.colorScheme, .light)
                }
            }
            .padding(20)
        }
        .accessibilityIdentifier("drawnFaces.gallery")
    }

    private func section(_ title: String, style: DrawnFaceStyle) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12)], spacing: 12) {
                ForEach(athletes.prefix(18), id: \.id) { s in
                    VStack(spacing: 4) {
                        DrawnFaceView(face: s.drawnFace.inStyle(style),
                                      background: Color(hex: dm.photoBackdropHex(for: s.id)))
                            .clipShape(style == .neutral ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 18)))
                        Text(s.primaryDisplayName).font(.caption2).lineLimit(1)
                    }
                }
            }
        }
    }

    private func labelled<V: View>(_ title: String, @ViewBuilder _ content: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.bold()).foregroundStyle(.secondary)
            content()
        }
    }

    /// The card as it would be with the drawn face in place of the photo.
    private func faceCard(for student: Student) -> AthleteCardFacts {
        var copy = student
        copy.profileImageData = student.drawnFace.pngData()
        return dm.athleteCard(for: copy)
    }
}
#endif
