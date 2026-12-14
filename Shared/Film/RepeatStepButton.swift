import SwiftUI

// Lifted from Hoopwise/Views/Hub/FilmCutScreen.swift (14 Dec 2026): the reel
// editor (shared with the Mac) steps frames with it. The two fills are the
// system's on the iPhone and iPad, unchanged.

enum FilmFill {
    #if canImport(UIKit)
    static let pressed = Color(.secondarySystemFill)
    static let rest = Color(.tertiarySystemFill)
    #else
    static let pressed = Color.secondary.opacity(0.28)
    static let rest = Color.secondary.opacity(0.14)
    #endif
}

/// One frame on a tap; held, it keeps stepping (after a third of a second,
/// twelve frames a second).
struct RepeatStepButton: View {
    let symbol: String
    let label: String
    let identifier: String
    let step: () -> Void
    @State private var timer: Timer?
    @State private var pressed = false

    var body: some View {
        Image(systemName: symbol)
            .font(.body)
            .foregroundStyle(.primary)
            .frame(width: 48, height: 40)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(pressed ? FilmFill.pressed : FilmFill.rest))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !pressed else { return }
                        pressed = true
                        step()
                        timer?.invalidate()
                        timer = Timer.scheduledTimer(withTimeInterval: 0.33, repeats: false) { _ in
                            MainActor.assumeIsolated {
                                guard pressed else { return }
                                timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 12, repeats: true) { _ in
                                    MainActor.assumeIsolated { step() }
                                }
                            }
                        }
                    }
                    .onEnded { _ in
                        pressed = false
                        timer?.invalidate()
                        timer = nil
                    }
            )
            .onDisappear { timer?.invalidate(); timer = nil }
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { step() }
            .accessibilityIdentifier(identifier)
    }
}
