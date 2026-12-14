import Photos
import PhotosUI
import SwiftUI

/// The vault's + : the Photos picker.
struct VaultAddButton: View {
    @Binding var picked: [PhotosPickerItem]
    var matching: PHPickerFilter
    var identifier: String

    private var plus: some View {
        Image(systemName: "plus").font(.subheadline.weight(.bold))
            .frame(width: 32, height: 32)
            .background(Circle().fill(Color(.tertiarySystemFill)))
    }

    var body: some View {
        PhotosPicker(selection: $picked, matching: matching, photoLibrary: .shared()) { plus }
            .accessibilityIdentifier(identifier)
    }
}
