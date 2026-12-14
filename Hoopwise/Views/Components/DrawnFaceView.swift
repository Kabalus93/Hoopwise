import SwiftUI
import UIKit

/// A drawn face (Models/Faces/DrawnFace.swift) on an optional background —
/// vector all the way, so it stays sharp at any size and on paper.
struct DrawnFaceView: View {
    let face: DrawnFace
    var framing: DrawnFace.Framing = .portrait
    var background: Color? = nil

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            if let background { context.fill(Path(rect), with: .color(background)) }
            context.withCGContext { ctx in face.draw(in: ctx, rect: rect, framing: framing) }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("Drawn face")
    }
}

